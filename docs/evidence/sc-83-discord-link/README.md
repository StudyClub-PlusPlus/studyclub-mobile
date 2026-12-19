# SC-83 Discord 계정 연결 Phase 1 · Visual Evidence

- Branch: `junsu/sc-83` (branched from `origin/main` `d1b77c7`)
- Simulator: `iPhone 17` / `iOS 27.3` (`47561E8F-2B99-4584-99BA-8C2A65BDA4CE`)
- Build / Mode: `Debug` (`life.studyclub.stage`), `study.design-system` ON (default)
- XCTest: `xcodebuild test -project ios/studyclub.xcodeproj -scheme studyclub -configuration Debug -destination "id=47561E8F-2B99-4584-99BA-8C2A65BDA4CE" -parallel-testing-enabled NO` — **288/288 passed, 0 failures, 0 runtime warnings**
- Builds: `Stage` and `Release` Simulator builds both `BUILD SUCCEEDED`

## Scope Note

1. **Feature Flag (`FeatureFlag.swift`)**:
   - `account.discord-link` (`FeatureFlag.discordLink`)를 `.inProgress`로 추가 (일반 Debug/Release 기본 OFF, `STAGE` 기본 ON). `MainTabBarController.presentProfile`이 모달을 열 때마다 최신 플래그 값을 반영하며, `DefaultAuthRepository` / `MockAuthRepository` 경계에서도 실시간 검사합니다.
2. **Domain & Data (`Member`, `AuthDTO`, `AuthMapper`, `AuthRouter`, `AuthAPIClient`, `DefaultAuthRepository`, `MockAuthRepository`)**:
   - `Member`에 `discordLinked`, `discordHandle`, `discordNickname` 기본값 포함 확장
   - `AccountDTO` (`GET /api/me`) 디코딩 확장 (`discordLinked: Bool?` → `?? false`) 및 `AuthMapper` 공백 trim → `nil` 처리
   - `AuthRouter.unlinkDiscord(accessToken:)` (`DELETE {APIHost.root}/api/me/discord/link`, `204 No Content`) 추가
   - `AuthAPIClient`: HTTP 오류 본문 `{ "errorCode", "errorMessage" }` 디코딩으로 `409 DISCORD_UNLINK_BLOCKED`를 `AuthRemoteError.discordUnlinkBlocked`로 구분
   - `DefaultAuthRepository`: `withAuthorization` 경유 `refreshMember()` 및 `unlinkDiscord()` 구현 (`401` single-flight refresh 자동 재시도, 요청 클로저 내부 포함 `isDiscordLinkEnabled()` 검사로 비행 중 플래그 OFF 전환 시 `401` 재시도 즉시 차단)
   - `MockAuthRepository`: 저장된 목 회원 상태만 그대로 반환·해제(웹 취소 시 임의 연동 성공 위조 없음)
3. **Presentation (`AuthDocuments.swift`, `SettingAccountViewModel.swift`, `MyPageViewController.swift`, `MainTabBarController.swift`)**:
   - `AuthDocuments.discordLinkWebURL` (`https://{StudyClubWebHost}/ko/my`, 기본 폴백 `https://studyclub.life/ko/my`)
   - 플래그 OFF 시 Discord 카드를 숨기고 기존 계정 카드 레이아웃을 유지
   - 플래그 ON + `.member` 상태에서 Discord 카드 표시: 미연결(`"연결되지 않음"`, 현재 앱 계정 닉네임 안내 `"웹에서 현재 계정(<닉네임>)으로 로그인한 뒤 Discord를 연결해 주세요."`, `"웹에서 연결하기"` → `SFSafariViewController` 열기 시점의 회원 세션 토큰을 캡처해 동일 세션이 유지된 채 닫힌 경우에만 `refreshAccount(expectedSessionToken:)` 자동 재조회, `"상태 새로고침"`), 연결됨(`@<handle>` / `discordNickname` / `"연결됨"`, `"연결 해제"` 확인 알림 + `409 DISCORD_UNLINK_BLOCKED` 인라인 안내 `"참여 중인 스터디가 있어 Discord 연결을 해제할 수 없어요."`, `"상태 새로고침"` 복구 버튼), `logout()` 등 계정 작업 진행 중 진입 차단 및 중복 탭 방지 busy 표시

## Simulator Captures

| Screen / State | Provenance | Capture |
|---|---|---|
| MyPage (`account.discord-link` OFF) | Controlled Debug Simulator `UIWindow` render (`MyPageViewController` + `SettingAccountViewModel`, `isDiscordLinkEnabled: false`, `01-mypage-flag-off.png` via `xcrun simctl io screenshot`) — Discord 카드 없이 기존 계정 카드만 표시 | ![MyPage flag OFF](01-mypage-flag-off.png) |
| MyPage Discord Unlinked (`account.discord-link` ON) | Controlled Debug Simulator `UIWindow` render (`isDiscordLinkEnabled: true`, `discordLinked: false`, `02-mypage-discord-unlinked.png`) — `"연결되지 않음"`, 현재 앱 계정(`테스트 회원`) 안내 문구, `"웹에서 연결하기"`, `"상태 새로고침"` 버튼 확인 | ![MyPage Discord unlinked](02-mypage-discord-unlinked.png) |
| MyPage Discord Linked (`account.discord-link` ON) | Controlled Debug Simulator `UIWindow` render (`isDiscordLinkEnabled: true`, `discordLinked: true`, `discordHandle: "studyclub_dev"`, `03-mypage-discord-linked.png`) — `"@studyclub_dev"` 상태와 `"연결 해제"` · `"상태 새로고침"` 버튼 확인 | ![MyPage Discord linked](03-mypage-discord-linked.png) |

## Verification Boundaries

- **Controlled Simulator captures**: `01`/`02`/`03`은 임시 제어 테스트(`TempDiscordCaptureTests`, 최종 테스트·커밋 전 삭제)로 동일 `MyPageViewController`·`SettingAccountViewModel`을 Simulator `UIWindow`에 렌더링해 `xcrun simctl io screenshot`으로 캡처한 화면입니다.
- **Phase 1 Safari Cookie Jar & Live Backend**: `SFSafariViewController`는 네이티브 앱과 별도 Safari 쿠키 저장소를 사용하므로 웹에서 다른 계정으로 로그인된 상태에서 연결하지 않도록 앱 닉네임 안내 및 세션 토큰 일치를 적용했습니다. 실제 서버(`api-stage` / `api`) `GET /api/me` · `DELETE /api/me/discord/link` 및 웹 `/ko/my` OAuth 왕복은 실계정·실환경 QA 대상이며, 2차 네이티브 Discord OAuth 전환은 `#236`에서 별도 진행합니다.
