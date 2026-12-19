import UIKit
import XCTest
@testable import studyclub

@MainActor
final class MarkdownRendererTests: XCTestCase {
    private let largeTraits = UITraitCollection(preferredContentSizeCategory: .large)
    private let axLargeTraits = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraLarge)

    func testHeadingsApplyTypographyHierarchyAndAllowedWeightsOnly() throws {
        let markdown = """
        # 제목 1
        ### 제목 3
        ###### 제목 6
        본문
        """
        let rendered = MarkdownRenderer.attributedString(from: markdown, compatibleWith: largeTraits)
        let nsString = rendered.string as NSString

        let h1Font = try XCTUnwrap(rendered.attribute(.font, at: nsString.range(of: "제목 1").location, effectiveRange: nil) as? UIFont)
        let h3Font = try XCTUnwrap(rendered.attribute(.font, at: nsString.range(of: "제목 3").location, effectiveRange: nil) as? UIFont)
        let h6Font = try XCTUnwrap(rendered.attribute(.font, at: nsString.range(of: "제목 6").location, effectiveRange: nil) as? UIFont)
        let bodyFont = try XCTUnwrap(rendered.attribute(.font, at: nsString.range(of: "본문").location, effectiveRange: nil) as? UIFont)

        XCTAssertEqual(h1Font.pointSize, AppTheme.Typography.font(.sectionTitle, compatibleWith: largeTraits).pointSize, accuracy: 0.1)
        XCTAssertEqual(h3Font.pointSize, AppTheme.Typography.font(.cardTitle, compatibleWith: largeTraits).pointSize, accuracy: 0.1)
        XCTAssertEqual(h6Font.pointSize, AppTheme.Typography.font(.body, compatibleWith: largeTraits).pointSize, accuracy: 0.1)
        XCTAssertEqual(bodyFont.pointSize, AppTheme.Typography.font(.body, compatibleWith: largeTraits).pointSize, accuracy: 0.1)

        try assertWeight(h1Font, equals: .semibold)
        try assertWeight(h3Font, equals: .semibold)
        try assertWeight(h6Font, equals: .medium)
        try assertWeight(bodyFont, equals: .regular)
    }

    func testUnorderedAndOrderedListsUseHangingIndentsAndSequentialNumbers() throws {
        let markdown = """
        - 첫째 항목
        * 둘째 항목
        + 셋째 항목

        1. 준비하기
        1. 실행하기
        """
        let rendered = MarkdownRenderer.attributedString(from: markdown, compatibleWith: largeTraits)
        let text = rendered.string
        XCTAssertTrue(text.contains("•\t첫째 항목"))
        XCTAssertTrue(text.contains("•\t둘째 항목"))
        XCTAssertTrue(text.contains("•\t셋째 항목"))
        XCTAssertTrue(text.contains("1.\t준비하기"))
        XCTAssertTrue(text.contains("2.\t실행하기"))

        let nsString = text as NSString
        let bulletStyle = try XCTUnwrap(
            rendered.attribute(.paragraphStyle, at: nsString.range(of: "첫째 항목").location, effectiveRange: nil) as? NSParagraphStyle
        )
        let orderedStyle = try XCTUnwrap(
            rendered.attribute(.paragraphStyle, at: nsString.range(of: "준비하기").location, effectiveRange: nil) as? NSParagraphStyle
        )
        XCTAssertGreaterThan(bulletStyle.headIndent, 0)
        XCTAssertGreaterThan(orderedStyle.headIndent, bulletStyle.headIndent)
        XCTAssertEqual(bulletStyle.lineBreakStrategy, .hangulWordPriority)
        XCTAssertEqual(orderedStyle.lineBreakStrategy, .hangulWordPriority)
    }

    func testInlineStylesAndFencedCodeBlock() throws {
        let markdown = """
        **굵게** __또한굵게__ *기울임* _또한기울임_ ~~취소선~~ `inlineCode()`

        ```swift
        let a = 1
        let b = 2
        ```
        """
        let rendered = MarkdownRenderer.attributedString(
            from: markdown,
            linkColor: .systemBlue,
            codeBackgroundColor: .secondarySystemBackground,
            compatibleWith: largeTraits
        )
        let nsString = rendered.string as NSString

        let boldFont1 = try XCTUnwrap(rendered.attribute(.font, at: nsString.range(of: "굵게").location, effectiveRange: nil) as? UIFont)
        let boldFont2 = try XCTUnwrap(rendered.attribute(.font, at: nsString.range(of: "또한굵게").location, effectiveRange: nil) as? UIFont)
        try assertWeight(boldFont1, equals: .semibold)
        try assertWeight(boldFont2, equals: .semibold)

        let italicFont1 = try XCTUnwrap(rendered.attribute(.font, at: nsString.range(of: "기울임").location, effectiveRange: nil) as? UIFont)
        let italicFont2 = try XCTUnwrap(rendered.attribute(.font, at: nsString.range(of: "또한기울임").location, effectiveRange: nil) as? UIFont)
        XCTAssertTrue(italicFont1.fontDescriptor.symbolicTraits.contains(.traitItalic))
        XCTAssertTrue(italicFont2.fontDescriptor.symbolicTraits.contains(.traitItalic))

        let strike = rendered.attribute(.strikethroughStyle, at: nsString.range(of: "취소선").location, effectiveRange: nil) as? Int
        XCTAssertEqual(strike, NSUnderlineStyle.single.rawValue)

        let inlineCodeFont = try XCTUnwrap(rendered.attribute(.font, at: nsString.range(of: "inlineCode()").location, effectiveRange: nil) as? UIFont)
        XCTAssertTrue(inlineCodeFont.fontDescriptor.symbolicTraits.contains(.traitMonoSpace))
        XCTAssertNotNil(rendered.attribute(.backgroundColor, at: nsString.range(of: "inlineCode()").location, effectiveRange: nil))

        let fencedRange = nsString.range(of: "let a = 1\nlet b = 2")
        XCTAssertNotEqual(fencedRange.location, NSNotFound)
        let fencedFont = try XCTUnwrap(rendered.attribute(.font, at: fencedRange.location, effectiveRange: nil) as? UIFont)
        XCTAssertTrue(fencedFont.fontDescriptor.symbolicTraits.contains(.traitMonoSpace))
    }

    func testBlankLinesPreservedAsParagraphBreaks() {
        let markdown = "첫째 문단\n둘째 줄\n\n둘째 문단"
        let rendered = MarkdownRenderer.attributedString(from: markdown, compatibleWith: largeTraits)
        XCTAssertEqual(rendered.string, "첫째 문단\n둘째 줄\n\n둘째 문단")
    }

    func testSafeHTTPAndHTTPSLinksAcceptedWhileUnsafeSchemesRejected() throws {
        let markdown = """
        [보안링크](https://studyclub.example.com/guide)
        [일반링크](http://studyclub.example.com)
        [위험JS](javascript:alert(1))
        [위험FILE](file:///etc/passwd)
        [위험TEL](tel:01012345678)
        [상대경로](/studies/1)
        """
        let rendered = MarkdownRenderer.attributedString(
            from: markdown,
            linkColor: .systemIndigo,
            compatibleWith: largeTraits
        )
        let nsString = rendered.string as NSString

        let httpsLoc = nsString.range(of: "보안링크").location
        let httpsURL = try XCTUnwrap(rendered.attribute(.link, at: httpsLoc, effectiveRange: nil) as? URL)
        XCTAssertEqual(httpsURL.absoluteString, "https://studyclub.example.com/guide")
        XCTAssertEqual(rendered.attribute(.foregroundColor, at: httpsLoc, effectiveRange: nil) as? UIColor, .systemIndigo)
        XCTAssertEqual(rendered.attribute(.underlineStyle, at: httpsLoc, effectiveRange: nil) as? Int, NSUnderlineStyle.single.rawValue)

        let httpLoc = nsString.range(of: "일반링크").location
        let httpURL = try XCTUnwrap(rendered.attribute(.link, at: httpLoc, effectiveRange: nil) as? URL)
        XCTAssertEqual(httpURL.absoluteString, "http://studyclub.example.com")

        for unsafeLabel in ["위험JS", "위험FILE", "위험TEL", "상대경로"] {
            let loc = nsString.range(of: unsafeLabel).location
            XCTAssertNotEqual(loc, NSNotFound)
            XCTAssertNil(rendered.attribute(.link, at: loc, effectiveRange: nil), "\(unsafeLabel) must not have .link")
        }
    }

    func testLinksWithBalancedParenthesesPreserveFullURLWithoutTrailingLeak() throws {
        let markdown = "[가이드](https://example.com/guide(v2)) 및 [위키](https://en.wikipedia.org/wiki/Swift_(programming_language)) 그리고 `[코드링크](https://example.com/ignored(1))`"
        let rendered = MarkdownRenderer.attributedString(
            from: markdown,
            linkColor: .systemBlue,
            compatibleWith: largeTraits
        )
        XCTAssertEqual(rendered.string, "가이드 및 위키 그리고 [코드링크](https://example.com/ignored(1))")

        let nsString = rendered.string as NSString
        let guideLoc = nsString.range(of: "가이드").location
        let guideURL = try XCTUnwrap(rendered.attribute(.link, at: guideLoc, effectiveRange: nil) as? URL)
        XCTAssertEqual(guideURL.absoluteString, "https://example.com/guide(v2)")

        let wikiLoc = nsString.range(of: "위키").location
        let wikiURL = try XCTUnwrap(rendered.attribute(.link, at: wikiLoc, effectiveRange: nil) as? URL)
        XCTAssertEqual(wikiURL.absoluteString, "https://en.wikipedia.org/wiki/Swift_(programming_language)")

        let codeLoc = nsString.range(of: "[코드링크]").location
        XCTAssertNil(rendered.attribute(.link, at: codeLoc, effectiveRange: nil))
    }

    func testDynamicTypeAccessibilityExtraLargeScalesFontsAndLineSpacing() throws {
        let markdown = "# 헤더\n본문 텍스트"
        let standard = MarkdownRenderer.attributedString(from: markdown, compatibleWith: largeTraits)
        let axl = MarkdownRenderer.attributedString(from: markdown, compatibleWith: axLargeTraits)

        let stdBodyLoc = (standard.string as NSString).range(of: "본문 텍스트").location
        let axlBodyLoc = (axl.string as NSString).range(of: "본문 텍스트").location

        let stdFont = try XCTUnwrap(standard.attribute(.font, at: stdBodyLoc, effectiveRange: nil) as? UIFont)
        let axlFont = try XCTUnwrap(axl.attribute(.font, at: axlBodyLoc, effectiveRange: nil) as? UIFont)
        let stdStyle = try XCTUnwrap(standard.attribute(.paragraphStyle, at: stdBodyLoc, effectiveRange: nil) as? NSParagraphStyle)
        let axlStyle = try XCTUnwrap(axl.attribute(.paragraphStyle, at: axlBodyLoc, effectiveRange: nil) as? NSParagraphStyle)

        XCTAssertGreaterThan(axlFont.pointSize, stdFont.pointSize)
        XCTAssertGreaterThan(axlStyle.lineSpacing, stdStyle.lineSpacing)
    }

    private func assertWeight(
        _ font: UIFont,
        equals expected: UIFont.Weight,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let traits = font.fontDescriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any]
        let rawWeight = try XCTUnwrap(traits?[.weight] as? CGFloat, file: file, line: line)
        XCTAssertEqual(rawWeight, expected.rawValue, accuracy: 0.01, file: file, line: line)
    }
}
