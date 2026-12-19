# 스터디 신청

> 상위 기획: [ST-008](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/stories/crew-submit-application/PRD.md) · [POL-0004](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/_registry/policies/POL-0004-application.md)
> 백엔드 계약: [specs/study-application/spec.md](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/study-application/spec.md)
> 디자인 기준: [DESIGN.md](../../DESIGN.md)
> ZAPP: `#I7` · `#82`
> 피처 플래그: `study.application` (`InProgress`, 일반 Debug·Release 기본 OFF / `STAGE` 기본 ON) — 요청 시작 및 `401` 재시도 전 실시간 확인, `Reset Flag to Default`로 override 초기화 가능
> 생성일: 2026-12-19 · 갱신일: 2026-12-19
> 상태: 구현중

## WHAT

스터디 상세 화면에서 내 신청 상태를 확인하고, 동적 신청 폼을 작성·제출하는 기능이다. v1에서는 조회·제출과 내 신청 상태 배지까지만 다루며(PR 1 머지 완료 `91d714b` / PR #41, PR 2 동적 폼 UI + Detail CTA 진행 예정), 신청서 수정·취소나 백오피스 신청 결과 조회는 포함하지 않는다.

## 화면 흐름 · 진입 경로

- **진입(PR 2 예정)**: [스터디 상세](../study-detail/spec.md) 화면에서 로그인 회원에게 내 신청 상태(`GET /api/studies/{studyId}/applications/me`)를 조회해 배지·CTA 버튼 상태를 정한다.
- 미신청 + 신청 가능 상태일 때 `"신청하기"` 버튼을 누르면 신청 폼 화면이 열린다. (`phase`·`canApply`가 모두 없는 구버전 응답에서는 `recruitStatus`로 폴백해 `canApply ?? (recruitStatus == .recruiting)` 기준으로 모집 중 스터디에 신청 CTA를 노출한다.)
- 비회원이 누르면 [로그인·온보딩](../auth-onboarding/spec.md)으로, Discord 미연동(`403`)이면 [마이페이지 Discord 연동](../mypage-discord/spec.md) 안내·연결 흐름으로 이어진다.
- 폼 구성:
  - **플랫폼 기본 문항**:
    - 디스코드 서버 별명: 계정 `discordNickname`을 초깃값으로 채우되(없으면 빈 값), **지원자가 직접 수정할 수 있으며** 제출 시 `FORM_ANSWER.discordNickname`과 `ACCOUNT.DISCORD_NICKNAME`이 함께 갱신된다(필요 시 `"새로고침"`으로 최신 `GET /api/me` 값을 다시 불러올 수 있다). 계정에 별명이 없어 빈 값으로 시작해도 폼 진입·편집은 가능하며, 비어 있는 상태로 제출하면 필수 검증(`empty`)으로 거절된다.
    - 참여 가능한 요일: `STUDY`·`CLUB` 구분 없이 모든 신청 폼에서 1~7개 필수.
    - 일정 참여 확인: `STUDY.SCHEDULE` 값(`form.hasSchedule`, 즉 `!schedule.javaIsBlank`)이 있을 때만 표시·`true` 필수이며, 없으면 숨기고 `nil`로 키를 생략한다.
  - **캡틴 추가 문항**: `TEXT`, `TEXTAREA`, `RADIO`, `CHECKBOX`, `SELECT` 5종과 `allowOther`(기타 자유 입력, `RADIO`/`CHECKBOX` 전용)를 서버 순서대로 렌더링한다.
- 제출 성공(`201 Created`) 후 완료 상태를 표시하고 상세 화면 배지를 신청 완료로 갱신한다.

## 화면 상태 계약

| 상태 / 상황 | 조건 | 화면 동작 / 사용자 안내 |
|---|---|---|
| Loading | 폼 조회 또는 내 신청 여부 조회 중 | 로딩 스피너 |
| 미신청 (이력 없음) | `applied == false`, `withdrawn == false` | 기존 신청·참여 중단 이력 없음. 실제 신청 가능 여부는 모집 기간·상태(`phase`/`canApply`), 정원, 중복/참여 중단 여부에 따름 |
| 이미 신청 / 참여 중 | `applied == true` 또는 `409 alreadyApplied` · `alreadyParticipating` | 상세 배지·CTA에 신청 완료 또는 참여 중 상태 표시 |
| 정원·모집 마감 / 기타 충돌 | `409 capacityFull` · `recruitmentClosed` · `unknown` | 정원 마감·모집 마감·기타 충돌 사유 안내 표시 (신청 완료 배지로 오표시 금지) |
| 참여 중단(`409 STUDY_WITHDRAWN`) | `withdrawn == true` 또는 `STUDY_WITHDRAWN` | 재신청 불가 안내 (같은 스터디 재신청 차단) |
| 폼 변경 충돌(`409 APPLICATION_FORM_CHANGED`) | 작성 중 캡틴이 폼을 수정함 | 폼 재조회 후 `ApplicationQuestionFingerprint`가 같은 문항의 기존 답변 유지 (자동 재조회·화면 복구는 PR 2 작업) |
| Discord 미연동(`403`) | `FORBIDDEN`(또는 코드 생략) 메시지에 `"디스코드 연동"` 포함 | Discord 연동 필요 안내 및 마이페이지 웹 연동 시트 연결 |
| Unavailable | `study.application` OFF | 진입 버튼 숨김 및 요청 차단 |

## API · 데이터 매핑 (BE 정본 대비 모바일 차이만)

- 사용하는 엔드포인트 3개(`studyID`는 양의 `Int64` 정규 문자열만 허용):
  - `GET /api/studies/{studyId}/applications/me` (로그인 필수)
  - `GET /api/studies/{studyId}/application-form` (공개, `questionVersion`·`locked`·`lockReason`·`showInRoster` optional 디코딩, 레거시 `label: String?` `nil`은 `""`로 호환)
  - `POST /api/studies/{studyId}/applications` (로그인 + Discord 연동 필수)
- **`locked` / `lockReason` 의미**: `ApplicationForm.locked`와 `lockReason`은 모집 시작 또는 기존 신청자 존재 시 캡틴의 폼 수정(`PUT /application-form`)을 잠그는 레거시/옵션 필드다. **지원자의 신청 제출을 막는 조건이 아니며**, PR 2 UI에서도 이 값으로 지원자 입력·제출을 차단하지 않는다.
- **`questionVersion` 전달**: 폼 조회 응답의 `questionVersion`을 제출 요청(`SubmitStudyApplicationRequestDTO`)에 그대로 전달하고, `nil`이면 JSON 키를 생략한다.
- **Domain 모델 & Java 호환 문자열 규칙**:
  - `ApplicationForm` / `ApplicationSubmission` / `ApplicationAnswerMap`(`UTF16StringKey`)으로 답변을 관리해 `"é"`와 `"e\u{0301}"`처럼 Unicode 정규화 시 같아지는 키도 손실 없이 구분해 직렬화한다.
  - 공백·트림 판별은 Swift 기본 `whitespacesAndNewlines` 대신 Java `String.isBlank()` / `String.trim()` 기준(`javaIsBlank`, `javaTrimmed()`)을 맞춰 `U+00A0`(NBSP), `U+2007`, `U+202F`를 공백으로 지우지 않고 `<= 0x0020` 코드 유닛만 제거한다.
- **`400` 오류 파싱(`parseInvalidInput`)**: `{ "errorCode", "errorMessage" }`에서 `"<field>: <reason>"`을 **마지막 `": "` 구분자** 기준으로 분리해 `answers.<id>` 안에 `": "`가 포함돼도 필드명과 사유를 정확히 나눈다.
- **질문 변경 시 답변 보존 경계**: `ApplicationForm.preservedAnswers(from:previousQuestions:)`는 PR 1에 구현·테스트된 Domain 로직이며, `ApplicationQuestionFingerprint`(`id`, `label`, `type`, `required`, `options`, `allowOther`)가 UTF-16 단위로 일치하는 질문의 답변만 유지한다. `409 APPLICATION_FORM_CHANGED` 수신 시 자동 재조회와 화면 답변 복구는 PR 2에서 연결한다.
- **Real vs Mock 제출 경계**:
  - Real `Repository`는 `ApplicationSubmission`을 DTO로 직렬화해 전송하며 서버 검증 결과를 따른다. 또한 요청 진입 시점, `withAuthorization` 내부, `401` 전파 직전(OFF 시 refresh와 세션 삭제 차단), 그리고 refresh 후 재시도 직전까지 `study.application`을 실시간 확인한다(단, 서버가 이미 처리를 끝낸 `201 Created`·`200 OK` 응답 후에는 플래그를 다시 검사해 성공을 가리지 않는다).
  - Debug `MockRepository`는 3개 메서드 진입 시 `study.application` ON/OFF를 검사하고, 모집 중 스터디(`"1"` 등)에는 미래 마감일(`2030-01-01T00:00:00Z`), 마감 스터디(`"9001"`)에는 과거 마감일(`2026-01-01T00:00:00Z`) 샘플 폼을 반환하며, 제출 시 `ApplicationSubmission.validate(against:)` 로컬 검증기까지 직접 실행해 통과하면 메모리 상태를 `applied == true`로 전환한다.

## 플랫폼·OS 제약 (iOS / App Store)

- Unicode 정규화 차이 때문에 Swift 기본 `==`나 `whitespacesAndNewlines` 대신 Java 서버 판정과 맞춘 UTF-16 단위 비교·트림을 사용한다.
- Discord 미연동 사용자가 앱에서 곧바로 Discord를 연결할 수 있도록, Phase 1에서는 마이페이지의 `SFSafariViewController` 웹 연동 + 닫힘 시 `GET /api/me` 재조회 경로를 연결한다(`#236` 네이티브 OAuth 완료 전까지).
- PR 2의 설문·질문 설명 마크다운 렌더링은 기존 `MarkdownRenderer`를 재사용한다.

## 완료 기준 · 검증 (AC)

- [x] PR 1 머지 완료(`91d714b`, PR #41): `study.application` 플래그 등록, Domain 계약·Java 호환 검증기, DTO/Mapper, Router/Repository 오류 매핑, `MockRepository` 상태 전환 및 단위 테스트(`StudyApplicationContractTests`, `StudyApplicationMapperTests`, `StudyApplicationRepositoryTests`).
- [ ] PR 2 진행 예정: 스터디 상세 내 신청 상태 배지·CTA 버튼 연결, 동적 폼 UIKit 화면, 유효성 오류 표시, `409 APPLICATION_FORM_CHANGED` 자동 재조회·답변 보존 UX 및 Simulator 검증.

## 미확정

- 신청서 수정·취소(v2) 지원 여부 및 세부 시점은 v1 이후 제품 결정 대상이다.
