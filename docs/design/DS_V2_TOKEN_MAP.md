# Design System v2.0 source-to-native token map

Single Source of Truth: `StudyClub-PlusPlus/studyclub-engineering` (`frontend/packages/design/tokens.css`, `typography.css`, `buttons.css`).
This document maps Web Design System v2.0 CSS tokens to native iOS `AppTheme` tokens when `study.design-system` is ON. When `study.design-system` is OFF, `AppTheme.Palette` falls back to dynamic UIKit system colors and OS-adaptive appearance.

## Feature boundary

- `study.design-system` is `Ready` (default ON in Debug, Stage, and Release; persisted override applies after cold launch).
- `AppTheme` resolves `isStudyDesignSystemEnabled` once per process through `DevelopmentSettingsStore`.
- All v2.0 colors, typography roles, layout density constants, and corner radii live in `ios/studyclub/Presentation/Shared/AppTheme.swift`. Screen-specific raw HEX literals are prohibited.

## Color mapping (`tokens.css` → `AppTheme.Palette`)

### Brand & accent

| Web CSS variable | Hex | `AppTheme.Palette` token | OFF fallback | Notes |
|---|---|---|---|---|
| `--color-primary` | `#5267D8` | `accent` | `UIColor.systemIndigo` | Primary brand Cobalt |
| `--color-primary-hover` | `#485BCB` | `accentHover` | `UIColor.systemIndigo` | Pointer/hover emphasis |
| `--color-primary-active` | `#4053BF` | `accentPressed` | `UIColor.systemIndigo` | Active/pressed primary control |
| `--color-primary-dark` | `#344183` | `accentDark` | `UIColor.systemIndigo` | Tertiary button text / dark Cobalt; required for text/links over `elevatedSurface` or `accentTint` (`#E9ECFF`) |
| `--color-primary-light` | `#E9ECFF` | `accentTint` | `systemIndigo` (12% alpha) | Subtle brand surface & chip tint |
| `--color-highlight` | `#FF805C` | `highlight` | `UIColor.systemOrange` | Limited Tangerine highlight; never use as status color |
| `--color-on-primary` | `#FFFFFF` | `onAccent` | `UIColor.white` | Text/icon on `accent` |
| `--color-on-highlight` | `#282A43` | `onHighlight` | `UIColor.label` | Text/icon on `highlight` |

### Surfaces

| Web CSS variable | Hex | `AppTheme.Palette` token | OFF fallback | Notes |
|---|---|---|---|---|
| `--color-page-bg` | `#FBFCFF` | `canvas` | `UIColor.systemGroupedBackground` | Screen background |
| `--color-surface-raised` | `#FFFFFF` | `surface` | `UIColor.secondarySystemGroupedBackground` | Card / grouped row background |
| `--color-cloud` | `#F7F5FB` | `subtleSurface` | `UIColor.secondarySystemBackground` | Secondary grouped / quiet surface |
| `--color-disabled-bg` | `#EFF0F5` | `disabledSurface` | `UIColor.quaternarySystemFill` | Disabled control background |
| `--color-primary-light` | `#E9ECFF` | `elevatedSurface` | `UIColor.tertiarySystemGroupedBackground` | Pressed card highlight (`#282A43` & `#626476` both maintain WCAG AA contrast) |

### Text hierarchy

| Web CSS variable | Hex | `AppTheme.Palette` token | OFF fallback | Notes |
|---|---|---|---|---|
| `--color-ink` | `#282A43` | `primaryText` | `UIColor.label` | Headings, body, primary labels |
| `--color-text-secondary` | `#626476` | `secondaryText` | `UIColor.secondaryLabel` | Summaries, supporting metadata |
| `--color-text-muted` | `#6C6D7F` | `mutedText` | `UIColor.secondaryLabel` | Quiet helper labels |
| `--color-text-placeholder` | `#717384` | `placeholderText` | `UIColor.placeholderText` | Text field placeholders |
| `--color-text-tertiary` | `#9798A8` | `tertiaryText` | `UIColor.tertiaryLabel` | Decorative / disabled-only (`2.85:1` contrast; never use for essential body or timestamp copy) |
| `--color-disabled-fg` | `#77798A` | `disabledText` | `UIColor.tertiaryLabel` | Disabled control foreground |

### Borders

| Web CSS variable | Hex | `AppTheme.Palette` token | OFF fallback | Notes |
|---|---|---|---|---|
| `--color-border` | `#E2E1E9` | `border` | `UIColor.separator` | Card outline and dividers |
| `--color-border-strong` | `#8D90A3` | `borderStrong` | `UIColor.opaqueSeparator` | Emphasized input/control stroke |
| `--color-border-interactive` | `#7A8BD8` | `borderInteractive` | `UIColor.systemIndigo` | Focused / active interactive border |
| `--color-button-secondary-border` | `#CBCFE5` | `secondaryButtonBorder` | `UIColor.separator` | Secondary button outline |

### Semantic status pairs (`AppTheme.Palette.Tone`)

| Web CSS variables | Background / Foreground | `AppTheme.Palette` token | OFF fallback (bg / fg) | Notes |
|---|---|---|---|---|
| `--color-success-bg` / `--color-success-fg` | `#E6F4EC` / `#357553` | `success` | `systemGreen` (14% / 100%) | Recruiting / positive feedback |
| `--color-warning-bg` / `--color-warning-fg` | `#FFF1D8` / `#8A5D18` | `warning` | `systemOrange` (14% / 100%) | Closing soon / caution |
| `--color-danger-bg` / `--color-danger-fg` | `#FCE9E6` / `#A94740` | `danger` (`error` = `danger.foreground`) | `systemRed` (14% / 100%) | Errors, validation, destructive actions (`#A94740` satisfies WCAG AA on `#FFFFFF`, `#FBFCFF`, and `#FCE9E6`) |
| `--color-info-bg` / `--color-info-fg` | `#E4F0F5` / `#356F86` | `info` | `systemBlue` (14% / 100%) | In-progress / informational state |
| `--color-neutral-bg` / `--color-neutral-fg` | `#F0EFF4` / `#696A7C` | `neutral` | `secondarySystemFill` / `secondaryLabel` | Closed / ended / neutral badge |

## Typography mapping (`typography.css` → `AppTheme.Typography`)

Web v2.0 uses `Pretendard` with desktop/web `rem` sizing and weights strictly restricted to `400`, `500`, and `600`. On iOS, `AppTheme.Typography` uses SF / Apple SD Gothic Neo system fonts calibrated for Korean mobile readability, scaled with `UIFontMetrics` for Dynamic Type support:

| `AppTheme.Typography` role | Base size | Weight (v2.0) | `UIFont.TextStyle` | Web counterpart / iOS usage |
|---|---|---|---|---|
| `detailTitle` | `22pt` | `.semibold` (`600`) | `.title2` | `type-headline-sm` mobile adaptation; detail screen study title |
| `pageHeading` | `20pt` | `.semibold` (`600`) | `.title3` | `type-title-lg`; inline page / section header |
| `sectionTitle` | `16pt` | `.semibold` (`600`) | `.headline` | Section headings (`커리큘럼`, form groups) |
| `cardTitle` | `16pt` | `.semibold` (`600`) | `.headline` | Feed/search study card title |
| `body` | `15pt` | `.regular` (`400`) | `.subheadline` | `type-body-md` mobile adaptation; primary prose |
| `bodySmall` (`summary` alias) | `14pt` | `.regular` (`400`) | `.footnote` | `type-body-sm`; card summary and compact descriptions |
| `helper` | `13pt` | `.regular` (`400`) | `.footnote` | Validation hints, secondary guidance |
| `caption` | `12pt` | `.regular` (`400`) | `.caption1` | Quiet captions, timestamps |
| `meta` | `12pt` | `.medium` (`500`) | `.caption1` | `type-label-sm`; status tags, category/member metadata |
| `buttonLabel` | `15pt` | `.semibold` (`600`) | `.subheadline` | `type-label-lg` mobile adaptation; primary/secondary button labels |

Multi-line Korean prose uses `AppTheme.Typography.attributedProse(_:role:color:lineSpacing:alignment:compatibleWith:)` with `5pt` base `lineSpacing` (~1.5x line height for 15pt body, scaled via `UIFontMetrics`) and `.hangulWordPriority` line breaking (matching CSS `word-break: keep-all`). Because it returns a snapshot for the supplied `traitCollection`, callers must regenerate it from source text when `preferredContentSizeCategory` changes.

## Layout & radius mapping (`tokens.css` / `buttons.css` → `AppTheme.Layout`, `Spacing`, `Radius`)

| Web CSS token | Web value | iOS `AppTheme` token | iOS value | Notes |
|---|---|---|---|---|
| `--spacing` (`4px` grid) | `4px` base | `Spacing` | `4, 8, 12, 16, 20, 24, 32` | `xSmall`..`xxLarge` preserved |
| Mobile container gutter | `16px` | `Layout.screenHorizontal` | `16pt` | Outer screen inset |
| Mobile card padding | `16px` | `Layout.cardPadding` | `16pt` | Standard card inner padding |
| Section gap | `16px` | `Layout.sectionGap` | `16pt` | Vertical spacing between sections |
| `.sc-button[data-size='lg']` height | `48px` | `Layout.controlHeight` | `48pt` | Minimum height (`minHeight`) for primary buttons/inputs (`>=44pt` HIG); expands with Dynamic Type |
| Coarse pointer min target | `44px` | `Layout.compactControlHeight` | `44pt` | Minimum height (`minHeight`) for compact buttons/rows; expands with Dynamic Type |
| Prose max width (`type-prose`) | `min(65ch, 40ic)` | `Layout.readableMaxWidth` | `560pt` | Readable width cap on iPad / regular width |
| `--radius-control` / `--radius-chip` | `8px` | `Radius.control` | `8pt` | Inputs, chips, tags |
| `--radius-button-lg` | `10px` | `Radius.button` | `10pt` | Primary/secondary buttons (`48pt` height) |
| `--radius-card` | `16px` | `Radius.card` | `16pt` | Study cards and grouped surfaces |
| `--radius-modal` | `24px` | `Radius.modal` | `20pt` | Mobile sheet / modal corner radius |
| `--radius-pill` | `9999px` | `Radius.pill` / `capsule(forHeight:)` | `9999` / `height / 2` | Use `capsule(forHeight:)` for `CALayer.cornerRadius` |

## Exclusions

- Web elevation box-shadows (`--shadow-xs`..`--shadow-card`), hover lift (`translateY(-1px)`), and CSS focus rings (`--ring`) are excluded in favor of crisp 1px borders, `elevatedSurface` pressed fill, and native UIKit focus/highlight behavior.
- Web font family declarations (`Pretendard`), `rem` units, and desktop display sizes (`type-display-*`, `type-headline-lg/md`) are excluded on iOS.
- Web chart categorical tokens (`--color-chart-*`) and attendance heatmap tokens (`--color-heat-*`) are excluded until a chart/calendar UI consumes them.
