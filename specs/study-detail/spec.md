# 스터디 상세

> 상위 기획: [ST-007](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/stories/crew-view-study-detail/PRD.md)
> 백엔드 계약: [specs/study/spec.md](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/study/spec.md)
> 디자인 기준: [DESIGN.md](../../DESIGN.md)
> ZAPP: `#I7` · `#33` · `#205` · `#206` · `#218`
> 피처 플래그: `study.detail-api` (`Ready`, 기본 ON) — Repository 생성 시 고정
> 생성일: 2026-12-19 · 갱신일: 2026-12-19
> 상태: 구현완료

## WHAT

선택한 `Study.ID`로 스터디의 전체 소개, 커리큘럼, 정원·모집 상태, 일정 정보를 독립적으로 조회해 보여 주는 공개 상세 화면이다. 목록 응답을 재사용하지 않으며, 비로그인 상태로 접근할 수 있다.

## 화면 흐름 · 진입 경로

- [스터디 둘러보기](../study-browse/spec.md), [스터디 검색](../study-search/spec.md), [내 스터디](../my-studies/spec.md)에서 스터디 카드를 누르면 `Study.ID`를 받아 상세 화면을 연다.
- 화면이 열릴 때(ViewModel init) 해당 ID로 상세 정보를 1회 요청한다.
- 상단 표준 뒤로 가기 버튼으로 이전 화면으로 돌아간다.
- 현재 단계에서는 신청하기 버튼이나 수정·저장 동작을 두지 않는다(신청 진입은 [스터디 신청](../study-application/spec.md) PR 2에서 `study.application` 플래그 뒤에 연결한다).

## 화면 상태 계약

| 상태 | 조건 | 화면 동작 / 사용자 안내 |
|---|---|---|
| Loading | 상세 요청 진행 중 | 중앙 로딩 스피너 |
| Content | ID 일치 정상 응답 | 분야, 제목, 종류·정원·모집 시간대·상태, 일정, 마크다운 소개·커리큘럼 |
| Empty | 404, 잘못된 데이터, 요청 ID 불일치 | `"스터디를 찾을 수 없어요"` |
| Failure | 네트워크·서버 오류 또는 Real OFF | 실패 안내 문구 및 이전 화면 복귀 안내 (재시도 버튼 없음) |

- 본문 상태(Content)와 안내 화면(State)은 동시에 보이지 않고 상호 배타적이다.
- 선택 항목(모집 시간대 라벨, 정기 일정, 킥오프 일시, 커리큘럼)이 비어 있으면 해당 줄과 여백을 접는다. 커리큘럼이 없거나 마크다운 렌더링 후 공백만 남으면 커리큘럼 제목·본문과 함께(`study.design-system` ON일 때) 구분선까지 숨긴다.

## API · 데이터 매핑 (BE 정본 대비 모바일 차이만)

- 공개 `GET /api/studies/{studyId}`를 호출하며, 기기 타임존 정규화 값이 유효하면 `?timeZone=` 쿼리를 붙인다.
- `DeliveryFormat` 제거(`#206`, SC77): 서버 응답에서 진행 방식(`deliveryFormat`) 필드가 삭제됨에 따라 iOS Data·Domain·Presentation에서 모두 제거했다. 일정 문구를 보고 온라인/오프라인을 추측해 채우지 않는다.
- 상태 표시: `phase`가 내려오면 `StudyPhase` 4종(`시작 예정` · `모집 중` · `진행 중` · `종료`)을 목록 카드와 동일하게 표시하고, 구버전 응답처럼 `phase`가 없으면 `recruitStatus`로 폴백한다.
- 종료일 하루 밀림 수정(`#205`): 기간 표시는 서버의 `startAtFormatted.localDate`와 `endDate`를 우선 사용한다. `endDate`가 없거나 날짜 형식이 잘못됐을 때는 `displayTimeZone`(기본 `Asia/Seoul`) 기준으로 `endAt`에서 1ms를 빼서 자정·서머타임 경계의 날짜 어긋남을 막는다(단, `endAt <= startAt`이면 1ms를 빼지 않는다).
- `beta` 전용 필드(`displayTimeZone`, `recruitmentTimeZoneLabel`, `canApply`, `endDate`, `startAtFormatted`, `recruitDeadlineFormatted`, `kickoffAt`, `kickoffAtFormatted`, `phase`)는 모두 optional로 디코딩해 PROD(`main`)와 STAGE(`beta`) 응답을 동시에 호환한다. `kickoffAt` 날짜 파싱에 실패해도 전체 응답을 깨지 않고 `nil`로 처리한다.
- 상세 응답에는 현재 참여 인원 수가 없으므로 정원(`capacity`)만 표시하고 현재 인원을 추정하지 않는다.
- Detail은 요청 취소나 세대 관리를 두지 않으며, `study.detail-api`가 OFF일 때 Real `Repository`는 API를 호출하지 않고 기존 실패 상태를 유지한다. 반면 Debug `MockRepository`는 `study.detail-api`가 OFF여도 샘플 상세를 정상 표시한다.

## 플랫폼·OS 제약 (iOS / App Store)

- 마크다운 렌더링(`MarkdownRenderer` vs 웹 `MarkdownLite`): `description`과 `curriculum`은 스크롤 없는 읽기 전용 `UITextView`로 렌더링한다. 제목, 목록, 코드 블록, 인라인 스타일과 `http`/`https` 외부 링크 탭을 지원한다. 웹과 달리 이미지 문법(`![alt](url)`)은 원격 이미지를 불러오지 않고 대체 텍스트(alt)만 표시하며, `/...` 같은 상대 경로 링크는 클릭되지 않는다.
- Dynamic Type(확대 글씨, `AXL` 포함)에서 제목·본문·코드 블록 줄간격과 여백이 깨지지 않도록 `UIFontMetrics`로 크기를 조정한다.

## 완료 기준 · 검증 (AC)

- [x] `PROD`/`STAGE` 합성 응답 디코딩, `StudyPhase` 4종·타임존·종료일 계산, `404`·ID 불일치 `Empty` 및 `Failure` 상태 전환: 단위 테스트(`DetailViewModelTests`, `StudyDetailMapperTests`, `StudyDetailContractTests` 등)로 확인.
- [x] 마크다운 렌더링·빈 커리큘럼 숨김·타이포그래피·동적 글씨(`AXL`): `sc-205`·`sc-206` 제어 Simulator `UIWindow` 렌더 및 `sc-218` 설치된 Debug `Mock` 앱 카드 탭 진입 캡처로 확인. (실제 배포 서버 QA는 별도 확인 대상)

## 미확정

- 공통 `ErrorView` 도입 및 상세 실패 화면 재시도 버튼 제공 여부.
