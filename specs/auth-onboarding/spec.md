# 로그인 · 온보딩 · 세션 관리

> 상위 기획: [ST-005](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/stories/crew-google-login-onboarding/PRD.md) · [POL-0005](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/_registry/policies/POL-0005-nickname.md) · [POL-0006](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/_registry/policies/POL-0006-timezone.md)
> 백엔드 계약: [auth-google-login](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/auth-google-login/spec.md) · [auth-apple-login](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/auth-apple-login/spec.md) · [user-onboarding](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/user-onboarding/spec.md) · [timezone](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/timezone/spec.md)
> 디자인 기준: [DESIGN.md](../../DESIGN.md)
> ZAPP: `#I7` · `#35` · `#52` · `#90` · `#97` · `#203` · `#204` · `#219`
> 피처 플래그: `auth.google-login` (`Ready`, 기본 ON) — Google·Apple 로그인 모두 제어, 설정 화면 진입 및 요청 시점마다 확인
> 생성일: 2026-12-19 · 갱신일: 2026-12-19
> 상태: 구현완료

## WHAT

Google·Apple 소셜 로그인으로 인증하고, 신규 회원일 경우 닉네임·타임존·약관 동의를 입력해 가입을 완료하는 흐름이다. 완료된 회원 세션만 Keychain에 보관하며, 만료 시 동시 요청의 토큰 갱신을 한 번만 수행하고 로그아웃 시 서버 토큰도 폐기한다.

## 화면 흐름 · 진입 경로

- [마이페이지](../mypage-discord/spec.md)의 `"로그인하기"` 또는 [내 스터디](../my-studies/spec.md) 비회원 안내의 `"로그인하기"`를 누르면 전체 화면 모달(`LoginViewController`)이 열린다. (`account.mypage` OFF일 때는 설정 탭에서 진입).
- 로그인 성공 후 `onboardingCompletedAt`이 명시적 `null`인 신규 회원이면 같은 모달 스택의 루트를 온보딩 화면(`OnboardingViewController`)으로 교체한다.
- 온보딩에서는 닉네임(서버 `suggestedNickname` 우선, 없거나 공백이면 기본값 `"스터디친구"`), 시간대 선택 화면(`TimeZoneViewController`), 필수 동의 3종(만 14세 이상·이용약관·개인정보 처리방침), 선택 마케팅 동의를 입력한다. 약관·개인정보 문서는 별도 버튼으로 `StudyClubWebHost`의 `/ko/terms`, `/ko/privacy` 페이지를 연다.
- 입력 변경 후나 제출 중 닫기를 누르면 확인 창을 띄우고, 닫으면 미완료 가입 토큰을 정리(`discardPendingSignup`)한 뒤 모달을 닫는다.
- 프로필에서 시작한 로그인은 완료·취소 시 열린 프로필에 남고, 내 스터디 게이트에서 시작한 로그인은 완료·안전한 취소 후 내 스터디 목록으로 돌아간다.

## 화면 상태 계약

### 로그인 화면 (`LoginViewController` / `LoginViewModel.State`)

| 상태 | 조건 | 화면 동작 / 사용자 안내 |
|---|---|---|
| `idle` | 대기 중 | `"Google로 계속하기"` · `"Apple로 계속하기"` 버튼 활성 |
| `signingIn` | SDK 인증·서버 교환 중 | 버튼 비활성, 스피너 + `"로그인 중이에요…"` + `"로그인 취소"` |
| `cancelling` | 취소·정리 중 | 버튼 비활성, 스피너 + `"로그인을 정리하는 중이에요."` |
| `cancelled` | 사용자가 취소함 | `"로그인을 취소했어요. 다시 시작할 수 있어요."`, 버튼 다시 활성 |
| `cleanupFailed` | 미완료 정리 실패 | 버튼 비활성, `"로그인 정리를 끝내지 못했어요. 다시 시도해 주세요."` + `"정리 다시 시도"` |
| `emailInUse` | 다른 수단으로 가입된 이메일 (`409`) | `"이미 다른 방법으로 가입된 이메일이에요. 처음 가입한 방법으로 로그인해 주세요."`, 버튼 활성 |
| `failure` | 네트워크 등 기타 실패 | `"로그인하지 못했어요. 다시 시도해 주세요."`, 버튼 다시 활성 |
| `unavailable` | OAuth 설정 누락 등 이용 불가 | 버튼 비활성, `"지금은 로그인을 이용할 수 없어요. 잠시 후 다시 시도해 주세요."` |

### 온보딩 화면 (`OnboardingViewController`)

- 상태는 `editing`, `submitting`, `unknownStatus`, `checkingStatus`, `cancelling`, `cleanupFailed`, `closed`로 나뉜다.
- 제출(`completeOnboarding`) 중에는 입력과 동의를 잠근다.
- 네트워크 끊김 등으로 가입 완료 여부를 알 수 없을 때(`unknownStatus`)는 재제출하지 않고 `"다시 확인"`(`checkSignupCompletion`)만 제공한다.
- 명확한 4xx 거절(예: 닉네임 중복 409, 입력 오류 400 등)이 오면 입력값과 동의 상태를 그대로 유지한 편집 화면으로 돌아간다.
- 닫기 시 미완료 정리(`discardPendingSignup`)가 실패하면 화면을 닫지 않고 정리 재시도를 유지한다.

## API · 데이터 매핑 (BE 정본 대비 모바일 차이만)

- `AuthRouter`는 4개의 호스트 루트 `POST`(`/auth/social-login`, `/auth/refresh`, `/auth/logout`, `/accounts/onboarding`)와 함께, 세션 복원(`restoreSession`) 및 가입 완료 재확인(`checkSignupCompletion`)에 Bearer 인증 `GET /api/me`를 호출한다.
- Google 로그인: SDK가 발급한 `serverAuthCode`는 콜백 URL 없이 발급되므로 `POST /auth/social-login` 요청 시 `redirectUri`를 **빈 문자열(`""`)**로 보낸다(생략 시 서버가 웹 콜백을 넣어 토큰 교환 실패).
- Apple 로그인: `AuthenticationServices`에서 받은 authorization code와 첫 인가 시에만 내려오는 사용자 이름을 `provider: "apple"`, `platform: "CORE"`로 보낸다.
- 계정 완료 판정: 유효한 계정(양의 `id`, 공백이 아닌 `nickname`)에서 `onboardingCompletedAt`이 **명시적 `null`**일 때만 미완료(온보딩 필요)로 본다(키 누락·형식 오류는 서버 오류). 온보딩 제출(`completeOnboarding`)과 가입 완료 재확인(`checkSignupCompletion`) 응답의 `account.id`는 로그인 시 받은 `accountID`와 일치해야 한다.
- 온보딩 타임존 400 방어(`#203`) vs 공개 조회 정규화: 온보딩 선택지(`TimeZoneCatalog`)는 **모든 빌드에서 4개**(`America/Los_Angeles`, `America/New_York`, `America/Vancouver`, `Asia/Seoul`)로 고정돼 있으며, 기기 기본 타임존이 목록에 없으면 임의로 치환하지 않고 **미선택(`""`)** 상태로 두어 `"지원되는 시간대를 선택해 주세요."` 안내를 표시한다. (공개 스터디 목록·검색·상세 `StudyRouter`의 `?timeZone=` 정규화 규칙은 별도로 동작한다.)
- 세션·토큰 저장: 온보딩을 끝내지 않은 `PendingSignup` 토큰은 메모리에만 두고 Keychain에 쓰지 않는다. 온보딩을 마친 회원 토큰만 Keychain에 스테이징·커밋한다.
- 동시 401 갱신 중복 막기(`#204`): 클라이언트는 토큰 만료 시간(TTL)을 별도로 계산하지 않고, 요청이 `401`을 반환할 때 반응형으로 토큰을 갱신한다. 여러 요청이 동시에 `401`을 받아도 `(epoch, refreshToken)` 단위로 `POST /auth/refresh`를 **1번만** 보내고 대기 중인 요청들이 새 Access Token을 공유한다. Refresh Token은 회전하지 않으며, `/auth/refresh`가 `401`을 반환하면 세션 무효로 보고 Keychain을 비운다.
- 로그아웃(`#204`): 저장된(또는 pending) Refresh Token을 먼저 확보한 뒤 Keychain 세션을 무효화·삭제한다. Keychain 읽기(`store.load()`) 단계에서 실패하면 pending 토큰으로 대체하지 않고, 로컬 삭제(`store.delete()`)가 성공하더라도 서버 `POST /auth/logout` 폐기를 건너뛴다. 로컬 삭제 자체가 실패하면 `AuthError.logoutFailed`를 반환하며 서버 폐기를 호출하지 않는다. 읽기가 유효했고 로컬 삭제가 성공한 뒤에만 확보한 토큰으로 best-effort `POST /auth/logout`(5초 타임아웃, `204 No Content`)을 호출한다.
- Debug `Mock` 모드: `Development Settings`의 `Mock 로그인 테스트`로 실제 OAuth 없이 비회원/회원 시드와 로컬 온보딩 흐름을 검증할 수 있다(실제 서버 가입·법적 약관 승인은 발생하지 않음).

## 플랫폼·OS 제약 (iOS / App Store)

- **App Store 심사 4.8**: Google 로그인을 제공하므로 동일한 최소 높이(`48pt`, `AppTheme.Layout.controlHeight`)와 레이아웃 틀로 `"Apple로 계속하기"` 버튼을 함께 제공한다. 두 버튼의 색상은 OS 다크 모드 여부가 아니라 실제 버튼 뒤 카드 표면(`AppTheme.Palette.surface`)의 밝기를 판별해 결정한다.
- **닉네임 입력 제약**: 입력 중 한글 조합을 깨뜨리지 않도록 입력마다 공백 제거나 정규식 치환을 하지 않는다.
- **OAuth 설정**: `GIDClientID`, `GIDServerClientID`, `CFBundleURLTypes`는 `Config.xcconfig`(로컬 개발용 `Config.local.xcconfig`)에서 `Info.plist`로 주입하며, 미설정 빌드에서는 `configurationMissing`(`unavailable`)로 안전하게 차단한다.
- **App Store 심사 5.1.1(v)**: Google·Apple 회원가입을 지원하므로 앱 내 회원 탈퇴(`DELETE /api/me`, `#85`)가 출시 전 필수 예정 작업으로 분리돼 있다.
- Simulator에서 Apple 로그인을 테스트하려면 Simulator 설정 앱에 Apple 계정이 로그인되어 있어야 한다.

## 완료 기준 · 검증 (AC)

- [x] 로그인·온보딩·세션 복원·불확실 상태 재확인·취소 정리·동시 `401` 단일 refresh·Keychain 선삭제 후 로그아웃·`TimeZoneCatalog` 4종/미선택 폴백: 대역 기반 단위 테스트로 확인.
- [x] `LoginViewController`·`OnboardingViewController`·`TimeZoneViewController` 레이아웃 및 타이포그래피: `sc-219` Debug `MockRepository` Simulator 캡처 및 `AuthAndMyPageDensityTests`로 확인. (실제 Google/Apple OAuth, 실서버 인증·온보딩 QA 및 약관 법적 승인은 별도 실환경 확인 대상)
- [ ] 출시 전 필수 예정 작업: 회원 탈퇴(`#85`, `DELETE /api/me`) 구현 및 실기기 OAuth·온보딩 QA.

## 미확정

- BE 전 세계 IANA 타임존(`TimeZoneIds`)의 PROD 배포 시점과 이에 맞춘 온보딩 `TimeZoneCatalog` 확장 일정.
- BE `#621`(온보딩 실명·직군·거주지역 필수 및 `403 PROFILE_REQUIRED`)의 모바일 반영 범위.
