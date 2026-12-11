import UIKit

/// Keeps the profile card and shares SC52's account presentation and cleanup implementation.
@MainActor
final class MyPageViewController: SettingViewController {
    private var actionButtonMinHeightConstraint: NSLayoutConstraint?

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

    override func viewDidLoad() {
        super.viewDidLoad()
        registerForTraitChanges([UITraitUserInterfaceStyle.self, UITraitDisplayScale.self]) { (self: MyPageViewController, _) in
            self.updateCardBorder()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateCardBorder()
    }

    private func updateCardBorder() {
        stackView.layer.borderWidth = 1 / max(traitCollection.displayScale, 1)
        stackView.layer.borderColor = AppTheme.Palette.border
            .resolvedColor(with: traitCollection)
            .withAlphaComponent(AppTheme.isStudyDesignSystemEnabled ? 1 : 0.35)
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
        let preferredWidth = stackView.widthAnchor.constraint(
            equalTo: scrollView.frameLayoutGuide.widthAnchor,
            constant: -2 * AppTheme.Layout.screenHorizontal
        )
        preferredWidth.priority = .init(999)
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: AppTheme.Spacing.regular),
            stackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -AppTheme.Spacing.regular),
            stackView.leadingAnchor.constraint(greaterThanOrEqualTo: scrollView.contentLayoutGuide.leadingAnchor, constant: AppTheme.Layout.screenHorizontal),
            stackView.trailingAnchor.constraint(lessThanOrEqualTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -AppTheme.Layout.screenHorizontal),
            scrollView.contentLayoutGuide.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            stackView.centerXAnchor.constraint(equalTo: scrollView.frameLayoutGuide.centerXAnchor),
            stackView.widthAnchor.constraint(lessThanOrEqualToConstant: AppTheme.Layout.readableMaxWidth),
            preferredWidth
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
    }

    @objc private func performAction() {
        switch viewModel.state {
        case .guest: requestAccountAction(.login)
        case .connectionFailure: requestAccountAction(.recheck)
        case .member, .logoutFailure: confirmLogout()
        case .hidden, .checking: break
        }
    }
}
