import Combine
import UIKit

@MainActor
final class DetailViewController: UIViewController {
    private let viewModel: DetailViewModel
    private let isDesignSystemEnabled: Bool
    private let palette: AppTheme.Palette.Scheme
    private let discordPresenter = DiscordLinkRequiredPresenter()
    private var cancellables = Set<AnyCancellable>()
    private var descriptionSourceText = ""
    private var curriculumSourceText = ""
    private var ctaBarView: UIView?
    private var ctaTopBorder: UIView?
    private var ctaButton: UIButton?

    var onRequestLogin: (() -> Void)?
    var onRecheckSession: (() -> Void)?
    var onRefreshDiscordStatus: ((UUID?, @escaping @MainActor (SettingAccountViewModel.MemberRefreshOutcome) -> Void) -> Void)?
    var onOpenApplication: ((String?, UUID?) -> Void)?
    var currentSessionTokenProvider: (() -> UUID?)?

    var studyID: Study.ID { viewModel.studyID }

    func refreshApplicationFlag() {
        viewModel.refreshApplicationFlag()
        if !viewModel.isStudyApplicationEnabled {
            applyCTA(nil)
        }
    }
    private let stateView: ContentStateView = {
        let view = ContentStateView()
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()
    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.alwaysBounceVertical = true
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()
    private let contentView: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()
    private let categoryContainer = UIView()
    private let categoryLabel: UILabel

    private let titleLabel: UILabel = {
        let titleLabel = UILabel()
        AppTheme.Typography.apply(.detailTitle, to: titleLabel)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        return titleLabel
    }()

    private let metadataLabel: UILabel = {
        let metadataLabel = UILabel()
        AppTheme.Typography.apply(.bodySmall, to: metadataLabel)
        metadataLabel.translatesAutoresizingMaskIntoConstraints = false
        return metadataLabel
    }()

    private let scheduleLabel: UILabel = {
        let scheduleLabel = UILabel()
        AppTheme.Typography.apply(.bodySmall, to: scheduleLabel)
        scheduleLabel.translatesAutoresizingMaskIntoConstraints = false
        return scheduleLabel
    }()

    private let descriptionTextView: UITextView
    private let divider: UIView = {
        let divider = UIView()
        divider.translatesAutoresizingMaskIntoConstraints = false
        return divider
    }()

    private let curriculumTitleLabel: UILabel = {
        let curriculumTitleLabel = UILabel()
        curriculumTitleLabel.text = "커리큘럼"
        AppTheme.Typography.apply(.sectionTitle, to: curriculumTitleLabel)
        curriculumTitleLabel.translatesAutoresizingMaskIntoConstraints = false
        return curriculumTitleLabel
    }()

    private let curriculumTextView: UITextView

    private let stackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = AppTheme.Spacing.regular
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }()

    convenience init(viewModel: DetailViewModel) {
        self.init(viewModel: viewModel, isDesignSystemEnabled: AppTheme.isStudyDesignSystemEnabled)
    }

    init(viewModel: DetailViewModel, isDesignSystemEnabled: Bool) {
        self.viewModel = viewModel
        self.isDesignSystemEnabled = isDesignSystemEnabled
        let resolvedPalette = AppTheme.Palette.scheme(isDesignSystemEnabled: isDesignSystemEnabled)
        self.palette = resolvedPalette
        self.categoryLabel = isDesignSystemEnabled ? UILabel() : InsetLabel()
        self.descriptionTextView = Self.makeMarkdownTextView(linkColor: resolvedPalette.accent)
        self.curriculumTextView = Self.makeMarkdownTextView(linkColor: resolvedPalette.accent)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        configureView()
        bindViewModel()
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self, UITraitUserInterfaceStyle.self, UITraitDisplayScale.self]) { (self: DetailViewController, _) in
            self.updateProseViews()
            self.updateCTABarBorder()
            if let cta = self.viewModel.applicationCTA {
                self.applyCTA(cta)
            }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateScrollBottomInsetForCTA()
        updateCTABarBorder()
    }

    private func configureView() {
        let horizontalInset = isDesignSystemEnabled ? AppTheme.Layout.screenHorizontal : AppTheme.Spacing.large
        let topInset = isDesignSystemEnabled ? AppTheme.Spacing.large : AppTheme.Spacing.xLarge
        let bottomInset = isDesignSystemEnabled ? AppTheme.Spacing.xLarge : AppTheme.Spacing.xxLarge
        let dividerSpacing = isDesignSystemEnabled ? AppTheme.Spacing.regular : AppTheme.Spacing.xLarge

        title = "스터디 상세"
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = palette.canvas

        titleLabel.textColor = palette.primaryText
        metadataLabel.textColor = palette.secondaryText
        scheduleLabel.textColor = palette.secondaryText
        divider.backgroundColor = palette.border
        curriculumTitleLabel.textColor = palette.primaryText

        if isDesignSystemEnabled {
            AppTheme.Typography.apply(
                .meta,
                to: categoryLabel,
                color: palette.secondaryText,
                numberOfLines: 0
            )
        } else {
            AppTheme.Typography.apply(
                .meta,
                to: categoryLabel,
                color: palette.accent,
                numberOfLines: 1
            )
            categoryLabel.backgroundColor = palette.accent.withAlphaComponent(0.10)
            categoryLabel.layer.cornerRadius = AppTheme.Radius.control
            categoryLabel.layer.cornerCurve = .continuous
            categoryLabel.clipsToBounds = true
        }
        categoryLabel.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        view.addSubview(stateView)
        NSLayoutConstraint.activate([
            stateView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            stateView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            stateView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stateView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])

        scrollView.addSubview(contentView)
        NSLayoutConstraint.activate([
            contentView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            contentView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            contentView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            contentView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])

        contentView.addSubview(stackView)
        if isDesignSystemEnabled {
            stackView.addArrangedSubview(categoryLabel)
            stackView.setCustomSpacing(AppTheme.Spacing.small, after: categoryLabel)
        } else {
            stackView.addArrangedSubview(categoryContainer)
            stackView.setCustomSpacing(AppTheme.Spacing.small, after: categoryContainer)
            categoryContainer.addSubview(categoryLabel)
            NSLayoutConstraint.activate([
                categoryLabel.topAnchor.constraint(equalTo: categoryContainer.topAnchor),
                categoryLabel.leadingAnchor.constraint(equalTo: categoryContainer.leadingAnchor),
                categoryLabel.trailingAnchor.constraint(lessThanOrEqualTo: categoryContainer.trailingAnchor),
                categoryLabel.bottomAnchor.constraint(equalTo: categoryContainer.bottomAnchor)
            ])
        }

        stackView.addArrangedSubview(titleLabel)
        stackView.setCustomSpacing(AppTheme.Spacing.small, after: titleLabel)

        stackView.addArrangedSubview(metadataLabel)
        stackView.setCustomSpacing(
            isDesignSystemEnabled ? AppTheme.Spacing.xSmall : AppTheme.Spacing.small,
            after: metadataLabel
        )

        stackView.addArrangedSubview(scheduleLabel)
        stackView.setCustomSpacing(AppTheme.Spacing.regular, after: scheduleLabel)

        stackView.addArrangedSubview(descriptionTextView)
        stackView.setCustomSpacing(dividerSpacing, after: descriptionTextView)

        stackView.addArrangedSubview(divider)
        stackView.setCustomSpacing(dividerSpacing, after: divider)
        let dividerHeight = divider.heightAnchor.constraint(
            equalToConstant: 1 / max(traitCollection.displayScale, 1)
        )
        if isDesignSystemEnabled {
            dividerHeight.priority = .defaultHigh
        }
        dividerHeight.isActive = true

        stackView.addArrangedSubview(curriculumTitleLabel)
        if isDesignSystemEnabled {
            stackView.setCustomSpacing(AppTheme.Spacing.small, after: curriculumTitleLabel)
        }
        stackView.addArrangedSubview(curriculumTextView)
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: topInset),
            stackView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: horizontalInset),
            stackView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -horizontalInset),
            stackView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -bottomInset)
        ])

        if viewModel.isStudyApplicationEnabled {
            configureCTABarIfNeeded()
        }
    }

    private func configureCTABarIfNeeded() {
        guard ctaBarView == nil else { return }
        let bar = UIView()
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.backgroundColor = palette.surface
        bar.isHidden = true

        let border = UIView()
        border.translatesAutoresizingMaskIntoConstraints = false
        border.backgroundColor = palette.border

        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.titleLabel?.numberOfLines = 0
        button.addTarget(self, action: #selector(didTapApplyCTA), for: .touchUpInside)
        button.registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (button: UIButton, _) in
            button.setNeedsUpdateConfiguration()
            button.invalidateIntrinsicContentSize()
        }

        view.addSubview(bar)
        bar.addSubview(border)
        bar.addSubview(button)

        let preferredWidth = button.widthAnchor.constraint(
            equalTo: bar.widthAnchor,
            constant: -2 * AppTheme.Layout.screenHorizontal
        )
        preferredWidth.priority = .init(999)

        NSLayoutConstraint.activate([
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            border.topAnchor.constraint(equalTo: bar.topAnchor),
            border.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            border.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            border.heightAnchor.constraint(equalToConstant: 1 / max(traitCollection.displayScale, 1)),

            button.topAnchor.constraint(equalTo: bar.topAnchor, constant: AppTheme.Spacing.medium),
            button.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -AppTheme.Spacing.medium),
            button.leadingAnchor.constraint(greaterThanOrEqualTo: bar.leadingAnchor, constant: AppTheme.Layout.screenHorizontal),
            button.trailingAnchor.constraint(lessThanOrEqualTo: bar.trailingAnchor, constant: -AppTheme.Layout.screenHorizontal),
            button.centerXAnchor.constraint(equalTo: bar.centerXAnchor),
            button.widthAnchor.constraint(lessThanOrEqualToConstant: AppTheme.Layout.readableMaxWidth),
            preferredWidth,
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: AppTheme.Layout.controlHeight)
        ])

        ctaBarView = bar
        ctaTopBorder = border
        ctaButton = button
        updateCTABarBorder()
    }

    private func updateCTABarBorder() {
        ctaTopBorder?.backgroundColor = palette.border.resolvedColor(with: traitCollection)
    }

    private func updateScrollBottomInsetForCTA() {
        guard ctaBarView != nil else { return }
        let barHeight: CGFloat
        if let bar = ctaBarView, !bar.isHidden {
            barHeight = max(0, bar.bounds.height - view.safeAreaInsets.bottom)
        } else {
            barHeight = 0
        }
        if abs(scrollView.contentInset.bottom - barHeight) > 0.5 {
            scrollView.contentInset.bottom = barHeight
            scrollView.verticalScrollIndicatorInsets.bottom = barHeight
        }
    }

    private func bindViewModel() {
        viewModel.statePublisher
            .sink { [weak self] state in
                guard let self else { return }
                self.scrollView.isHidden = state != .content
                switch state {
                case .loading:
                    self.stateView.updateViews(.loading, context: .detail)
                case .failure:
                    self.stateView.updateViews(.failure, context: .detail)
                case .empty:
                    self.stateView.updateViews(.empty, context: .detail)
                case .content:
                    self.stateView.isHidden = true
                    self.updateViews()
                }
            }
            .store(in: &cancellables)

        viewModel.applicationCTAPublisher
            .sink { [weak self] cta in
                self?.applyCTA(cta)
            }
            .store(in: &cancellables)
    }

    private func applyCTA(_ cta: DetailViewModel.ApplicationCTA?) {
        guard let cta, viewModel.isStudyApplicationEnabled else {
            ctaBarView?.isHidden = true
            updateScrollBottomInsetForCTA()
            return
        }
        configureCTABarIfNeeded()
        guard let bar = ctaBarView, let button = ctaButton else { return }
        bar.isHidden = false
        var config = UIButton.Configuration.filled()
        config.title = cta.title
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
        if cta.isEnabled {
            let primary = AccountPresentationColors.primaryButton(isDesignSystemEnabled: isDesignSystemEnabled)
            config.baseBackgroundColor = primary.background
            config.baseForegroundColor = primary.foreground
        } else {
            config.baseBackgroundColor = disabledCTABackgroundColor()
            config.baseForegroundColor = AccountPresentationColors.secondaryText(isDesignSystemEnabled: isDesignSystemEnabled)
        }
        button.configuration = config
        button.configurationUpdateHandler = { [weak self] button in
            guard let self, var updated = button.configuration else { return }
            let foreground: UIColor
            let background: UIColor
            if button.isEnabled {
                let primary = AccountPresentationColors.primaryButton(isDesignSystemEnabled: self.isDesignSystemEnabled)
                foreground = primary.foreground
                background = primary.background
            } else {
                foreground = AccountPresentationColors.secondaryText(
                    isDesignSystemEnabled: self.isDesignSystemEnabled
                )
                background = self.disabledCTABackgroundColor()
            }
            updated.baseForegroundColor = foreground
            updated.baseBackgroundColor = background
            updated.background.backgroundColor = background
            // Prevent UIKit from dimming disabled filled button labels below WCAG AA 4.5:1.
            updated.background.backgroundColorTransformer = UIConfigurationColorTransformer { _ in background }
            updated.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { [weak button] incoming in
                var outgoing = incoming
                outgoing.font = AppTheme.Typography.font(.buttonLabel, compatibleWith: button?.traitCollection)
                outgoing.foregroundColor = foreground
                return outgoing
            }
            button.configuration = updated
        }
        button.isEnabled = cta.isEnabled
        button.setNeedsUpdateConfiguration()
        view.layoutIfNeeded()
        updateScrollBottomInsetForCTA()
    }

    private func disabledCTABackgroundColor() -> UIColor {
        guard !isDesignSystemEnabled else { return palette.disabledSurface }
        return UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(white: 0.22, alpha: 1)
                : UIColor(white: 0.92, alpha: 1)
        }
    }

    @objc private func didTapApplyCTA() {
        guard !hasPresentedModalInHierarchy else { return }
        switch viewModel.handleApplyTap() {
        case .none:
            break
        case .authUnavailable:
            let alert = UIAlertController(
                title: "로그인 기능이 준비 중이에요",
                message: "로그인 기능이 활성화되면 스터디를 신청할 수 있어요.",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "확인", style: .default))
            present(alert, animated: true)
        case .recheckSession:
            let alert = UIAlertController(
                title: "로그인 상태를 확인하지 못했어요",
                message: "연결을 확인하고 다시 시도해 주세요.",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "닫기", style: .cancel))
            alert.addAction(UIAlertAction(title: "다시 확인", style: .default) { [weak self] _ in
                self?.confirmRecheckSession()
            })
            present(alert, animated: true)
        case .requestLogin:
            onRequestLogin?()
        case let .discordLinkRequired(guidance, sessionToken):
            presentDiscordRequiredAlert(guidance: guidance, sessionToken: sessionToken)
        case let .openForm(initialDiscordNickname):
            guard viewModel.isStudyApplicationEnabled else {
                refreshApplicationFlag()
                return
            }
            onOpenApplication?(initialDiscordNickname, currentSessionTokenProvider?())
        }
    }

    func confirmRecheckSession() {
        guard viewModel.isStudyApplicationEnabled else {
            refreshApplicationFlag()
            return
        }
        onRecheckSession?()
    }

    private func presentDiscordRequiredAlert(guidance: String, sessionToken: UUID?) {
        guard viewModel.isStudyApplicationEnabled else {
            refreshApplicationFlag()
            return
        }
        discordPresenter.present(
            guidance: guidance,
            sessionToken: sessionToken,
            from: self
        ) { [weak self] expectedToken in
            self?.handleDiscordRecheck(expectedToken: expectedToken, fallbackGuidance: guidance)
        }
    }

    private func handleDiscordRecheck(expectedToken: UUID?, fallbackGuidance: String) {
        guard viewModel.isStudyApplicationEnabled else {
            refreshApplicationFlag()
            return
        }
        let targetStudyID = viewModel.studyID
        onRefreshDiscordStatus?(expectedToken) { [weak self] outcome in
            guard let self,
                  self.viewModel.isStudyApplicationEnabled,
                  self.viewModel.studyID == targetStudyID,
                  expectedToken == nil || self.currentSessionTokenProvider?() == expectedToken,
                  self.isTopVisibleDetail else {
                if self?.viewModel.isStudyApplicationEnabled == false {
                    self?.refreshApplicationFlag()
                }
                return
            }
            switch outcome {
            case let .member(member):
                if member.discordLinked {
                    let nickname = member.discordNickname.flatMap { $0.javaIsBlank ? nil : $0 }
                    self.onOpenApplication?(nickname, expectedToken ?? self.currentSessionTokenProvider?())
                } else {
                    self.presentDiscordRequiredAlert(
                        guidance: "아직 Discord 연결이 확인되지 않았어요.\n웹에서 현재 계정(\(member.nickname))으로 연결한 뒤 다시 확인해 주세요.",
                        sessionToken: expectedToken
                    )
                }
            case .guest:
                self.onRequestLogin?()
            case let .failed(message):
                self.discordPresenter.presentFailure(message: message, from: self) { [weak self] in
                    self?.handleDiscordRecheck(expectedToken: expectedToken, fallbackGuidance: fallbackGuidance)
                }
            case .ignored:
                break
            }
        }
    }

    private var hasPresentedModalInHierarchy: Bool {
        var current: UIViewController? = self
        while let controller = current {
            if controller.presentedViewController != nil {
                return true
            }
            current = controller.parent
        }
        return false
    }

    private var isTopVisibleDetail: Bool {
        guard isViewLoaded, view.window != nil, !hasPresentedModalInHierarchy else {
            return false
        }
        if let navigationController, navigationController.topViewController !== self {
            return false
        }
        if let tabBarController, let navigationController,
           tabBarController.selectedViewController !== navigationController {
            return false
        }
        return true
    }

    private func updateViews() {
        categoryLabel.text = viewModel.category
        categoryLabel.isHidden = isDesignSystemEnabled && viewModel.category.isEmpty
        titleLabel.text = viewModel.title
        metadataLabel.text = [viewModel.metadataText, viewModel.recruitStatusText]
            .filter { !$0.isEmpty }
            .joined(separator: "  ·  ")
        scheduleLabel.text = viewModel.scheduleText
        scheduleLabel.isHidden = viewModel.scheduleText.isEmpty

        descriptionSourceText = viewModel.descriptionText
        curriculumSourceText = viewModel.curriculum
        updateProseViews()

        guard isDesignSystemEnabled else { return }

        stackView.setCustomSpacing(
            viewModel.scheduleText.isEmpty ? AppTheme.Spacing.regular : AppTheme.Spacing.xSmall,
            after: metadataLabel
        )
    }

    private func updateProseViews() {
        let renderedDescription = descriptionSourceText.isEmpty
            ? nil
            : MarkdownRenderer.attributedString(
                from: descriptionSourceText,
                role: .body,
                textColor: palette.primaryText,
                linkColor: palette.accent,
                codeBackgroundColor: palette.subtleSurface,
                compatibleWith: traitCollection
            )
        let hasDescription = renderedDescription.map {
            !$0.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        } ?? false
        descriptionTextView.attributedText = hasDescription ? renderedDescription : nil
        descriptionTextView.isHidden = !hasDescription
        descriptionTextView.invalidateIntrinsicContentSize()

        let renderedCurriculum = curriculumSourceText.isEmpty
            ? nil
            : MarkdownRenderer.attributedString(
                from: curriculumSourceText,
                role: .body,
                textColor: palette.primaryText,
                linkColor: palette.accent,
                codeBackgroundColor: palette.subtleSurface,
                compatibleWith: traitCollection
            )
        let hasCurriculum = renderedCurriculum.map {
            !$0.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        } ?? false
        divider.isHidden = isDesignSystemEnabled && !hasCurriculum
        curriculumTitleLabel.isHidden = !hasCurriculum
        curriculumTextView.attributedText = hasCurriculum ? renderedCurriculum : nil
        curriculumTextView.isHidden = !hasCurriculum
        curriculumTextView.invalidateIntrinsicContentSize()
    }

    private static func makeMarkdownTextView(linkColor: UIColor) -> UITextView {
        let textView = UITextView()
        textView.isEditable = false
        textView.isScrollEnabled = false
        textView.isSelectable = true
        textView.dataDetectorTypes = []
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.backgroundColor = .clear
        textView.adjustsFontForContentSizeCategory = true
        textView.linkTextAttributes = [
            .foregroundColor: linkColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue
        ]
        textView.translatesAutoresizingMaskIntoConstraints = false
        return textView
    }
}
