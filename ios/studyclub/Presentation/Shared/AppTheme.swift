import UIKit

enum AppTheme {
    // Resolve once per process; toggling/resetting flags or rebuilding the root
    // must not mix palettes and layouts. Changes apply after a cold relaunch.
    static let isStudyDesignSystemEnabled = DevelopmentSettingsStore()
        .isEnabled(FeatureFlag.studyDesignSystem.definition)

    enum Palette {
        struct Tone: Equatable {
            let background: UIColor
            let foreground: UIColor
        }

        struct Scheme {
            let accent: UIColor
            let accentHover: UIColor
            let accentPressed: UIColor
            let accentDark: UIColor
            let accentTint: UIColor
            let highlight: UIColor
            let onAccent: UIColor
            let onHighlight: UIColor

            let canvas: UIColor
            let surface: UIColor
            let subtleSurface: UIColor
            let disabledSurface: UIColor
            let elevatedSurface: UIColor

            let primaryText: UIColor
            let secondaryText: UIColor
            let mutedText: UIColor
            let placeholderText: UIColor
            let tertiaryText: UIColor
            let disabledText: UIColor

            let border: UIColor
            let borderStrong: UIColor
            let borderInteractive: UIColor
            let secondaryButtonBorder: UIColor

            let success: Tone
            let warning: Tone
            let danger: Tone
            let info: Tone
            let neutral: Tone

            var error: UIColor { danger.foreground }
        }

        private static let current = scheme(isDesignSystemEnabled: isStudyDesignSystemEnabled)

        static let accent = current.accent
        static let accentHover = current.accentHover
        static let accentPressed = current.accentPressed
        /// Text or links placed over `elevatedSurface` / `accentTint` (`#E9ECFF`) must use `accentDark` (`#344183`) rather than `accent` (`#5267D8`, 4.17:1).
        static let accentDark = current.accentDark
        static let accentTint = current.accentTint
        static let highlight = current.highlight
        static let onAccent = current.onAccent
        static let onHighlight = current.onHighlight

        static let canvas = current.canvas
        static let surface = current.surface
        static let subtleSurface = current.subtleSurface
        static let disabledSurface = current.disabledSurface
        /// Pressed card / subtle accent surface (`#E9ECFF`). Pair interactive text with `accentDark`, or use `primaryText` / `secondaryText`.
        static let elevatedSurface = current.elevatedSurface

        static let primaryText = current.primaryText
        static let secondaryText = current.secondaryText
        static let mutedText = current.mutedText
        static let placeholderText = current.placeholderText
        /// Decorative or disabled-only text (`#9798A8`, 2.85:1 on white/canvas). Never use for essential body or timestamp copy.
        static let tertiaryText = current.tertiaryText
        static let disabledText = current.disabledText

        static let border = current.border
        static let borderStrong = current.borderStrong
        static let borderInteractive = current.borderInteractive
        static let secondaryButtonBorder = current.secondaryButtonBorder

        static let success = current.success
        static let warning = current.warning
        static let danger = current.danger
        static let info = current.info
        static let neutral = current.neutral
        static let error = current.error

        /// Resolves either the StudyClub Design System v2.0 palette or the system fallback scheme.
        static func scheme(isDesignSystemEnabled: Bool) -> Scheme {
            guard isDesignSystemEnabled else {
                return Scheme(
                    accent: UIColor.systemIndigo,
                    accentHover: UIColor.systemIndigo,
                    accentPressed: UIColor.systemIndigo,
                    accentDark: UIColor.systemIndigo,
                    accentTint: UIColor.systemIndigo.withAlphaComponent(0.12),
                    highlight: UIColor.systemOrange,
                    onAccent: UIColor.white,
                    onHighlight: UIColor.label,
                    canvas: UIColor.systemGroupedBackground,
                    surface: UIColor.secondarySystemGroupedBackground,
                    subtleSurface: UIColor.secondarySystemBackground,
                    disabledSurface: UIColor.quaternarySystemFill,
                    elevatedSurface: UIColor.tertiarySystemGroupedBackground,
                    primaryText: UIColor.label,
                    secondaryText: UIColor.secondaryLabel,
                    mutedText: UIColor.secondaryLabel,
                    placeholderText: UIColor.placeholderText,
                    tertiaryText: UIColor.tertiaryLabel,
                    disabledText: UIColor.tertiaryLabel,
                    border: UIColor.separator,
                    borderStrong: UIColor.opaqueSeparator,
                    borderInteractive: UIColor.systemIndigo,
                    secondaryButtonBorder: UIColor.separator,
                    success: Tone(
                        background: UIColor.systemGreen.withAlphaComponent(0.14),
                        foreground: UIColor.systemGreen
                    ),
                    warning: Tone(
                        background: UIColor.systemOrange.withAlphaComponent(0.14),
                        foreground: UIColor.systemOrange
                    ),
                    danger: Tone(
                        background: UIColor.systemRed.withAlphaComponent(0.14),
                        foreground: UIColor.systemRed
                    ),
                    info: Tone(
                        background: UIColor.systemBlue.withAlphaComponent(0.14),
                        foreground: UIColor.systemBlue
                    ),
                    neutral: Tone(
                        background: UIColor.secondarySystemFill,
                        foreground: UIColor.secondaryLabel
                    )
                )
            }

            return Scheme(
                accent: color(0x5267D8),
                accentHover: color(0x485BCB),
                accentPressed: color(0x4053BF),
                accentDark: color(0x344183),
                accentTint: color(0xE9ECFF),
                highlight: color(0xFF805C),
                onAccent: color(0xFFFFFF),
                onHighlight: color(0x282A43),
                canvas: color(0xFBFCFF),
                surface: color(0xFFFFFF),
                subtleSurface: color(0xF7F5FB),
                disabledSurface: color(0xEFF0F5),
                elevatedSurface: color(0xE9ECFF),
                primaryText: color(0x282A43),
                secondaryText: color(0x626476),
                mutedText: color(0x6C6D7F),
                placeholderText: color(0x717384),
                tertiaryText: color(0x9798A8),
                disabledText: color(0x77798A),
                border: color(0xE2E1E9),
                borderStrong: color(0x8D90A3),
                borderInteractive: color(0x7A8BD8),
                secondaryButtonBorder: color(0xCBCFE5),
                success: Tone(background: color(0xE6F4EC), foreground: color(0x357553)),
                warning: Tone(background: color(0xFFF1D8), foreground: color(0x8A5D18)),
                danger: Tone(background: color(0xFCE9E6), foreground: color(0xA94740)),
                info: Tone(background: color(0xE4F0F5), foreground: color(0x356F86)),
                neutral: Tone(background: color(0xF0EFF4), foreground: color(0x696A7C))
            )
        }

        private static func color(_ hex: UInt32) -> UIColor {
            UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        }
    }

    enum Typography {
        enum Role: CaseIterable {
            case detailTitle
            case pageHeading
            case sectionTitle
            case cardTitle
            case body
            case bodySmall
            case helper
            case caption
            case meta
            case buttonLabel

            var baseSize: CGFloat {
                switch self {
                case .detailTitle: 22
                case .pageHeading: 20
                case .sectionTitle, .cardTitle: 16
                case .body, .buttonLabel: 15
                case .bodySmall: 14
                case .helper: 13
                case .caption, .meta: 12
                }
            }

            // Design System v2.0 strictly restricts weights to 400 / 500 / 600.
            var weight: UIFont.Weight {
                switch self {
                case .detailTitle, .pageHeading, .sectionTitle, .cardTitle, .buttonLabel:
                    .semibold
                case .meta:
                    .medium
                case .body, .bodySmall, .helper, .caption:
                    .regular
                }
            }

            var textStyle: UIFont.TextStyle {
                switch self {
                case .detailTitle: .title2
                case .pageHeading: .title3
                case .sectionTitle, .cardTitle: .headline
                case .body, .buttonLabel: .subheadline
                case .bodySmall, .helper: .footnote
                case .caption, .meta: .caption1
                }
            }
        }

        static var detailTitle: UIFont { font(.detailTitle) }
        static var pageHeading: UIFont { font(.pageHeading) }
        static var sectionTitle: UIFont { font(.sectionTitle) }
        static var cardTitle: UIFont { font(.cardTitle) }
        static var body: UIFont { font(.body) }
        static var bodySmall: UIFont { font(.bodySmall) }
        static var summary: UIFont { font(.bodySmall) }
        static var helper: UIFont { font(.helper) }
        static var caption: UIFont { font(.caption) }
        static var meta: UIFont { font(.meta) }
        static var buttonLabel: UIFont { font(.buttonLabel) }

        /// Returns a Dynamic Type-scaled font calibrated for Korean mobile hierarchy.
        static func font(_ role: Role, compatibleWith traitCollection: UITraitCollection? = nil) -> UIFont {
            let baseFont = UIFont.systemFont(ofSize: role.baseSize, weight: role.weight)
            return UIFontMetrics(forTextStyle: role.textStyle)
                .scaledFont(for: baseFont, compatibleWith: traitCollection)
        }

        /// Builds multi-line Korean prose with scaled line spacing and Hangul word-priority wrapping.
        ///
        /// Note: Returns a static `NSAttributedString` snapshot for the provided `traitCollection`.
        /// Unlike `UILabel.font` with `adjustsFontForContentSizeCategory`, callers must regenerate
        /// this attributed string from source text when `preferredContentSizeCategory` changes.
        static func attributedProse(
            _ text: String,
            role: Role = .body,
            color: UIColor = Palette.primaryText,
            lineSpacing: CGFloat = 5,
            alignment: NSTextAlignment = .natural,
            compatibleWith traitCollection: UITraitCollection? = nil
        ) -> NSAttributedString {
            let scaledFont = font(role, compatibleWith: traitCollection)
            let scaledSpacing = UIFontMetrics(forTextStyle: role.textStyle)
                .scaledValue(for: lineSpacing, compatibleWith: traitCollection)
            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.lineSpacing = scaledSpacing
            paragraphStyle.alignment = alignment
            paragraphStyle.lineBreakStrategy = .hangulWordPriority
            return NSAttributedString(
                string: text,
                attributes: [
                    .font: scaledFont,
                    .foregroundColor: color,
                    .paragraphStyle: paragraphStyle
                ]
            )
        }

        /// Applies a typography role using `label.traitCollection` and enables automatic Dynamic Type adjustment.
        static func apply(
            _ role: Role,
            to label: UILabel,
            color: UIColor? = nil,
            numberOfLines: Int = 0
        ) {
            label.font = font(role, compatibleWith: label.traitCollection)
            label.adjustsFontForContentSizeCategory = true
            label.numberOfLines = numberOfLines
            if let color {
                label.textColor = color
            }
        }
    }

    enum Spacing {
        static let xSmall: CGFloat = 4
        static let small: CGFloat = 8
        static let medium: CGFloat = 12
        static let regular: CGFloat = 16
        static let large: CGFloat = 20
        static let xLarge: CGFloat = 24
        static let xxLarge: CGFloat = 32
    }

    enum Layout {
        static let screenHorizontal: CGFloat = 16
        static let cardPadding: CGFloat = 16
        static let sectionGap: CGFloat = 16
        /// Minimum height for primary controls (`>= 44pt` HIG); allow expansion with Dynamic Type.
        static let controlHeight: CGFloat = 48
        /// Minimum height for compact controls and rows (`44pt` HIG touch target); allow expansion with Dynamic Type.
        static let compactControlHeight: CGFloat = 44
        static let readableMaxWidth: CGFloat = 560
    }

    enum Radius {
        static let control: CGFloat = 8
        static let button: CGFloat = 10
        static let card: CGFloat = 16
        static let modal: CGFloat = 20
        static let pill: CGFloat = 9999

        static func capsule(forHeight height: CGFloat) -> CGFloat {
            height / 2
        }
    }
}
