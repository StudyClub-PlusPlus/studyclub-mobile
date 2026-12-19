# SC-82 스터디 신청 (PR 2/2) · Visual Evidence

- Branch: `junsu/sc-82-ui` (rebased onto `origin/main` `f41d7079f6f834f7cd1a4215d2493e19f3926057`, PR #43 review fixes applied on top of prior commits `d3743ad8` / `f3d71855`; final amended HEAD SHA is recorded in the PR #43 description so the README does not create a self-referential SHA mismatch after `commit --amend`)
- Simulator: `iPhone 17` / `iOS 27.3` (`47561E8F-2B99-4584-99BA-8C2A65BDA4CE`)
- Build / Mode: `Debug` (`studyclub`, bundle `life.studyclub.stage`), `study.design-system` ON (default) and OFF Dark comparison (`08-form-dark-off.png`)
- Captures: `01`–`15` are native Simulator framebuffer captures via `xcrun simctl io screenshot` from a temporary controlled `UIWindow` test (`TempStudyApplicationCaptureTests`); `16`–`17` are controlled Debug `UIWindow` renders captured via `UIGraphicsImageRenderer` / `window.drawHierarchy(afterScreenUpdates: true)` (`TempVerifyStateCaptureTests`). Both temporary test files were deleted before final test run and commit.

## Decisions & Visual Defects Fixed

1. **Disabled Detail CTA contrast**: UIKit `UIButton.Configuration.filled()` dimmed disabled labels below WCAG AA on the first capture (`03`–`05`). Fixed in `DetailViewController.applyCTA` using explicit `UIConfigurationColorTransformer` and `titleTextAttributesTransformer` inside `configurationUpdateHandler` (`#626476` on `#EFF0F5`, `>= 4.5:1`).
2. **Submitting button contrast (PR #43 P2-8)**: Removed `submitButton.alpha = 0.72` and applied explicit opaque colors in `configurationUpdateHandler` (`#FFFFFF` on `#344183` in DS ON Light, dark indigo in DS OFF Light/Dark, `>= 4.5:1` — `14-form-submitting.png`).
3. **Loading icon constraint & AXL long `TEXTAREA` placeholder (PR #43 P2-7)**: Deactivated `stateIconView` `44pt` constraints while hidden in `.loading` (`13-form-loading.png`) and constrained `TEXTAREA` placeholder `bottom <= container.bottom - medium` while visible so multi-line AXL placeholders expand the container cleanly (`09b-form-axl-textarea.png`).
4. **Option A (`discordNickname` editable) & `form.locked` non-blocking**: Per backend contract confirmation and user decision, `discordNickname` is always editable (prefilled from `member.discordNickname`, synced via non-blocking post-submit refresh — `07-form-light.png`, `09-form-axl.png`), and `form.locked == true` no longer blocks applicant submissions (`13-form-locked.png` removed, replaced by `13-form-loading.png`, `14-form-submitting.png`, and `15-form-reload-required.png`).

## Simulator Captures

| Screen / State | Provenance | Capture |
|---|---|---|
| Detail (`study.application` OFF) | Controlled Debug `UIWindow` (`isStudyApplicationEnabled: { false }`) — 하단 CTA 바·인셋 변경 없음 | ![Detail flag OFF](01-detail-flag-off.png) |
| Detail CTA · 신청하기 | Controlled Debug `UIWindow` (`study.application` ON, `canApply: true`, 미신청) | ![Detail CTA apply](02-detail-cta-apply.png) |
| Detail CTA · 모집 마감 | Controlled Debug `UIWindow` (`study.application` ON, `canApply: false`, disabled 고대비) | ![Detail CTA closed](03-detail-cta-closed.png) |
| Detail CTA · 신청 완료 | Controlled Debug `UIWindow` (`study.application` ON, `applied: true`, disabled 고대비) | ![Detail CTA applied](04-detail-cta-applied.png) |
| Detail CTA · 참여 중단됨 | Controlled Debug `UIWindow` (`study.application` ON, `withdrawn: true`, disabled 고대비) | ![Detail CTA dropped](05-detail-cta-dropped.png) |
| Discord 미연동 안내 알림 | Controlled Debug `UIWindow` (`discordLinked: false`, `"신청하기"` 탭 → 네이티브 알림) | ![Discord unlinked alert](06-discord-unlinked-alert.png) |
| 신청 폼 · Light (DS ON, 상단) | Controlled Debug `UIWindow` (Option A 수정 가능한 prefilled Discord 닉네임, 요일 칩, 일정 동의) | ![Form light top](07-form-light.png) |
| 신청 폼 · Light (DS ON, 중단 질문) | Controlled Debug `UIWindow` (`TEXT`, `showInRoster` 안내, `TEXTAREA`, `RADIO` + 기타) | ![Form light questions](07b-form-questions-light.png) |
| 신청 폼 · Light (DS ON, 하단) | Controlled Debug `UIWindow` (`CHECKBOX` + 기타, `SELECT`, `"신청 제출"` 버튼) | ![Form light bottom](07c-form-bottom-light.png) |
| 신청 폼 · Dark (DS OFF) | Controlled Debug `UIWindow` (`isDesignSystemEnabled: false`, 다크 모드, 빈 Discord 닉네임) | ![Form dark OFF](08-form-dark-off.png) |
| 신청 폼 · AXL (DS ON, 상단) | Controlled Debug `UIWindow` (`.accessibilityExtraLarge`, 수정 가능한 Discord, 3열 요일 칩) | ![Form AXL top](09-form-axl.png) |
| 신청 폼 · AXL (DS ON, 긴 TEXTAREA) | Controlled Debug `UIWindow` (`.accessibilityExtraLarge`, 5줄 placeholder 무잘림 확인) | ![Form AXL textarea](09b-form-axl-textarea.png) |
| 신청 폼 · 유효성 오류 | Controlled Debug `UIWindow` (`submit()` 인라인 오류 표시) | ![Form validation error](10-form-validation-error.png) |
| 신청 폼 · `409` 변경 안내 배너 | Controlled Debug `UIWindow` (`APPLICATION_FORM_CHANGED` 재조회 성공 후 배너 + 기존 답변 보존) | ![Form 409 notice](11-form-409-notice.png) |
| 신청 폼 · 제출 완료 | Controlled Debug `UIWindow` (`.submitted` 상태) | ![Form submitted](12-form-submitted.png) |
| 신청 폼 · 로딩 | Controlled Debug `UIWindow` (`.loading` 상태, 숨김 아이콘 제약 충돌 없음) | ![Form loading](13-form-loading.png) |
| 신청 폼 · 제출 중 | Controlled Debug `UIWindow` (`.submitting` 불투명 고대비 버튼 `#FFFFFF` / `#344183`) | ![Form submitting](14-form-submitting.png) |
| 신청 폼 · `409` 재조회 필요 | Controlled Debug `UIWindow` (`.reloadRequired`, 초안 보존·제출 차단·GET 재시도만 노출) | ![Form reload required](15-form-reload-required.png) |
| 신청 폼 · 접수 여부 확인 중 | Controlled Debug `UIWindow` (`drawHierarchy`, `POST` `CancellationError` → `.verifyingSubmission`, 재제출 차단) | ![Form verifying submission](16-form-verifying-submission.png) |
| 신청 폼 · 접수 여부 확인 실패 | Controlled Debug `UIWindow` (`drawHierarchy`, 확인 GET 실패 → `.verificationFailed`, `"접수 상태 다시 확인"` GET 전용 재시도) | ![Form verification failed](17-form-verification-failed.png) |

## Verification Boundaries

- All 20 screenshots are captures of the real shipped `DetailViewController` / `StudyApplicationViewController` and their ViewModels hosted in a controlled Debug `UIWindow` with in-memory repository doubles; no temporary helpers remain in shipped source.
- Live backend endpoints (`GET /api/studies/{id}/applications/me`, `GET /api/studies/{id}/application-form`, `POST /api/studies/{id}/applications`), `SFSafariViewController` web `/ko/my` OAuth round-trip, interactive page-sheet swipe dismissal, Korean/CJK IME keyboard interaction, VoiceOver screen reading, and live Development Settings runtime toggles remain real-app / live-environment QA items outside controlled `UIWindow` captures.
- Note on Debug Mock mode: `MockAuthRepository` keeps `discordLinked: false` per PR #40's test contract, so tapping `"신청하기"` in Debug Mock mode exercises the Discord-unlinked handoff sheet directly.
