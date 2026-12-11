import UIKit

final class StudyListFooterView: UICollectionReusableView {
    private let spinner: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .medium)
        view.hidesWhenStopped = true
        return view
    }()
    private let messageLabel: UILabel = {
        let view = UILabel()
        AppTheme.Typography.apply(.helper, to: view, color: AppTheme.Palette.secondaryText)
        view.textAlignment = .center
        return view
    }()
    private let retryButtonMinHeightConstraint: NSLayoutConstraint
    let retryButton: UIButton = {
        let view = UIButton(type: .system)
        var configuration = UIButton.Configuration.plain()
        configuration.title = "다시 시도"
        configuration.baseForegroundColor = AppTheme.Palette.accent
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: AppTheme.Spacing.small,
            leading: AppTheme.Layout.screenHorizontal,
            bottom: AppTheme.Spacing.small,
            trailing: AppTheme.Layout.screenHorizontal
        )
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { [weak view] incoming in
            var outgoing = incoming
            outgoing.font = AppTheme.Typography.font(.bodySmall, compatibleWith: view?.traitCollection)
            return outgoing
        }
        view.configuration = configuration
        view.titleLabel?.adjustsFontForContentSizeCategory = true
        view.registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (button: UIButton, _) in
            button.setNeedsUpdateConfiguration()
            button.invalidateIntrinsicContentSize()
        }
        return view
    }()
    private let stack: UIStackView = {
        let view = UIStackView()
        view.axis = .vertical
        view.alignment = .center
        view.spacing = AppTheme.Spacing.xSmall
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    override init(frame: CGRect) {
        retryButtonMinHeightConstraint = retryButton.heightAnchor.constraint(
            greaterThanOrEqualToConstant: AppTheme.Layout.compactControlHeight
        )
        super.init(frame: frame)
        addSubview(stack)
        stack.addArrangedSubview(spinner)
        stack.addArrangedSubview(messageLabel)
        stack.addArrangedSubview(retryButton)
        let centerYConstraint = stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        centerYConstraint.priority = .defaultHigh
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            centerYConstraint,
            stack.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: AppTheme.Spacing.small),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -AppTheme.Spacing.small),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: AppTheme.Layout.screenHorizontal),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -AppTheme.Layout.screenHorizontal)
        ])
        updateViews(.idle)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func updateViews(_ state: MainViewModel.PageState) {
        spinner.stopAnimating()
        messageLabel.isHidden = true
        retryButtonMinHeightConstraint.isActive = false
        retryButton.isHidden = true
        switch state {
        case .idle: break
        case .loading:
            spinner.startAnimating()
        case .failure:
            messageLabel.text = "다음 스터디를 불러오지 못했어요."
            messageLabel.isHidden = false
            retryButton.isHidden = false
            retryButtonMinHeightConstraint.isActive = true
        case .stalled:
            messageLabel.text = "목록이 변경됐어요. 당겨서 새로고침해 주세요."
            messageLabel.isHidden = false
        }
    }
}
