# 스터디 신청

> 상위 기획: [ST-008](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/stories/crew-submit-application/PRD.md) · [POL-0004](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/_registry/policies/POL-0004-application.md)
> 백엔드 계약: [specs/study-application/spec.md](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/study-application/spec.md)
> 디자인 기준: [DESIGN.md](../../DESIGN.md)
> ZAPP: `#I7` · `#82`
> 피처 플래그: `study.application` (`InProgress`, 일반 Debug·Release 기본 OFF / `STAGE` 기본 ON) — 요청 시작 및 `401` 재시도 전 실시간 확인, `Reset Flag to Default`로 override 초기화 가능
> 생성일: 2026-12-19 · 갱신일: 2026-12-19
> 상태: 구현완료 (코드 · XCTest · 제어 Simulator 증거 기준, 실서버 · 실기기 QA 미포함)

## WHAT

스터디 상세 화면에서 내 신청 상태를 확인하고, 동적 신청 폼을 작성·제출하는 기능이다. v1에서는 조회·제출과 내 신청 상태 배지·CTA까지만 다루며(PR 1 머지 완료 `91d714b` / PR #41, PR 2 동적 폼 UI + Detail CTA 구현 · PR #43), 신청서 수정·취소나 백오피스 신청 결과 조회는 포함하지 않는다.

## 화면 흐름 · 진입 경로

- **진입**: [스터디 상세](../study-detail/spec.md) 화면에서 로그인 회원에게 내 신청 상태(`GET /api/studies/{studyId}/applications/me`)를 조회해 배지·CTA 버튼 상태를 정한다.
  - Detail 진입은 `MainTabBarController` 콜백을 통해 `MemberAreaViewModel`의 단일 `AuthRepository`·인증 `Repository`를 공유한다(`study.detail-api`는 Detail 진입 경계에서 실시간 평가).
  - `study.application`이 OFF이면 하단 CTA·인셋·`/applications/me` 조회가 모두 비활성화되며, 계정 복원(`.checking -> .member`)으로 공개 Detail을 재조회하지 않는다.
- 미신청 + 신청 가능 상태일 때 `"신청하기"` 버튼을 누르면 신청 폼 화면이 열린다. (`phase`·`canApply`가 모두 없는 구버전 응답에서는 `recruitStatus`로 폴백해 `canApply ?? (recruitStatus == .recruiting)` 기준으로 모집 중 스터디에 신청 CTA를 노출한다.)
- 비회원이 누르면 [로그인·온보딩](../auth-onboarding/spec.md)으로, Discord 미연동(`403` 또는 `member.discordLinked == false`)이면 [마이페이지 Discord 연동](../mypage-discord/spec.md) 안내·연결(`SFSafariViewController` → 닫힘 완료 `presentingViewController == nil` 이후 1회 재확인) 흐름으로 이어진다.
- 폼 구성:
  - **플랫폼 기본 문항**:
    - 디스코드 서버 별명: 계정 `discordNickname`을 초깃값으로 채우되(없거나 `javaIsBlank`이면 빈 값), **항상 수정 가능한 `UITextField`**로 제공하며 dirty tracking과 제출 검증 대상에 포함한다. 제출 시 `FORM_ANSWER.discordNickname`과 `ACCOUNT.DISCORD_NICKNAME`이 함께 갱신되며, `201 Created` 직후에는 `.submitted` 상태를 절대 덮어쓰지 않는 비차단 백그라운드 `GET /api/me` 갱신(진행 중인 조회가 있으면 1회 pending 예약)으로 계정 상태를 맞춘다.
    - 참여 가능한 요일: `STUDY`·`CLUB` 구분 없이 모든 신청 폼에서 1~7개 필수.
    - 일정 참여 확인: `STUDY.SCHEDULE` 값(`form.hasSchedule`, 즉 `!schedule.javaIsBlank`)이 있을 때만 표시·`true` 필수이며, 없으면 숨기고 `nil`로 키를 생략한다.
  - **캡틴 추가 문항**: `TEXT`, `TEXTAREA`, `RADIO`, `CHECKBOX`, `SELECT` 5종과 `allowOther`(기타 자유 입력, `RADIO`/`CHECKBOX` 전용)를 서버 순서대로 렌더링한다.
- 제출 성공(`201 Created`) 후 완료 상태를 표시하고 상세 화면 CTA를 `"신청 완료"`로 갱신하며, 내 스터디 목록 갱신(`refresh(queueIfBusy: true)`)을 예약한다. 같은 세션에서 이미 `201`로 접수 확인된 상태는 `study.application` OFF→ON 전환 뒤나 후속 `GET /applications/me`가 실패·일시적 `.none`을 반환해도 `.applied`를 유지하며, 명시적 `.dropped` 또는 세션 변경 시에만 갱신한다.
- 신청 폼은 열릴 때의 `expectedSessionToken`을 고정해 세션 변경 시 비활성화하고, 조회·제출·재조회·`403` 안내 모두 고정된 세션 토큰과 실시간 `study.application` 플래그를 검사한다. 이미 전송된 `POST`가 진행 중일 때는 플래그 OFF 알림이 와도 `POST`를 취소하지 않아 접수된 `201` 완료를 보존하며, 실패한 경우에만 `.unavailable`로 전환한다.

## 화면 상태 계약

| 상태 / 상황 | 조건 | 화면 동작 / 사용자 안내 |
|---|---|---|
| Loading | 폼 조회 또는 내 신청 여부 조회 중 | 로딩 스피너 |
| 미신청 (이력 없음) | `applied == false`, `withdrawn == false` | 기존 신청·참여 중단 이력 없음. 실제 신청 가능 여부는 모집 기간·상태(`phase`/`canApply`), 정원, 중복/참여 중단 여부에 따름 |
| 이미 신청 / 참여 중 | `applied == true` 또는 `409 alreadyApplied` · `alreadyParticipating` | 상세 배지·CTA에 신청 완료 또는 참여 중 상태 표시 |
| 정원·모집 마감 / 기타 충돌 | `409 capacityFull` · `recruitmentClosed` · `unknown` | 정원 마감·모집 마감·기타 충돌 사유 안내 표시 (신청 완료 배지로 오표시 금지) |
| 참여 중단(`409 STUDY_WITHDRAWN`) | `withdrawn == true` 또는 `STUDY_WITHDRAWN` | 재신청 불가 안내 (같은 스터디 재신청 차단) |
| 폼 변경 충돌(`409 APPLICATION_FORM_CHANGED`) | 작성 중 캡틴이 폼을 수정함 | 자동 폼 재조회 후 `ApplicationQuestionFingerprint`가 같은 문항의 기존 답변 유지·새 `questionVersion` 바인딩. 첫 재조회 실패·취소(`CancellationError`)·다른 `studyID` 수신 시 초안을 보존하는 `.reloadRequired` 상태로 전환해 제출을 숨기고 `GET` 전용 재시도만 허용 |
| 제출 결과 불확실(`POST` `CancellationError`) | 전송된 `POST`가 클라이언트에서 취소됨 | 즉시 재POST하지 않고 `.verifyingSubmission` 상태로 전환해 `GET /applications/me`로 접수 여부를 확인한다. 미확정 `(sessionToken, studyID)` 키는 `MemberAreaViewModel`에 유지돼 폼을 닫고 다시 열어도 확인 모드부터 시작한다. `.applied`→완료, `.withdrawn`→참여 중단 안내, `.none`→편집(또는 재진입 시 폼 로드), 조회 실패→`.verificationFailed`(`"접수 상태 다시 확인"` `GET` 재시도) |
| Discord 미연동(`403`) | `FORBIDDEN`(또는 코드 생략) 메시지에 `"디스코드 연동"` 포함 | 입력값과 고정 `expectedSessionToken`을 유지한 채 Discord 연동 필요 안내 및 웹 연동 시트 연결 |
| Unavailable | `study.application` OFF 또는 세션 변경 | 진입 버튼 숨김·요청 차단(`401` 토큰 갱신·`/api/me` 재시도·갱신 `401` 공유 자격 증명 삭제 및 로그인 재확인 복원/알림 액션 포함), 이미 열린 폼은 진행 중인 `POST`가 없을 때 즉시 `.unavailable`로 종료 |

## API · 데이터 매핑 (BE 정본 대비 모바일 차이만)

- 사용하는 엔드포인트 3개(`studyID`는 양의 `Int64` 정규 문자열만 허용):
  - `GET /api/studies/{studyId}/applications/me` (로그인 필수)
  - `GET /api/studies/{studyId}/application-form` (공개, `questionVersion`·`locked`·`lockReason`·`showInRoster` optional 디코딩, 레거시 `label: String?` `nil`은 `""`로 호환)
  - `POST /api/studies/{studyId}/applications` (로그인 + Discord 연동 필수)
- **`locked` / `lockReason` 의미**: `ApplicationForm.locked`와 `lockReason`은 모집 시작 또는 기존 신청자 존재 시 캡틴의 폼 수정(`PUT /application-form`)을 잠그는 레거시/옵션 필드다. **지원자의 신청 제출을 막는 조건이 아니며**, iOS UI에서도 이 값으로 지원자 입력·제출을 차단하지 않는다.
- **`questionVersion` 전달**: 폼 조회 응답의 `questionVersion`을 제출 요청(`SubmitStudyApplicationRequestDTO`)에 그대로 전달하고, `nil`이면 JSON 키를 생략한다.
- **Domain 모델 & Java 호환 문자열 규칙**:
  - `ApplicationForm` / `ApplicationSubmission` / `ApplicationAnswerMap`(`UTF16StringKey`)으로 답변을 관리해 `"é"`와 `"e\u{0301}"`처럼 Unicode 정규화 시 같아지는 키도 손실 없이 구분해 직렬화한다.
  - 공백·트림 판별은 Swift 기본 `whitespacesAndNewlines` 대신 Java `String.isBlank()` / `String.trim()` 기준(`javaIsBlank`, `javaTrimmed()`)을 맞춰 `U+00A0`(NBSP), `U+2007`, `U+202F`를 공백으로 지우지 않고 `<= 0x0020` 코드 유닛만 제거한다.
- **`400` 오류 파싱(`parseInvalidInput`)**: `{ "errorCode", "errorMessage" }`에서 `"<field>: <reason>"`을 **마지막 `": "` 구분자** 기준으로 분리해 `answers.<id>` 안에 `": "`가 포함돼도 필드명과 사유를 정확히 나누며, 후행 공백 보존과 UTF-16 코드 단위 `answers.` 접두어 판별로 결합 문자로 시작하는 질문 ID도 정확히 인라인 오류·스크롤 대상에 연결한다.
- **질문 변경 시 답변 보존 경계**: `ApplicationForm.preservedAnswers(from:previousQuestions:)`는 `ApplicationQuestionFingerprint`(`id`, `label`, `type`, `required`, `options`, `allowOther`)가 UTF-16 단위로 일치하는 질문의 답변만 유지하며, `409 APPLICATION_FORM_CHANGED` 수신 시 자동 재조회·`.reloadRequired` 복구와 연결되어 있다.
- **Real vs Mock 제출 경계**:
  - Real `Repository`는 `ApplicationSubmission`을 DTO로 직렬화해 전송하며 서버 검증 결과를 따른다. 또한 요청 진입 시점, `withAuthorization` 내부, `401` 전파 직전(OFF 시 refresh와 세션 삭제 차단), 그리고 refresh 후 재시도 직전까지 `study.application`을 실시간 확인한다(단, 서버가 이미 처리를 끝낸 `201 Created`·`200 OK` 응답 후에는 플래그를 다시 검사해 성공을 가리지 않는다).
  - Debug `MockRepository`는 3개 메서드 진입 시 `study.application` ON/OFF를 검사하고, 모집 중 스터디(`"1"` 등)에는 미래 마감일(`2030-01-01T00:00:00Z`), 마감 스터디(`"9001"`)에는 과거 마감일(`2026-01-01T00:00:00Z`) 샘플 폼을 반환하며, 제출 시 `ApplicationSubmission.validate(against:)` 로컬 검증기까지 직접 실행해 통과하면 메모리 상태를 `applied == true`로 전환한다.

## 플랫폼·OS 제약 (iOS / App Store)

- Unicode 정규화 차이 때문에 Swift 기본 `==`나 `whitespacesAndNewlines` 대신 Java 서버 판정과 맞춘 UTF-16 단위 비교·트림을 사용한다.
- Discord 미연동 사용자가 앱에서 곧바로 Discord를 연결할 수 있도록, Phase 1에서는 마이페이지의 `SFSafariViewController` 웹 연동 + 닫힘 시 `GET /api/me` 재조회 경로를 연결한다(`#236` 네이티브 OAuth 완료 전까지).
- PR 2의 신청 폼 화면은 UIKit과 `AppTheme` v2.0 토큰, Dynamic Type(`.accessibilityExtraLarge`), `>= 44/48pt` 탭 타깃, Light/Dark WCAG AA(`>= 4.5:1`), 선택 상태 접근성(`accessibilityLabel`/`accessibilityTraits`/`accessibilityValue`, `accessibilityIdentifier` 0건)을 준수한다.
- Safari 복귀 감지는 `activeSafari` 인스턴스 식별자와 `presentingViewController == nil` 완료 확인을 거쳐 1회만 재확인하며, 최상단/모달 검사는 `parent` 체인의 상위 내비게이션·탭 컨트롤러 모달까지 포함한다.

## 완료 기준 · 검증 (AC)

- [x] PR 1 머지 완료(`91d714b`, PR #41): `study.application` 플래그 등록, Domain 계약·Java 호환 검증기, DTO/Mapper, Router/Repository 오류 매핑, `MockRepository` 상태 전환 및 단위 테스트(`StudyApplicationContractTests`, `StudyApplicationMapperTests`, `StudyApplicationRepositoryTests`).
- [x] PR 2 구현·검증 완료(PR #43, 코드 · XCTest · 제어 Simulator 증거 기준): 스터디 상세 내 신청 상태 배지·CTA 버튼 연결, 루트 단일 인증 공유(`MainTabBarController` → `MemberAreaViewModel`), 동적 폼 UIKit 화면(Option A `discordNickname` 수정 + 제출 후 예약 갱신, `form.locked` 비차단), 실시간 플래그/세션 고정, `409` `.reloadRequired`, `POST` 취소 `.verifyingSubmission`/`.verificationFailed`, Safari 닫힘 경합 수정, 단위·레이아웃 테스트(`StudyApplicationViewModelTests`, `DetailApplicationTests`, `StudyApplicationViewLayoutTests`, `DefaultAuthRepositoryTests`).
- 시각 증거: [docs/evidence/sc-82-study-application/README.md](../../docs/evidence/sc-82-study-application/README.md) (제어 Debug `UIWindow` 기반 네이티브 Simulator 캡처).
- **미실행 / 추후 QA 범위**: 실서버 엔드포인트 제출, `SFSafariViewController` 웹 `/ko/my` OAuth 왕복·대화형 스와이프 닫기, 설치 앱에서 개발 설정 토글 전체 흐름, 한국어/CJK IME 키보드 입력, VoiceOver 실제 낭독, 실기기 QA(`Ready` 전환 전 필수).

## 미확정

- 신청서 수정·취소(v2) 지원 여부 및 세부 시점은 v1 이후 제품 결정 대상이다.
