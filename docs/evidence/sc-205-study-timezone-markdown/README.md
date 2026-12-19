# SC-205 스터디 목록·상세 타임존 반영 — 종료일 하루 밀림·마크다운 수정 · Visual Evidence

- Branch: `junsu/sc-205` (branched from `origin/main` `d1b77c7`)
- Simulator: `iPhone 17` / `iOS 27.3` (`47561E8F-2B99-4584-99BA-8C2A65BDA4CE`)
- Build / Mode: `Debug` (`life.studyclub.stage`), `MockRepository`, `study.design-system` ON (default)
- XCTest: `xcodebuild test -project ios/studyclub.xcodeproj -scheme studyclub -configuration Debug -destination 'platform=iOS Simulator,id=47561E8F-2B99-4584-99BA-8C2A65BDA4CE' -parallel-testing-enabled NO` — **0 failures** (see PR #39 for exact test count after final edits)
- Builds: `Stage` and `Release` Simulator builds both `BUILD SUCCEEDED`

## Scope Summary

1. **`StudyPhase.upcoming` & PROD/BETA Dual Decoding**:
   - Added `StudyPhase.upcoming` (`"UPCOMING"` / `"시작 예정"`) across Domain, `StudyCardCellViewModel`, and `DetailViewModel`.
   - Kept `SearchResultsViewController.phaseFilterOptions` restricted to `[nil, .recruiting, .ongoing, .closed]` so live PROD (`main`) never receives `status=UPCOMING` (HTTP 400).
   - Added Domain `FormattedInstant` and Data `FormattedInstantDTO`, and decoded all new `beta` fields optionally (`?`) on `StudyListResponseDTO`, `StudyDTO`, and `StudyDetailDTO` so both live PROD (`main`) and STAGE (`beta`) decode cleanly (`kickoffAt` parse failures are non-fatal in both mappers).
2. **Safe `?timeZone=` Query Parameter (`StudyRouter`, `StudyAPIClient`)**:
   - Added `StudyRouter.normalizedTimeZoneQueryValue(_:)` matching backend `TimeZoneIds.normalize` (`UTC` + UTC aliases → `"UTC"`, common links like `ROK` → `"Asia/Seoul"` / `US/Pacific` → `"America/Los_Angeles"`, restricted after normalization to `"UTC"` or the 10 standard IANA continent/ocean areas <= 64 chars, rejecting `US/Pacific-New`, `Canada/East-Saskatchewan`, fixed offsets, `Etc/GMT±N`, `SystemV/*`, POSIX rules, and `CET/EET/MET/WET/EST/MST/HST`). Unrecognized IDs are omitted so the server falls back to `Asia/Seoul`.
   - Attached `?timeZone=<validId>` on `studies`, `searchStudies`, and `study(id:)` only when valid.
3. **End-Date Off-by-One Fix & New Metadata (`DetailViewModel`, `StudyCardCellViewModel`)**:
   - `DetailViewModel.scheduleText(for:)` prefers server `endDate` (`YYYY-MM-DD`) and `startAtFormatted.localDate`; when `endDate` is `nil`, formats in resolved `displayTimeZone` (fallback `Asia/Seoul`) using `endAt.addingTimeInterval(-0.001)` (`StudyDateInput.lastDayOf`, handling midnight and DST spring-forward transitions).
   - Surfaced all 4 `StudyPhase` values consistently in `DetailViewModel` when `phase != nil` (falling back to `recruitStatus` when `phase == nil`), plus non-empty `recruitmentTimeZoneLabel`, `schedule`, and `kickoffAtFormatted` in `DetailViewModel`, and compact `schedule` on `StudyCardCellViewModel`.
4. **Lightweight `MarkdownRenderer` (`description` + `curriculum`)**:
   - Added `MarkdownRenderer.swift` matching web `MarkdownLite` text features (`#`–`######` headings, ordered/unordered lists with hanging indents, fenced code blocks, blank-line paragraph breaks, bold/italic/strikethrough/inline code, balanced-parenthesis URLs, and `http://`/`https://`-only links; images render as alt text and relative paths are not linked).
   - Replaced `descriptionLabel` & `curriculumLabel` in `DetailViewController` with read-only non-scrolling `UITextView`s with tappable `linkTextAttributes`, live Dynamic Type regeneration, and hiding empty rendered curriculum sections.

## Simulator Captures

| Screen / State | Provenance | Capture |
|---|---|---|
| Study Detail Markdown & Metadata (`.large`) | Controlled Debug Simulator `UIWindow` render (`UINavigationController` + `DetailViewController` + `DetailViewModel(studyID: "1", repository: MockRepository())`, `xcrun simctl io` capture): shows `모집 시간대 한국 / 미국 서부`, corrected end date `2026. 10. 15. - 2026. 12. 14.`, `매주 목 20:00`, `킥오프 2026. 10. 10. 20:00 KST`, headings, bold/italic/inline code/strikethrough, unordered & ordered lists, tappable `https://` link, and fenced code block | ![Detail markdown large](01-detail-markdown-large.png) |
| Study Detail Markdown & Metadata (`.accessibilityExtraLarge`) | Same controlled Debug Simulator `UIWindow` render upgraded to `.accessibilityExtraLarge`: live `registerForTraitChanges` regenerated both `UITextView`s with scaled fonts, line spacing, and zero clipping | ![Detail markdown AXL](02-detail-markdown-axl.png) |

## Verification Boundaries (Unit / Synthetic vs Live Server QA)

- **Controlled Simulator renders**: `01-detail-markdown-large.png` and `02-detail-markdown-axl.png` were captured from a temporary controlled `UIWindowScene` render using `MockRepository` (removed before commit) rather than live server data or manual `DeviceHub` tap navigation.
- **Synthetic contract & unit checks (not live server QA)**: `StudyDetailContractTests`, `StudyRouterTests`, `DetailViewModelTests`, `StudyDetailMapperTests`, `StudyMapperTests`, `MarkdownRendererTests`, and `DetailTypographyLayoutTests` verify synthetic JSON decoding, `timeZone` normalization/omission, end-date rules, search filter options, and UIKit layout deterministically without calling live PROD or STAGE servers. Live PROD/STAGE API QA remains a separate deployment check.
