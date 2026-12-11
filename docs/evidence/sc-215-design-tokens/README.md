# SC-215 Design System v2.0 Tokens · Visual Evidence

- Branch: `junsu/sc-215` (branched from `origin/main` `a50ab6e`)
- Simulator: `iPhone 17` / `iOS 27.2` (`C2C51011-7CBA-4989-AF20-D06861DFC118`)
- Build / Mode: `Debug` (`life.studyclub.stage`), `MockRepository`, `study.design-system` ON (default)
- XCTest: `xcodebuild test ... -parallel-testing-enabled NO` — **254/254 passed, 0 failures** (including 7 new tests in `AppThemeTests`)
- Builds: `Stage` and `Release` Simulator builds both `BUILD SUCCEEDED`

## Scope Note

This PR (`#215`, PR 1 of 4) updates `AppTheme.Palette` to Design System v2.0 (Cobalt `#5267D8`, Cool Slate surfaces `#FBFCFF`/`#FFFFFF`, Cool Ink text `#282A43`, Danger `#A94740`) and introduces `AppTheme.Typography`, `AppTheme.Layout`, and expanded `AppTheme.Radius` tokens. Screen-level typography, spacing, and status badge refactors are deferred to `#217`, `#218`, and `#219`.

## Live Debug Simulator Captures

| Screen | State / Provenance | Capture |
|---|---|---|
| Main feed | Debug Mock guest (`01-main-feed.png`) — Cobalt tab tint, Cool Slate `#FBFCFF` canvas, `#FFFFFF` cards, `#E2E1E9` borders, `#282A43` / `#626476` text | ![Main feed](01-main-feed.png) |
| Study Detail | Debug Mock guest (`02-detail.png`) — navigated from first card, Cool Slate canvas, Cool Ink prose, `#E2E1E9` divider | ![Study detail](02-detail.png) |
| MyPage (Guest) | Debug Mock guest (`03-mypage-guest.png`) — Cobalt `#5267D8` avatar & CTA button on `#FFFFFF` card | ![MyPage guest](03-mypage-guest.png) |
| Login | Debug Mock guest (`04-login.png`) — navigated from MyPage 로그인 button | ![Login](04-login.png) |
| Onboarding | Debug Mock guest (`05-onboarding.png`) — navigated from Google 로그인 button, Cobalt action links & disclosure chevron | ![Onboarding](05-onboarding.png) |
| MyPage (Member) | Debug Mock member (`06-mypage-member.png`, `development.mockSession = member` temporarily set then cleared) — Cobalt avatar & Danger `#A94740` logout button | ![MyPage member](06-mypage-member.png) |
