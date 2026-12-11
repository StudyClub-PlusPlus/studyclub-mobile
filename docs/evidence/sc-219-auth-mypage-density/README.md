# SC-219 Auth, Onboarding, TimeZone, MyPage & Setting Density · Visual Evidence

- Branch: `junsu/sc-219` (branched from `origin/main` `a9c853f`)
- Simulator: `iPhone 17` / `iOS 27.2` (`C2C51011-7CBA-4989-AF20-D06861DFC118`, driven via background `AXPress` on `Device Hub` + `xcrun simctl io screenshot`)
- Build / Mode: `Debug` (`life.studyclub.stage`), `MockRepository` (default), `study.design-system` ON (default)
- XCTest: `xcodebuild test ... -parallel-testing-enabled NO` — **269/269 passed, 0 failures** (including 5 new tests in `AuthAndMyPageDensityTests`, zero Auto Layout constraint conflict warnings)
- Builds: `Stage` and `Release` Simulator builds both `BUILD SUCCEEDED`

## Scope & Design System v2.0 Alignment

This PR (`#219`, PR 4 of 4) applies Design System v2.0 typography roles, layout density (`16pt` horizontal inset, `16pt` section gap, `>= 48pt` primary / `>= 44pt` compact minHeight), continuous corners, hairline borders, and live Dynamic Type updates across `LoginViewController`, `OnboardingViewController`, `TimeZoneViewController`, `MyPageViewController`, and `SettingViewController`:

- `LoginViewController`: `.pageHeading` (`20pt` Semibold), `.body` (`15pt`), `.bodySmall` (`14pt`), `.buttonLabel` (`15pt` Semibold), `16pt` horizontal inset, `8pt` heading-to-intro gap, `providerGroup` `12/16` padding with `.continuous` corner curve, `>= 48pt` provider buttons (`8pt` radius), `>= 44pt` inline buttons (`cancelButton` / `cleanupRetryButton`) with hidden minHeight constraint toggling and live trait-change configuration refresh.
- `OnboardingViewController` & `TimeZoneViewController`: `.pageHeading` / `.sectionTitle` / `.body` / `.helper` / `.bodySmall` / `.buttonLabel` hierarchy, `16pt` horizontal inset, `>= 48pt` `nickname` / `timeZone` / `submitButton` (`8pt` radius), `>= 44pt` `documentButton`, live Dynamic Type configuration refresh, and `TimeZoneViewController` cell `configurationUpdateHandler` + trait-change snapshot reconfiguration.
- `MyPageViewController`: tightened `16pt` outer vertical/horizontal margins, `20pt` card padding, `16pt` stack spacing, `56pt` avatar height, `1 / displayScale` hairline border matching `StudyCardCell`, `.pageHeading` + `.body` + `.buttonLabel` (`>= 48pt` `actionButton` with hidden minHeight toggling and live trait-change refresh).
- `SettingViewController`: native `UIListContentConfiguration` with `.body` (`15pt`) primary and `.helper` (`13pt`) secondary/header typography, highlight surface feedback (`elevatedSurface`), and trait-change snapshot reconfiguration while preserving `study.design-system` OFF light/dark readability.

## Live Debug Simulator Captures

| Screen | State / Provenance | Capture |
|---|---|---|
| MyPage (Guest, `.large`) | Debug Mock guest (`01-mypage-guest.png`) — `16pt` outer margins, `20pt` card padding, `16pt` spacing, `56pt` avatar, `1px` hairline border, `48pt` Cobalt button | ![MyPage guest](01-mypage-guest.png) |
| Login (Idle, `.large`) | Debug Mock (`02-login-default.png`) — `20pt` Semibold heading, `8pt` intro gap, `12/16` `providerGroup`, `48pt` Google/Apple buttons (`8pt` radius) | ![Login default](02-login-default.png) |
| Onboarding (`.large`) | Debug Mock (`03-onboarding-default.png`) — `16pt` horizontal margin, `.sectionTitle`/`.body`/`.helper`/`.bodySmall` hierarchy, `>= 48pt` inputs & `>= 44pt` document links | ![Onboarding default](03-onboarding-default.png) |
| TimeZone list (`.large`) | Debug Mock (`04-timezone-list.png`) — `.body` (`15pt`) identifier + `.helper` (`13pt`) localized subtitle with Cobalt checkmark | ![TimeZone list](04-timezone-list.png) |
| MyPage (Member, `.large`) | Debug Mock member (`development.mockSession = member`, cleared afterward; `05-mypage-member.png`) — Danger `#A94740` logout button | ![MyPage member](05-mypage-member.png) |
| MyPage (Member, `.accessibilityExtraLarge`) | Live Dynamic Type via `xcrun simctl ui booted content_size accessibility-extra-large` (`06-mypage-axl.png`, reset to `large` afterward) — heading, body, and button scale cleanly without clipping | ![MyPage AXL](06-mypage-axl.png) |

## Unverified Interactive Simulator States

- `SettingViewController` (visible only when `account.mypage = false`) and `study.design-system` OFF dark mode could not be navigated to via background `AXPress` on `Device Hub` because the floating `Tab Bar` container did not expose clickable tab-item children in the macOS AX tree (and `--restore-window` was intentionally never used).
- `SettingViewController` `.helper` / `.body` typography, `.accessibilityExtraLarge` live scaling, hidden inline button `0pt` collapse without Auto Layout conflicts, and alpha-composited `>= 4.5:1` WCAG AA contrast in `study.design-system` OFF Light/Dark (`AccountPresentationColors` without mutating global `AppTheme.Palette`) and ON mode are verified deterministically in `AuthAndMyPageDensityTests`.
