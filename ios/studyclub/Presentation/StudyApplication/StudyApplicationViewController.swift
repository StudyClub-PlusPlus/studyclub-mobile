import Combine
import UIKit

@MainActor
final class StudyApplicationViewController: UIViewController, UIAdaptivePresentationControllerDelegate, UITextFieldDelegate, UITextViewDelegate {
    private enum UTF16FieldKey: Hashable {
        case discordNickname
        case availableDays
        case scheduleAgreed
        case answers
        case answer([UTF16.CodeUnit])

        init(_ field: ApplicationValidationField) {
            switch field {
            case .discordNickname: self = .discordNickname
            case .availableDays: self = .availableDays
            case .scheduleAgreed: self = .scheduleAgreed
            case .answers: self = .answers
            case let .answer(questionID): self = .answer(Array(questionID.utf16))
            }
        }
    }

    private struct UTF16QuestionKey: Hashable {
        let units: [UTF16.CodeUnit]

        init(_ questionID: String) {
            units = Array(questionID.utf16)
        }
    }

    private struct ChoiceRowControl {
        let value: String? // nil means "other"
        let button: UIButton
        let iconView: UIImageView
        let label: UILabel
        let minHeightConstraint: NSLayoutConstraint
    }

    private struct QuestionControls {
        let question: ApplicationQuestion
        let cardView: UIView
        let errorLabel: UILabel
        var textField: UITextField?
        var textView: UITextView?
        var textViewPlaceholder: UILabel?
        var textViewPlaceholderBottom: NSLayoutConstraint?
        var choiceRows: [ChoiceRowControl] = []
        var otherField: UITextField?
        var otherFieldMinHeight: NSLayoutConstraint?
        var selectButton: UIButton?
    }

    private let viewModel: StudyApplicationViewModel
    private let isDesignSystemEnabled: Bool
    private let palette: AppTheme.Palette.Scheme
    private let discordPresenter = DiscordLinkRequiredPresenter()

    var onRecheckDiscord: ((UUID?, @escaping @MainActor (SettingAccountViewModel.MemberRefreshOutcome) -> Void) -> Void)?
    var onDismissed: (() -> Void)?

    private var cancellables = Set<AnyCancellable>()
    private var renderedFormRevision = -1
    private var lastDayRowUsesAccessibilityLayout: Bool?
    private var fieldViews: [UTF16FieldKey: UIView] = [:]
    private var questionControls: [UTF16QuestionKey: QuestionControls] = [:]
    private var stateIconWidthConstraint: NSLayoutConstraint?
    private var stateIconHeightConstraint: NSLayoutConstraint?
    private var dayChipButtons: [ApplicationDay: UIButton] = [:]
    private var dayChipMinHeightConstraints: [ApplicationDay: NSLayoutConstraint] = [:]
    private var scheduleCardMinHeightConstraint: NSLayoutConstraint?
    private var submitButtonMinHeightConstraint: NSLayoutConstraint?
    private var retryButtonMinHeightConstraint: NSLayoutConstraint?
    private var reloadRequiredButtonMinHeightConstraint: NSLayoutConstraint?
    private var successDoneButtonMinHeightConstraint: NSLayoutConstraint?
    private var borderedViews: [UIView] = []
    private var activeTextFieldIDs: [ObjectIdentifier: UTF16QuestionKey] = [:]
    private var otherTextFieldIDs: [ObjectIdentifier: UTF16QuestionKey] = [:]
    private var textViewIDs: [ObjectIdentifier: UTF16QuestionKey] = [:]
    private var currentDiscordNicknameFieldID: ObjectIdentifier?

    // MARK: - Fixed Views

    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.alwaysBounceVertical = true
        view.keyboardDismissMode = .interactive
        return view
    }()
    private let contentStack: UIStackView = {
        let view = UIStackView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.axis = .vertical
        view.spacing = AppTheme.Layout.sectionGap
        return view
    }()

    // State overlays
    private let stateContainer = UIView()
    private let stateStack: UIStackView = {
        let view = UIStackView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.axis = .vertical
        view.alignment = .center
        view.spacing = AppTheme.Spacing.medium
        return view
    }()
    private let stateSpinner: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .medium)
        view.hidesWhenStopped = true
        return view
    }()
    private let stateIconView: UIImageView = {
        let view = UIImageView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.contentMode = .scaleAspectFit
        view.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 36, weight: .regular)
        return view
    }()
    private let stateTitleLabel = UILabel()
    private let stateMessageLabel = UILabel()
    private let retryButton = UIButton(type: .system)
    private let successDoneButton = UIButton(type: .system)

    // Form header & banners
    private let noticeBannerView = UIView()
    private let noticeBannerLabel = UILabel()
    private let headerCard = UIStackView()
    private let formTitleLabel = UILabel()
    private let formDescriptionLabel = UILabel()
    private let scheduleSummaryContainer = UIView()
    private let scheduleSummaryLabel = UILabel()

    // Reload-required card (after 409 refetch failure)
    private let reloadRequiredCard = UIStackView()
    private let reloadRequiredTitleLabel = UILabel()
    private let reloadRequiredMessageLabel = UILabel()
    private let reloadRequiredButton = UIButton(type: .system)

    // Discord nickname card
    private let discordCard = UIStackView()
    private let discordHeaderRow = UIStackView()
    private let discordTitleLabel = UILabel()
    private let discordRequiredLabel = UILabel()
    private let discordTextField = UITextField()
    private var discordTextFieldMinHeight: NSLayoutConstraint?
    private let discordHelperLabel = UILabel()
    private let discordErrorLabel = UILabel()

    // Available days card
    private let daysCard = UIStackView()
    private let daysHeaderRow = UIStackView()
    private let daysTitleLabel = UILabel()
    private let daysRequiredLabel = UILabel()
    private let daysRowsStack: UIStackView = {
        let view = UIStackView()
        view.axis = .vertical
        view.spacing = AppTheme.Spacing.small
        return view
    }()
    private let daysErrorLabel = UILabel()

    // Schedule agreement card
    private let scheduleCard = UIStackView()
    private let scheduleAgreeButton = UIButton(type: .system)
    private let scheduleAgreeIcon = UIImageView()
    private let scheduleAgreeLabel = UILabel()
    private let scheduleErrorLabel = UILabel()

    // Dynamic questions
    private let generalAnswersErrorLabel = UILabel()
    private let questionsStack: UIStackView = {
        let view = UIStackView()
        view.axis = .vertical
        view.spacing = AppTheme.Layout.sectionGap
        return view
    }()

    // Submit error & action
    private let submitErrorBannerView = UIView()
    private let submitErrorBannerLabel = UILabel()
    private let submitButton = UIButton(type: .system)
    private let submitSpinner: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .medium)
        view.hidesWhenStopped = true
        return view
    }()

    // MARK: - Init

    convenience init(viewModel: StudyApplicationViewModel) {
        self.init(viewModel: viewModel, isDesignSystemEnabled: AppTheme.isStudyDesignSystemEnabled)
    }

    init(viewModel: StudyApplicationViewModel, isDesignSystemEnabled: Bool) {
        self.viewModel = viewModel
        self.isDesignSystemEnabled = isDesignSystemEnabled
        self.palette = AppTheme.Palette.scheme(isDesignSystemEnabled: isDesignSystemEnabled)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        configureView()
        bindViewModel()
        registerForTraitChanges([
            UITraitPreferredContentSizeCategory.self,
            UITraitUserInterfaceStyle.self,
            UITraitDisplayScale.self
        ]) { (self: StudyApplicationViewController, _) in
            self.handleTraitChanges()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        navigationController?.presentationController?.delegate = self
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateBorders()
    }

    // MARK: - View Construction

    private func configureView() {
        title = "스터디 신청"
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = palette.canvas
        view.tintColor = palette.accent
        navigationController?.navigationBar.tintColor = palette.accent
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "닫기",
            style: .plain,
            target: self,
            action: #selector(didTapClose)
        )

        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor)
        ])

        scrollView.addSubview(contentStack)
        let preferredWidth = contentStack.widthAnchor.constraint(
            equalTo: scrollView.frameLayoutGuide.widthAnchor,
            constant: -2 * AppTheme.Layout.screenHorizontal
        )
        preferredWidth.priority = .init(999)
        NSLayoutConstraint.activate([
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: AppTheme.Spacing.regular),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -AppTheme.Spacing.xLarge),
            contentStack.leadingAnchor.constraint(greaterThanOrEqualTo: scrollView.contentLayoutGuide.leadingAnchor, constant: AppTheme.Layout.screenHorizontal),
            contentStack.trailingAnchor.constraint(lessThanOrEqualTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -AppTheme.Layout.screenHorizontal),
            contentStack.centerXAnchor.constraint(equalTo: scrollView.frameLayoutGuide.centerXAnchor),
            contentStack.widthAnchor.constraint(lessThanOrEqualToConstant: AppTheme.Layout.readableMaxWidth),
            preferredWidth,
            scrollView.contentLayoutGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])

        configureStateContainer()
        configureBannersAndHeader()
        configureReloadRequiredCard()
        configureDiscordCard()
        configureDaysCard()
        configureScheduleCard()
        configureQuestionsAndSubmit()
        rebuildDayChipRows()
        updateBorders()
    }

    private func configureStateContainer() {
        stateContainer.translatesAutoresizingMaskIntoConstraints = false
        stateContainer.backgroundColor = palette.canvas
        view.addSubview(stateContainer)
        NSLayoutConstraint.activate([
            stateContainer.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            stateContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stateContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stateContainer.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])

        stateContainer.addSubview(stateStack)
        NSLayoutConstraint.activate([
            stateStack.centerYAnchor.constraint(equalTo: stateContainer.centerYAnchor),
            stateStack.centerXAnchor.constraint(equalTo: stateContainer.centerXAnchor),
            stateStack.leadingAnchor.constraint(greaterThanOrEqualTo: stateContainer.leadingAnchor, constant: AppTheme.Spacing.large),
            stateStack.trailingAnchor.constraint(lessThanOrEqualTo: stateContainer.trailingAnchor, constant: -AppTheme.Spacing.large),
            stateStack.topAnchor.constraint(greaterThanOrEqualTo: stateContainer.topAnchor, constant: AppTheme.Spacing.large),
            stateStack.bottomAnchor.constraint(lessThanOrEqualTo: stateContainer.bottomAnchor, constant: -AppTheme.Spacing.large),
            stateStack.widthAnchor.constraint(lessThanOrEqualToConstant: AppTheme.Layout.readableMaxWidth)
        ])

        stateSpinner.color = palette.accent
        stateStack.addArrangedSubview(stateSpinner)
        stateStack.addArrangedSubview(stateIconView)
        stateIconWidthConstraint = stateIconView.widthAnchor.constraint(equalToConstant: 44)
        stateIconHeightConstraint = stateIconView.heightAnchor.constraint(equalToConstant: 44)
        stateIconWidthConstraint?.isActive = true
        stateIconHeightConstraint?.isActive = true

        AppTheme.Typography.apply(.sectionTitle, to: stateTitleLabel, color: palette.primaryText)
        stateTitleLabel.textAlignment = .center
        stateStack.addArrangedSubview(stateTitleLabel)

        AppTheme.Typography.apply(
            .bodySmall,
            to: stateMessageLabel,
            color: AccountPresentationColors.secondaryText(isDesignSystemEnabled: isDesignSystemEnabled)
        )
        stateMessageLabel.textAlignment = .center
        stateStack.addArrangedSubview(stateMessageLabel)

        configurePrimaryButton(retryButton, title: "다시 시도")
        retryButton.addTarget(self, action: #selector(didTapRetry), for: .touchUpInside)
        stateStack.addArrangedSubview(retryButton)
        retryButtonMinHeightConstraint = retryButton.heightAnchor.constraint(greaterThanOrEqualToConstant: AppTheme.Layout.controlHeight)
        retryButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 160).isActive = true

        configurePrimaryButton(successDoneButton, title: "확인")
        successDoneButton.addTarget(self, action: #selector(didTapSuccessDone), for: .touchUpInside)
        stateStack.addArrangedSubview(successDoneButton)
        successDoneButtonMinHeightConstraint = successDoneButton.heightAnchor.constraint(greaterThanOrEqualToConstant: AppTheme.Layout.controlHeight)
        successDoneButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 160).isActive = true
    }

    private func configureBannersAndHeader() {
        configureBanner(
            container: noticeBannerView,
            label: noticeBannerLabel,
            background: palette.warning.background,
            foreground: warningForegroundColor()
        )
        contentStack.addArrangedSubview(noticeBannerView)

        styleCardStack(headerCard, spacing: AppTheme.Spacing.small)
        AppTheme.Typography.apply(.pageHeading, to: formTitleLabel, color: palette.primaryText)
        AppTheme.Typography.apply(
            .bodySmall,
            to: formDescriptionLabel,
            color: AccountPresentationColors.secondaryText(isDesignSystemEnabled: isDesignSystemEnabled)
        )
        scheduleSummaryContainer.backgroundColor = palette.subtleSurface
        scheduleSummaryContainer.layer.cornerRadius = AppTheme.Radius.control
        scheduleSummaryContainer.layer.cornerCurve = .continuous
        scheduleSummaryContainer.translatesAutoresizingMaskIntoConstraints = false
        scheduleSummaryLabel.translatesAutoresizingMaskIntoConstraints = false
        AppTheme.Typography.apply(.helper, to: scheduleSummaryLabel, color: palette.primaryText)
        scheduleSummaryContainer.addSubview(scheduleSummaryLabel)
        NSLayoutConstraint.activate([
            scheduleSummaryLabel.topAnchor.constraint(equalTo: scheduleSummaryContainer.topAnchor, constant: AppTheme.Spacing.small),
            scheduleSummaryLabel.bottomAnchor.constraint(equalTo: scheduleSummaryContainer.bottomAnchor, constant: -AppTheme.Spacing.small),
            scheduleSummaryLabel.leadingAnchor.constraint(equalTo: scheduleSummaryContainer.leadingAnchor, constant: AppTheme.Spacing.medium),
            scheduleSummaryLabel.trailingAnchor.constraint(equalTo: scheduleSummaryContainer.trailingAnchor, constant: -AppTheme.Spacing.medium)
        ])

        headerCard.addArrangedSubview(formTitleLabel)
        headerCard.addArrangedSubview(formDescriptionLabel)
        headerCard.addArrangedSubview(scheduleSummaryContainer)
        contentStack.addArrangedSubview(headerCard)
    }

    private func configureReloadRequiredCard() {
        styleCardStack(reloadRequiredCard, spacing: AppTheme.Spacing.medium)
        reloadRequiredCard.backgroundColor = palette.warning.background
        AppTheme.Typography.apply(.sectionTitle, to: reloadRequiredTitleLabel, color: warningForegroundColor())
        reloadRequiredTitleLabel.text = "최신 신청 폼을 다시 불러와 주세요"
        AppTheme.Typography.apply(.bodySmall, to: reloadRequiredMessageLabel, color: palette.primaryText)
        configurePrimaryButton(reloadRequiredButton, title: "최신 폼 다시 불러오기")
        reloadRequiredButton.addTarget(self, action: #selector(didTapReloadConflictForm), for: .touchUpInside)
        reloadRequiredCard.addArrangedSubview(reloadRequiredTitleLabel)
        reloadRequiredCard.addArrangedSubview(reloadRequiredMessageLabel)
        reloadRequiredCard.addArrangedSubview(reloadRequiredButton)
        reloadRequiredButtonMinHeightConstraint = reloadRequiredButton.heightAnchor.constraint(greaterThanOrEqualToConstant: AppTheme.Layout.controlHeight)
        reloadRequiredCard.isHidden = true
        contentStack.addArrangedSubview(reloadRequiredCard)
    }

    private func configureDiscordCard() {
        styleCardStack(discordCard, spacing: AppTheme.Spacing.small)
        configureFieldHeader(
            row: discordHeaderRow,
            titleLabel: discordTitleLabel,
            title: "Discord 닉네임",
            badgeLabel: discordRequiredLabel,
            isRequired: true
        )
        discordCard.addArrangedSubview(discordHeaderRow)

        configureTextField(discordTextField, placeholder: "Discord 닉네임을 입력해 주세요")
        discordTextField.delegate = self
        discordTextField.addTarget(self, action: #selector(discordNicknameChanged(_:)), for: .editingChanged)
        currentDiscordNicknameFieldID = ObjectIdentifier(discordTextField)
        discordCard.addArrangedSubview(discordTextField)
        discordTextFieldMinHeight = discordTextField.heightAnchor.constraint(greaterThanOrEqualToConstant: AppTheme.Layout.controlHeight)

        AppTheme.Typography.apply(
            .helper,
            to: discordHelperLabel,
            color: AccountPresentationColors.secondaryText(isDesignSystemEnabled: isDesignSystemEnabled)
        )
        discordHelperLabel.text = "스터디에서 사용할 Discord 닉네임이에요. 수정하면 계정에도 함께 반영돼요."
        discordCard.addArrangedSubview(discordHelperLabel)

        configureErrorLabel(discordErrorLabel)
        discordCard.addArrangedSubview(discordErrorLabel)

        contentStack.addArrangedSubview(discordCard)
        fieldViews[.discordNickname] = discordCard
    }

    private func configureDaysCard() {
        styleCardStack(daysCard, spacing: AppTheme.Spacing.small)
        configureFieldHeader(
            row: daysHeaderRow,
            titleLabel: daysTitleLabel,
            title: "참여 가능한 요일",
            badgeLabel: daysRequiredLabel,
            isRequired: true
        )
        daysCard.addArrangedSubview(daysHeaderRow)

        for day in ApplicationDay.allCases {
            let button = makeDayChipButton(for: day)
            dayChipButtons[day] = button
            dayChipMinHeightConstraints[day] = button.heightAnchor.constraint(
                greaterThanOrEqualToConstant: AppTheme.Layout.compactControlHeight
            )
        }
        daysCard.addArrangedSubview(daysRowsStack)

        configureErrorLabel(daysErrorLabel)
        daysCard.addArrangedSubview(daysErrorLabel)

        contentStack.addArrangedSubview(daysCard)
        fieldViews[.availableDays] = daysCard
    }

    private func configureScheduleCard() {
        styleCardStack(scheduleCard, spacing: AppTheme.Spacing.small)
        scheduleAgreeButton.translatesAutoresizingMaskIntoConstraints = false
        scheduleAgreeButton.addTarget(self, action: #selector(didTapScheduleAgreed), for: .touchUpInside)

        scheduleAgreeIcon.translatesAutoresizingMaskIntoConstraints = false
        scheduleAgreeIcon.contentMode = .scaleAspectFit
        scheduleAgreeIcon.isUserInteractionEnabled = false
        scheduleAgreeIcon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 22, weight: .regular)

        scheduleAgreeLabel.translatesAutoresizingMaskIntoConstraints = false
        scheduleAgreeLabel.isUserInteractionEnabled = false
        AppTheme.Typography.apply(.body, to: scheduleAgreeLabel, color: palette.primaryText)
        scheduleAgreeLabel.text = "정규 스터디 일정에 참여할 수 있어요"

        scheduleAgreeButton.addSubview(scheduleAgreeIcon)
        scheduleAgreeButton.addSubview(scheduleAgreeLabel)
        NSLayoutConstraint.activate([
            scheduleAgreeIcon.leadingAnchor.constraint(equalTo: scheduleAgreeButton.leadingAnchor),
            scheduleAgreeIcon.centerYAnchor.constraint(equalTo: scheduleAgreeButton.centerYAnchor),
            scheduleAgreeIcon.widthAnchor.constraint(equalToConstant: 24),
            scheduleAgreeIcon.heightAnchor.constraint(equalToConstant: 24),
            scheduleAgreeLabel.leadingAnchor.constraint(equalTo: scheduleAgreeIcon.trailingAnchor, constant: AppTheme.Spacing.small),
            scheduleAgreeLabel.trailingAnchor.constraint(equalTo: scheduleAgreeButton.trailingAnchor),
            scheduleAgreeLabel.topAnchor.constraint(equalTo: scheduleAgreeButton.topAnchor, constant: AppTheme.Spacing.small),
            scheduleAgreeLabel.bottomAnchor.constraint(equalTo: scheduleAgreeButton.bottomAnchor, constant: -AppTheme.Spacing.small)
        ])
        scheduleCardMinHeightConstraint = scheduleAgreeButton.heightAnchor.constraint(
            greaterThanOrEqualToConstant: AppTheme.Layout.compactControlHeight
        )
        scheduleCard.addArrangedSubview(scheduleAgreeButton)

        configureErrorLabel(scheduleErrorLabel)
        scheduleCard.addArrangedSubview(scheduleErrorLabel)

        contentStack.addArrangedSubview(scheduleCard)
        fieldViews[.scheduleAgreed] = scheduleCard
    }

    private func configureQuestionsAndSubmit() {
        configureErrorLabel(generalAnswersErrorLabel)
        contentStack.addArrangedSubview(generalAnswersErrorLabel)
        fieldViews[.answers] = generalAnswersErrorLabel

        contentStack.addArrangedSubview(questionsStack)

        configureBanner(
            container: submitErrorBannerView,
            label: submitErrorBannerLabel,
            background: palette.danger.background,
            foreground: AccountPresentationColors.errorText(isDesignSystemEnabled: isDesignSystemEnabled)
        )
        contentStack.addArrangedSubview(submitErrorBannerView)

        configurePrimaryButton(submitButton, title: "신청 제출")
        submitButton.addTarget(self, action: #selector(didTapSubmit), for: .touchUpInside)
        submitButton.configurationUpdateHandler = { [weak self] button in
            guard let self, var updated = button.configuration else { return }
            let isBusy = self.viewModel.currentState == .submitting
            let (foreground, background) = isBusy
                ? self.submittingButtonColors()
                : (
                    AccountPresentationColors.primaryButton(isDesignSystemEnabled: self.isDesignSystemEnabled).foreground,
                    AccountPresentationColors.primaryButton(isDesignSystemEnabled: self.isDesignSystemEnabled).background
                )
            updated.title = isBusy ? "제출 중…" : "신청 제출"
            updated.baseForegroundColor = foreground
            updated.baseBackgroundColor = background
            updated.background.backgroundColor = background
            // Prevent UIKit disabled dimming so submitting button keeps WCAG AA >= 4.5:1 contrast.
            updated.background.backgroundColorTransformer = UIConfigurationColorTransformer { _ in background }
            updated.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { [weak button] incoming in
                var outgoing = incoming
                outgoing.font = AppTheme.Typography.font(.buttonLabel, compatibleWith: button?.traitCollection)
                outgoing.foregroundColor = foreground
                return outgoing
            }
            button.configuration = updated
            self.submitSpinner.color = foreground
        }
        submitSpinner.translatesAutoresizingMaskIntoConstraints = false
        submitSpinner.color = AccountPresentationColors.primaryButton(isDesignSystemEnabled: isDesignSystemEnabled).foreground
        submitButton.addSubview(submitSpinner)
        NSLayoutConstraint.activate([
            submitSpinner.trailingAnchor.constraint(equalTo: submitButton.trailingAnchor, constant: -AppTheme.Spacing.regular),
            submitSpinner.centerYAnchor.constraint(equalTo: submitButton.centerYAnchor)
        ])
        contentStack.addArrangedSubview(submitButton)
        submitButtonMinHeightConstraint = submitButton.heightAnchor.constraint(greaterThanOrEqualToConstant: AppTheme.Layout.controlHeight)
    }

    func refreshApplicationFlag() {
        viewModel.refreshApplicationFlag()
    }

    // MARK: - Binding & Rendering

    private func bindViewModel() {
        viewModel.statePublisher
            .sink { [weak self] _ in
                self?.updateViews()
            }
            .store(in: &cancellables)

        viewModel.scrollToFieldPublisher
            .sink { [weak self] field in
                self?.scrollToField(field)
            }
            .store(in: &cancellables)

        viewModel.discordLinkRequiredPublisher
            .sink { [weak self] prompt in
                self?.presentDiscordRequiredAlert(prompt)
            }
            .store(in: &cancellables)
    }

    private func updateViews() {
        let state = viewModel.currentState
        let isSubmitting = state == .submitting
        navigationItem.leftBarButtonItem?.isEnabled = !isSubmitting
        isModalInPresentation = viewModel.hasUnsavedChanges || isSubmitting

        stateSpinner.stopAnimating()
        retryButtonMinHeightConstraint?.isActive = false
        successDoneButtonMinHeightConstraint?.isActive = false
        retryButton.isHidden = true
        successDoneButton.isHidden = true
        stateIconView.isHidden = false
        stateIconWidthConstraint?.isActive = true
        stateIconHeightConstraint?.isActive = true

        switch state {
        case .loading:
            scrollView.isHidden = true
            stateContainer.isHidden = false
            stateIconView.isHidden = true
            stateIconWidthConstraint?.isActive = false
            stateIconHeightConstraint?.isActive = false
            stateSpinner.startAnimating()
            stateTitleLabel.text = "신청 폼을 불러오는 중이에요"
            stateMessageLabel.text = "잠시만 기다려 주세요."
            deactivateHiddenFormMinHeights()
        case let .loadError(message):
            scrollView.isHidden = true
            stateContainer.isHidden = false
            stateIconView.image = UIImage(systemName: "exclamationmark.circle")
            stateIconView.tintColor = AccountPresentationColors.errorText(isDesignSystemEnabled: isDesignSystemEnabled)
            stateTitleLabel.text = "신청 폼을 불러오지 못했어요"
            stateMessageLabel.text = message
            setButtonTitle(retryButton, "다시 시도")
            retryButton.isHidden = false
            retryButtonMinHeightConstraint?.isActive = true
            deactivateHiddenFormMinHeights()
        case let .verifyingSubmission(message):
            scrollView.isHidden = true
            stateContainer.isHidden = false
            stateIconView.isHidden = true
            stateIconWidthConstraint?.isActive = false
            stateIconHeightConstraint?.isActive = false
            stateSpinner.startAnimating()
            stateTitleLabel.text = "접수 여부를 확인하고 있어요"
            stateMessageLabel.text = message
            deactivateHiddenFormMinHeights()
        case let .verificationFailed(message):
            scrollView.isHidden = true
            stateContainer.isHidden = false
            stateIconView.image = UIImage(systemName: "exclamationmark.circle")
            stateIconView.tintColor = warningForegroundColor()
            stateTitleLabel.text = "접수 여부를 확인하지 못했어요"
            stateMessageLabel.text = message
            setButtonTitle(retryButton, "접수 상태 다시 확인")
            retryButton.isHidden = false
            retryButtonMinHeightConstraint?.isActive = true
            deactivateHiddenFormMinHeights()
        case .submitted:
            scrollView.isHidden = true
            stateContainer.isHidden = false
            stateIconView.image = UIImage(systemName: "checkmark.circle.fill")
            stateIconView.tintColor = successForegroundColor()
            stateTitleLabel.text = "신청이 완료되었어요"
            stateMessageLabel.text = "스터디 신청이 정상적으로 접수되었어요.\n상세 화면에서 신청 상태를 확인할 수 있어요."
            setButtonTitle(successDoneButton, "확인")
            successDoneButton.isHidden = false
            successDoneButtonMinHeightConstraint?.isActive = true
            deactivateHiddenFormMinHeights()
        case let .unavailable(title, message):
            scrollView.isHidden = true
            stateContainer.isHidden = false
            stateIconView.image = UIImage(systemName: "info.circle")
            stateIconView.tintColor = AccountPresentationColors.secondaryText(isDesignSystemEnabled: isDesignSystemEnabled)
            stateTitleLabel.text = title
            stateMessageLabel.text = message
            setButtonTitle(successDoneButton, "닫기")
            successDoneButton.isHidden = false
            successDoneButtonMinHeightConstraint?.isActive = true
            deactivateHiddenFormMinHeights()
        case let .reloadRequired(message):
            stateContainer.isHidden = true
            scrollView.isHidden = false
            updateHeaderContent()
            noticeBannerView.isHidden = true
            reloadRequiredCard.isHidden = false
            reloadRequiredMessageLabel.text = message
            reloadRequiredButtonMinHeightConstraint?.isActive = true
            setEditableSectionsVisible(false)
        case .editing, .submitting:
            stateContainer.isHidden = true
            scrollView.isHidden = false
            reloadRequiredCard.isHidden = true
            reloadRequiredButtonMinHeightConstraint?.isActive = false
            updateHeaderContent()
            updateNoticeBanner()
            rebuildQuestionsIfNeeded()
            setEditableSectionsVisible(true)
            updateDiscordSection(isEnabled: !isSubmitting)
            updateDaysSection(isEnabled: !isSubmitting)
            updateScheduleSection(isEnabled: !isSubmitting)
            updateQuestionSections(isEnabled: !isSubmitting)
            updateSubmitSection(isSubmitting: isSubmitting)
        }
    }

    private func deactivateHiddenFormMinHeights() {
        discordTextFieldMinHeight?.isActive = false
        scheduleCardMinHeightConstraint?.isActive = false
        submitButtonMinHeightConstraint?.isActive = false
        reloadRequiredButtonMinHeightConstraint?.isActive = false
        for constraint in dayChipMinHeightConstraints.values {
            constraint.isActive = false
        }
        for control in questionControls.values {
            control.otherFieldMinHeight?.isActive = false
            control.textViewPlaceholderBottom?.isActive = false
            for row in control.choiceRows {
                row.minHeightConstraint.isActive = false
            }
        }
    }

    private func setEditableSectionsVisible(_ visible: Bool) {
        discordCard.isHidden = !visible
        daysCard.isHidden = !visible
        questionsStack.isHidden = !visible
        submitButton.isHidden = !visible
        submitButtonMinHeightConstraint?.isActive = visible
        if !visible {
            scheduleCard.isHidden = true
            scheduleCardMinHeightConstraint?.isActive = false
            discordTextFieldMinHeight?.isActive = false
            generalAnswersErrorLabel.isHidden = true
            submitErrorBannerView.isHidden = true
            for constraint in dayChipMinHeightConstraints.values {
                constraint.isActive = false
            }
        }
    }

    private func updateHeaderContent() {
        guard let form = viewModel.form else { return }
        formTitleLabel.text = form.title
        let descriptionText = form.description?.javaTrimmed() ?? ""
        formDescriptionLabel.text = descriptionText
        formDescriptionLabel.isHidden = descriptionText.isEmpty

        if form.hasSchedule, let schedule = form.schedule?.javaTrimmed(), !schedule.isEmpty {
            scheduleSummaryLabel.text = "정규 일정 · \(schedule)"
            scheduleSummaryContainer.isHidden = false
        } else {
            scheduleSummaryLabel.text = nil
            scheduleSummaryContainer.isHidden = true
        }
    }

    private func updateNoticeBanner() {
        if let notice = viewModel.noticeBanner, !notice.isEmpty {
            noticeBannerLabel.text = notice
            noticeBannerView.isHidden = false
        } else {
            noticeBannerLabel.text = nil
            noticeBannerView.isHidden = true
        }
    }

    private func updateDiscordSection(isEnabled: Bool) {
        discordTextField.isHidden = false
        discordTextFieldMinHeight?.isActive = true
        if !discordTextField.isFirstResponder, discordTextField.text != viewModel.discordNickname {
            discordTextField.text = viewModel.discordNickname
        }
        discordTextField.isEnabled = isEnabled
        applyError(viewModel.errorMessage(for: .discordNickname), to: discordErrorLabel)
    }

    private func updateDaysSection(isEnabled: Bool) {
        for day in ApplicationDay.allCases {
            guard let button = dayChipButtons[day] else { continue }
            let selected = viewModel.availableDays.contains(day)
            button.isEnabled = isEnabled
            dayChipMinHeightConstraints[day]?.isActive = true
            applyDayChipStyle(button, title: Self.dayLabel(day), isSelected: selected)
        }
        applyError(viewModel.errorMessage(for: .availableDays), to: daysErrorLabel)
    }

    private func updateScheduleSection(isEnabled: Bool) {
        let hasSchedule = viewModel.form?.hasSchedule == true
        scheduleCard.isHidden = !hasSchedule
        scheduleCardMinHeightConstraint?.isActive = hasSchedule
        guard hasSchedule else { return }

        scheduleAgreeButton.isEnabled = isEnabled
        let agreed = viewModel.scheduleAgreed
        scheduleAgreeIcon.image = UIImage(systemName: agreed ? "checkmark.square.fill" : "square")
        scheduleAgreeIcon.tintColor = agreed ? palette.accent : AccountPresentationColors.secondaryText(isDesignSystemEnabled: isDesignSystemEnabled)
        scheduleAgreeButton.accessibilityLabel = "정규 스터디 일정에 참여할 수 있어요"
        scheduleAgreeButton.accessibilityTraits = agreed ? [.button, .selected] : [.button]
        scheduleAgreeButton.accessibilityValue = agreed ? "동의함" : "동의 안 함"
        applyError(viewModel.errorMessage(for: .scheduleAgreed), to: scheduleErrorLabel)
    }

    private func rebuildQuestionsIfNeeded() {
        guard renderedFormRevision != viewModel.formRenderRevision else { return }
        renderedFormRevision = viewModel.formRenderRevision

        for subview in questionsStack.arrangedSubviews {
            questionsStack.removeArrangedSubview(subview)
            subview.removeFromSuperview()
        }
        for key in fieldViews.keys {
            if case .answer = key {
                fieldViews.removeValue(forKey: key)
            }
        }
        questionControls.removeAll()
        activeTextFieldIDs.removeAll()
        otherTextFieldIDs.removeAll()
        textViewIDs.removeAll()

        guard let form = viewModel.form else { return }
        for question in form.questions {
            let control = makeQuestionCard(for: question)
            let key = UTF16QuestionKey(question.id)
            questionControls[key] = control
            fieldViews[.answer(Array(question.id.utf16))] = control.cardView
            questionsStack.addArrangedSubview(control.cardView)
        }
        updateBorders()
    }

    private func updateQuestionSections(isEnabled: Bool) {
        applyError(viewModel.generalAnswersError, to: generalAnswersErrorLabel)
        guard let form = viewModel.form else { return }
        for question in form.questions {
            let key = UTF16QuestionKey(question.id)
            guard let control = questionControls[key] else { continue }
            switch question.type {
            case .text:
                if let field = control.textField {
                    field.isEnabled = isEnabled
                    let current = viewModel.textAnswer(for: question.id)
                    if !field.isFirstResponder, field.text != current {
                        field.text = current
                    }
                }
            case .textarea:
                if let textView = control.textView {
                    textView.isEditable = isEnabled
                    let current = viewModel.textAnswer(for: question.id)
                    if !textView.isFirstResponder, textView.text != current {
                        textView.text = current
                    }
                    let showsPlaceholder = current.isEmpty
                    control.textViewPlaceholder?.isHidden = !showsPlaceholder
                    control.textViewPlaceholderBottom?.isActive = showsPlaceholder
                }
            case .radio:
                let selectedOption = viewModel.selectedRadioOption(for: question.id)
                let otherSelected = viewModel.isRadioOtherSelected(for: question.id)
                for row in control.choiceRows {
                    let isSelected = row.value.map { selectedOption?.utf16Equals($0) == true } ?? otherSelected
                    row.button.isEnabled = isEnabled
                    row.minHeightConstraint.isActive = true
                    row.iconView.image = UIImage(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    row.iconView.tintColor = isSelected ? palette.accent : AccountPresentationColors.secondaryText(isDesignSystemEnabled: isDesignSystemEnabled)
                    row.button.accessibilityLabel = row.label.text
                    row.button.accessibilityTraits = isSelected ? [.button, .selected] : [.button]
                    row.button.accessibilityValue = isSelected ? "선택됨" : "선택 안 됨"
                }
                if let otherField = control.otherField {
                    let showOther = question.allowOther && otherSelected
                    otherField.isHidden = !showOther
                    control.otherFieldMinHeight?.isActive = showOther
                    otherField.isEnabled = isEnabled
                    let otherText = viewModel.otherText(for: question.id)
                    if !otherField.isFirstResponder, otherField.text != otherText {
                        otherField.text = otherText
                    }
                }
            case .checkbox:
                let selectedOptions = viewModel.selectedCheckboxOptions(for: question.id)
                let otherSelected = viewModel.isCheckboxOtherSelected(for: question.id)
                for row in control.choiceRows {
                    let isSelected = row.value.map { option in
                        selectedOptions.contains { $0.utf16Equals(option) }
                    } ?? otherSelected
                    row.button.isEnabled = isEnabled
                    row.minHeightConstraint.isActive = true
                    row.iconView.image = UIImage(systemName: isSelected ? "checkmark.square.fill" : "square")
                    row.iconView.tintColor = isSelected ? palette.accent : AccountPresentationColors.secondaryText(isDesignSystemEnabled: isDesignSystemEnabled)
                    row.button.accessibilityLabel = row.label.text
                    row.button.accessibilityTraits = isSelected ? [.button, .selected] : [.button]
                    row.button.accessibilityValue = isSelected ? "선택됨" : "선택 안 됨"
                }
                if let otherField = control.otherField {
                    let showOther = question.allowOther && otherSelected
                    otherField.isHidden = !showOther
                    control.otherFieldMinHeight?.isActive = showOther
                    otherField.isEnabled = isEnabled
                    let otherText = viewModel.otherText(for: question.id)
                    if !otherField.isFirstResponder, otherField.text != otherText {
                        otherField.text = otherText
                    }
                }
            case .select:
                if let selectButton = control.selectButton {
                    selectButton.isEnabled = isEnabled
                    configureSelectMenu(button: selectButton, question: question)
                }
            }
            applyError(viewModel.errorMessage(for: .answer(questionID: question.id)), to: control.errorLabel)
        }
    }

    private func updateSubmitSection(isSubmitting: Bool) {
        if let message = viewModel.submitErrorMessage, !message.isEmpty {
            submitErrorBannerLabel.text = message
            submitErrorBannerView.isHidden = false
        } else {
            submitErrorBannerLabel.text = nil
            submitErrorBannerView.isHidden = true
        }
        submitButton.isEnabled = !isSubmitting
        submitButton.alpha = 1
        submitButton.setNeedsUpdateConfiguration()
        if isSubmitting {
            submitSpinner.startAnimating()
        } else {
            submitSpinner.stopAnimating()
        }
    }

    private func submittingButtonColors() -> (foreground: UIColor, background: UIColor) {
        if isDesignSystemEnabled {
            return (palette.onAccent, palette.accentDark)
        }
        let background = UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.20, green: 0.19, blue: 0.56, alpha: 1)
                : UIColor(red: 0.22, green: 0.21, blue: 0.62, alpha: 1)
        }
        return (.white, background)
    }

    // MARK: - Dynamic Question Factory

    private func makeQuestionCard(for question: ApplicationQuestion) -> QuestionControls {
        let card = UIStackView()
        styleCardStack(card, spacing: AppTheme.Spacing.small)

        let headerRow = UIStackView()
        let label = UILabel()
        let badge = UILabel()
        configureFieldHeader(
            row: headerRow,
            titleLabel: label,
            title: question.label.isEmpty ? "질문" : question.label,
            badgeLabel: badge,
            isRequired: question.required
        )
        card.addArrangedSubview(headerRow)

        if let description = question.description?.javaTrimmed(), !description.isEmpty {
            let descLabel = UILabel()
            AppTheme.Typography.apply(
                .helper,
                to: descLabel,
                color: AccountPresentationColors.secondaryText(isDesignSystemEnabled: isDesignSystemEnabled)
            )
            descLabel.text = description
            card.addArrangedSubview(descLabel)
        }

        if question.showInRoster {
            let privacyRow = UIStackView()
            privacyRow.axis = .horizontal
            privacyRow.alignment = .center
            privacyRow.spacing = AppTheme.Spacing.xSmall
            let icon = UIImageView(image: UIImage(systemName: "person.2"))
            icon.contentMode = .scaleAspectFit
            icon.tintColor = AccountPresentationColors.secondaryText(isDesignSystemEnabled: isDesignSystemEnabled)
            icon.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                icon.widthAnchor.constraint(equalToConstant: 14),
                icon.heightAnchor.constraint(equalToConstant: 14)
            ])
            let caption = UILabel()
            AppTheme.Typography.apply(
                .caption,
                to: caption,
                color: AccountPresentationColors.secondaryText(isDesignSystemEnabled: isDesignSystemEnabled)
            )
            caption.text = "스터디 명단에 공개되는 항목이에요"
            privacyRow.addArrangedSubview(icon)
            privacyRow.addArrangedSubview(caption)
            card.addArrangedSubview(privacyRow)
        }

        let errorLabel = UILabel()
        configureErrorLabel(errorLabel)
        var controls = QuestionControls(question: question, cardView: card, errorLabel: errorLabel)

        switch question.type {
        case .text:
            let field = UITextField()
            configureTextField(field, placeholder: question.placeholder ?? "답변을 입력해 주세요")
            field.delegate = self
            field.addTarget(self, action: #selector(questionTextFieldChanged(_:)), for: .editingChanged)
            activeTextFieldIDs[ObjectIdentifier(field)] = UTF16QuestionKey(question.id)
            card.addArrangedSubview(field)
            field.heightAnchor.constraint(greaterThanOrEqualToConstant: AppTheme.Layout.controlHeight).isActive = true
            controls.textField = field

        case .textarea:
            let container = UIView()
            container.translatesAutoresizingMaskIntoConstraints = false
            container.backgroundColor = palette.surface
            container.layer.cornerRadius = AppTheme.Radius.control
            container.layer.cornerCurve = .continuous
            borderedViews.append(container)

            let textView = UITextView()
            textView.translatesAutoresizingMaskIntoConstraints = false
            textView.backgroundColor = .clear
            textView.textColor = palette.primaryText
            textView.tintColor = palette.accent
            textView.font = AppTheme.Typography.font(.body, compatibleWith: traitCollection)
            textView.adjustsFontForContentSizeCategory = true
            textView.isScrollEnabled = false
            textView.textContainerInset = UIEdgeInsets(
                top: AppTheme.Spacing.medium,
                left: AppTheme.Spacing.small,
                bottom: AppTheme.Spacing.medium,
                right: AppTheme.Spacing.small
            )
            textView.delegate = self
            textViewIDs[ObjectIdentifier(textView)] = UTF16QuestionKey(question.id)

            let placeholder = UILabel()
            placeholder.translatesAutoresizingMaskIntoConstraints = false
            AppTheme.Typography.apply(.body, to: placeholder, color: placeholderTextColor())
            placeholder.text = question.placeholder ?? "답변을 입력해 주세요"
            placeholder.isUserInteractionEnabled = false

            let placeholderBottom = placeholder.bottomAnchor.constraint(
                lessThanOrEqualTo: container.bottomAnchor,
                constant: -AppTheme.Spacing.medium
            )
            container.addSubview(textView)
            container.addSubview(placeholder)
            NSLayoutConstraint.activate([
                textView.topAnchor.constraint(equalTo: container.topAnchor),
                textView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
                textView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                textView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                textView.heightAnchor.constraint(greaterThanOrEqualToConstant: 112),
                placeholder.topAnchor.constraint(equalTo: container.topAnchor, constant: AppTheme.Spacing.medium),
                placeholder.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: AppTheme.Spacing.medium),
                placeholder.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -AppTheme.Spacing.medium),
                placeholderBottom
            ])
            card.addArrangedSubview(container)
            controls.textView = textView
            controls.textViewPlaceholder = placeholder
            controls.textViewPlaceholderBottom = placeholderBottom

        case .radio, .checkbox:
            let optionsStack = UIStackView()
            optionsStack.axis = .vertical
            optionsStack.spacing = AppTheme.Spacing.xSmall
            let isRadio = question.type == .radio
            for option in question.options {
                let row = makeChoiceRow(title: option, value: option, isRadio: isRadio) { [weak self] in
                    self?.view.endEditing(true)
                    if isRadio {
                        self?.viewModel.selectRadioOption(option, for: question.id)
                    } else {
                        self?.viewModel.toggleCheckboxOption(option, for: question.id)
                    }
                }
                optionsStack.addArrangedSubview(row.button)
                controls.choiceRows.append(row)
            }
            if question.allowOther {
                let otherRow = makeChoiceRow(title: "기타 (직접 입력)", value: nil, isRadio: isRadio) { [weak self] in
                    if isRadio {
                        self?.viewModel.selectRadioOther(for: question.id)
                    } else {
                        self?.viewModel.toggleCheckboxOther(for: question.id)
                    }
                }
                optionsStack.addArrangedSubview(otherRow.button)
                controls.choiceRows.append(otherRow)

                let otherField = UITextField()
                configureTextField(otherField, placeholder: "직접 입력해 주세요")
                otherField.delegate = self
                otherField.addTarget(self, action: #selector(questionOtherFieldChanged(_:)), for: .editingChanged)
                otherTextFieldIDs[ObjectIdentifier(otherField)] = UTF16QuestionKey(question.id)
                optionsStack.addArrangedSubview(otherField)
                let minHeight = otherField.heightAnchor.constraint(greaterThanOrEqualToConstant: AppTheme.Layout.controlHeight)
                otherField.isHidden = true
                controls.otherField = otherField
                controls.otherFieldMinHeight = minHeight
            }
            card.addArrangedSubview(optionsStack)

        case .select:
            let selectButton = UIButton(type: .system)
            selectButton.translatesAutoresizingMaskIntoConstraints = false
            selectButton.showsMenuAsPrimaryAction = true
            selectButton.contentHorizontalAlignment = .leading
            selectButton.backgroundColor = palette.surface
            selectButton.layer.cornerRadius = AppTheme.Radius.control
            selectButton.layer.cornerCurve = .continuous
            selectButton.layer.borderWidth = 1
            selectButton.layer.borderColor = palette.borderStrong.cgColor
            borderedViews.append(selectButton)
            selectButton.titleLabel?.adjustsFontForContentSizeCategory = true
            selectButton.titleLabel?.numberOfLines = 0
            selectButton.registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (button: UIButton, _) in
                button.setNeedsUpdateConfiguration()
                button.invalidateIntrinsicContentSize()
            }
            configureSelectMenu(button: selectButton, question: question)
            card.addArrangedSubview(selectButton)
            selectButton.heightAnchor.constraint(greaterThanOrEqualToConstant: AppTheme.Layout.controlHeight).isActive = true
            controls.selectButton = selectButton
        }

        card.addArrangedSubview(errorLabel)
        return controls
    }

    private func makeChoiceRow(
        title: String,
        value: String?,
        isRadio: Bool,
        action: @escaping () -> Void
    ) -> ChoiceRowControl {
        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)

        let icon = UIImageView(image: UIImage(systemName: isRadio ? "circle" : "square"))
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.contentMode = .scaleAspectFit
        icon.isUserInteractionEnabled = false
        icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 20, weight: .regular)

        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.isUserInteractionEnabled = false
        AppTheme.Typography.apply(.body, to: label, color: palette.primaryText)
        label.text = title

        button.addSubview(icon)
        button.addSubview(label)
        let minHeight = button.heightAnchor.constraint(greaterThanOrEqualToConstant: AppTheme.Layout.compactControlHeight)
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: button.leadingAnchor),
            icon.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 24),
            icon.heightAnchor.constraint(equalToConstant: 24),
            label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: AppTheme.Spacing.small),
            label.trailingAnchor.constraint(equalTo: button.trailingAnchor),
            label.topAnchor.constraint(equalTo: button.topAnchor, constant: AppTheme.Spacing.small),
            label.bottomAnchor.constraint(equalTo: button.bottomAnchor, constant: -AppTheme.Spacing.small)
        ])
        return ChoiceRowControl(
            value: value,
            button: button,
            iconView: icon,
            label: label,
            minHeightConstraint: minHeight
        )
    }

    private func configureSelectMenu(button: UIButton, question: ApplicationQuestion) {
        let selected = viewModel.selectedSelectOption(for: question.id)
        var actions: [UIAction] = []
        if !question.required {
            actions.append(UIAction(title: "선택 안 함", state: selected == nil ? .on : .off) { [weak self] _ in
                self?.viewModel.selectDropdownOption(nil, for: question.id)
            })
        }
        for option in question.options {
            actions.append(UIAction(title: option, state: selected?.utf16Equals(option) == true ? .on : .off) { [weak self] _ in
                self?.viewModel.selectDropdownOption(option, for: question.id)
            })
        }
        button.menu = UIMenu(title: question.label, children: actions)

        var config = UIButton.Configuration.plain()
        config.title = selected ?? (question.placeholder ?? "선택해 주세요")
        config.baseForegroundColor = selected == nil ? placeholderTextColor() : palette.primaryText
        config.image = UIImage(systemName: "chevron.up.chevron.down")
        config.imagePlacement = .trailing
        config.imagePadding = AppTheme.Spacing.small
        config.titleLineBreakMode = .byWordWrapping
        config.contentInsets = NSDirectionalEdgeInsets(
            top: AppTheme.Spacing.medium,
            leading: AppTheme.Spacing.medium,
            bottom: AppTheme.Spacing.medium,
            trailing: AppTheme.Spacing.medium
        )
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { [weak button] incoming in
            var outgoing = incoming
            outgoing.font = AppTheme.Typography.font(.body, compatibleWith: button?.traitCollection)
            return outgoing
        }
        button.configuration = config
        button.accessibilityLabel = question.label.isEmpty ? "질문" : question.label
        button.accessibilityValue = selected ?? "선택 안 됨"
    }

    // MARK: - Day Chips

    private func makeDayChipButton(for day: ApplicationDay) -> UIButton {
        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.titleLabel?.numberOfLines = 0
        button.addAction(UIAction { [weak self] _ in
            self?.view.endEditing(true)
            self?.viewModel.toggleDay(day)
        }, for: .touchUpInside)
        button.registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (button: UIButton, _) in
            button.setNeedsUpdateConfiguration()
            button.invalidateIntrinsicContentSize()
        }
        applyDayChipStyle(button, title: Self.dayLabel(day), isSelected: false)
        return button
    }

    private func applyDayChipStyle(_ button: UIButton, title: String, isSelected: Bool) {
        var config = UIButton.Configuration.filled()
        config.title = title
        config.cornerStyle = .fixed
        config.background.cornerRadius = AppTheme.Radius.control
        config.contentInsets = NSDirectionalEdgeInsets(
            top: AppTheme.Spacing.small,
            leading: AppTheme.Spacing.small,
            bottom: AppTheme.Spacing.small,
            trailing: AppTheme.Spacing.small
        )
        if isSelected {
            if isDesignSystemEnabled {
                config.baseBackgroundColor = palette.accentTint
                config.baseForegroundColor = palette.accentDark
                config.background.strokeColor = palette.borderInteractive
                config.background.strokeWidth = 1
            } else {
                let primary = AccountPresentationColors.primaryButton(isDesignSystemEnabled: false)
                config.baseBackgroundColor = primary.background
                config.baseForegroundColor = primary.foreground
                config.background.strokeWidth = 0
            }
        } else {
            config.baseBackgroundColor = palette.subtleSurface
            config.baseForegroundColor = palette.primaryText
            config.background.strokeColor = palette.border
            config.background.strokeWidth = 1
        }
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { [weak button] incoming in
            var outgoing = incoming
            outgoing.font = AppTheme.Typography.font(.buttonLabel, compatibleWith: button?.traitCollection)
            return outgoing
        }
        button.configuration = config
        button.accessibilityLabel = "\(title)요일"
        button.accessibilityTraits = isSelected ? [.button, .selected] : [.button]
        button.accessibilityValue = isSelected ? "선택됨" : "선택 안 됨"
    }

    private func rebuildDayChipRows() {
        let usesAccessibility = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
        guard lastDayRowUsesAccessibilityLayout != usesAccessibility else { return }
        lastDayRowUsesAccessibilityLayout = usesAccessibility

        for row in daysRowsStack.arrangedSubviews {
            daysRowsStack.removeArrangedSubview(row)
            row.removeFromSuperview()
        }

        let groups: [[ApplicationDay]] = usesAccessibility
            ? [[.mon, .tue, .wed], [.thu, .fri, .sat], [.sun]]
            : [[.mon, .tue, .wed, .thu], [.fri, .sat, .sun]]

        for group in groups {
            let row = UIStackView()
            row.axis = .horizontal
            row.distribution = .fillEqually
            row.spacing = AppTheme.Spacing.small
            let maxColumns = usesAccessibility ? 3 : 4
            for day in group {
                if let button = dayChipButtons[day] {
                    row.addArrangedSubview(button)
                }
            }
            if group.count < maxColumns {
                for _ in 0..<(maxColumns - group.count) {
                    let spacer = UIView()
                    spacer.isUserInteractionEnabled = false
                    row.addArrangedSubview(spacer)
                }
            }
            daysRowsStack.addArrangedSubview(row)
        }
    }

    // MARK: - Actions & Delegates

    @objc private func didTapClose() {
        requestDismiss()
    }

    @objc private func didTapRetry() {
        if case .verificationFailed = viewModel.currentState {
            viewModel.retrySubmissionVerification()
        } else {
            viewModel.reloadForm()
        }
    }

    private func setButtonTitle(_ button: UIButton, _ title: String) {
        var config = button.configuration ?? .filled()
        config.title = title
        button.configuration = config
        button.setNeedsUpdateConfiguration()
    }

    @objc private func didTapReloadConflictForm() {
        viewModel.retryConflictReload()
    }

    @objc private func didTapSuccessDone() {
        dismiss(animated: true) { [weak self] in
            self?.onDismissed?()
        }
    }

    @objc private func didTapSubmit() {
        view.endEditing(true)
        viewModel.submit()
    }

    @objc private func didTapScheduleAgreed() {
        view.endEditing(true)
        viewModel.updateScheduleAgreed(!viewModel.scheduleAgreed)
    }

    @objc private func discordNicknameChanged(_ sender: UITextField) {
        viewModel.updateDiscordNickname(sender.text ?? "")
    }

    @objc private func questionTextFieldChanged(_ sender: UITextField) {
        guard let key = activeTextFieldIDs[ObjectIdentifier(sender)],
              let questionID = questionControls[key]?.question.id else {
            return
        }
        viewModel.updateTextAnswer(sender.text ?? "", for: questionID)
    }

    @objc private func questionOtherFieldChanged(_ sender: UITextField) {
        guard let key = otherTextFieldIDs[ObjectIdentifier(sender)],
              let questionID = questionControls[key]?.question.id else {
            return
        }
        viewModel.updateOtherText(sender.text ?? "", for: questionID)
    }

    func textViewDidChange(_ textView: UITextView) {
        guard let key = textViewIDs[ObjectIdentifier(textView)],
              let control = questionControls[key] else {
            return
        }
        let text = textView.text ?? ""
        let showsPlaceholder = text.isEmpty
        control.textViewPlaceholder?.isHidden = !showsPlaceholder
        control.textViewPlaceholderBottom?.isActive = showsPlaceholder
        viewModel.updateTextAnswer(text, for: control.question.id)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }

    func presentationControllerShouldDismiss(_ presentationController: UIPresentationController) -> Bool {
        !viewModel.hasUnsavedChanges && viewModel.currentState != .submitting
    }

    func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
        requestDismiss()
    }

    func requestDismiss() {
        guard viewModel.currentState != .submitting else { return }
        guard viewModel.hasUnsavedChanges else {
            dismiss(animated: true) { [weak self] in
                self?.onDismissed?()
            }
            return
        }
        guard presentedViewController == nil else { return }
        let alert = UIAlertController(
            title: "작성 중인 내용을 버릴까요?",
            message: "지금 닫으면 입력한 신청 내용이 저장되지 않아요.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "계속 작성", style: .cancel))
        alert.addAction(UIAlertAction(title: "버리기", style: .destructive) { [weak self] _ in
            self?.dismiss(animated: true) { [weak self] in
                self?.onDismissed?()
            }
        })
        present(alert, animated: true)
    }

    private func presentDiscordRequiredAlert(_ prompt: StudyApplicationViewModel.DiscordPrompt) {
        discordPresenter.present(
            guidance: prompt.guidance,
            sessionToken: prompt.sessionToken,
            from: self
        ) { [weak self] expectedToken in
            self?.handleDiscordRecheck(expectedToken: expectedToken, fallbackPrompt: prompt)
        }
    }

    private func handleDiscordRecheck(
        expectedToken: UUID?,
        fallbackPrompt: StudyApplicationViewModel.DiscordPrompt
    ) {
        guard viewModel.isFormUsable else {
            viewModel.refreshApplicationFlag()
            return
        }
        onRecheckDiscord?(expectedToken) { [weak self] outcome in
            guard let self,
                  self.viewModel.isFormUsable,
                  expectedToken == nil || expectedToken == self.viewModel.expectedSessionToken,
                  self.isTopVisibleModal else {
                self?.viewModel.refreshApplicationFlag()
                return
            }
            switch outcome {
            case let .member(member):
                self.viewModel.applyRefreshedMember(member)
                if !member.discordLinked {
                    self.presentDiscordRequiredAlert(
                        StudyApplicationViewModel.DiscordPrompt(
                            guidance: "아직 Discord 연결이 확인되지 않았어요.\n웹에서 현재 계정(\(member.nickname))으로 연결한 뒤 다시 확인해 주세요.",
                            sessionToken: self.viewModel.expectedSessionToken
                        )
                    )
                }
            case .guest:
                self.dismiss(animated: true) { [weak self] in
                    self?.onDismissed?()
                }
            case let .failed(message):
                self.discordPresenter.presentFailure(message: message, from: self) { [weak self] in
                    self?.handleDiscordRecheck(expectedToken: expectedToken, fallbackPrompt: fallbackPrompt)
                }
            case .ignored:
                break
            }
        }
    }

    private var isTopVisibleModal: Bool {
        guard isViewLoaded, view.window != nil else { return false }
        var current: UIViewController? = self
        while let controller = current {
            if controller.presentedViewController != nil {
                return false
            }
            current = controller.parent
        }
        return true
    }

    private func scrollToField(_ field: ApplicationValidationField) {
        guard let target = fieldViews[UTF16FieldKey(field)], !target.isHidden else { return }
        view.layoutIfNeeded()
        let rect = target.convert(target.bounds, to: scrollView)
        scrollView.scrollRectToVisible(rect.insetBy(dx: 0, dy: -AppTheme.Spacing.regular), animated: true)
    }

    // MARK: - Styling Helpers

    private func handleTraitChanges() {
        rebuildDayChipRows()
        updateBorders()
        updateViews()
    }

    private func updateBorders() {
        let width = 1 / max(traitCollection.displayScale, 1)
        let cardBorder = palette.border.resolvedColor(with: traitCollection).cgColor
        let fieldBorder = palette.borderStrong.resolvedColor(with: traitCollection).cgColor
        for card in [headerCard, discordCard, daysCard, scheduleCard] + questionControls.values.map(\.cardView) {
            card.layer.borderWidth = width
            card.layer.borderColor = cardBorder
        }
        noticeBannerView.layer.borderWidth = width
        noticeBannerView.layer.borderColor = warningForegroundColor()
            .resolvedColor(with: traitCollection)
            .withAlphaComponent(0.35)
            .cgColor
        submitErrorBannerView.layer.borderWidth = width
        submitErrorBannerView.layer.borderColor = AccountPresentationColors
            .errorText(isDesignSystemEnabled: isDesignSystemEnabled)
            .resolvedColor(with: traitCollection)
            .withAlphaComponent(0.35)
            .cgColor
        reloadRequiredCard.layer.borderWidth = width
        reloadRequiredCard.layer.borderColor = warningForegroundColor()
            .resolvedColor(with: traitCollection)
            .withAlphaComponent(0.35)
            .cgColor
        for bordered in borderedViews {
            bordered.layer.borderWidth = 1
            bordered.layer.borderColor = fieldBorder
        }
    }

    private func styleCardStack(_ stack: UIStackView, spacing: CGFloat) {
        stack.axis = .vertical
        stack.spacing = spacing
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: AppTheme.Layout.cardPadding,
            leading: AppTheme.Layout.cardPadding,
            bottom: AppTheme.Layout.cardPadding,
            trailing: AppTheme.Layout.cardPadding
        )
        stack.backgroundColor = palette.surface
        stack.layer.cornerRadius = AppTheme.Radius.card
        stack.layer.cornerCurve = .continuous
        stack.clipsToBounds = true
        stack.translatesAutoresizingMaskIntoConstraints = false
    }

    private func configureBanner(
        container: UIView,
        label: UILabel,
        background: UIColor,
        foreground: UIColor
    ) {
        container.translatesAutoresizingMaskIntoConstraints = false
        container.backgroundColor = background
        container.layer.cornerRadius = AppTheme.Radius.control
        container.layer.cornerCurve = .continuous
        label.translatesAutoresizingMaskIntoConstraints = false
        AppTheme.Typography.apply(.bodySmall, to: label, color: foreground)
        container.addSubview(label)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: container.topAnchor, constant: AppTheme.Spacing.medium),
            label.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -AppTheme.Spacing.medium),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: AppTheme.Spacing.medium),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -AppTheme.Spacing.medium)
        ])
        container.isHidden = true
    }

    private func configureFieldHeader(
        row: UIStackView,
        titleLabel: UILabel,
        title: String,
        badgeLabel: UILabel,
        isRequired: Bool
    ) {
        row.axis = .horizontal
        row.alignment = .firstBaseline
        row.spacing = AppTheme.Spacing.small
        AppTheme.Typography.apply(.sectionTitle, to: titleLabel, color: palette.primaryText)
        titleLabel.text = title
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        AppTheme.Typography.apply(
            .meta,
            to: badgeLabel,
            color: isRequired
                ? AccountPresentationColors.errorText(isDesignSystemEnabled: isDesignSystemEnabled)
                : AccountPresentationColors.secondaryText(isDesignSystemEnabled: isDesignSystemEnabled),
            numberOfLines: 1
        )
        badgeLabel.text = isRequired ? "필수" : "선택"
        badgeLabel.setContentHuggingPriority(.required, for: .horizontal)
        badgeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        row.addArrangedSubview(titleLabel)
        row.addArrangedSubview(badgeLabel)
    }

    private func configureTextField(_ field: UITextField, placeholder: String) {
        field.translatesAutoresizingMaskIntoConstraints = false
        field.borderStyle = .none
        field.backgroundColor = palette.surface
        field.textColor = palette.primaryText
        field.tintColor = palette.accent
        field.font = AppTheme.Typography.font(.body, compatibleWith: traitCollection)
        field.adjustsFontForContentSizeCategory = true
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.returnKeyType = .done
        field.layer.cornerRadius = AppTheme.Radius.control
        field.layer.cornerCurve = .continuous
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: placeholderTextColor()]
        )
        let leftPad = UIView(frame: CGRect(x: 0, y: 0, width: AppTheme.Spacing.medium, height: 1))
        field.leftView = leftPad
        field.leftViewMode = .always
        let rightPad = UIView(frame: CGRect(x: 0, y: 0, width: AppTheme.Spacing.medium, height: 1))
        field.rightView = rightPad
        field.rightViewMode = .always
        borderedViews.append(field)
    }

    private func configureErrorLabel(_ label: UILabel) {
        AppTheme.Typography.apply(
            .helper,
            to: label,
            color: AccountPresentationColors.errorText(isDesignSystemEnabled: isDesignSystemEnabled)
        )
        label.isHidden = true
    }

    private func applyError(_ message: String?, to label: UILabel) {
        if let message, !message.isEmpty {
            label.text = message
            label.isHidden = false
        } else {
            label.text = nil
            label.isHidden = true
        }
    }

    private func configurePrimaryButton(_ button: UIButton, title: String) {
        button.translatesAutoresizingMaskIntoConstraints = false
        var config = UIButton.Configuration.filled()
        config.title = title
        let primary = AccountPresentationColors.primaryButton(isDesignSystemEnabled: isDesignSystemEnabled)
        config.baseBackgroundColor = primary.background
        config.baseForegroundColor = primary.foreground
        config.cornerStyle = .fixed
        config.background.cornerRadius = AppTheme.Radius.button
        config.contentInsets = NSDirectionalEdgeInsets(
            top: AppTheme.Spacing.medium,
            leading: AppTheme.Layout.screenHorizontal,
            bottom: AppTheme.Spacing.medium,
            trailing: AppTheme.Layout.screenHorizontal
        )
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { [weak button] incoming in
            var outgoing = incoming
            outgoing.font = AppTheme.Typography.font(.buttonLabel, compatibleWith: button?.traitCollection)
            return outgoing
        }
        button.configuration = config
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.titleLabel?.numberOfLines = 0
        button.registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (button: UIButton, _) in
            button.setNeedsUpdateConfiguration()
            button.invalidateIntrinsicContentSize()
        }
    }

    private func placeholderTextColor() -> UIColor {
        guard !isDesignSystemEnabled else { return palette.placeholderText }
        return AccountPresentationColors.secondaryText(isDesignSystemEnabled: false)
    }

    private func warningForegroundColor() -> UIColor {
        guard !isDesignSystemEnabled else { return palette.warning.foreground }
        return UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 1.0, green: 0.82, blue: 0.48, alpha: 1)
                : UIColor(red: 0.48, green: 0.30, blue: 0.0, alpha: 1)
        }
    }

    private func successForegroundColor() -> UIColor {
        guard !isDesignSystemEnabled else { return palette.success.foreground }
        return UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 0.45, green: 0.88, blue: 0.60, alpha: 1)
                : UIColor(red: 0.10, green: 0.46, blue: 0.24, alpha: 1)
        }
    }

    static func dayLabel(_ day: ApplicationDay) -> String {
        switch day {
        case .mon: "월"
        case .tue: "화"
        case .wed: "수"
        case .thu: "목"
        case .fri: "금"
        case .sat: "토"
        case .sun: "일"
        }
    }
}
