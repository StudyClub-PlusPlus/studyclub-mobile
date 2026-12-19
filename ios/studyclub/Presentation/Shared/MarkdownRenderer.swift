import UIKit

/// Lightweight markdown-to-attributed-string renderer aligned with web `MarkdownLite`.
/// Supports headings (`#`–`######`), unordered/ordered lists, fenced code blocks, blank-line paragraph breaks,
/// bold (`**`/`__`), italic (`*`/`_`), strikethrough (`~~`), inline code, and `http://`/`https://` links.
enum MarkdownRenderer {
    private static let headingRegex = try! NSRegularExpression(pattern: #"^(#{1,6})\s+(.*)$"#)
    private static let orderedRegex = try! NSRegularExpression(pattern: #"^\d+\.\s+(.*)$"#)
    private static let unorderedRegex = try! NSRegularExpression(pattern: #"^[-*+]\s+(.*)$"#)
    private static let inlineRegex = try! NSRegularExpression(
        pattern: #"`([^`]+)`|\*\*([^*]+)\*\*|__([^_]+)__|~~([^~]+)~~|\*([^*]+)\*|_([^_]+)_"#
    )

    static func attributedString(
        from markdown: String,
        role: AppTheme.Typography.Role = .body,
        textColor: UIColor = AppTheme.Palette.primaryText,
        linkColor: UIColor = AppTheme.Palette.accent,
        codeBackgroundColor: UIColor = AppTheme.Palette.subtleSurface,
        lineSpacing: CGFloat = 5,
        compatibleWith traitCollection: UITraitCollection? = nil
    ) -> NSAttributedString {
        let normalized = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n")

        let baseFont = AppTheme.Typography.font(role, compatibleWith: traitCollection)
        let codeFontSize = AppTheme.Typography.font(.bodySmall, compatibleWith: traitCollection).pointSize
        let codeFont = UIFont.monospacedSystemFont(ofSize: codeFontSize, weight: .regular)
        let metrics = UIFontMetrics(forTextStyle: role.textStyle)
        let scaledLineSpacing = metrics.scaledValue(for: lineSpacing, compatibleWith: traitCollection)
        let bulletIndent = metrics.scaledValue(for: 16, compatibleWith: traitCollection)
        let orderedIndent = metrics.scaledValue(for: 22, compatibleWith: traitCollection)

        enum Block {
            case paragraph(NSAttributedString)
            case blank
        }

        var blocks: [Block] = []
        var codeBuffer: [String]?
        var orderedIndex = 0
        var hasContent = false

        func flushCodeBlock(_ buffer: [String]) {
            let content = buffer.joined(separator: "\n")
            let style = makeParagraphStyle(lineSpacing: scaledLineSpacing)
            let attr = NSAttributedString(
                string: content,
                attributes: [
                    .font: codeFont,
                    .foregroundColor: textColor,
                    .backgroundColor: codeBackgroundColor,
                    .paragraphStyle: style
                ]
            )
            blocks.append(.paragraph(attr))
            hasContent = true
        }

        for line in lines {
            if line.hasPrefix("```") {
                if let buffer = codeBuffer {
                    flushCodeBlock(buffer)
                    codeBuffer = nil
                } else {
                    orderedIndex = 0
                    codeBuffer = []
                }
                continue
            }

            if codeBuffer != nil {
                codeBuffer?.append(line)
                continue
            }

            if let headingMatch = firstMatch(headingRegex, in: line) {
                orderedIndex = 0
                let level = rangeString(headingMatch, at: 1, in: line).count
                let content = rangeString(headingMatch, at: 2, in: line)
                let headingFont = headingFont(forLevel: level, compatibleWith: traitCollection)
                let style = makeParagraphStyle(lineSpacing: scaledLineSpacing)
                let attr = formatInline(
                    content,
                    baseFont: headingFont,
                    codeFont: codeFont,
                    textColor: textColor,
                    linkColor: linkColor,
                    codeBackgroundColor: codeBackgroundColor,
                    paragraphStyle: style
                )
                blocks.append(.paragraph(attr))
                hasContent = true
                continue
            }

            if let orderedMatch = firstMatch(orderedRegex, in: line) {
                orderedIndex += 1
                let content = rangeString(orderedMatch, at: 1, in: line)
                let style = makeParagraphStyle(lineSpacing: scaledLineSpacing, hangingIndent: orderedIndent)
                let item = NSMutableAttributedString(
                    string: "\(orderedIndex).\t",
                    attributes: [
                        .font: baseFont,
                        .foregroundColor: textColor,
                        .paragraphStyle: style
                    ]
                )
                item.append(
                    formatInline(
                        content,
                        baseFont: baseFont,
                        codeFont: codeFont,
                        textColor: textColor,
                        linkColor: linkColor,
                        codeBackgroundColor: codeBackgroundColor,
                        paragraphStyle: style
                    )
                )
                blocks.append(.paragraph(item))
                hasContent = true
                continue
            }

            if let unorderedMatch = firstMatch(unorderedRegex, in: line) {
                orderedIndex = 0
                let content = rangeString(unorderedMatch, at: 1, in: line)
                let style = makeParagraphStyle(lineSpacing: scaledLineSpacing, hangingIndent: bulletIndent)
                let item = NSMutableAttributedString(
                    string: "•\t",
                    attributes: [
                        .font: baseFont,
                        .foregroundColor: textColor,
                        .paragraphStyle: style
                    ]
                )
                item.append(
                    formatInline(
                        content,
                        baseFont: baseFont,
                        codeFont: codeFont,
                        textColor: textColor,
                        linkColor: linkColor,
                        codeBackgroundColor: codeBackgroundColor,
                        paragraphStyle: style
                    )
                )
                blocks.append(.paragraph(item))
                hasContent = true
                continue
            }

            orderedIndex = 0
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                if hasContent, case .paragraph = blocks.last {
                    blocks.append(.blank)
                }
                continue
            }

            let style = makeParagraphStyle(lineSpacing: scaledLineSpacing)
            let attr = formatInline(
                line,
                baseFont: baseFont,
                codeFont: codeFont,
                textColor: textColor,
                linkColor: linkColor,
                codeBackgroundColor: codeBackgroundColor,
                paragraphStyle: style
            )
            blocks.append(.paragraph(attr))
            hasContent = true
        }

        if let unclosedCode = codeBuffer {
            flushCodeBlock(unclosedCode)
        }

        while case .blank = blocks.last {
            blocks.removeLast()
        }

        let result = NSMutableAttributedString()
        let blankBreak = NSAttributedString(
            string: "\n",
            attributes: [
                .font: baseFont,
                .foregroundColor: textColor,
                .paragraphStyle: makeParagraphStyle(lineSpacing: scaledLineSpacing)
            ]
        )

        for (index, block) in blocks.enumerated() {
            if index > 0 {
                result.append(blankBreak)
            }
            if case let .paragraph(content) = block {
                result.append(content)
            }
        }
        return result
    }

    static func safeHTTPURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.isEmpty
        else {
            return nil
        }
        return url
    }

    private static func headingFont(forLevel level: Int, compatibleWith traitCollection: UITraitCollection?) -> UIFont {
        switch level {
        case 1, 2:
            AppTheme.Typography.font(.sectionTitle, compatibleWith: traitCollection)
        case 3...5:
            AppTheme.Typography.font(.cardTitle, compatibleWith: traitCollection)
        default:
            UIFont.systemFont(
                ofSize: AppTheme.Typography.font(.body, compatibleWith: traitCollection).pointSize,
                weight: .medium
            )
        }
    }

    private static func makeParagraphStyle(
        lineSpacing: CGFloat,
        hangingIndent: CGFloat? = nil
    ) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing
        style.alignment = .natural
        style.lineBreakStrategy = .hangulWordPriority
        if let hangingIndent {
            style.headIndent = hangingIndent
            style.tabStops = [NSTextTab(textAlignment: .left, location: hangingIndent)]
        }
        return style
    }

    private struct BalancedLink {
        let range: NSRange
        let isImage: Bool
        let label: String
        let rawURL: String
    }

    private static func findBalancedBracketLink(
        in nsText: NSString,
        from start: Int,
        before limit: Int
    ) -> BalancedLink? {
        var idx = start
        while idx < limit {
            let ch = nsText.character(at: idx)
            guard ch == 0x5B else { // '['
                idx += 1
                continue
            }
            let isImage = idx > start && nsText.character(at: idx - 1) == 0x21 // '!'
            let fullStart = isImage ? idx - 1 : idx

            // Scan label up to matching ']' without crossing newline or another '['
            var closeBracket = idx + 1
            var foundCloseBracket = false
            while closeBracket < nsText.length {
                let c = nsText.character(at: closeBracket)
                if c == 0x5D { // ']'
                    foundCloseBracket = true
                    break
                }
                if c == 0x0A || c == 0x5B { // '\n' or '['
                    break
                }
                closeBracket += 1
            }

            guard foundCloseBracket,
                  closeBracket + 1 < nsText.length,
                  nsText.character(at: closeBracket + 1) == 0x28 else { // '('
                idx += 1
                continue
            }

            let labelRange = NSRange(location: idx + 1, length: closeBracket - (idx + 1))
            let label = nsText.substring(with: labelRange)
            if !isImage && label.isEmpty {
                idx += 1
                continue
            }

            // Scan URL with balanced parentheses
            let urlStart = closeBracket + 2
            var cursor = urlStart
            var depth = 1
            var foundCloseParen = false
            while cursor < nsText.length {
                let c = nsText.character(at: cursor)
                if c == 0x28 { // '('
                    depth += 1
                } else if c == 0x29 { // ')'
                    depth -= 1
                    if depth == 0 {
                        foundCloseParen = true
                        break
                    }
                } else if c == 0x0A { // '\n'
                    break
                }
                cursor += 1
            }

            guard foundCloseParen else {
                idx += 1
                continue
            }

            let rawURL = nsText.substring(with: NSRange(location: urlStart, length: cursor - urlStart))
            if rawURL.isEmpty {
                idx += 1
                continue
            }

            return BalancedLink(
                range: NSRange(location: fullStart, length: (cursor + 1) - fullStart),
                isImage: isImage,
                label: label,
                rawURL: rawURL
            )
        }
        return nil
    }

    private static func formatInline(
        _ text: String,
        baseFont: UIFont,
        codeFont: UIFont,
        textColor: UIColor,
        linkColor: UIColor,
        codeBackgroundColor: UIColor,
        paragraphStyle: NSParagraphStyle
    ) -> NSAttributedString {
        let baseAttributes: [NSAttributedString.Key: Any] = [
            .font: baseFont,
            .foregroundColor: textColor,
            .paragraphStyle: paragraphStyle
        ]
        let nsText = text as NSString
        let result = NSMutableAttributedString()
        var cursor = 0

        while cursor < nsText.length {
            let searchRange = NSRange(location: cursor, length: nsText.length - cursor)
            let regexMatch = inlineRegex.firstMatch(in: text, range: searchRange)
            let linkLimit = regexMatch?.range.location ?? nsText.length
            let linkMatch = findBalancedBracketLink(in: nsText, from: cursor, before: linkLimit)

            if let linkMatch {
                if linkMatch.range.location > cursor {
                    let plain = nsText.substring(
                        with: NSRange(location: cursor, length: linkMatch.range.location - cursor)
                    )
                    result.append(NSAttributedString(string: plain, attributes: baseAttributes))
                }
                if linkMatch.isImage {
                    if !linkMatch.label.isEmpty {
                        result.append(NSAttributedString(string: linkMatch.label, attributes: baseAttributes))
                    }
                } else if let safeURL = safeHTTPURL(from: linkMatch.rawURL) {
                    var linkAttributes = baseAttributes
                    linkAttributes[.link] = safeURL
                    linkAttributes[.foregroundColor] = linkColor
                    linkAttributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
                    result.append(NSAttributedString(string: linkMatch.label, attributes: linkAttributes))
                } else {
                    result.append(NSAttributedString(string: linkMatch.label, attributes: baseAttributes))
                }
                cursor = linkMatch.range.location + linkMatch.range.length
            } else if let match = regexMatch {
                if match.range.location > cursor {
                    let plain = nsText.substring(
                        with: NSRange(location: cursor, length: match.range.location - cursor)
                    )
                    result.append(NSAttributedString(string: plain, attributes: baseAttributes))
                }

                if match.range(at: 1).location != NSNotFound {
                    let code = nsText.substring(with: match.range(at: 1))
                    var codeAttributes = baseAttributes
                    codeAttributes[.font] = codeFont
                    codeAttributes[.backgroundColor] = codeBackgroundColor
                    result.append(NSAttributedString(string: code, attributes: codeAttributes))
                } else if match.range(at: 2).location != NSNotFound || match.range(at: 3).location != NSNotFound {
                    let groupIndex = match.range(at: 2).location != NSNotFound ? 2 : 3
                    let content = nsText.substring(with: match.range(at: groupIndex))
                    var boldAttributes = baseAttributes
                    boldAttributes[.font] = semiboldFont(from: baseFont)
                    result.append(NSAttributedString(string: content, attributes: boldAttributes))
                } else if match.range(at: 4).location != NSNotFound {
                    let content = nsText.substring(with: match.range(at: 4))
                    var strikeAttributes = baseAttributes
                    strikeAttributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                    result.append(NSAttributedString(string: content, attributes: strikeAttributes))
                } else {
                    let groupIndex = match.range(at: 5).location != NSNotFound ? 5 : 6
                    let content = nsText.substring(with: match.range(at: groupIndex))
                    var italicAttributes = baseAttributes
                    italicAttributes[.font] = italicFont(from: baseFont)
                    result.append(NSAttributedString(string: content, attributes: italicAttributes))
                }

                cursor = match.range.location + match.range.length
            } else {
                let tail = nsText.substring(from: cursor)
                result.append(NSAttributedString(string: tail, attributes: baseAttributes))
                break
            }
        }

        return result
    }

    private static func semiboldFont(from baseFont: UIFont) -> UIFont {
        let isItalic = baseFont.fontDescriptor.symbolicTraits.contains(.traitItalic)
        let semibold = UIFont.systemFont(ofSize: baseFont.pointSize, weight: .semibold)
        guard isItalic,
              let descriptor = semibold.fontDescriptor.withSymbolicTraits(
                  semibold.fontDescriptor.symbolicTraits.union(.traitItalic)
              )
        else {
            return semibold
        }
        return UIFont(descriptor: descriptor, size: baseFont.pointSize)
    }

    private static func italicFont(from baseFont: UIFont) -> UIFont {
        let traits = baseFont.fontDescriptor.symbolicTraits.union(.traitItalic)
        guard let descriptor = baseFont.fontDescriptor.withSymbolicTraits(traits) else {
            return UIFont.italicSystemFont(ofSize: baseFont.pointSize)
        }
        return UIFont(descriptor: descriptor, size: baseFont.pointSize)
    }

    private static func firstMatch(_ regex: NSRegularExpression, in string: String) -> NSTextCheckingResult? {
        let range = NSRange(location: 0, length: (string as NSString).length)
        return regex.firstMatch(in: string, range: range)
    }

    private static func rangeString(_ match: NSTextCheckingResult, at index: Int, in string: String) -> String {
        let range = match.range(at: index)
        guard range.location != NSNotFound else { return "" }
        return (string as NSString).substring(with: range)
    }
}
