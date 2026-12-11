import UIKit
import XCTest
@testable import studyclub

@MainActor
final class FeedCardsDensityTests: XCTestCase {
    func testStudyCardCellUsesAppThemeTypographyAndDynamicTypeHierarchy() throws {
        let cell = StudyCardCell(frame: CGRect(x: 0, y: 0, width: 361, height: 200))
        cell.traitOverrides.preferredContentSizeCategory = .large
        cell.updateTraitsIfNeeded()

        let item = StudyCardCellViewModel(
            id: "study-1",
            category: "백엔드",
            title: "Swift 동시성과 구조적 동시성 깊이 파기",
            summary: "Task, TaskGroup, Actor 격리 규칙을 실전 예제와 함께 차근차근 정리합니다.",
            memberText: "참여 4/8명",
            statusText: "모집 중"
        )
        cell.updateViews(with: item)
        cell.contentView.layoutIfNeeded()

        let labels = allSubviews(of: UILabel.self, in: cell.contentView)
        let titleLabel = try XCTUnwrap(labels.first { $0.text == item.title })
        let summaryLabel = try XCTUnwrap(labels.first { $0.text == item.summary })
        let memberLabel = try XCTUnwrap(labels.first { $0.text == item.memberText })

        XCTAssertTrue(titleLabel.adjustsFontForContentSizeCategory)
        XCTAssertTrue(summaryLabel.adjustsFontForContentSizeCategory)
        XCTAssertTrue(memberLabel.adjustsFontForContentSizeCategory)

        XCTAssertEqual(
            titleLabel.font.pointSize,
            AppTheme.Typography.font(.cardTitle, compatibleWith: cell.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            summaryLabel.font.pointSize,
            AppTheme.Typography.font(.bodySmall, compatibleWith: cell.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            memberLabel.font.pointSize,
            AppTheme.Typography.font(.caption, compatibleWith: cell.traitCollection).pointSize,
            accuracy: 0.1
        )

        if AppTheme.isStudyDesignSystemEnabled {
            let metaLabel = try XCTUnwrap(labels.first { $0.text == "백엔드 · 모집 중" })
            XCTAssertTrue(metaLabel.adjustsFontForContentSizeCategory)
            XCTAssertEqual(
                metaLabel.font.pointSize,
                AppTheme.Typography.font(.meta, compatibleWith: cell.traitCollection).pointSize,
                accuracy: 0.1
            )
            XCTAssertGreaterThan(titleLabel.font.pointSize, summaryLabel.font.pointSize)
            XCTAssertGreaterThan(summaryLabel.font.pointSize, metaLabel.font.pointSize)
            XCTAssertEqual(titleLabel.textColor, AppTheme.Palette.primaryText)
            XCTAssertEqual(summaryLabel.textColor, AppTheme.Palette.secondaryText)
            XCTAssertEqual(metaLabel.textColor, AppTheme.Palette.secondaryText)
            XCTAssertEqual(memberLabel.textColor, AppTheme.Palette.secondaryText)
        }
    }

    func testStudyCardCellExpandsAtAccessibilityExtraLargeAndLabelsStayWithinCardBounds() throws {
        let width: CGFloat = 361
        let window = makeHostWindow(width: width, height: 800)
        let cell = StudyCardCell(frame: CGRect(x: 0, y: 0, width: width, height: 200))
        cell.translatesAutoresizingMaskIntoConstraints = false
        window.addSubview(cell)
        NSLayoutConstraint.activate([
            cell.topAnchor.constraint(equalTo: window.topAnchor),
            cell.leadingAnchor.constraint(equalTo: window.leadingAnchor),
            cell.widthAnchor.constraint(equalToConstant: width)
        ])

        let item = StudyCardCellViewModel(
            id: "study-axl",
            category: "소프트웨어",
            title: "대규모 트래픽 처리를 위한 백엔드 아키텍처와 캐시 전략 스터디",
            summary: "실제 장애 사례를 바탕으로 병목 지점을 분석하고 개선 방안을 함께 설계합니다.",
            memberText: "참여 5/10명",
            statusText: "모집 중 · 마감 임박"
        )
        cell.updateViews(with: item)

        cell.traitOverrides.preferredContentSizeCategory = .large
        cell.updateTraitsIfNeeded()
        window.layoutIfNeeded()
        let standardSize = cell.contentView.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )

        cell.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        cell.updateTraitsIfNeeded()
        cell.setNeedsLayout()
        window.layoutIfNeeded()
        let axlSize = cell.contentView.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )

        XCTAssertGreaterThan(axlSize.height, standardSize.height)

        cell.frame.size = axlSize
        cell.layoutIfNeeded()

        let labels = allSubviews(of: UILabel.self, in: cell.contentView).filter { !$0.isHidden }
        XCTAssertFalse(labels.isEmpty)
        for label in labels {
            let rectInCell = label.convert(label.bounds, to: cell.contentView)
            XCTAssertGreaterThan(rectInCell.width, 0)
            XCTAssertGreaterThan(rectInCell.height, 0)
            XCTAssertGreaterThanOrEqual(rectInCell.minX, AppTheme.Layout.cardPadding - 1)
            XCTAssertGreaterThanOrEqual(rectInCell.minY, AppTheme.Layout.cardPadding - 1)
            XCTAssertLessThanOrEqual(rectInCell.maxX, cell.contentView.bounds.width - AppTheme.Layout.cardPadding + 1)
            XCTAssertLessThanOrEqual(rectInCell.maxY, cell.contentView.bounds.height - AppTheme.Layout.cardPadding + 1)
        }
    }

    func testContentStateViewUsesAppThemeTypographyAndExpandsAtAccessibilityExtraLarge() throws {
        let width: CGFloat = 393
        let window = makeHostWindow(width: width, height: 852)
        let stateView = ContentStateView(frame: window.bounds)
        stateView.translatesAutoresizingMaskIntoConstraints = false
        window.addSubview(stateView)
        NSLayoutConstraint.activate([
            stateView.topAnchor.constraint(equalTo: window.topAnchor),
            stateView.leadingAnchor.constraint(equalTo: window.leadingAnchor),
            stateView.trailingAnchor.constraint(equalTo: window.trailingAnchor),
            stateView.bottomAnchor.constraint(equalTo: window.bottomAnchor)
        ])

        stateView.updateViews(.failure, context: .main)

        stateView.traitOverrides.preferredContentSizeCategory = .large
        stateView.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        let labels = allSubviews(of: UILabel.self, in: stateView)
        let titleLabel = try XCTUnwrap(labels.first { $0.text == "목록을 불러오지 못했어요" })
        let messageLabel = try XCTUnwrap(labels.first { $0.text == "지금은 목록을 확인할 수 없어요." })
        let stackView = try XCTUnwrap(allSubviews(of: UIStackView.self, in: stateView).first)

        XCTAssertTrue(titleLabel.adjustsFontForContentSizeCategory)
        XCTAssertTrue(messageLabel.adjustsFontForContentSizeCategory)
        XCTAssertEqual(
            titleLabel.font.pointSize,
            AppTheme.Typography.font(.sectionTitle, compatibleWith: stateView.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            messageLabel.font.pointSize,
            AppTheme.Typography.font(.bodySmall, compatibleWith: stateView.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertGreaterThan(titleLabel.font.pointSize, messageLabel.font.pointSize)

        let standardStackHeight = stackView.bounds.height
        XCTAssertGreaterThan(standardStackHeight, 0)

        stateView.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        stateView.updateTraitsIfNeeded()
        stateView.setNeedsLayout()
        window.layoutIfNeeded()

        let axlStackHeight = stackView.bounds.height
        XCTAssertGreaterThan(axlStackHeight, standardStackHeight)
        XCTAssertGreaterThan(titleLabel.bounds.width, 0)
        XCTAssertGreaterThan(titleLabel.bounds.height, 0)
        XCTAssertGreaterThan(messageLabel.bounds.width, 0)
        XCTAssertGreaterThan(messageLabel.bounds.height, 0)
        XCTAssertGreaterThanOrEqual(stackView.frame.minX, AppTheme.Spacing.large - 1)
        XCTAssertLessThanOrEqual(stackView.frame.maxX, width - AppTheme.Spacing.large + 1)
    }

    func testStudyListFooterViewUsesAppThemeTypographyAndTransitionsCleanlyWithoutConstraintConflict() throws {
        let width: CGFloat = 393
        let window = makeHostWindow(width: width, height: 300)
        let footer = StudyListFooterView(frame: CGRect(x: 0, y: 0, width: width, height: 120))
        footer.translatesAutoresizingMaskIntoConstraints = false
        window.addSubview(footer)
        NSLayoutConstraint.activate([
            footer.topAnchor.constraint(equalTo: window.topAnchor),
            footer.leadingAnchor.constraint(equalTo: window.leadingAnchor),
            footer.widthAnchor.constraint(equalToConstant: width)
        ])

        footer.traitOverrides.preferredContentSizeCategory = .large
        footer.updateTraitsIfNeeded()
        footer.updateViews(.failure)
        window.layoutIfNeeded()

        let messageLabel = try XCTUnwrap(
            allSubviews(of: UILabel.self, in: footer).first { $0.text == "다음 스터디를 불러오지 못했어요." }
        )
        XCTAssertTrue(messageLabel.adjustsFontForContentSizeCategory)
        XCTAssertEqual(
            messageLabel.font.pointSize,
            AppTheme.Typography.font(.helper, compatibleWith: footer.traitCollection).pointSize,
            accuracy: 0.1
        )

        let standardFailureSize = footer.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        footer.frame.size = standardFailureSize
        footer.layoutIfNeeded()

        XCTAssertFalse(footer.retryButton.isHidden)
        XCTAssertGreaterThanOrEqual(footer.retryButton.bounds.height, AppTheme.Layout.compactControlHeight)
        let standardButtonFont = try XCTUnwrap(footer.retryButton.titleLabel?.font)
        XCTAssertEqual(
            standardButtonFont.pointSize,
            AppTheme.Typography.font(.bodySmall, compatibleWith: footer.traitCollection).pointSize,
            accuracy: 0.1
        )

        // Transition .failure -> .loading -> .idle and confirm hidden retryButton collapses cleanly.
        footer.updateViews(.loading)
        window.layoutIfNeeded()
        XCTAssertTrue(footer.retryButton.isHidden)
        XCTAssertEqual(footer.retryButton.bounds.height, 0, accuracy: 0.5)

        footer.updateViews(.idle)
        window.layoutIfNeeded()
        XCTAssertTrue(footer.retryButton.isHidden)
        XCTAssertEqual(footer.retryButton.bounds.height, 0, accuracy: 0.5)

        // Transition back to .failure and verify live Dynamic Type scaling without manual setNeedsUpdateConfiguration().
        footer.updateViews(.failure)
        footer.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        footer.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        let axlFailureSize = footer.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        )
        XCTAssertGreaterThan(axlFailureSize.height, standardFailureSize.height)
        XCTAssertGreaterThanOrEqual(footer.retryButton.bounds.height, AppTheme.Layout.compactControlHeight)

        let axlButtonFont = try XCTUnwrap(footer.retryButton.titleLabel?.font)
        XCTAssertGreaterThan(axlButtonFont.pointSize, standardButtonFont.pointSize)
        XCTAssertEqual(
            axlButtonFont.pointSize,
            AppTheme.Typography.font(.bodySmall, compatibleWith: footer.traitCollection).pointSize,
            accuracy: 0.1
        )
    }

    func testSearchResultsButtonsMeetMinimumHeightAndDoNotOverflowAtNarrowAccessibilityExtraLarge() throws {
        let width: CGFloat = 375
        let window = makeHostWindow(width: width, height: 812)
        let viewModel = StudySearchViewModel(repository: MockRepository(), isSearchEnabled: true)
        let controller = SearchResultsViewController(viewModel: viewModel)
        window.rootViewController = controller
        controller.loadViewIfNeeded()

        // Select the longest Korean category name ("라이프스타일") on a narrow 375pt screen.
        viewModel.selectCategory(.lifestyle)
        controller.traitOverrides.preferredContentSizeCategory = .large
        controller.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        let buttons = allSubviews(of: UIButton.self, in: controller.view)
        let phaseButton = try XCTUnwrap(buttons.first { $0.configuration?.title?.hasPrefix("상태 ·") == true })
        let categoryButton = try XCTUnwrap(buttons.first { $0.configuration?.title == "분야 · 라이프스타일" })
        let pageButton = try XCTUnwrap(buttons.first { $0 !== phaseButton && $0 !== categoryButton })
        let filterStack = try XCTUnwrap(phaseButton.superview as? UIStackView)

        let standardFilterFont = try XCTUnwrap(categoryButton.titleLabel?.font)
        let standardPageFont = try XCTUnwrap(pageButton.titleLabel?.font)
        XCTAssertEqual(
            standardFilterFont.pointSize,
            AppTheme.Typography.font(.helper, compatibleWith: categoryButton.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            standardPageFont.pointSize,
            AppTheme.Typography.font(.bodySmall, compatibleWith: pageButton.traitCollection).pointSize,
            accuracy: 0.1
        )

        controller.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        controller.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        XCTAssertGreaterThanOrEqual(phaseButton.bounds.height, AppTheme.Layout.compactControlHeight)
        XCTAssertGreaterThanOrEqual(categoryButton.bounds.height, AppTheme.Layout.compactControlHeight)
        XCTAssertGreaterThanOrEqual(pageButton.bounds.height, AppTheme.Layout.compactControlHeight)

        XCTAssertGreaterThanOrEqual(phaseButton.frame.minX, -0.5)
        XCTAssertLessThanOrEqual(phaseButton.frame.maxX, filterStack.bounds.width + 0.5)
        XCTAssertGreaterThanOrEqual(categoryButton.frame.minX, -0.5)
        XCTAssertLessThanOrEqual(categoryButton.frame.maxX, filterStack.bounds.width + 0.5)
        XCTAssertLessThanOrEqual(filterStack.frame.maxX, width - AppTheme.Layout.screenHorizontal + 0.5)

        let axlPhaseFont = try XCTUnwrap(phaseButton.titleLabel?.font)
        let axlCategoryFont = try XCTUnwrap(categoryButton.titleLabel?.font)
        let axlPageFont = try XCTUnwrap(pageButton.titleLabel?.font)
        XCTAssertGreaterThan(axlCategoryFont.pointSize, standardFilterFont.pointSize)
        XCTAssertGreaterThan(axlPageFont.pointSize, standardPageFont.pointSize)
        XCTAssertEqual(
            axlPhaseFont.pointSize,
            AppTheme.Typography.font(.helper, compatibleWith: phaseButton.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            axlCategoryFont.pointSize,
            AppTheme.Typography.font(.helper, compatibleWith: categoryButton.traitCollection).pointSize,
            accuracy: 0.1
        )
        XCTAssertEqual(
            axlPageFont.pointSize,
            AppTheme.Typography.font(.bodySmall, compatibleWith: pageButton.traitCollection).pointSize,
            accuracy: 0.1
        )
    }

    func testMyStudiesLoginButtonUpdatesFontAndMaintainsMinimumHeightAtAccessibilityExtraLarge() throws {
        let width: CGFloat = 375
        let window = makeHostWindow(width: width, height: 812)
        let controller = MyStudiesListViewController(viewModel: MyStudiesListViewModel(state: .guest))
        window.rootViewController = controller
        controller.loadViewIfNeeded()

        controller.traitOverrides.preferredContentSizeCategory = .large
        controller.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        let loginButton = try XCTUnwrap(
            allSubviews(of: UIButton.self, in: controller.view).first { $0.configuration?.title == "로그인하기" }
        )
        XCTAssertFalse(loginButton.isHidden)
        XCTAssertGreaterThanOrEqual(loginButton.bounds.height, AppTheme.Layout.controlHeight)

        let standardFont = try XCTUnwrap(loginButton.titleLabel?.font)
        XCTAssertEqual(
            standardFont.pointSize,
            AppTheme.Typography.font(.buttonLabel, compatibleWith: loginButton.traitCollection).pointSize,
            accuracy: 0.1
        )

        controller.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        controller.updateTraitsIfNeeded()
        window.layoutIfNeeded()

        XCTAssertGreaterThanOrEqual(loginButton.bounds.height, AppTheme.Layout.controlHeight)
        let axlFont = try XCTUnwrap(loginButton.titleLabel?.font)
        XCTAssertGreaterThan(axlFont.pointSize, standardFont.pointSize)
        XCTAssertEqual(
            axlFont.pointSize,
            AppTheme.Typography.font(.buttonLabel, compatibleWith: loginButton.traitCollection).pointSize,
            accuracy: 0.1
        )
    }

    private func makeHostWindow(width: CGFloat, height: CGFloat) -> UIWindow {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: height))
        window.isHidden = false
        return window
    }

    private func allSubviews<T: UIView>(of type: T.Type, in root: UIView) -> [T] {
        var result: [T] = []
        for subview in root.subviews {
            if let match = subview as? T {
                result.append(match)
            }
            result.append(contentsOf: allSubviews(of: type, in: subview))
        }
        return result
    }
}
