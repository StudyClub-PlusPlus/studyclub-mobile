import Combine
import UIKit

@MainActor
final class DetailViewController: UIViewController {
    private let viewModel: DetailViewModel
    private let isDesignSystemEnabled: Bool
    private let palette: AppTheme.Palette.Scheme
    private var cancellables = Set<AnyCancellable>()
    private var descriptionSourceText = ""
    private var curriculumSourceText = ""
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
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (self: DetailViewController, _) in
            self.updateProseViews()
        }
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
