import UIKit
import XCTest
@testable import studyclub

final class AppThemeTests: XCTestCase {
    func testPaletteV2SchemeMatchesDesignTokens() throws {
        let scheme = AppTheme.Palette.scheme(isDesignSystemEnabled: true)

        try assertColor(scheme.accent, equalsHex: 0x5267D8)
        try assertColor(scheme.accentHover, equalsHex: 0x485BCB)
        try assertColor(scheme.accentPressed, equalsHex: 0x4053BF)
        try assertColor(scheme.accentDark, equalsHex: 0x344183)
        try assertColor(scheme.accentTint, equalsHex: 0xE9ECFF)
        try assertColor(scheme.highlight, equalsHex: 0xFF805C)
        try assertColor(scheme.onAccent, equalsHex: 0xFFFFFF)
        try assertColor(scheme.onHighlight, equalsHex: 0x282A43)

        try assertColor(scheme.canvas, equalsHex: 0xFBFCFF)
        try assertColor(scheme.surface, equalsHex: 0xFFFFFF)
        try assertColor(scheme.subtleSurface, equalsHex: 0xF7F5FB)
        try assertColor(scheme.disabledSurface, equalsHex: 0xEFF0F5)
        try assertColor(scheme.elevatedSurface, equalsHex: 0xE9ECFF)

        try assertColor(scheme.primaryText, equalsHex: 0x282A43)
        try assertColor(scheme.secondaryText, equalsHex: 0x626476)
        try assertColor(scheme.mutedText, equalsHex: 0x6C6D7F)
        try assertColor(scheme.placeholderText, equalsHex: 0x717384)
        try assertColor(scheme.tertiaryText, equalsHex: 0x9798A8)
        try assertColor(scheme.disabledText, equalsHex: 0x77798A)

        try assertColor(scheme.border, equalsHex: 0xE2E1E9)
        try assertColor(scheme.borderStrong, equalsHex: 0x8D90A3)
        try assertColor(scheme.borderInteractive, equalsHex: 0x7A8BD8)
        try assertColor(scheme.secondaryButtonBorder, equalsHex: 0xCBCFE5)

        try assertColor(scheme.success.background, equalsHex: 0xE6F4EC)
        try assertColor(scheme.success.foreground, equalsHex: 0x357553)
        try assertColor(scheme.warning.background, equalsHex: 0xFFF1D8)
        try assertColor(scheme.warning.foreground, equalsHex: 0x8A5D18)
        try assertColor(scheme.danger.background, equalsHex: 0xFCE9E6)
        try assertColor(scheme.danger.foreground, equalsHex: 0xA94740)
        try assertColor(scheme.info.background, equalsHex: 0xE4F0F5)
        try assertColor(scheme.info.foreground, equalsHex: 0x356F86)
        try assertColor(scheme.neutral.background, equalsHex: 0xF0EFF4)
        try assertColor(scheme.neutral.foreground, equalsHex: 0x696A7C)
        try assertColor(scheme.error, equalsHex: 0xA94740)
    }

    func testPaletteSystemFallbackAndActiveFlagMatch() {
        let fallback = AppTheme.Palette.scheme(isDesignSystemEnabled: false)
        XCTAssertEqual(fallback.canvas, .systemGroupedBackground)
        XCTAssertEqual(fallback.surface, .secondarySystemGroupedBackground)
        XCTAssertEqual(fallback.elevatedSurface, .tertiarySystemGroupedBackground)
        XCTAssertEqual(fallback.primaryText, .label)
        XCTAssertEqual(fallback.secondaryText, .secondaryLabel)
        XCTAssertEqual(fallback.accent, .systemIndigo)
        XCTAssertEqual(fallback.error, .systemRed)
        XCTAssertEqual(fallback.border, .separator)

        let active = AppTheme.Palette.scheme(isDesignSystemEnabled: AppTheme.isStudyDesignSystemEnabled)
        XCTAssertEqual(AppTheme.Palette.canvas, active.canvas)
        XCTAssertEqual(AppTheme.Palette.surface, active.surface)
        XCTAssertEqual(AppTheme.Palette.accent, active.accent)
        XCTAssertEqual(AppTheme.Palette.primaryText, active.primaryText)
        XCTAssertEqual(AppTheme.Palette.error, active.error)
    }

    func testPaletteV2MeetsWCAGAAContrast() throws {
        let scheme = AppTheme.Palette.scheme(isDesignSystemEnabled: true)

        XCTAssertGreaterThanOrEqual(try contrastRatio(scheme.primaryText, scheme.canvas), 4.5)
        XCTAssertGreaterThanOrEqual(try contrastRatio(scheme.primaryText, scheme.surface), 4.5)
        XCTAssertGreaterThanOrEqual(try contrastRatio(scheme.primaryText, scheme.elevatedSurface), 4.5)
        XCTAssertGreaterThanOrEqual(try contrastRatio(scheme.secondaryText, scheme.canvas), 4.5)
        XCTAssertGreaterThanOrEqual(try contrastRatio(scheme.secondaryText, scheme.surface), 4.5)
        XCTAssertGreaterThanOrEqual(try contrastRatio(scheme.secondaryText, scheme.elevatedSurface), 4.5)
        XCTAssertGreaterThanOrEqual(try contrastRatio(scheme.onAccent, scheme.accent), 4.5)
        XCTAssertGreaterThanOrEqual(try contrastRatio(scheme.accent, scheme.canvas), 4.5)
        XCTAssertGreaterThanOrEqual(try contrastRatio(scheme.accent, scheme.surface), 4.5)
        XCTAssertGreaterThanOrEqual(try contrastRatio(scheme.accentDark, scheme.elevatedSurface), 4.5)
        XCTAssertGreaterThanOrEqual(try contrastRatio(scheme.accentDark, scheme.accentTint), 4.5)
        XCTAssertGreaterThanOrEqual(try contrastRatio(scheme.error, scheme.canvas), 4.5)
        XCTAssertGreaterThanOrEqual(try contrastRatio(scheme.error, scheme.surface), 4.5)

        for tone in [scheme.success, scheme.warning, scheme.danger, scheme.info, scheme.neutral] {
            XCTAssertGreaterThanOrEqual(try contrastRatio(tone.foreground, tone.background), 4.5)
        }
    }

    func testTypographyEnforcesKoreanHierarchyAndStrictWeights() {
        let allowedWeights: Set<UIFont.Weight> = [.regular, .medium, .semibold]
        for role in AppTheme.Typography.Role.allCases {
            XCTAssertTrue(allowedWeights.contains(role.weight))
        }

        let defaultTraits = UITraitCollection(preferredContentSizeCategory: .large)
        let detailTitle = AppTheme.Typography.font(.detailTitle, compatibleWith: defaultTraits).pointSize
        let pageHeading = AppTheme.Typography.font(.pageHeading, compatibleWith: defaultTraits).pointSize
        let sectionTitle = AppTheme.Typography.font(.sectionTitle, compatibleWith: defaultTraits).pointSize
        let cardTitle = AppTheme.Typography.font(.cardTitle, compatibleWith: defaultTraits).pointSize
        let body = AppTheme.Typography.font(.body, compatibleWith: defaultTraits).pointSize
        let bodySmall = AppTheme.Typography.font(.bodySmall, compatibleWith: defaultTraits).pointSize
        let helper = AppTheme.Typography.font(.helper, compatibleWith: defaultTraits).pointSize
        let caption = AppTheme.Typography.font(.caption, compatibleWith: defaultTraits).pointSize
        let meta = AppTheme.Typography.font(.meta, compatibleWith: defaultTraits).pointSize
        let buttonLabel = AppTheme.Typography.font(.buttonLabel, compatibleWith: defaultTraits).pointSize

        XCTAssertGreaterThan(detailTitle, pageHeading)
        XCTAssertGreaterThan(pageHeading, sectionTitle)
        XCTAssertEqual(sectionTitle, cardTitle)
        XCTAssertGreaterThan(cardTitle, body)
        XCTAssertEqual(buttonLabel, body)
        XCTAssertGreaterThan(body, bodySmall)
        XCTAssertGreaterThan(bodySmall, helper)
        XCTAssertGreaterThan(helper, caption)
        XCTAssertEqual(caption, meta)
        XCTAssertEqual(AppTheme.Typography.summary.pointSize, AppTheme.Typography.bodySmall.pointSize)
    }

    func testTypographyScalesWithDynamicTypeTraits() {
        let standard = UITraitCollection(preferredContentSizeCategory: .large)
        let accessibilityLarge = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraLarge)

        for role in AppTheme.Typography.Role.allCases {
            let base = AppTheme.Typography.font(role, compatibleWith: standard)
            let scaled = AppTheme.Typography.font(role, compatibleWith: accessibilityLarge)
            XCTAssertGreaterThan(scaled.pointSize, base.pointSize)
        }
    }

    func testTypographyProseAndLabelHelpers() throws {
        let standard = UITraitCollection(preferredContentSizeCategory: .large)
        let accessibilityLarge = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraLarge)
        let prose = "한국어 본문 가독성을 위한 줄간격과 어절 단위 줄바꿈 테스트 문장입니다."

        let standardAttr = AppTheme.Typography.attributedProse(prose, compatibleWith: standard)
        let largeAttr = AppTheme.Typography.attributedProse(prose, compatibleWith: accessibilityLarge)

        XCTAssertEqual(standardAttr.string, prose)
        let standardStyle = try XCTUnwrap(
            standardAttr.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        )
        let largeStyle = try XCTUnwrap(
            largeAttr.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        )
        XCTAssertGreaterThan(standardStyle.lineSpacing, 0)
        XCTAssertEqual(standardStyle.lineBreakStrategy, .hangulWordPriority)
        XCTAssertGreaterThan(largeStyle.lineSpacing, standardStyle.lineSpacing)

        let label = UILabel()
        label.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        label.updateTraitsIfNeeded()
        AppTheme.Typography.apply(.cardTitle, to: label, color: AppTheme.Palette.primaryText)
        XCTAssertTrue(label.adjustsFontForContentSizeCategory)
        XCTAssertEqual(label.numberOfLines, 0)
        XCTAssertEqual(label.textColor, AppTheme.Palette.primaryText)
        XCTAssertEqual(
            label.font.pointSize,
            AppTheme.Typography.font(.cardTitle, compatibleWith: accessibilityLarge).pointSize
        )
    }

    func testLayoutAndRadiusSatisfyHIGAndGrid() {
        XCTAssertGreaterThanOrEqual(AppTheme.Layout.controlHeight, 44)
        XCTAssertGreaterThanOrEqual(AppTheme.Layout.compactControlHeight, 44)

        let gridValues = [
            AppTheme.Layout.screenHorizontal,
            AppTheme.Layout.cardPadding,
            AppTheme.Layout.sectionGap,
            AppTheme.Layout.controlHeight,
            AppTheme.Layout.compactControlHeight,
            AppTheme.Layout.readableMaxWidth
        ]
        for value in gridValues {
            XCTAssertEqual(value.truncatingRemainder(dividingBy: 4), 0)
        }

        XCTAssertEqual(AppTheme.Radius.control, 8)
        XCTAssertEqual(AppTheme.Radius.button, 10)
        XCTAssertEqual(AppTheme.Radius.card, 16)
        XCTAssertEqual(AppTheme.Radius.modal, 20)
        XCTAssertEqual(AppTheme.Radius.pill, 9999)
        XCTAssertEqual(AppTheme.Radius.capsule(forHeight: 44), 22)
    }

    private func assertColor(
        _ color: UIColor,
        equalsHex hex: UInt32,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        let resolved = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        XCTAssertTrue(resolved.getRed(&r, green: &g, blue: &b, alpha: &a), file: file, line: line)

        let expectedR = CGFloat((hex >> 16) & 0xFF) / 255
        let expectedG = CGFloat((hex >> 8) & 0xFF) / 255
        let expectedB = CGFloat(hex & 0xFF) / 255

        XCTAssertEqual(r, expectedR, accuracy: 0.002, file: file, line: line)
        XCTAssertEqual(g, expectedG, accuracy: 0.002, file: file, line: line)
        XCTAssertEqual(b, expectedB, accuracy: 0.002, file: file, line: line)
        XCTAssertEqual(a, 1, accuracy: 0.002, file: file, line: line)
    }

    private func contrastRatio(_ foreground: UIColor, _ background: UIColor) throws -> CGFloat {
        let l1 = try relativeLuminance(foreground)
        let l2 = try relativeLuminance(background)
        let lighter = max(l1, l2)
        let darker = min(l1, l2)
        return (lighter + 0.05) / (darker + 0.05)
    }

    private func relativeLuminance(_ color: UIColor) throws -> CGFloat {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        let resolved = color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light))
        guard resolved.getRed(&r, green: &g, blue: &b, alpha: &a) else {
            throw NSError(domain: "AppThemeTests", code: 1)
        }
        func linearize(_ channel: CGFloat) -> CGFloat {
            channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linearize(r) + 0.7152 * linearize(g) + 0.0722 * linearize(b)
    }
}
