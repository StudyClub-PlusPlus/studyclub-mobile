import Combine
import UIKit

@MainActor
final class LoginViewController: UIViewController {
    private let viewModel: LoginViewModel
    private let onGoogleSignIn: (LoginViewController) -> Void
    private let onAppleSignIn: () -> Void
    private let onCancelSignIn: () -> Void
    private let onRetryCleanup: () -> Void
    private let onClose: () -> Void
    private var subscriptions = Set<AnyCancellable>()

    private var cancelButtonMinHeightConstraint: NSLayoutConstraint?
    private var cleanupRetryButtonMinHeightConstraint: NSLayoutConstraint?

    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()
    private let content: UIStackView = {
        let view = UIStackView()
        view.axis = .vertical
        view.spacing = AppTheme.Layout.sectionGap
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()
    private let heading: UILabel = {
        let view = UILabel()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.text = "스터디클럽에 로그인"
        AppTheme.Typography.apply(.pageHeading, to: view, color: AppTheme.Palette.primaryText)
        return view
    }()
    private let introduction: UILabel = {
        let view = UILabel()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.text = "Google 계정으로 스터디클럽에 로그인하세요."
        AppTheme.Typography.apply(.body, to: view, color: AccountPresentationColors.secondaryText())
        return view
    }()
    private let providerGroup: UIStackView = {
        let view = UIStackView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.axis = .vertical
        view.spacing = AppTheme.Spacing.medium
        view.isLayoutMarginsRelativeArrangement = true
        view.directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: AppTheme.Spacing.medium,
            leading: AppTheme.Layout.cardPadding,
            bottom: AppTheme.Spacing.medium,
            trailing: AppTheme.Layout.cardPadding
        )
        view.backgroundColor = AppTheme.Palette.surface
        view.layer.cornerRadius = AppTheme.Radius.card
        view.layer.cornerCurve = .continuous
        view.clipsToBounds = true
        return view
    }()
    private let statusRow: UIStackView = {
        let view = UIStackView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.alignment = .center
        view.spacing = AppTheme.Spacing.medium
        return view
    }()
    /// Custom buttons that follow both brands' rules (official Google "G" from the SDK, Apple logo,
    /// brand colors) so the two share one height, radius, type and icon position.
    private let googleButton = LoginViewController.providerButton(title: "Google로 계속하기", image: UIImage(named: "GoogleLogo"))
    private let appleButton = LoginViewController.providerButton(title: "Apple로 계속하기", image: UIImage(systemName: "apple.logo"))
    private let spinner: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .medium)
        view.translatesAutoresizingMaskIntoConstraints = false
        view.hidesWhenStopped = true
        view.color = AppTheme.Palette.accent
        return view
    }()
    private let statusLabel: UILabel = {
        let view = UILabel()
        view.translatesAutoresizingMaskIntoConstraints = false
        AppTheme.Typography.apply(.bodySmall, to: view, color: AccountPresentationColors.secondaryText())
        return view
    }()
    private let cancelButton = LoginViewController.inlineActionButton(title: "로그인 취소")
    private let cleanupRetryButton = LoginViewController.inlineActionButton(title: "정리 다시 시도")

    convenience init(
        onGoogleSignIn: @escaping (LoginViewController) -> Void,
        onAppleSignIn: @escaping () -> Void = {},
        onCancelSignIn: @escaping () -> Void,
        onRetryCleanup: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.init(
            viewModel: LoginViewModel(),
            onGoogleSignIn: onGoogleSignIn,
            onAppleSignIn: onAppleSignIn,
            onCancelSignIn: onCancelSignIn,
            onRetryCleanup: onRetryCleanup,
            onClose: onClose
        )
    }

    init(
        viewModel: LoginViewModel,
        onGoogleSignIn: @escaping (LoginViewController) -> Void,
        onAppleSignIn: @escaping () -> Void = {},
        onCancelSignIn: @escaping () -> Void,
        onRetryCleanup: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.onGoogleSignIn = onGoogleSignIn
        self.onAppleSignIn = onAppleSignIn
        self.onCancelSignIn = onCancelSignIn
        self.onRetryCleanup = onRetryCleanup
        self.onClose = onClose
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        configureView()
        viewModel.statePublisher
            .sink { [weak self] _ in self?.updateViews() }
            .store(in: &subscriptions)
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitDisplayScale.self]) { (self: LoginViewController, _) in
            self.updateBorderAppearance()
            self.updateProviderStyle()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateBorderAppearance()
        updateProviderStyle()
    }

    private func updateBorderAppearance() {
        providerGroup.layer.borderWidth = 1 / max(traitCollection.displayScale, 1)
        providerGroup.layer.borderColor = AppTheme.Palette.border.resolvedColor(with: traitCollection).cgColor
    }

    private func configureView() {
        title = "로그인"
        view.backgroundColor = AppTheme.Palette.canvas
        navigationItem.largeTitleDisplayMode = .never
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "닫기", style: .plain, target: self, action: #selector(requestClose)
        )
        // All dismissal must reach the owner, including while provider work is pending.
        isModalInPresentation = true
        navigationController?.isModalInPresentation = true
        navigationController?.navigationBar.tintColor = AppTheme.Palette.accent

        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            scrollView.contentLayoutGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])

        scrollView.addSubview(content)
        let equalWidth = content.widthAnchor.constraint(
            equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -2 * AppTheme.Layout.screenHorizontal
        )
        equalWidth.priority = .defaultHigh
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: AppTheme.Spacing.large),
            content.centerXAnchor.constraint(equalTo: scrollView.frameLayoutGuide.centerXAnchor),
            content.leadingAnchor.constraint(greaterThanOrEqualTo: scrollView.contentLayoutGuide.leadingAnchor, constant: AppTheme.Layout.screenHorizontal),
            content.trailingAnchor.constraint(lessThanOrEqualTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -AppTheme.Layout.screenHorizontal),
            content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -AppTheme.Spacing.large),
            content.widthAnchor.constraint(lessThanOrEqualToConstant: AppTheme.Layout.readableMaxWidth),
            equalWidth
        ])

        content.addArrangedSubview(heading)
        content.setCustomSpacing(AppTheme.Spacing.small, after: heading)
        content.addArrangedSubview(introduction)
        introduction.text = viewModel.introduction

        content.addArrangedSubview(providerGroup)
        for button in [googleButton, appleButton] {
            providerGroup.addArrangedSubview(button)
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: AppTheme.Layout.controlHeight).isActive = true
        }
        googleButton.addTarget(self, action: #selector(requestGoogleSignIn), for: .touchUpInside)
        appleButton.addTarget(self, action: #selector(requestAppleSignIn), for: .touchUpInside)

        providerGroup.addArrangedSubview(statusRow)
        statusRow.addArrangedSubview(spinner)
        spinner.setContentHuggingPriority(.required, for: .horizontal)
        spinner.setContentCompressionResistancePriority(.required, for: .horizontal)
        statusRow.addArrangedSubview(statusLabel)
        providerGroup.addArrangedSubview(cancelButton)
        cancelButtonMinHeightConstraint = cancelButton.heightAnchor.constraint(
            greaterThanOrEqualToConstant: AppTheme.Layout.compactControlHeight
        )
        cancelButton.addTarget(self, action: #selector(requestCancellation), for: .touchUpInside)
        providerGroup.addArrangedSubview(cleanupRetryButton)
        cleanupRetryButtonMinHeightConstraint = cleanupRetryButton.heightAnchor.constraint(
            greaterThanOrEqualToConstant: AppTheme.Layout.compactControlHeight
        )
        cleanupRetryButton.addTarget(self, action: #selector(requestCleanupRetry), for: .touchUpInside)
    }

    private func updateViews() {
        let signingIn = viewModel.state == .signingIn
        let cleaning = viewModel.state == .cancelling
        for button in [googleButton, appleButton] {
            button.isEnabled = viewModel.canSignIn
            button.alpha = viewModel.canSignIn ? 1 : 0.5
        }
        statusLabel.text = viewModel.statusMessage
        statusRow.isHidden = viewModel.statusMessage == nil
        statusLabel.textColor = [.failure, .cleanupFailed, .emailInUse].contains(viewModel.state)
            ? AccountPresentationColors.errorText() : AccountPresentationColors.secondaryText()
        spinner.isHidden = !(signingIn || cleaning)
        if signingIn || cleaning { spinner.startAnimating() } else { spinner.stopAnimating() }
        cancelButtonMinHeightConstraint?.isActive = false
        cancelButton.isHidden = !signingIn
        cancelButtonMinHeightConstraint?.isActive = signingIn
        cleanupRetryButtonMinHeightConstraint?.isActive = false
        let showCleanupRetry = viewModel.state == .cleanupFailed
        cleanupRetryButton.isHidden = !showCleanupRetry
        cleanupRetryButtonMinHeightConstraint?.isActive = showCleanupRetry
    }

    /// Brand colors follow the surface behind the buttons, not the system appearance: the design
    /// system keeps a light surface in dark mode. Light surface: white Google, black Apple.
    private func updateProviderStyle() {
        let resolvedSurface = AppTheme.Palette.surface.resolvedColor(with: traitCollection)
        let dark = Self.isDarkColor(resolvedSurface)
        let google = (foreground: UIColor(white: dark ? 0.89 : 0.12, alpha: 1),
                      background: UIColor(white: dark ? 0.075 : 1, alpha: 1))
        let apple = (foreground: dark ? UIColor.black : .white, background: dark ? UIColor.white : .black)
        googleButton.configuration?.baseForegroundColor = google.foreground
        googleButton.configuration?.baseBackgroundColor = google.background
        googleButton.layer.borderWidth = 1
        googleButton.layer.cornerRadius = AppTheme.Radius.control
        googleButton.layer.cornerCurve = .continuous
        googleButton.layer.borderColor = UIColor(white: dark ? 0.56 : 0.46, alpha: 1).cgColor
        appleButton.configuration?.baseForegroundColor = apple.foreground
        appleButton.configuration?.baseBackgroundColor = apple.background
    }

    private static func isDarkColor(_ color: UIColor) -> Bool {
        var white: CGFloat = 1
        if color.getWhite(&white, alpha: nil) {
            return white < 0.5
        }
        var r: CGFloat = 1
        var g: CGFloat = 1
        var b: CGFloat = 1
        if color.getRed(&r, green: &g, blue: &b, alpha: nil) {
            return (0.2126 * r + 0.7152 * g + 0.0722 * b) < 0.5
        }
        return false
    }

    private static func providerButton(title: String, image: UIImage?) -> UIButton {
        let button = UIButton(type: .system)
        var configuration = UIButton.Configuration.filled()
        configuration.title = title
        // The Google "G" keeps its colors; the Apple symbol takes the title color.
        configuration.image = image?.withRenderingMode(image?.isSymbolImage == true ? .alwaysTemplate : .alwaysOriginal)
        configuration.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 18, weight: .medium)
        configuration.imagePadding = AppTheme.Spacing.small
        configuration.background.cornerRadius = AppTheme.Radius.control
        configuration.cornerStyle = .fixed
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: AppTheme.Spacing.medium,
            leading: AppTheme.Layout.cardPadding,
            bottom: AppTheme.Spacing.medium,
            trailing: AppTheme.Layout.cardPadding
        )
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { [weak button] attributes in
            var attributes = attributes
            attributes.font = AppTheme.Typography.font(.buttonLabel, compatibleWith: button?.traitCollection)
            return attributes
        }
        button.configuration = configuration
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.titleLabel?.numberOfLines = 0
        button.registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (button: UIButton, _) in
            button.setNeedsUpdateConfiguration()
            button.invalidateIntrinsicContentSize()
        }
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }

    private static func inlineActionButton(title: String) -> UIButton {
        let button = UIButton(type: .system)
        var configuration = UIButton.Configuration.plain()
        configuration.title = title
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
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }

    @objc private func requestAppleSignIn() {
        guard viewModel.requestSignIn() else { return }
        onAppleSignIn()
    }

    @objc private func requestGoogleSignIn() {
        guard viewModel.requestSignIn() else { return }
        onGoogleSignIn(self)
    }

    @objc private func requestCancellation() {
        guard viewModel.requestCancellation() else { return }
        onCancelSignIn()
    }

    @objc private func requestCleanupRetry() {
        onRetryCleanup()
    }

    @objc private func requestClose() {
        onClose()
    }
}
