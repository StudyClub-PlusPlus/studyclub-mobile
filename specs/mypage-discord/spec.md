# 마이페이지 · Discord 계정 연결

> 상위 기획: [ST-012](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/stories/crew-edit-profile/PRD.md) · [POL-0007](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/_registry/policies/POL-0007-account-data.md)
> 백엔드 계약: [profile-edit](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/profile-edit/spec.md) · [study-application](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/study-application/spec.md)
> 디자인 기준: [DESIGN.md](../../DESIGN.md)
> ZAPP: `#I7` · `#34` · `#83` · `#219` · `#236`
> 피처 플래그: `account.mypage` (`Ready`, 기본 ON — UI 라벨은 `· 앱 재실행`이며, 앱 재실행과 `Repository`/`Mock 로그인 테스트` 변경에 따른 `installTabs()` 실행 시 다시 읽음) · `account.discord-link` (`InProgress`, 기본 OFF / `STAGE` ON — 프로필 모달을 열 때마다 반영)
> 생성일: 2026-12-19 · 갱신일: 2026-12-19
> 상태: 구현중

## WHAT

`스터디`와 `내 스터디` 두 탭 상단에서 여는 전체 화면 프로필 모달이다. 내 계정 상태(로그인·닉네임·로그아웃)를 관리하고, 회원일 때 Discord 계정 연결 상태를 확인·연결·해제할 수 있다.

## 화면 흐름 · 진입 경로

- `account.mypage` ON일 때 `스터디`·`내 스터디` 두 루트 화면의 우측 상단 `"프로필"` 버튼으로 `MyPageViewController`를 전체 화면(`fullScreen`) 모달로 연다.
- 닫기 버튼을 누르면 모달을 닫고 원래 선택했던 탭과 두 탭의 내비게이션 스택을 그대로 유지한다.
- 단, 진행 중이던 계정 정리(`invalidateAccountWorkflow`)가 실패한 상태라면 모달을 닫지 않고 알림을 띄워 닫기 재시도를 유도한다.
- 비회원이 `"로그인하기"`를 누르면 [로그인·온보딩](../auth-onboarding/spec.md) 모달로 이어지고, 완료·취소 시 열린 마이페이지로 돌아온다.
- `account.discord-link` ON이고 로그인 회원(`.member`)이면 계정 카드 아래에 `Discord` 카드를 표시한다.
  - **미연결**: `"웹에서 연결하기"`를 누르면 열기 시점의 앱 회원 세션 토큰(`activeSafariSessionToken`)을 저장한 뒤 `SFSafariViewController`로 `https://{StudyClubWebHost}/ko/my`를 연다. 시트를 닫을 때 열었던 시점과 동일한 회원 세션 토큰이 유지된 경우에만 자동으로 `refreshMember()`(`GET /api/me`)를 호출해 연결 여부를 갱신한다.
  - **연결됨**: `"연결 해제"`를 누르면 확인 창을 띄운 뒤 `unlinkDiscord()`(`DELETE /api/me/discord/link`)를 호출한다.
  - **수동 복구**: 연결됨·미연결 상태 모두 `"상태 새로고침"` 버튼으로 `refreshMember()`(`GET /api/me`)를 직접 호출할 수 있다.

## 화면 상태 계약

### 계정 카드 (`SettingAccountViewModel` 공유)

| 상태 | 조건 | 화면 동작 / 사용자 안내 |
|---|---|---|
| Guest | 비로그인 상태 | 안내 문구 + `"로그인하기"` 버튼 |
| Checking | 세션 복원 확인 중 | 스피너 + 확인 중 안내 (닉네임 미표시) |
| ConnectionFailure | 세션 복원 네트워크 실패 | 실패 안내 + `"다시 확인"` 버튼 |
| Member | 로그인 완료 회원 | 확인된 닉네임 + `"로그인됨"` + `"로그아웃"` 버튼 (이메일·아바타 편집 없음) |
| LogoutFailure | 로그아웃 실패 | 회원 닉네임 유지 + 실패 안내 + `"로그아웃 다시 시도"` 버튼 |

### Discord 카드 (`account.discord-link` ON + `.member`)

| 상태 | 조건 | 화면 동작 / 사용자 안내 |
|---|---|---|
| 미연결 | `discordLinked == false` | `"연결되지 않음"`, `"웹에서 현재 계정(<닉네임>)으로 로그인한 뒤 Discord를 연결해 주세요."`, `"웹에서 연결하기"`, `"상태 새로고침"` |
| 연결됨 | `discordLinked == true` | `@<discordHandle>`(없으면 `discordNickname`, 둘 다 없으면 `"연결됨"`), `"연결 해제"`, `"상태 새로고침"` |
| 해제 차단 (`409`) | `DISCORD_UNLINK_BLOCKED` | 연결 상태 유지 + 인라인 문구 `"참여 중인 스터디가 있어 Discord 연결을 해제할 수 없어요."` |
| 플래그 OFF | `account.discord-link` OFF | Discord 카드 전체 숨김 (기존 계정 카드 레이아웃 유지) |

## API · 데이터 매핑 (BE 정본 대비 모바일 차이만)

- 별도 `AccountRepository`를 두지 않고 `AuthRepository`가 `GET /api/me`와 `DELETE /api/me/discord/link`를 함께 소유한다.
- **`refreshMember()` vs 일반 세션 복원(`restoreSession()`)**:
  - 일반 세션 복원(`restoreSession()`)은 `account.discord-link`가 OFF여도 실행되며 `GET /api/me` 응답에서 Discord 필드도 함께 디코딩한다.
  - 반면 `account.discord-link` 플래그로 차단하는 경로는 Discord 카드의 새로고침과 웹 시트 복귀 자동 재조회가 사용하는 `refreshMember()`다.
- `AccountDTO`는 서버의 `discordLinked`를 호환성을 위해 `Bool?`(`?? false`)로 디코딩하고, `discordHandle`·`discordNickname`의 공백 전용 문자열은 `nil`로 정리한다.
- `DELETE /api/me/discord/link`는 HTTP `204 No Content`만 성공으로 처리한다.
- `refreshMember()`와 `unlinkDiscord()`는 `withAuthorization`을 통해 동시 `401` 토큰 갱신을 공유하며, 요청 진입 시점·`withAuthorization` 내부뿐 아니라 **성공 경로(`200`/`204`) 응답 직후에도** `account.discord-link` 활성을 다시 확인해 도중 플래그가 꺼지면 성공을 차단한다(`409 DISCORD_UNLINK_BLOCKED` 등 HTTP 오류는 실패 분기에서 별도 매핑된다).
- Debug `MockAuthRepository`의 `refreshMember()`는 메모리 상의 회원 상태만 그대로 반환하므로, `SFSafariViewController` 웹 시트를 닫아도 실제 Discord 연결 성공 상태를 재현하지는 않는다.
- 웹 연결 버튼은 로그아웃 등 다른 계정 작업이 진행 중일 때는 동작하지 않는다.

## 플랫폼·OS 제약 (iOS / App Store)

- **Phase 1 웹 시트 쿠키 분리 제약**: `SFSafariViewController`는 네이티브 앱과 별도 Safari 쿠키 저장소를 사용하므로 웹에 다른 계정이 로그인돼 있을 수 있다. 이를 막기 위해 카드 안내에 현재 앱 계정의 닉네임을 표시해 올바른 웹 계정 선택을 돕고, 시트를 열 때 기록한 세션 토큰(`activeSafariSessionToken`)과 닫을 때의 앱 회원 세션 토큰을 비교해 같은 앱 세션일 때만 `GET /api/me` 자동 재조회를 허용한다.
- **프로필 모달 열기 시점 플래그 갱신**: `MainTabBarController`가 프로필을 열 때마다 `account.discord-link` 플래그를 새로 읽어 `Development Settings` 토글이 앱 재실행 없이 다음 모달 열기에 바로 반영된다.

## 완료 기준 · 검증 (AC)

- [x] `account.mypage` ON/OFF 직접 조작·비로그인/로그아웃 복귀: `docs/evidence/mypage/README.md`(최초 후보 Debug Mock 수동 조작·제어 캡처)로 확인.
- [x] 프로필 로그인 유지·게이트 로그인 복귀·정리 실패 시 닫기 유지: `sc-94-integration` 제어 actual-root 호스트 캡처(및 관련 단위 테스트)로 확인.
- [x] `MyPageViewController` 타이포그래피·여백·동적 글씨 크기(`AXL`): `sc-219` Debug `MockRepository` Simulator 캡처 및 `AuthAndMyPageDensityTests`로 확인.
- [x] `account.discord-link` ON/OFF 상태 전환, `409 DISCORD_UNLINK_BLOCKED`·`204` 해제 및 플래그 경계: 단위 테스트 확인 및 `sc-83` 제어된 Simulator `UIWindow` 렌더 3종(`OFF`·미연결·연결됨) 확인. (실계정 웹 `/ko/my` 왕복과 실제 서버 `GET /api/me`·`DELETE /api/me/discord/link` 연동은 별도 실환경 QA 대상)
- [ ] Phase 2(`#236`): 백엔드 네이티브 Discord OAuth `redirectUri` 지원 추가 후 웹 시트 우회를 인앱 네이티브 OAuth로 전환한다.

## 미확정

- **Phase 2 네이티브 Discord OAuth (`#236`)** 세부 인증·복귀 흐름과 **프로필 편집·사진·마케팅 동의 수정 (`#207`)**, **회원 탈퇴 (`#85`, 심사 5.1.1(v))** 범위는 후속 작업에서 확정한다.
