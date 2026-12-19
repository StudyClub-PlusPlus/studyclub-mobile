import Combine
import UIKit
import XCTest
@testable import studyclub

@MainActor
final class DetailTypographyLayoutTests: XCTestCase {
    func testTypographyHierarchyMarginsAndVerticalRhythm() throws {
        try XCTSkipUnless(
            AppTheme.isStudyDesignSystemEnabled,
            "v2.0 typography and layout assertions target study.design-system ON"
        )

        let detail = makeStudyDetail(
            title: "UIKit 아키텍처와 Korean 타이포그래피 위계 정리 스터디",
            description: "긴 한국어 본문이 자연스럽게 줄바꿈되고 [가이드](https://studyclub.example.com) 링크와 함께 읽히는지 확인하는 스터디 설명입니다.",
            curriculum: "1주차: 타이포 위계\n2주차: 여백 리듬\n3주차: Dynamic Type"
        )
        let (viewController, window, views) = try renderDetail(detail, category: .large)
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        let largeTraits = UITraitCollection(preferredContentSizeCategory: .large)
        let titleSize = views.titleLabel.font.pointSize
        let sectionSize = views.curriculumTitleLabel.font.pointSize
        let descriptionAttrs = try XCTUnwrap(views.descriptionTextView.attributedText)
        let descriptionFont = try XCTUnwrap(descriptionAttrs.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        let bodySmallSize = views.metadataLabel.font.pointSize
        let metaSize = views.categoryLabel.font.pointSize

        XCTAssertEqual(titleSize, AppTheme.Typography.font(.detailTitle, compatibleWith: largeTraits).pointSize, accuracy: 0.1)
        XCTAssertEqual(sectionSize, AppTheme.Typography.font(.sectionTitle, compatibleWith: largeTraits).pointSize, accuracy: 0.1)
        XCTAssertEqual(descriptionFont.pointSize, AppTheme.Typography.font(.body, compatibleWith: largeTraits).pointSize, accuracy: 0.1)
        XCTAssertEqual(bodySmallSize, AppTheme.Typography.font(.bodySmall, compatibleWith: largeTraits).pointSize, accuracy: 0.1)
        XCTAssertEqual(views.scheduleLabel.font.pointSize, bodySmallSize, accuracy: 0.1)
        XCTAssertEqual(metaSize, AppTheme.Typography.font(.meta, compatibleWith: largeTraits).pointSize, accuracy: 0.1)

        XCTAssertGreaterThan(titleSize, sectionSize)
        XCTAssertGreaterThan(sectionSize, descriptionFont.pointSize)
        XCTAssertGreaterThan(descriptionFont.pointSize, bodySmallSize)
        XCTAssertGreaterThan(bodySmallSize, metaSize)

        try assertFontWeight(views.titleLabel.font, equals: .semibold)
        try assertFontWeight(views.curriculumTitleLabel.font, equals: .semibold)
        try assertFontWeight(descriptionFont, equals: .regular)
        try assertFontWeight(views.metadataLabel.font, equals: .regular)
        try assertFontWeight(views.scheduleLabel.font, equals: .regular)
        try assertFontWeight(views.categoryLabel.font, equals: .medium)

        for label in views.allLabels {
            XCTAssertTrue(label.adjustsFontForContentSizeCategory)
        }
        for textView in views.proseTextViews {
            XCTAssertFalse(textView.isEditable)
            XCTAssertFalse(textView.isScrollEnabled)
            XCTAssertTrue(textView.isSelectable)
            XCTAssertTrue(textView.adjustsFontForContentSizeCategory)
            XCTAssertEqual(textView.textContainerInset, .zero)
            XCTAssertEqual(textView.textContainer.lineFragmentPadding, 0)
            XCTAssertEqual(textView.linkTextAttributes[.foregroundColor] as? UIColor, AppTheme.Palette.accent)
            XCTAssertEqual(textView.linkTextAttributes[.underlineStyle] as? Int, NSUnderlineStyle.single.rawValue)
        }

        // Verify tappable link attribute in rendered description
        let linkLoc = (descriptionAttrs.string as NSString).range(of: "가이드").location
        XCTAssertNotEqual(linkLoc, NSNotFound)
        let linkURL = try XCTUnwrap(descriptionAttrs.attribute(.link, at: linkLoc, effectiveRange: nil) as? URL)
        XCTAssertEqual(linkURL.absoluteString, "https://studyclub.example.com")

        // Prose line spacing & Hangul word priority
        let descriptionStyle = try XCTUnwrap(
            descriptionAttrs.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        )
        XCTAssertGreaterThan(descriptionStyle.lineSpacing, 0)
        XCTAssertEqual(descriptionStyle.lineBreakStrategy, .hangulWordPriority)

        let curriculumAttrs = try XCTUnwrap(views.curriculumTextView.attributedText)
        let curriculumStyle = try XCTUnwrap(
            curriculumAttrs.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        )
        XCTAssertGreaterThan(curriculumStyle.lineSpacing, 0)
        XCTAssertEqual(curriculumStyle.lineBreakStrategy, .hangulWordPriority)

        // Horizontal, top, and bottom margins
        XCTAssertEqual(views.stackView.frame.minX, AppTheme.Layout.screenHorizontal, accuracy: 0.5)
        XCTAssertEqual(
            views.contentView.bounds.width - views.stackView.frame.maxX,
            AppTheme.Layout.screenHorizontal,
            accuracy: 0.5
        )
        XCTAssertEqual(views.stackView.frame.minY, AppTheme.Spacing.large, accuracy: 0.5)
        XCTAssertEqual(
            views.contentView.bounds.height - views.stackView.frame.maxY,
            AppTheme.Spacing.xLarge,
            accuracy: 0.5
        )

        // Vertical rhythm inside stackView
        XCTAssertEqual(views.titleLabel.frame.minY - views.categoryLabel.frame.maxY, AppTheme.Spacing.small, accuracy: 0.5)
        XCTAssertEqual(views.metadataLabel.frame.minY - views.titleLabel.frame.maxY, AppTheme.Spacing.small, accuracy: 0.5)
        XCTAssertEqual(views.scheduleLabel.frame.minY - views.metadataLabel.frame.maxY, AppTheme.Spacing.xSmall, accuracy: 0.5)
        XCTAssertEqual(views.descriptionTextView.frame.minY - views.scheduleLabel.frame.maxY, AppTheme.Spacing.regular, accuracy: 0.5)
        XCTAssertEqual(views.divider.frame.minY - views.descriptionTextView.frame.maxY, AppTheme.Spacing.regular, accuracy: 0.5)
        XCTAssertEqual(views.curriculumTitleLabel.frame.minY - views.divider.frame.maxY, AppTheme.Spacing.regular, accuracy: 0.5)
        XCTAssertEqual(views.curriculumTextView.frame.minY - views.curriculumTitleLabel.frame.maxY, AppTheme.Spacing.small, accuracy: 0.5)

        _ = viewController
    }

    func testLiveDynamicTypeChangeRegeneratesMarkdownAndExpandsScrollContentWithoutClipping() throws {
        let detail = makeStudyDetail(
            title: "긴 한국어 스터디 제목이 접근성 큰 글씨에서도 잘리지 않고 자연스럽게 여러 줄로 감기는지 검증합니다",
            description: "Dynamic Type 크기가 실행 중에 커질 때 **MarkdownRenderer**가 새로운 traitCollection 기준으로 본문 폰트와 줄간격을 다시 계산해야 합니다.\n\n- 어절 단위 줄바꿈과 스크롤 높이 확장을 함께 확인합니다.",
            curriculum: "1. 기본 폰트 스케일과 줄간격 점검\n2. 접근성 특대 글씨에서의 레이아웃 확장 검증\n3. 클리핑 없이 전체 스크롤 확인"
        )
        let (viewController, window, views) = try renderDetail(detail, category: .large)
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        let initialDescriptionAttrs = try XCTUnwrap(views.descriptionTextView.attributedText)
        let initialDescriptionFont = try XCTUnwrap(initialDescriptionAttrs.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        let initialDescriptionStyle = try XCTUnwrap(
            initialDescriptionAttrs.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        )
        let initialCurriculumAttrs = try XCTUnwrap(views.curriculumTextView.attributedText)
        let initialCurriculumFont = try XCTUnwrap(initialCurriculumAttrs.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        let initialCurriculumStyle = try XCTUnwrap(
            initialCurriculumAttrs.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        )
        let initialContentHeight = views.scrollView.contentSize.height
        let initialTitlePointSize = views.titleLabel.font.pointSize

        // Live Dynamic Type upgrade on the rendered view controller
        viewController.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        viewController.updateTraitsIfNeeded()
        window.layoutIfNeeded()
        viewController.view.layoutIfNeeded()

        let axLargeTraits = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraLarge)
        let expectedBodySize = AppTheme.Typography.font(.body, compatibleWith: axLargeTraits).pointSize

        let updatedDescriptionAttrs = try XCTUnwrap(views.descriptionTextView.attributedText)
        let updatedDescriptionFont = try XCTUnwrap(updatedDescriptionAttrs.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        let updatedDescriptionStyle = try XCTUnwrap(
            updatedDescriptionAttrs.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        )
        XCTAssertGreaterThan(updatedDescriptionFont.pointSize, initialDescriptionFont.pointSize)
        XCTAssertEqual(updatedDescriptionFont.pointSize, expectedBodySize, accuracy: 0.1)
        XCTAssertGreaterThan(updatedDescriptionStyle.lineSpacing, initialDescriptionStyle.lineSpacing)

        let updatedCurriculumAttrs = try XCTUnwrap(views.curriculumTextView.attributedText)
        let updatedCurriculumFont = try XCTUnwrap(updatedCurriculumAttrs.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        let updatedCurriculumStyle = try XCTUnwrap(
            updatedCurriculumAttrs.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        )
        XCTAssertGreaterThan(updatedCurriculumFont.pointSize, initialCurriculumFont.pointSize)
        XCTAssertEqual(updatedCurriculumFont.pointSize, expectedBodySize, accuracy: 0.1)
        XCTAssertGreaterThan(updatedCurriculumStyle.lineSpacing, initialCurriculumStyle.lineSpacing)

        XCTAssertGreaterThan(views.titleLabel.font.pointSize, initialTitlePointSize)
        XCTAssertGreaterThan(views.scrollView.contentSize.height, initialContentHeight)

        // Verify label and prose text views expanded cleanly without vertical clipping
        for view in [views.titleLabel, views.descriptionTextView, views.curriculumTextView] as [UIView] {
            let neededHeight = view.sizeThatFits(
                CGSize(width: view.bounds.width, height: .greatestFiniteMagnitude)
            ).height
            XCTAssertGreaterThanOrEqual(view.bounds.height + 1.0, neededHeight)
        }
        XCTAssertLessThanOrEqual(views.stackView.frame.maxY, views.contentView.bounds.height + 0.5)
    }

    func testOptionalSectionsHideAndPreserveCleanSpacing() throws {
        try XCTSkipUnless(
            AppTheme.isStudyDesignSystemEnabled,
            "Optional divider hiding and tight spacing apply under study.design-system ON"
        )

        // Case 1: Schedule & curriculum omitted (only description present)
        let withoutCurriculum = makeStudyDetail(
            title: "일정·커리큘럼 없는 스터디",
            description: "설명만 제공되는 스터디입니다.",
            curriculum: "",
            startAt: nil,
            endAt: nil
        )
        let (vc1, window1, views1) = try renderDetail(withoutCurriculum, category: .large)
        defer {
            window1.isHidden = true
            window1.rootViewController = nil
        }

        XCTAssertTrue(views1.scheduleLabel.isHidden)
        XCTAssertFalse(views1.descriptionTextView.isHidden)
        XCTAssertTrue(views1.divider.isHidden)
        XCTAssertTrue(views1.curriculumTitleLabel.isHidden)
        XCTAssertTrue(views1.curriculumTextView.isHidden)
        XCTAssertTrue(views1.curriculumTextView.attributedText.string.isEmpty)
        XCTAssertEqual(
            views1.descriptionTextView.frame.minY - views1.metadataLabel.frame.maxY,
            AppTheme.Spacing.regular,
            accuracy: 0.5
        )
        XCTAssertEqual(
            views1.contentView.bounds.height - (views1.stackView.frame.minY + views1.descriptionTextView.frame.maxY),
            AppTheme.Spacing.xLarge,
            accuracy: 0.5
        )
        _ = vc1

        // Case 2: Schedule & description omitted, curriculum present
        let curriculumOnly = makeStudyDetail(
            title: "커리큘럼만 있는 스터디",
            description: "",
            curriculum: "1주차: 오리엔테이션\n2주차: 실전 과제",
            startAt: nil,
            endAt: nil
        )
        let (vc2, window2, views2) = try renderDetail(curriculumOnly, category: .large)
        defer {
            window2.isHidden = true
            window2.rootViewController = nil
        }

        XCTAssertTrue(views2.scheduleLabel.isHidden)
        XCTAssertTrue(views2.descriptionTextView.isHidden)
        XCTAssertTrue(views2.descriptionTextView.attributedText.string.isEmpty)
        XCTAssertFalse(views2.divider.isHidden)
        XCTAssertFalse(views2.curriculumTitleLabel.isHidden)
        XCTAssertFalse(views2.curriculumTextView.isHidden)
        XCTAssertEqual(
            views2.divider.frame.minY - views2.metadataLabel.frame.maxY,
            AppTheme.Spacing.regular,
            accuracy: 0.5
        )
        XCTAssertEqual(
            views2.curriculumTitleLabel.frame.minY - views2.divider.frame.maxY,
            AppTheme.Spacing.regular,
            accuracy: 0.5
        )
        XCTAssertEqual(
            views2.curriculumTextView.frame.minY - views2.curriculumTitleLabel.frame.maxY,
            AppTheme.Spacing.small,
            accuracy: 0.5
        )
        _ = vc2

        // Case 3: Schedule present, description omitted, curriculum present
        let scheduleAndCurriculum = makeStudyDetail(
            title: "일정과 커리큘럼만 있는 스터디",
            description: "",
            curriculum: "1주차: 설계\n2주차: 검증"
        )
        let (vc3, window3, views3) = try renderDetail(scheduleAndCurriculum, category: .large)
        defer {
            window3.isHidden = true
            window3.rootViewController = nil
        }

        XCTAssertFalse(views3.scheduleLabel.isHidden)
        XCTAssertTrue(views3.descriptionTextView.isHidden)
        XCTAssertFalse(views3.divider.isHidden)
        XCTAssertEqual(
            views3.scheduleLabel.frame.minY - views3.metadataLabel.frame.maxY,
            AppTheme.Spacing.xSmall,
            accuracy: 0.5
        )
        XCTAssertEqual(
            views3.divider.frame.minY - views3.scheduleLabel.frame.maxY,
            AppTheme.Spacing.regular,
            accuracy: 0.5
        )
        _ = vc3

        // Case 4: Empty fenced code block in curriculum renders empty and hides curriculum + divider
        let emptyCodeCurriculum = makeStudyDetail(
            title: "빈 코드 블록 커리큘럼",
            description: "설명",
            curriculum: "```\n   \n```"
        )
        let (vc4, window4, views4) = try renderDetail(emptyCodeCurriculum, category: .large)
        defer {
            window4.isHidden = true
            window4.rootViewController = nil
        }
        XCTAssertTrue(views4.divider.isHidden)
        XCTAssertTrue(views4.curriculumTitleLabel.isHidden)
        XCTAssertTrue(views4.curriculumTextView.isHidden)
        XCTAssertTrue(views4.curriculumTextView.attributedText.string.isEmpty)
        _ = vc4
    }

    func testDesignSystemOFFPreservesLegacyMarginsBadgeAndSystemPaletteWithUnifiedTypography() throws {
        let detail = makeStudyDetail(
            title: "디자인 시스템 OFF 레거시 여백·배지·팔레트 보존 검증",
            description: "OFF 모드에서도 한국어 본문 타이포와 [링크](https://studyclub.example.com)는 동일하게 적용됩니다.",
            curriculum: "1주차: 레거시 여백 검증\n2주차: 시스템 팔레트 확인"
        )
        let (viewController, window, views) = try renderDetail(
            detail,
            category: .large,
            isDesignSystemEnabled: false
        )
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        let fallback = AppTheme.Palette.scheme(isDesignSystemEnabled: false)
        let largeTraits = UITraitCollection(preferredContentSizeCategory: .large)

        // Unified Korean AppTheme.Typography applies even when study.design-system is OFF
        let descriptionAttrs = try XCTUnwrap(views.descriptionTextView.attributedText)
        let descriptionFont = try XCTUnwrap(descriptionAttrs.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        let descriptionStyle = try XCTUnwrap(
            descriptionAttrs.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        )
        let descriptionColor = try XCTUnwrap(
            descriptionAttrs.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor
        )
        XCTAssertEqual(views.titleLabel.font.pointSize, AppTheme.Typography.font(.detailTitle, compatibleWith: largeTraits).pointSize, accuracy: 0.1)
        XCTAssertEqual(views.curriculumTitleLabel.font.pointSize, AppTheme.Typography.font(.sectionTitle, compatibleWith: largeTraits).pointSize, accuracy: 0.1)
        XCTAssertEqual(descriptionFont.pointSize, AppTheme.Typography.font(.body, compatibleWith: largeTraits).pointSize, accuracy: 0.1)
        XCTAssertEqual(views.metadataLabel.font.pointSize, AppTheme.Typography.font(.bodySmall, compatibleWith: largeTraits).pointSize, accuracy: 0.1)
        XCTAssertEqual(views.categoryLabel.font.pointSize, AppTheme.Typography.font(.meta, compatibleWith: largeTraits).pointSize, accuracy: 0.1)
        XCTAssertGreaterThan(descriptionStyle.lineSpacing, 0)
        XCTAssertEqual(descriptionStyle.lineBreakStrategy, .hangulWordPriority)
        for label in views.allLabels {
            XCTAssertTrue(label.adjustsFontForContentSizeCategory)
        }
        for textView in views.proseTextViews {
            XCTAssertTrue(textView.adjustsFontForContentSizeCategory)
            XCTAssertEqual(textView.linkTextAttributes[.foregroundColor] as? UIColor, fallback.accent)
        }

        // Legacy InsetLabel badge & system palette
        XCTAssertTrue(views.categoryLabel is InsetLabel)
        XCTAssertEqual(views.categoryLabel.numberOfLines, 1)
        XCTAssertEqual(views.categoryLabel.textColor, fallback.accent)
        XCTAssertEqual(views.categoryLabel.backgroundColor, fallback.accent.withAlphaComponent(0.10))
        XCTAssertEqual(viewController.view.backgroundColor, fallback.canvas)
        XCTAssertEqual(views.titleLabel.textColor, fallback.primaryText)
        XCTAssertEqual(views.metadataLabel.textColor, fallback.secondaryText)
        XCTAssertEqual(views.divider.backgroundColor, fallback.border)
        XCTAssertEqual(descriptionColor, fallback.primaryText)

        // Legacy outer margins (20/24/32pt) and divider spacing (24+24pt)
        XCTAssertEqual(views.stackView.frame.minX, AppTheme.Spacing.large, accuracy: 0.5)
        XCTAssertEqual(
            views.contentView.bounds.width - views.stackView.frame.maxX,
            AppTheme.Spacing.large,
            accuracy: 0.5
        )
        XCTAssertEqual(views.stackView.frame.minY, AppTheme.Spacing.xLarge, accuracy: 0.5)
        XCTAssertEqual(
            views.contentView.bounds.height - views.stackView.frame.maxY,
            AppTheme.Spacing.xxLarge,
            accuracy: 0.5
        )
        XCTAssertEqual(views.divider.frame.minY - views.descriptionTextView.frame.maxY, AppTheme.Spacing.xLarge, accuracy: 0.5)
        XCTAssertEqual(views.curriculumTitleLabel.frame.minY - views.divider.frame.maxY, AppTheme.Spacing.xLarge, accuracy: 0.5)
        XCTAssertEqual(views.scheduleLabel.frame.minY - views.metadataLabel.frame.maxY, AppTheme.Spacing.small, accuracy: 0.5)
        XCTAssertEqual(views.curriculumTextView.frame.minY - views.curriculumTitleLabel.frame.maxY, AppTheme.Spacing.regular, accuracy: 0.5)

        // Legacy OFF keeps divider visible even when curriculum is empty
        let withoutCurriculum = makeStudyDetail(
            title: "OFF 커리큘럼 없음",
            description: "본문",
            curriculum: ""
        )
        let (_, windowEmpty, viewsEmpty) = try renderDetail(
            withoutCurriculum,
            category: .large,
            isDesignSystemEnabled: false
        )
        defer {
            windowEmpty.isHidden = true
            windowEmpty.rootViewController = nil
        }
        XCTAssertFalse(viewsEmpty.divider.isHidden)
    }

    // MARK: - Helpers

    private struct InspectedViews {
        let scrollView: UIScrollView
        let contentView: UIView
        let stackView: UIStackView
        let categoryLabel: UILabel
        let titleLabel: UILabel
        let metadataLabel: UILabel
        let scheduleLabel: UILabel
        let descriptionTextView: UITextView
        let divider: UIView
        let curriculumTitleLabel: UILabel
        let curriculumTextView: UITextView

        var allLabels: [UILabel] {
            [
                categoryLabel,
                titleLabel,
                metadataLabel,
                scheduleLabel,
                curriculumTitleLabel
            ]
        }

        var proseTextViews: [UITextView] {
            [descriptionTextView, curriculumTextView]
        }
    }

    private func renderDetail(
        _ detail: StudyDetail,
        category: UIContentSizeCategory,
        isDesignSystemEnabled: Bool? = nil
    ) throws -> (DetailViewController, UIWindow, InspectedViews) {
        let repository = DetailLayoutRepositoryStub(detail: detail)
        let viewModel = DetailViewModel(studyID: detail.id, repository: repository)
        let viewController = if let isDesignSystemEnabled {
            DetailViewController(viewModel: viewModel, isDesignSystemEnabled: isDesignSystemEnabled)
        } else {
            DetailViewController(viewModel: viewModel)
        }

        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        }
        window.traitOverrides.preferredContentSizeCategory = category
        window.rootViewController = UINavigationController(rootViewController: viewController)
        window.makeKeyAndVisible()

        let contentLoaded = expectation(description: "detail content loaded")
        let subscription = viewModel.statePublisher
            .filter { $0 == .content }
            .prefix(1)
            .sink { _ in contentLoaded.fulfill() }

        wait(for: [contentLoaded], timeout: 2)
        subscription.cancel()

        window.layoutIfNeeded()
        viewController.view.layoutIfNeeded()

        let views = try inspectViews(in: viewController)
        return (viewController, window, views)
    }

    private func inspectViews(in viewController: DetailViewController) throws -> InspectedViews {
        let scrollView = try XCTUnwrap(
            viewController.view.subviews.first { $0 is UIScrollView } as? UIScrollView
        )
        let stackView = try XCTUnwrap(
            scrollView.subviews.lazy
                .compactMap { subview in subview.subviews.first { $0 is UIStackView } as? UIStackView }
                .first
        )
        let contentView = try XCTUnwrap(stackView.superview)
        let arranged = stackView.arrangedSubviews
        XCTAssertEqual(arranged.count, 8)

        let categoryLabel: UILabel
        if let direct = arranged[0] as? UILabel {
            categoryLabel = direct
        } else {
            categoryLabel = try XCTUnwrap(arranged[0].subviews.first as? UILabel)
        }

        return InspectedViews(
            scrollView: scrollView,
            contentView: contentView,
            stackView: stackView,
            categoryLabel: categoryLabel,
            titleLabel: try XCTUnwrap(arranged[1] as? UILabel),
            metadataLabel: try XCTUnwrap(arranged[2] as? UILabel),
            scheduleLabel: try XCTUnwrap(arranged[3] as? UILabel),
            descriptionTextView: try XCTUnwrap(arranged[4] as? UITextView),
            divider: arranged[5],
            curriculumTitleLabel: try XCTUnwrap(arranged[6] as? UILabel),
            curriculumTextView: try XCTUnwrap(arranged[7] as? UITextView)
        )
    }

    private func assertFontWeight(
        _ font: UIFont,
        equals expected: UIFont.Weight,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let traits = font.fontDescriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any]
        let rawWeight = try XCTUnwrap(traits?[.weight] as? CGFloat, file: file, line: line)
        XCTAssertEqual(rawWeight, expected.rawValue, accuracy: 0.01, file: file, line: line)
    }

    private func makeStudyDetail(
        id: Study.ID = "detail-test",
        title: String,
        description: String,
        curriculum: String,
        startAt: Date? = Date(timeIntervalSince1970: 1_792_022_400),
        endAt: Date? = Date(timeIntervalSince1970: 1_797_292_800)
    ) -> StudyDetail {
        StudyDetail(
            id: id,
            title: title,
            description: description,
            category: .software,
            studyKind: .study,
            thumbnailURL: nil,
            status: .open,
            recruitStatus: .recruiting,
            curriculum: curriculum,
            capacity: 8,
            recruitDeadlineAt: nil,
            startAt: startAt,
            endAt: endAt
        )
    }
}

private actor DetailLayoutRepositoryStub: RepositoryProtocol {
    let detail: StudyDetail

    init(detail: StudyDetail) {
        self.detail = detail
    }

    func fetchStudies(offset: Int) async throws -> StudyPage {
        StudyPage(studies: [], totalCount: 0, offset: offset)
    }

    func fetchStudy(id: Study.ID) async throws -> StudyDetail {
        detail
    }

    func fetchMyStudies() async throws -> [MyStudy] {
        []
    }

    func searchStudies(query: StudySearchQuery, offset: Int) async throws -> StudyPage {
        StudyPage(studies: [], totalCount: 0, offset: offset)
    }
}
