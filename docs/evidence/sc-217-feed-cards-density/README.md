# SC-217 Feed, Search, MyStudies Cards & State Views Density · Visual Evidence

- Branch: `junsu/sc-217` (branched from `origin/main` `bef4988`)
- Simulator: `iPhone 17` / `iOS 27.2` (`C2C51011-7CBA-4989-AF20-D06861DFC118`, headless CoreSimulator)
- Build / Mode: `Debug` (`life.studyclub.stage`), `MockRepository` (default), `study.design-system` ON (default)
- XCTest: `xcodebuild test ... -parallel-testing-enabled NO` — **260/260 passed, 0 failures** (including 6 new tests in `FeedCardsDensityTests`)
- Builds: `Stage` and `Release` Simulator builds both `BUILD SUCCEEDED`

## Scope & Top Chrome Decision

This PR (`#217`, PR 2 of 4) applies Design System v2.0 typography, layout density, and spacing tokens across `StudyCardCell`, `MainViewController`, `MyStudiesListViewController`, `SearchResultsViewController`, `ContentStateView`, and `StudyListFooterView`.

- `MainViewController` retains `navigationItem.largeTitleDisplayMode = .always` (`DESIGN.md` contract: large `"스터디"` title) while tightening `section.contentInsets.top` from `16pt` (`Spacing.regular`) to `12pt` (`Spacing.medium`), matching `interGroupSpacing = 12pt` so the first card sits comfortably above the fold both with and without the search bar.

## Live Debug Simulator Captures

| Screen | State / Provenance | Capture |
|---|---|---|
| Main feed (`.large`) | Debug Mock guest (`01-main-feed-default.png`) — `16pt` card padding, `8pt`/`8pt`/`12pt` vertical card rhythm, `12pt` top inset, `.meta` / `.cardTitle` / `.bodySmall` / `.caption` typography | ![Main feed default](01-main-feed-default.png) |
| Main feed (`.accessibilityExtraLarge`) | Live Dynamic Type via `xcrun simctl ui booted content_size accessibility-extra-large` (`02-main-feed-axl.png`, reset to `large` afterward) — Korean titles, metadata, and member counts expand cleanly without clipping | ![Main feed AXL](02-main-feed-axl.png) |
| Main state (`ContentStateView.unavailable`) | Debug Real + `study.list-api = false` (`03-main-state-unavailable.png`, temporary UserDefaults override cleared afterward) — `.sectionTitle` + `.bodySmall`, `16pt` image-to-title spacing, `20pt` outer padding | ![Main state unavailable](03-main-state-unavailable.png) |
| Main feed with search bar | Debug Mock + `study.search = true` (`04-main-feed-with-search-bar.png`, temporary UserDefaults override cleared afterward) — `12pt` top inset below `"스터디 검색"` search bar | ![Main feed with search bar](04-main-feed-with-search-bar.png) |

## Unverified Interactive Simulator States

- `Simulator.app` GUI is not installed on this headless CoreSimulator host (`com.apple.iphonesimulator` unavailable for background `AXPress`), so interactive tab/search navigation (`MyStudiesListViewController`, `SearchResultsViewController` live filter/page controls, and scrolled `StudyListFooterView` retry state) could not be captured via live GUI interaction without modifying shipped code.
- Layout expansion, typography roles, `adjustsFontForContentSizeCategory`, and `>= 44pt` minimum tap targets for `StudyCardCell`, `ContentStateView`, and `StudyListFooterView` are verified deterministically in `FeedCardsDensityTests`.
