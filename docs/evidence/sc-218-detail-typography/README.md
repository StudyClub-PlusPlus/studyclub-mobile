# SC-218 Detail Typography & Rhythm · Visual Evidence

- Branch: `junsu/sc-218` (branched from `origin/main` `bef4988`)
- Simulator: `iPhone 17` / `iOS 27.2` (`C2C51011-7CBA-4989-AF20-D06861DFC118`)
- Build / Mode: `Debug` (`life.studyclub.stage`), `MockRepository`, `study.design-system` ON (default)
- XCTest: `xcodebuild test -project ios/studyclub.xcodeproj -scheme studyclub -configuration Debug -destination 'platform=iOS Simulator,id=C2C51011-7CBA-4989-AF20-D06861DFC118' -parallel-testing-enabled NO` — **258/258 passed, 0 failures** (including 4 tests in `DetailTypographyLayoutTests`)
- Builds: `Stage` and `Release` Simulator builds both `BUILD SUCCEEDED`

## Scope Note

This PR (`#218`, PR 3 of 4, child of `#212`) refactors `DetailViewController` typography hierarchy (`meta`, `detailTitle`, `bodySmall`, `sectionTitle`, `attributedProse` with `.body` + `.hangulWordPriority`), registers `UITraitPreferredContentSizeCategory` trait changes so `descriptionLabel` and `curriculumLabel` regenerate `attributedProse` live when Dynamic Type size changes, and tightens outer margins (`16pt` horizontal, `20pt` top, `24pt` bottom) and vertical stack rhythm (`16pt + 16pt` around `divider`, `4pt` metadata-to-schedule, `8pt` curriculumTitle-to-curriculum).

### `study.design-system` ON/OFF Boundary

- **Unified across ON & OFF**: Korean mobile-calibrated `AppTheme.Typography` (`22pt` / `16pt` / `15pt` + `attributedProse` with scaled `lineSpacing` and `.hangulWordPriority`) applies uniformly in both modes.
- **Preserved in OFF**: `study.design-system` OFF retains the legacy dynamic system palette (`AppTheme.Palette.scheme(isDesignSystemEnabled: false)`), legacy `InsetLabel` category badge styling (`1` line, `accent` 10% tint), legacy outer margins (`20pt` horizontal, `24pt` top, `32pt` bottom), legacy `divider` spacing (`24pt + 24pt`), and always-visible `divider` behavior (`DetailTypographyLayoutTests.testDesignSystemOFFPreservesLegacyMarginsBadgeAndSystemPaletteWithUnifiedTypography`).

## Live Debug Simulator Captures

All captures were taken from the installed Debug app (`life.studyclub.stage`) navigated from Main list cards via background `AXPress` (`Device Hub`) and `xcrun simctl ui ... content_size` transitions.

| Screen / State | Provenance | Capture |
|---|---|---|
| Study Detail (`.large`) | Debug Mock guest (`01-detail-large.png`) — tapped first card (`UIKit 아키텍처 같이 읽기`), `detailTitle` 22pt Semibold, `16pt` horizontal margins, `16pt + 16pt` divider rhythm, Korean `attributedProse` | ![Study detail large](01-detail-large.png) |
| Study Detail (`.accessibilityExtraLarge`) | Debug Mock guest (`02-detail-ax-extra-large.png`) — live `xcrun simctl ui content_size accessibility-extra-large` on screen; `registerForTraitChanges` regenerated `descriptionLabel` and `curriculumLabel` `attributedProse` with scaled font & lineSpacing and zero clipping | ![Study detail AX extra large](02-detail-ax-extra-large.png) |
| Study Detail (second study, `.large`) | Debug Mock guest (`03-detail-second-study.png`) — navigated back and tapped second card (`알고리즘 문제 풀이`), verified `모집 마감` metadata wrapping and prose rhythm | ![Study detail second study](03-detail-second-study.png) |
