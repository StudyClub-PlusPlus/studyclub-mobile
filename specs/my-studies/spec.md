# 내 스터디

> 상위 기획: [ST-009](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/stories/crew-joined-studies/PRD.md) · [POL-0001](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/_registry/policies/POL-0001-roles.md)
> 백엔드 계약: [specs/my-studies/spec.md](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/my-studies/spec.md)
> 디자인 기준: [DESIGN.md](../../DESIGN.md)
> ZAPP: `#I7` · `#55` · `#206` · `#217`
> 피처 플래그: `study.my-studies` (`Ready`, 기본 ON) · `account.mypage` (`Ready`, 기본 ON)
> 생성일: 2026-12-19 · 갱신일: 2026-12-19
> 상태: 구현완료

## WHAT

로그인한 회원이 참여 중이거나 참여했던 스터디 목록을 모아 보고, 카드를 눌러 공개 상세 화면으로 이동할 수 있는 두 번째 탭이다. 비회원이 탭에 진입해도 로그인 화면을 강제로 띄우지 않고 기능 안내와 로그인 버튼을 보여 준다.

## 화면 흐름 · 진입 경로

- `account.mypage` ON일 때 두 번째 탭(`내 스터디`)으로 노출된다.
- 비회원이 탭을 열면 기능 안내와 `"로그인하기"` 버튼(guest 상태)을 표시한다. 버튼을 눌러 [로그인·온보딩](../auth-onboarding/spec.md)을 완료하거나 안전하게 취소하면 원래 내 스터디 탭으로 돌아온다.
- 로그인 회원으로 확인되면 `GET /api/me/studies`를 1회 호출해 전체 목록을 표시한다(페이지네이션 없음).
- `content`, `empty`, `failure` 상태에서 당겨서 새로고침(pull-to-refresh)을 지원한다.
- 로그아웃하거나 세션이 무효화되면 즉시 목록과 선택 상태를 지우고 guest 상태로 전환한다.
- 카드를 누르면 안정적인 `Study.ID`를 [스터디 상세](../study-detail/spec.md)로 전달해 상세 화면을 연다.

## 화면 상태 계약

| 상태 | 조건 | 화면 동작 / 사용자 안내 |
|---|---|---|
| Guest | 비로그인 상태, 또는 목록 조회 `401`·`403` 직후 | 기능 안내 문구(가입 안내 메시지 포함 가능) + `"로그인하기"` 버튼 (`UIRefreshControl` 미연결, `401`·`403` 직후 자동 세션 재확인은 별도) |
| Loading | 세션 확인 중 또는 목록 조회 중 | 로딩 인디케이터 (이전 목록 숨김) |
| Content | 1건 이상 존재 (`DELETED` 제외) | `StudyCardCell` 목록 (하단에 역할·참여 상태 표시) |
| Empty | 응답 0건 또는 전부 `DELETED` | 빈 상태 안내 (당겨서 새로고침 가능) |
| Failure | 요청 실패, 세션 확인 실패, 또는 `401`·`403` 재확인 후 회원 확인 | 오류 안내 문구 (당겨서 새로고침으로 재시도 가능) |
| Unavailable | `study.my-studies` OFF 또는 계정 상태 `hidden`(`auth.google-login` OFF) | 미제공 안내 (목록 API·목록 출발 재확인 차단, 새로고침 없음) |

- 카드 하단 표시 규칙(`#206` 용어 통일):
  - 역할(`captain` 우선): `captain == true` → `"캡틴"`, `captain == false` 이고 `LEADER` → `"네비게이터"`, `MEMBER` → `"크루"` (`CO_LEADER`는 사용하지 않는다).
  - 참여 상태(`relation`): `UPCOMING` → `"시작 전"`, `ONGOING` → `"참여 중"`, `COMPLETED` → `"완주"`, `WITHDRAWN` → `"참여 중단"`.
- 새로고침 실패 시 기존 목록을 유지하고, 새로고침이 빈 배열로 성공하면 기존 목록을 지운다.

## API · 데이터 매핑 (BE 정본 대비 모바일 차이만)

- `GET /api/me/studies`를 `Authorization: Bearer <accessToken>` 헤더와 함께 호출한다. (페이지네이션·정렬 파라미터 없음).
- 응답의 `meetings` 필드는 유효성 검증 후 Domain 모델(`MyStudyMeeting`)에 보관하지만, 현재 v1 내 스터디 목록 카드에는 회차 목록이나 주간 캘린더를 그리지 않는다.
- **`DELETED` 숨김**: `participantStatus == DELETED` 항목은 카드 목록에서 걸러내고, 걸러낸 뒤 남은 항목이 없으면 `Empty`로 처리한다.
- **레거시 PROD 하위 호환**:
  - 서버 일부 환경에 `PAUSED` 상태가 남아 있어도 디코딩이 깨지지 않도록 Data 매핑 경계에서 `relation` 기준(`COMPLETED` → `.completed`, `WITHDRAWN` → `.withdrawn`, 그 외 → `.active`)으로 변환한다.
  - `captain` 필드가 생략되거나 `null`로 오면 `false`로 매핑한다.
  - 구버전 PROD의 킥오프 회차(`sequence == 0`)를 허용하기 위해 `sequence >= 0`을 유효한 값으로 받는다.
- **인증 거절(`401`/`403`) 및 재확인 경계**:
  - `Repository.fetchMyStudies()`는 오류 본문의 `ONBOARDING_REQUIRED` 코드를 검사하지 않고 HTTP `403`을 `.onboardingRequired`로 분류한다.
  - `MyStudiesListViewModel`은 `.unauthorized`(`401`) 또는 `.onboardingRequired`(`403`)를 받으면 먼저 `Guest`로 전환하고(`.onboardingRequired`는 `"가입 정보를 확인한 뒤 다시 로그인해 주세요."` 안내), 공유 계정(`SettingAccountViewModel`)에 세션 재확인을 **1번만** 요청한다(진행 중인 로그아웃/가입 작업이 있으면 끝난 뒤 실행).
  - 재확인 결과 **회원**으로 확인되면 무한 재시도를 막기 위해 목록을 자동 재조회하지 않고 **`Failure`로 전환**하며(사용자가 당겨서 재시도 가능), **비회원(`guest`)**으로 확인되면 **`Guest`를 유지**한다.
- **플래그 분리 경계**: `study.my-studies` OFF는 목록 API 요청과 목록에서 시작하는 세션 재확인을 차단하지만, `auth.google-login`이 ON인 공유 `SettingAccountViewModel`의 세션 복원은 독립적으로 실행될 수 있다.

## 플랫폼·OS 제약 (iOS / App Store)

- [로그인·온보딩](../auth-onboarding/spec.md)과 같은 `AuthRepository` actor 인스턴스를 `MemberAreaViewModel`이 공유해, 세션 무효화·로그아웃·재확인이 목록 상태와 어긋나지 않게 묶는다.
- 목록 요청은 `Task` 1개로 관리하며 취소된 이전 응답이 최신 목록을 덮어쓰지 않도록 막는다.
- Debug `Mock` 모드에서도 비회원/회원 게이트는 동일하게 동작하며, `Development Settings`의 `Mock 로그인 테스트`로 샘플 4개(역할·상태 조합)를 확인할 수 있다.

## 완료 기준 · 검증 (AC)

- [x] 비회원 guest 안내·로그인 게이트 복귀, 목록 조회/새로고침/로그아웃 초기화, `401`·`403` 1회 재확인 후 `Failure`/`Guest` 분기: `MemberAreaViewModelTests`, `MyStudiesListIntegrationTests`, `MemberAuthorizationTests` 단위·통합 테스트로 확인.
- [x] 역할(`크루`/`네비게이터`/`캡틴`)·상태(`시작 전`/`참여 중`/`완주`/`참여 중단`) 표시, `DELETED` 제외, `PAUSED`·`sequence: 0`·`captain: null` 호환 및 `CO_LEADER` 거부: `MyStudyMapperTests` 단위 테스트 및 `sc-206` 제어 Simulator `UIWindow` 렌더(`MockRepository`)로 확인. (실제 배포 서버 `/api/me/studies` 디코딩은 별도 확인 대상)
- [x] Ready 전환 기록(SC69): 2026-10-30 사용자가 로그인 연동 플래그 기능을 직접 확인 후 `study.my-studies` Ready 전환을 지시했으나 환경·개별 사례는 미명시되었으며, 에이전트가 실서버 OAuth·신규/기존 회원·목록 경계·법적 승인을 검증한 근거로 간주하지 않는다.

## 확정된 후속 제품 결정

- **내 스터디 캘린더 (`#56`)**: 참여 스터디들의 모임 일정을 캘린더에 모아 보여주며, 독립 하단 탭으로 두지 않고 내 스터디 화면 내부의 두 번째 보기(참여 스터디 목록 / 캘린더 전환)로 배치하고 모임 일정 목록은 별도 보기로 추가하지 않는다.

## 미확정

- **내 스터디 캘린더 (`#56`)** 내부 전환 컨트롤의 최종 디자인·표시 이름·기본 선택·선택 유지 정책.
