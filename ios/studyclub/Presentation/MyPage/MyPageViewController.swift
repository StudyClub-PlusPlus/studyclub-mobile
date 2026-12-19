import Combine
import SafariServices
import UIKit

/// Keeps the profile card and shares SC52's account presentation and cleanup implementation.
@MainActor
final class MyPageViewController: SettingViewController, SFSafariViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
    private var actionButtonMinHeightConstraint: NSLayoutConstraint?
    private var stackViewBottomConstraint: NSLayoutConstraint?
    private var discordCardTopConstraint: NSLayoutConstraint?
    private var discordCardBottomConstraint: NSLayoutConstraint?
    private var discordLinkButtonMinHeightConstraint: NSLayoutConstraint?
    private var discordRefreshButtonMinHeightConstraint: NSLayoutConstraint?
    private var discordUnlinkButtonMinHeightConstraint: NSLayoutConstraint?
    private var myPageSubscriptions = Set<AnyCancellable>()
    private var activeSafariSessionToken: UUID?

    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()
    private let stackView: UIStackView = {
        let view = UIStackView()
        view.axis = .vertical
        view.spacing = AppTheme.Spacing.regular
        view.isLayoutMarginsRelativeArrangement = true
        view.directionalLayoutMargins = .init(
            top: AppTheme.Spacing.large,
            leading: AppTheme.Spacing.large,
            bottom: AppTheme.Spacing.large,
            trailing: AppTheme.Spacing.large
        )
        view.backgroundColor = AppTheme.Palette.surface
        view.layer.cornerRadius = AppTheme.Radius.card
        view.layer.cornerCurve = .continuous
        view.clipsToBounds = true
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()
    private let avatarView: UIImageView = {
        let view = UIImageView(image: UIImage(systemName: "person.crop.circle.fill"))
        view.contentMode = .scaleAspectFit
        view.tintColor = AppTheme.Palette.accent
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()
    private let headingLabel: UILabel = {
        let view = UILabel()
        AppTheme.Typography.apply(.pageHeading, to: view, color: AppTheme.Palette.primaryText)
        return view
    }()
    private let bodyLabel: UILabel = {
        let view = UILabel()
        AppTheme.Typography.apply(.body, to: view, color: AccountPresentationColors.secondaryText())
        return view
    }()
    private let activity: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .medium)
        view.hidesWhenStopped = true
        view.color = AppTheme.Palette.accent
        return view
    }()
    private let actionButton: UIButton = {
        let view = UIButton(type: .system)
        var configuration = UIButton.Configuration.filled()
        let primary = AccountPresentationColors.primaryButton()
        configuration.baseBackgroundColor = primary.background
        configuration.baseForegroundColor = primary.foreground
        configuration.cornerStyle = .fixed
        configuration.background.cornerRadius = AppTheme.Radius.button
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: AppTheme.Spacing.medium,
            leading: AppTheme.Layout.screenHorizontal,
            bottom: AppTheme.Spacing.medium,
            trailing: AppTheme.Layout.screenHorizontal
        )
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { [weak view] incoming in
            var outgoing = incoming
            outgoing.font = AppTheme.Typography.font(.buttonLabel, compatibleWith: view?.traitCollection)
            return outgoing
        }
        view.configuration = configuration
        view.tintColor = AppTheme.Palette.accent
        view.titleLabel?.adjustsFontForContentSizeCategory = true
        view.titleLabel?.numberOfLines = 0
        view.registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (button: UIButton, _) in
            button.setNeedsUpdateConfiguration()
            button.invalidateIntrinsicContentSize()
        }
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()
    private let discordCardStack: UIStackView = {
        let view = UIStackView()
        view.axis = .vertical
        view.spacing = AppTheme.Spacing.medium
        view.isLayoutMarginsRelativeArrangement = true
        view.directionalLayoutMargins = .init(
            top: AppTheme.Spacing.large,
            leading: AppTheme.Spacing.large,
            bottom: AppTheme.Spacing.large,
            trailing: AppTheme.Spacing.large
        )
        view.backgroundColor = AppTheme.Palette.surface
        view.layer.cornerRadius = AppTheme.Radius.card
        view.layer.cornerCurve = .continuous
        view.clipsToBounds = true
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()
    private let discordTitleLabel: UILabel = {
        let view = UILabel()
        view.text = "Discord"
        AppTheme.Typography.apply(.sectionTitle, to: view, color: AppTheme.Palette.primaryText)
        return view
    }()
    private let discordStatusLabel: UILabel = {
        let view = UILabel()
        AppTheme.Typography.apply(.body, to: view, color: AccountPresentationColors.secondaryText())
        return view
    }()
    private let discordGuidanceLabel: UILabel = {
        let view = UILabel()
        AppTheme.Typography.apply(.helper, to: view, color: AccountPresentationColors.secondaryText())
        return view
    }()
    private let discordBusyRow: UIStackView = {
        let view = UIStackView()
        view.axis = .horizontal
        view.alignment = .center
        view.spacing = AppTheme.Spacing.small
        return view
    }()
    private let discordActivity: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .medium)
        view.hidesWhenStopped = true
        view.color = AppTheme.Palette.accent
        return view
    }()
    private let discordBusyLabel: UILabel = {
        let view = UILabel()
        AppTheme.Typography.apply(.bodySmall, to: view, color: AccountPresentationColors.secondaryText())
        return view
    }()
    private let discordErrorLabel: UILabel = {
        let view = UILabel()
        AppTheme.Typography.apply(.bodySmall, to: view, color: AccountPresentationColors.errorText())
        return view
    }()
    private let discordLinkButton: UIButton = {
        let primary = AccountPresentationColors.primaryButton()
        return MyPageViewController.makeCardButton(
            title: "웹에서 연결하기",
            foreground: primary.foreground,
            background: primary.background,
            tint: primary.background
        )
    }()
    private let discordRefreshButton: UIButton = {
        let foreground: UIColor = AppTheme.isStudyDesignSystemEnabled
            ? AppTheme.Palette.accentDark
            : AppTheme.Palette.accent
        return MyPageViewController.makeCardButton(
            title: "상태 새로고침",
            foreground: foreground,
            background: AppTheme.Palette.surface,
            tint: foreground
        )
    }()
    private let discordUnlinkButton: UIButton = {
        let foreground = AccountPresentationColors.errorText()
        return MyPageViewController.makeCardButton(
            title: "연결 해제",
            foreground: foreground,
            background: AppTheme.Palette.surface,
            tint: foreground
        )
    }()

    private static func makeCardButton(
        title: String,
        foreground: UIColor,
        background: UIColor,
        tint: UIColor
    ) -> UIButton {
        let view = UIButton(type: .system)
        var configuration = UIButton.Configuration.filled()
        configuration.title = title
        configuration.baseBackgroundColor = background
        configuration.baseForegroundColor = foreground
        configuration.cornerStyle = .fixed
        configuration.background.cornerRadius = AppTheme.Radius.button
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: AppTheme.Spacing.medium,
            leading: AppTheme.Layout.screenHorizontal,
            bottom: AppTheme.Spacing.medium,
            trailing: AppTheme.Layout.screenHorizontal
        )
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { [weak view] incoming in
            var outgoing = incoming
            outgoing.font = AppTheme.Typography.font(.buttonLabel, compatibleWith: view?.traitCollection)
            return outgoing
        }
        view.configuration = configuration
        view.tintColor = tint
        view.titleLabel?.adjustsFontForContentSizeCategory = true
        view.titleLabel?.numberOfLines = 0
        view.registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (button: UIButton, _) in
            button.setNeedsUpdateConfiguration()
            button.invalidateIntrinsicContentSize()
        }
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        viewModel.discordLinkStatePublisher
            .sink { [weak self] _ in self?.updateDiscordViews() }
            .store(in: &myPageSubscriptions)
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitDisplayScale.self, UITraitPreferredContentSizeCategory.self]) { (self: MyPageViewController, _) in
            self.updateCardBorder()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateCardBorder()
    }

    private func updateCardBorder() {
        let borderWidth = 1 / max(traitCollection.displayScale, 1)
        let cardBorderColor = AppTheme.Palette.border
            .resolvedColor(with: traitCollection)
            .withAlphaComponent(AppTheme.isStudyDesignSystemEnabled ? 1 : 0.35)
            .cgColor
        for card in [stackView, discordCardStack] {
            card.layer.borderWidth = borderWidth
            card.layer.borderColor = cardBorderColor
        }
        discordRefreshButton.layer.borderWidth = borderWidth
        discordRefreshButton.layer.cornerRadius = AppTheme.Radius.button
        discordRefreshButton.layer.cornerCurve = .continuous
        discordRefreshButton.layer.borderColor = AppTheme.Palette.secondaryButtonBorder
            .resolvedColor(with: traitCollection)
            .cgColor
        discordUnlinkButton.layer.borderWidth = borderWidth
        discordUnlinkButton.layer.cornerRadius = AppTheme.Radius.button
        discordUnlinkButton.layer.cornerCurve = .continuous
        discordUnlinkButton.layer.borderColor = AccountPresentationColors.errorText()
            .resolvedColor(with: traitCollection)
            .withAlphaComponent(0.45)
            .cgColor
    }

    override func configureView() {
        title = "마이페이지"
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = AppTheme.Palette.canvas
        view.tintColor = AppTheme.Palette.accent
        view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])
        scrollView.addSubview(stackView)
        scrollView.addSubview(discordCardStack)
        let preferredWidth = stackView.widthAnchor.constraint(
            equalTo: scrollView.frameLayoutGuide.widthAnchor,
            constant: -2 * AppTheme.Layout.screenHorizontal
        )
        preferredWidth.priority = .init(999)
        let discordPreferredWidth = discordCardStack.widthAnchor.constraint(
            equalTo: scrollView.frameLayoutGuide.widthAnchor,
            constant: -2 * AppTheme.Layout.screenHorizontal
        )
        discordPreferredWidth.priority = .init(999)
        let stackBottom = stackView.bottomAnchor.constraint(
            equalTo: scrollView.contentLayoutGuide.bottomAnchor,
            constant: -AppTheme.Spacing.regular
        )
        stackViewBottomConstraint = stackBottom
        discordCardTopConstraint = discordCardStack.topAnchor.constraint(
            equalTo: stackView.bottomAnchor,
            constant: AppTheme.Layout.sectionGap
        )
        discordCardBottomConstraint = discordCardStack.bottomAnchor.constraint(
            equalTo: scrollView.contentLayoutGuide.bottomAnchor,
            constant: -AppTheme.Spacing.regular
        )
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: AppTheme.Spacing.regular),
            stackBottom,
            stackView.leadingAnchor.constraint(greaterThanOrEqualTo: scrollView.contentLayoutGuide.leadingAnchor, constant: AppTheme.Layout.screenHorizontal),
            stackView.trailingAnchor.constraint(lessThanOrEqualTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -AppTheme.Layout.screenHorizontal),
            scrollView.contentLayoutGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            stackView.centerXAnchor.constraint(equalTo: scrollView.frameLayoutGuide.centerXAnchor),
            stackView.widthAnchor.constraint(lessThanOrEqualToConstant: AppTheme.Layout.readableMaxWidth),
            preferredWidth,
            discordCardStack.leadingAnchor.constraint(greaterThanOrEqualTo: scrollView.contentLayoutGuide.leadingAnchor, constant: AppTheme.Layout.screenHorizontal),
            discordCardStack.trailingAnchor.constraint(lessThanOrEqualTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -AppTheme.Layout.screenHorizontal),
            discordCardStack.centerXAnchor.constraint(equalTo: scrollView.frameLayoutGuide.centerXAnchor),
            discordCardStack.widthAnchor.constraint(lessThanOrEqualToConstant: AppTheme.Layout.readableMaxWidth),
            discordPreferredWidth
        ])
        stackView.addArrangedSubview(avatarView)
        avatarView.heightAnchor.constraint(equalToConstant: 56).isActive = true
        stackView.addArrangedSubview(headingLabel)
        stackView.addArrangedSubview(bodyLabel)
        stackView.addArrangedSubview(activity)
        stackView.addArrangedSubview(actionButton)
        actionButtonMinHeightConstraint = actionButton.heightAnchor.constraint(
            greaterThanOrEqualToConstant: AppTheme.Layout.controlHeight
        )
        actionButton.addTarget(self, action: #selector(performAction), for: .touchUpInside)

        discordCardStack.addArrangedSubview(discordTitleLabel)
        discordCardStack.setCustomSpacing(AppTheme.Spacing.xSmall, after: discordTitleLabel)
        discordCardStack.addArrangedSubview(discordStatusLabel)
        discordCardStack.setCustomSpacing(AppTheme.Spacing.xSmall, after: discordStatusLabel)
        discordCardStack.addArrangedSubview(discordGuidanceLabel)
        discordBusyRow.addArrangedSubview(discordActivity)
        discordActivity.setContentHuggingPriority(.required, for: .horizontal)
        discordActivity.setContentCompressionResistancePriority(.required, for: .horizontal)
        discordBusyRow.addArrangedSubview(discordBusyLabel)
        discordCardStack.addArrangedSubview(discordBusyRow)
        discordCardStack.addArrangedSubview(discordErrorLabel)
        discordCardStack.addArrangedSubview(discordLinkButton)
        discordCardStack.addArrangedSubview(discordUnlinkButton)
        discordCardStack.addArrangedSubview(discordRefreshButton)
        discordLinkButtonMinHeightConstraint = discordLinkButton.heightAnchor.constraint(
            greaterThanOrEqualToConstant: AppTheme.Layout.controlHeight
        )
        discordRefreshButtonMinHeightConstraint = discordRefreshButton.heightAnchor.constraint(
            greaterThanOrEqualToConstant: AppTheme.Layout.compactControlHeight
        )
        discordUnlinkButtonMinHeightConstraint = discordUnlinkButton.heightAnchor.constraint(
            greaterThanOrEqualToConstant: AppTheme.Layout.compactControlHeight
        )
        discordLinkButton.addTarget(self, action: #selector(openDiscordLinkWeb), for: .touchUpInside)
        discordRefreshButton.addTarget(self, action: #selector(refreshDiscordStatus), for: .touchUpInside)
        discordUnlinkButton.addTarget(self, action: #selector(confirmUnlinkDiscord), for: .touchUpInside)
        discordCardStack.isHidden = true
    }

    override func updateViews() {
        activity.stopAnimating()
        actionButtonMinHeightConstraint?.isActive = false
        var actionConfig = actionButton.configuration ?? .filled()
        let primary = AccountPresentationColors.primaryButton()
        actionConfig.baseBackgroundColor = primary.background
        actionConfig.baseForegroundColor = primary.foreground
        var showAction = true
        actionButton.tintColor = primary.background
        switch viewModel.state {
        case .hidden:
            headingLabel.text = "계정 기능을 준비하고 있어요"
            bodyLabel.text = "아직 로그인 기능이 제공되지 않아요."
            showAction = false
        case .guest:
            headingLabel.text = "로그인이 필요해요"
            bodyLabel.text = "로그인하고 내 계정 정보를 확인하세요."
            actionConfig.title = "로그인"
        case .checking:
            headingLabel.text = "로그인 상태를 확인하고 있어요…"
            bodyLabel.text = "잠시만 기다려 주세요."
            activity.startAnimating()
            showAction = false
        case .connectionFailure:
            headingLabel.text = "로그인 상태를 확인하지 못했어요."
            bodyLabel.text = "연결을 확인하고 다시 시도해 주세요."
            actionConfig.title = "다시 확인"
        case let .member(nickname):
            headingLabel.text = nickname
            bodyLabel.text = "로그인됨"
            actionConfig.title = "로그아웃"
            let destructive = AccountPresentationColors.destructiveButton()
            actionConfig.baseBackgroundColor = destructive.background
            actionConfig.baseForegroundColor = destructive.foreground
            actionButton.tintColor = destructive.background
        case let .logoutFailure(nickname):
            headingLabel.text = nickname
            bodyLabel.text = "로그아웃하지 못했어요. 다시 시도해 주세요."
            actionConfig.title = "로그아웃 다시 시도"
            let destructive = AccountPresentationColors.destructiveButton()
            actionConfig.baseBackgroundColor = destructive.background
            actionConfig.baseForegroundColor = destructive.foreground
            actionButton.tintColor = destructive.background
        }
        actionButton.configuration = actionConfig
        actionButton.isHidden = !showAction
        actionButtonMinHeightConstraint?.isActive = showAction
        updateDiscordViews()
    }

    private func updateDiscordViews() {
        discordLinkButtonMinHeightConstraint?.isActive = false
        discordRefreshButtonMinHeightConstraint?.isActive = false
        discordUnlinkButtonMinHeightConstraint?.isActive = false
        discordActivity.stopAnimating()

        switch viewModel.discordLinkState {
        case .hidden:
            discordCardTopConstraint?.isActive = false
            discordCardBottomConstraint?.isActive = false
            discordCardStack.isHidden = true
            stackViewBottomConstraint?.isActive = true
            discordGuidanceLabel.isHidden = true
            discordLinkButton.isHidden = true
            discordRefreshButton.isHidden = true
            discordUnlinkButton.isHidden = true
            discordBusyRow.isHidden = true
            discordErrorLabel.isHidden = true
        case let .unlinked(guidance, isBusy, errorMessage):
            stackViewBottomConstraint?.isActive = false
            discordCardStack.isHidden = false
            discordCardTopConstraint?.isActive = true
            discordCardBottomConstraint?.isActive = true
            discordStatusLabel.text = "연결되지 않음"
            discordGuidanceLabel.text = guidance
            discordGuidanceLabel.isHidden = false
            discordBusyRow.isHidden = !isBusy
            discordBusyLabel.text = isBusy ? (viewModel.discordBusyMessage ?? "Discord 연결 상태를 확인하고 있어요…") : nil
            if isBusy { discordActivity.startAnimating() }
            discordErrorLabel.text = errorMessage
            discordErrorLabel.isHidden = errorMessage == nil
            discordLinkButton.isHidden = false
            discordRefreshButton.isHidden = false
            discordUnlinkButton.isHidden = true
            discordLinkButtonMinHeightConstraint?.isActive = true
            discordRefreshButtonMinHeightConstraint?.isActive = true
            discordLinkButton.isEnabled = !isBusy
            discordLinkButton.alpha = isBusy ? 0.5 : 1
            discordRefreshButton.isEnabled = !isBusy
            discordRefreshButton.alpha = isBusy ? 0.5 : 1
        case let .linked(displayName, isBusy, errorMessage):
            stackViewBottomConstraint?.isActive = false
            discordCardStack.isHidden = false
            discordCardTopConstraint?.isActive = true
            discordCardBottomConstraint?.isActive = true
            discordStatusLabel.text = displayName
            discordGuidanceLabel.text = nil
            discordGuidanceLabel.isHidden = true
            discordBusyRow.isHidden = !isBusy
            discordBusyLabel.text = isBusy ? (viewModel.discordBusyMessage ?? "Discord 상태를 확인하고 있어요…") : nil
            if isBusy { discordActivity.startAnimating() }
            discordErrorLabel.text = errorMessage
            discordErrorLabel.isHidden = errorMessage == nil
            discordLinkButton.isHidden = true
            discordUnlinkButton.isHidden = false
            discordRefreshButton.isHidden = false
            discordUnlinkButtonMinHeightConstraint?.isActive = true
            discordRefreshButtonMinHeightConstraint?.isActive = true
            discordUnlinkButton.isEnabled = !isBusy
            discordUnlinkButton.alpha = isBusy ? 0.5 : 1
            discordRefreshButton.isEnabled = !isBusy
            discordRefreshButton.alpha = isBusy ? 0.5 : 1
        }
    }

    @objc private func performAction() {
        switch viewModel.state {
        case .guest: requestAccountAction(.login)
        case .connectionFailure: requestAccountAction(.recheck)
        case .member, .logoutFailure: confirmLogout()
        case .hidden, .checking: break
        }
    }

    @objc private func openDiscordLinkWeb() {
        refreshFeatureVisibility()
        guard viewModel.canOpenDiscordLinkWeb,
              let sessionToken = viewModel.currentMemberSessionToken,
              presentedViewController == nil else { return }
        activeSafariSessionToken = sessionToken
        let safari = SFSafariViewController(url: AuthDocuments.discordLinkWebURL)
        safari.delegate = self
        safari.presentationController?.delegate = self
        present(safari, animated: true)
    }

    @objc private func refreshDiscordStatus() {
        refreshFeatureVisibility()
        viewModel.refreshAccount()
    }

    @objc private func confirmUnlinkDiscord() {
        refreshFeatureVisibility()
        guard viewModel.allowsDiscordUnlink, presentedViewController == nil else { return }
        let alert = UIAlertController(
            title: "Discord 연결을 해제할까요?",
            message: "해제 후에는 마이페이지에서 다시 연결할 수 있어요.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "취소", style: .cancel))
        alert.addAction(UIAlertAction(title: "연결 해제", style: .destructive) { [weak self] _ in
            self?.viewModel.unlinkDiscord()
        })
        present(alert, animated: true)
    }

    func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
        refreshAfterSafariDismissIfSameSession()
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        if presentationController.presentedViewController is SFSafariViewController {
            refreshAfterSafariDismissIfSameSession()
        }
    }

    private func refreshAfterSafariDismissIfSameSession() {
        guard let token = activeSafariSessionToken else { return }
        activeSafariSessionToken = nil
        viewModel.refreshAccount(expectedSessionToken: token)
    }
}
