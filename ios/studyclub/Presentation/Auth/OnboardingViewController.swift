import Combine
import SafariServices
import UIKit

@MainActor
final class OnboardingViewController: UIViewController, UITextFieldDelegate {
    private let viewModel: OnboardingViewModel
    private let onSubmit: ((OnboardingViewModel.Input) -> Void)?
    private let onRecheck: (() -> Void)?
    private let onRetryCleanup: (() -> Void)?
    private let onClose: (() -> Void)?
    private var subscriptions = Set<AnyCancellable>()

    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.keyboardDismissMode = .interactive
        return view
    }()
    private let content: UIStackView = {
        let view = UIStackView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.axis = .vertical
        view.spacing = AppTheme.Layout.sectionGap
        return view
    }()
    private let heading = OnboardingViewController.label("스터디클럽에서 사용할 정보를 알려주세요", role: .pageHeading)
    private let introduction = OnboardingViewController.label(
        "닉네임과 시간대를 확인하고 필요한 항목에 동의해 주세요.",
        role: .body,
        color: AccountPresentationColors.secondaryText()
    )
    private let informationGroup = OnboardingViewController.group()
    private let requiredGroup = OnboardingViewController.group()
    private let optionalGroup = OnboardingViewController.group()
    private let nicknameRow = OnboardingViewController.paddedRow()
    private let timeZoneRow = OnboardingViewController.paddedRow()
    private let nicknameTitle = OnboardingViewController.label("닉네임", role: .sectionTitle)
    private let nicknameHelp = OnboardingViewController.label(
        "스터디클럽에서 사용할 이름이에요.",
        role: .helper,
        color: AccountPresentationColors.secondaryText()
    )
    private let timeZoneTitle = OnboardingViewController.label("시간대", role: .sectionTitle)
    private let timeZoneHelp = OnboardingViewController.label(
        "스터디 일정은 이 시간대를 기준으로 표시돼요.",
        role: .helper,
        color: AccountPresentationColors.secondaryText()
    )
    private let requiredTitle = OnboardingViewController.label(
        "필수 동의",
        role: .helper,
        color: AccountPresentationColors.secondaryText()
    )
    private let optionalTitle = OnboardingViewController.label(
        "선택 동의",
        role: .helper,
        color: AccountPresentationColors.secondaryText()
    )
    private let stateArea: UIStackView = {
        let view = UIStackView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.axis = .vertical
        view.spacing = AppTheme.Spacing.medium
        return view
    }()
    private let progressRow: UIStackView = {
        let view = UIStackView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.alignment = .center
        view.spacing = AppTheme.Spacing.medium
        return view
    }()
    private let nickname: UITextField = {
        let view = UITextField()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.borderStyle = .roundedRect
        view.backgroundColor = AppTheme.Palette.surface
        view.textColor = AppTheme.Palette.primaryText
        view.tintColor = AppTheme.Palette.accent
        view.placeholder = "닉네임을 입력하세요"
        view.font = AppTheme.Typography.font(.body, compatibleWith: view.traitCollection)
        view.adjustsFontForContentSizeCategory = true
        view.autocorrectionType = .no
        view.autocapitalizationType = .none
        view.returnKeyType = .done
        return view
    }()
    private let timeZone: UIButton = {
        let view = UIButton(type: .system)
        view.translatesAutoresizingMaskIntoConstraints = false
        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(systemName: "chevron.right")
        configuration.imagePlacement = .trailing
        configuration.imagePadding = AppTheme.Spacing.small
        configuration.contentInsets = .zero
        configuration.titleAlignment = .leading
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { [weak view] attributes in
            var attributes = attributes
            attributes.font = AppTheme.Typography.font(.body, compatibleWith: view?.traitCollection)
            attributes.foregroundColor = AppTheme.Palette.primaryText
            return attributes
        }
        configuration.subtitleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { [weak view] attributes in
            var attributes = attributes
            attributes.font = AppTheme.Typography.font(.helper, compatibleWith: view?.traitCollection)
            attributes.foregroundColor = AccountPresentationColors.secondaryText()
            return attributes
        }
        view.configuration = configuration
        view.contentHorizontalAlignment = .leading
        view.titleLabel?.numberOfLines = 0
        view.titleLabel?.adjustsFontForContentSizeCategory = true
        view.subtitleLabel?.numberOfLines = 0
        view.subtitleLabel?.adjustsFontForContentSizeCategory = true
        view.tintColor = AppTheme.Palette.accent
        view.registerForTraitChanges([UITraitPreferredContentSizeCategory.self, UITraitUserInterfaceStyle.self]) { (button: UIButton, _) in
            button.setNeedsUpdateConfiguration()
            button.invalidateIntrinsicContentSize()
        }
        return view
    }()
    private let nicknameError = OnboardingViewController.errorLabel()
    private let timeZoneError = OnboardingViewController.errorLabel()
    private let consentError = OnboardingViewController.errorLabel()
    private let ageSwitch = OnboardingViewController.consentSwitch()
    private let termsSwitch = OnboardingViewController.consentSwitch()
    private let privacySwitch = OnboardingViewController.consentSwitch()
    private let marketingSwitch = OnboardingViewController.consentSwitch()
    private let spinner: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .medium)
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()
    private let statusLabel = OnboardingViewController.label("", role: .bodySmall, color: AccountPresentationColors.secondaryText())
    private let failureLabel = OnboardingViewController.errorLabel()
    private let submitButton: UIButton = {
        let view = UIButton(type: .system)
        view.translatesAutoresizingMaskIntoConstraints = false
        var configuration = UIButton.Configuration.filled()
        configuration.title = "가입 완료"
        let primary = AccountPresentationColors.primaryButton()
        configuration.baseBackgroundColor = primary.background
        configuration.baseForegroundColor = primary.foreground
        configuration.cornerStyle = .fixed
        configuration.background.cornerRadius = AppTheme.Radius.control
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: AppTheme.Spacing.medium,
            leading: AppTheme.Layout.screenHorizontal,
            bottom: AppTheme.Spacing.medium,
            trailing: AppTheme.Layout.screenHorizontal
        )
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { [weak view] attributes in
            var attributes = attributes
            attributes.font = AppTheme.Typography.font(.buttonLabel, compatibleWith: view?.traitCollection)
            return attributes
        }
        view.configuration = configuration
        view.titleLabel?.adjustsFontForContentSizeCategory = true
        view.titleLabel?.numberOfLines = 0
        view.registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (button: UIButton, _) in
            button.setNeedsUpdateConfiguration()
            button.invalidateIntrinsicContentSize()
        }
        return view
    }()

    convenience init() {
        self.init(viewModel: OnboardingViewModel())
    }

    init(viewModel: OnboardingViewModel,
         onSubmit: ((OnboardingViewModel.Input) -> Void)? = nil,
         onRecheck: (() -> Void)? = nil,
         onRetryCleanup: (() -> Void)? = nil,
         onClose: (() -> Void)? = nil) {
        self.viewModel = viewModel
        self.onSubmit = onSubmit
        self.onRecheck = onRecheck
        self.onRetryCleanup = onRetryCleanup
        self.onClose = onClose
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        configureView()
        viewModel.statePublisher.sink { [weak self] _ in self?.updateViews() }.store(in: &subscriptions)
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitDisplayScale.self]) { (self: OnboardingViewController, _) in
            self.updateGroupBorders()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateGroupBorders()
    }

    private func updateGroupBorders() {
        for group in [informationGroup, requiredGroup, optionalGroup] {
            group.layer.borderWidth = 1 / max(traitCollection.displayScale, 1)
            group.layer.borderColor = AppTheme.Palette.border.resolvedColor(with: traitCollection).cgColor
        }
    }

    private func configureView() {
        title = "가입 정보 입력"
        view.backgroundColor = AppTheme.Palette.canvas
        view.tintColor = AppTheme.Palette.accent
        navigationController?.navigationBar.tintColor = AppTheme.Palette.accent
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.hidesBackButton = true
        isModalInPresentation = true
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "닫기", style: .plain, target: self, action: #selector(requestClose))

        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor)
        ])

        scrollView.addSubview(content)
        let equalWidth = content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -2 * AppTheme.Layout.screenHorizontal)
        equalWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: AppTheme.Spacing.large),
            content.centerXAnchor.constraint(equalTo: scrollView.frameLayoutGuide.centerXAnchor),
            content.leadingAnchor.constraint(greaterThanOrEqualTo: scrollView.contentLayoutGuide.leadingAnchor, constant: AppTheme.Layout.screenHorizontal),
            content.trailingAnchor.constraint(lessThanOrEqualTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -AppTheme.Layout.screenHorizontal),
            content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -AppTheme.Spacing.large),
            content.widthAnchor.constraint(lessThanOrEqualToConstant: AppTheme.Layout.readableMaxWidth), equalWidth
        ])
        content.addArrangedSubview(heading)
        content.setCustomSpacing(AppTheme.Spacing.small, after: heading)
        content.addArrangedSubview(introduction)
        introduction.text = viewModel.introduction

        content.addArrangedSubview(informationGroup)
        informationGroup.addArrangedSubview(nicknameRow)
        nicknameRow.addArrangedSubview(nicknameTitle)
        nicknameRow.addArrangedSubview(nickname)
        nickname.heightAnchor.constraint(greaterThanOrEqualToConstant: AppTheme.Layout.controlHeight).isActive = true
        nickname.text = viewModel.input.nickname
        nickname.delegate = self
        nickname.addTarget(self, action: #selector(nicknameChanged), for: .editingChanged)
        nicknameRow.addArrangedSubview(nicknameHelp)
        nicknameRow.addArrangedSubview(nicknameError)

        addSeparator(to: informationGroup)
        informationGroup.addArrangedSubview(timeZoneRow)
        timeZoneRow.addArrangedSubview(timeZoneTitle)
        timeZoneRow.addArrangedSubview(timeZone)
        timeZone.heightAnchor.constraint(greaterThanOrEqualToConstant: AppTheme.Layout.controlHeight).isActive = true
        timeZone.addAction(UIAction { [weak self] _ in self?.chooseTimeZone() }, for: .touchUpInside)
        timeZoneRow.addArrangedSubview(timeZoneHelp)
        timeZoneRow.addArrangedSubview(timeZoneError)

        content.addArrangedSubview(requiredTitle)
        content.setCustomSpacing(AppTheme.Spacing.small, after: requiredTitle)
        content.addArrangedSubview(requiredGroup)
        requiredGroup.addArrangedSubview(consent("만 14세 이상입니다", control: ageSwitch))
        addSeparator(to: requiredGroup)
        requiredGroup.addArrangedSubview(consent("이용약관에 동의합니다", control: termsSwitch, document: .terms))
        addSeparator(to: requiredGroup)
        requiredGroup.addArrangedSubview(consent("개인정보 처리방침에 동의합니다", control: privacySwitch, document: .privacy))
        content.addArrangedSubview(consentError)

        content.addArrangedSubview(optionalTitle)
        content.setCustomSpacing(AppTheme.Spacing.small, after: optionalTitle)
        content.addArrangedSubview(optionalGroup)
        optionalGroup.addArrangedSubview(consent("마케팅 정보 수신에 동의합니다", control: marketingSwitch, document: .marketing))

        content.addArrangedSubview(stateArea)
        stateArea.addArrangedSubview(progressRow)
        progressRow.addArrangedSubview(spinner)
        progressRow.addArrangedSubview(statusLabel)
        stateArea.addArrangedSubview(failureLabel)
        content.addArrangedSubview(submitButton)
        submitButton.heightAnchor.constraint(greaterThanOrEqualToConstant: AppTheme.Layout.controlHeight).isActive = true
        submitButton.addAction(UIAction { [weak self] _ in self?.submit() }, for: .touchUpInside)
    }

    private func updateViews() {
        let input = viewModel.input
        // Never replace text while the user is composing Korean with the keyboard.
        if !nickname.isFirstResponder && nickname.markedTextRange == nil { nickname.text = input.nickname }
        nickname.isEnabled = viewModel.isEditing
        timeZone.isEnabled = viewModel.isEditing
        let isTimeZoneSelected = viewModel.hasValidTimeZone
        var timeZoneConfig = timeZone.configuration
        timeZoneConfig?.title = isTimeZoneSelected ? input.timeZone : "시간대를 선택해 주세요"
        timeZoneConfig?.subtitle = isTimeZoneSelected
            ? TimeZone(identifier: input.timeZone)?.localizedName(for: .standard, locale: .current)
            : nil
        timeZoneConfig?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { [weak button = timeZone] attributes in
            var attributes = attributes
            attributes.font = AppTheme.Typography.font(.body, compatibleWith: button?.traitCollection)
            attributes.foregroundColor = isTimeZoneSelected
                ? AppTheme.Palette.primaryText
                : AccountPresentationColors.secondaryText()
            return attributes
        }
        timeZone.configuration = timeZoneConfig
        ageSwitch.isOn = input.age14Confirmed
        termsSwitch.isOn = input.termsOfServiceAgreed
        privacySwitch.isOn = input.privacyPolicyAgreed
        marketingSwitch.isOn = input.marketingAgreed
        let consentEnabled = viewModel.isEditing && viewModel.allowsConsentAndSubmit
        for control in [ageSwitch, termsSwitch, privacySwitch, marketingSwitch] { control.isEnabled = consentEnabled }
        nicknameError.text = viewModel.nicknameError.map { "ⓘ \($0)" }
        nicknameError.isHidden = viewModel.nicknameError == nil
        timeZoneError.text = viewModel.timeZoneError.map { "ⓘ \($0)" }
        timeZoneError.isHidden = viewModel.timeZoneError == nil
        consentError.text = viewModel.consentError.map { "ⓘ \($0)" }
        consentError.isHidden = viewModel.consentError == nil
        failureLabel.text = viewModel.errorMessage
        failureLabel.isHidden = viewModel.errorMessage == nil
        switch viewModel.state {
        case .editing, .closed:
            statusLabel.text = nil
        case .cancelling:
            statusLabel.text = "가입을 정리하는 중이에요."
        case .cleanupFailed:
            statusLabel.text = nil
        case .submitting:
            statusLabel.text = "가입을 완료하고 있어요…"
        case .unknownStatus:
            statusLabel.text = "가입 완료 여부를 확인하지 못했어요. 다시 제출하지 말고 완료 여부를 확인해 주세요."
        case .checkingStatus:
            statusLabel.text = "가입 완료 여부를 확인하고 있어요…"
        }
        statusLabel.isHidden = statusLabel.text == nil
        stateArea.isHidden = statusLabel.text == nil && viewModel.errorMessage == nil
        spinner.isHidden = !viewModel.isBusy
        if viewModel.isBusy { spinner.startAnimating() } else { spinner.stopAnimating() }
        var submitConfig = submitButton.configuration
        if viewModel.state == .cleanupFailed {
            submitConfig?.title = "정리 다시 시도"
            submitButton.isEnabled = true
        } else {
            submitConfig?.title = viewModel.requiresStatusCheck ? "다시 확인" : "가입 완료"
            submitButton.isEnabled = viewModel.canSubmit || viewModel.state == .unknownStatus
        }
        submitButton.configuration = submitConfig
    }

    @objc private func nicknameChanged() { viewModel.updateNickname(nickname.text ?? "") }

    @objc private func consentsChanged() {
        viewModel.updateConsents(age: ageSwitch.isOn, terms: termsSwitch.isOn,
                                 privacy: privacySwitch.isOn, marketing: marketingSwitch.isOn)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
        viewModel.updateNickname(textField.text ?? "")
        viewModel.validateNickname()
    }

    private func submit() {
        view.endEditing(true)
        if viewModel.state == .cleanupFailed {
            onRetryCleanup?()
        } else if viewModel.requiresStatusCheck {
            if viewModel.beginStatusCheck() { onRecheck?() }
        } else if let input = viewModel.submit() {
            onSubmit?(input)
        }
    }

    private func chooseTimeZone() {
        view.endEditing(true)
        navigationController?.pushViewController(
            TimeZoneViewController(
                zones: viewModel.timeZoneIdentifiers,
                selected: viewModel.input.timeZone
            ) { [weak self] zone in
                self?.viewModel.selectTimeZone(zone)
            },
            animated: true
        )
    }

    @objc private func requestClose() {
        view.endEditing(true)
        guard viewModel.state != .cancelling, viewModel.state != .cleanupFailed else { return }
        let uncertain = viewModel.state == .submitting || viewModel.requiresStatusCheck
        guard uncertain || viewModel.hasChanges else { close(); return }
        let alert = UIAlertController(
            title: uncertain ? "가입 화면을 닫을까요?" : "가입을 그만둘까요?",
            message: uncertain ? "서버에서 가입이 완료됐을 수 있어요. 다음 로그인에서 완료 여부를 확인해요." : "입력한 내용은 저장되지 않아요. 다음에는 Google 로그인부터 다시 시작해요.",
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: uncertain ? "계속 확인" : "계속 입력", style: .cancel))
        alert.addAction(UIAlertAction(title: uncertain ? "닫기" : "그만두기", style: .destructive) { [weak self] _ in self?.close() })
        present(alert, animated: true)
    }

    private func close() {
        guard viewModel.state != .closed, viewModel.state != .cancelling else { return }
        if let onClose {
            viewModel.beginClose()
            onClose()
        } else {
            viewModel.close()
            (navigationController?.presentingViewController ?? presentingViewController)?.dismiss(animated: true)
        }
    }

    private func openDocument(_ kind: AuthDocuments.Kind) {
        if let url = AuthDocuments().url(for: kind) {
            present(SFSafariViewController(url: url), animated: true)
            return
        }
        let controller = UIViewController()
        controller.title = kind.rawValue
        controller.view.backgroundColor = AppTheme.Palette.canvas
        let text = Self.label(AuthDocuments().content(for: kind), role: .body)
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        controller.view.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: controller.view.safeAreaLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: controller.view.safeAreaLayoutGuide.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: controller.view.safeAreaLayoutGuide.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: controller.view.safeAreaLayoutGuide.bottomAnchor)
        ])
        scroll.addSubview(text)
        NSLayoutConstraint.activate([
            text.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: AppTheme.Spacing.large),
            text.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: AppTheme.Layout.screenHorizontal),
            text.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -AppTheme.Layout.screenHorizontal),
            text.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -AppTheme.Spacing.large),
            text.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -2 * AppTheme.Layout.screenHorizontal)
        ])
        navigationController?.pushViewController(controller, animated: true)
    }

    private static func label(
        _ text: String,
        role: AppTheme.Typography.Role,
        color: UIColor = AppTheme.Palette.primaryText
    ) -> UILabel {
        let view = UILabel()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.text = text
        AppTheme.Typography.apply(role, to: view, color: color)
        return view
    }

    private static func errorLabel() -> UILabel {
        let view = label("", role: .helper, color: AccountPresentationColors.errorText())
        view.isHidden = true
        return view
    }

    private static func group() -> UIStackView {
        let view = UIStackView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.axis = .vertical
        view.backgroundColor = AppTheme.Palette.surface
        view.layer.cornerRadius = AppTheme.Radius.card
        view.layer.cornerCurve = .continuous
        view.clipsToBounds = true
        return view
    }

    private static func consentSwitch() -> UISwitch {
        let view = UISwitch()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.onTintColor = AppTheme.Palette.accent
        return view
    }

    private static func paddedRow() -> UIStackView {
        let view = UIStackView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.axis = .vertical
        view.spacing = AppTheme.Spacing.small
        view.isLayoutMarginsRelativeArrangement = true
        view.directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: AppTheme.Spacing.medium, leading: AppTheme.Spacing.regular,
            bottom: AppTheme.Spacing.medium, trailing: AppTheme.Spacing.regular)
        return view
    }

    private func addSeparator(to group: UIStackView) {
        let separator = UIView()
        separator.translatesAutoresizingMaskIntoConstraints = false
        separator.backgroundColor = AppTheme.Palette.border
        group.addArrangedSubview(separator)
        separator.heightAnchor.constraint(equalToConstant: 1 / max(traitCollection.displayScale, 1)).isActive = true
    }

    private func consent(_ text: String, control: UISwitch, document: AuthDocuments.Kind? = nil) -> UIView {
        let container = Self.paddedRow()
        let row = UIStackView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.spacing = AppTheme.Spacing.regular
        row.alignment = .center
        container.addArrangedSubview(row)
        row.addArrangedSubview(Self.label(text, role: .body))
        control.translatesAutoresizingMaskIntoConstraints = false
        row.addArrangedSubview(control)
        control.setContentHuggingPriority(.required, for: .horizontal)
        control.setContentCompressionResistancePriority(.required, for: .horizontal)
        control.addTarget(self, action: #selector(consentsChanged), for: .valueChanged)
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: 32).isActive = true
        if let document { container.addArrangedSubview(documentButton(document)) }
        return container
    }

    private func documentButton(_ kind: AuthDocuments.Kind) -> UIButton {
        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        var configuration = UIButton.Configuration.plain()
        configuration.title = "\(kind.rawValue) 보기"
        configuration.baseForegroundColor = AppTheme.Palette.accent
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: AppTheme.Spacing.small,
            leading: 0,
            bottom: AppTheme.Spacing.small,
            trailing: AppTheme.Spacing.small
        )
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { [weak button] incoming in
            var outgoing = incoming
            outgoing.font = AppTheme.Typography.font(.bodySmall, compatibleWith: button?.traitCollection)
            return outgoing
        }
        button.configuration = configuration
        button.tintColor = AppTheme.Palette.accent
        button.contentHorizontalAlignment = .leading
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.titleLabel?.numberOfLines = 0
        button.registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (button: UIButton, _) in
            button.setNeedsUpdateConfiguration()
            button.invalidateIntrinsicContentSize()
        }
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: AppTheme.Layout.compactControlHeight).isActive = true
        button.addAction(UIAction { [weak self] _ in self?.openDocument(kind) }, for: .touchUpInside)
        return button
    }
}
