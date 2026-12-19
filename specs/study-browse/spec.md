# 스터디 둘러보기 (Main List)

> 상위 기획: [ST-006](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/stories/crew-browse-studies/PRD.md) · [POL-0002](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/_registry/policies/POL-0002-study-status.md) · [POL-0006](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/_registry/policies/POL-0006-timezone.md)
> 백엔드 계약: [specs/study/spec.md](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/study/spec.md)
> 디자인 기준: [DESIGN.md](../../DESIGN.md)
> ZAPP: `#I7` · `#32` · `#205` · `#217`
> 피처 플래그: `study.list-api` (`Ready`, 기본 ON) — 화면 생성 시 고정
> 생성일: 2026-12-19 · 갱신일: 2026-12-19
> 상태: 구현완료

## WHAT

비로그인 사용자도 앱을 열자마자 바로 모집 중인 스터디를 둘러볼 수 있는 첫 탭 목록 화면이다. 20건 단위 무한 스크롤과 당겨서 새로고침을 제공하며, 카드를 누르면 해당 ID의 스터디 상세 화면을 연다.

## 화면 흐름 · 진입 경로

- 앱 초기 진입 시 첫 번째 탭(`스터디`, 큰 제목 `스터디`)으로 표시된다.
- 화면이 만들어질 때 첫 페이지(`offset=0`)를 자동으로 1회 요청한다.
- 스크롤이 목록 끝 근처에 닿으면 다음 페이지를 자동으로 불러온다(별도 더 보기 버튼 없음).
- 당겨서 새로고침(pull-to-refresh) 시 첫 페이지부터 다시 불러오며, 진행 중이던 추가 페이지 요청은 취소한다.
- 카드를 누르면 안정적인 `Study.ID`를 상세 화면에 넘겨 상세 화면을 연다. 상세에서 돌아오거나 검색을 취소해도 목록과 스크롤 위치를 그대로 유지한다(자동 재조회 안 함).
- `study.search`가 ON이면 상단 검색창에서 [스터디 검색](../study-search/spec.md) 결과 화면을 연다.

## 화면 상태 계약

| 상태 | 조건 | 화면 동작 / 사용자 안내 |
|---|---|---|
| Loading | 첫 요청 진행 중 | 중앙 로딩 스피너 및 안내 문구 |
| Content | 1건 이상 로드됨 | 1열 카드 목록(분야·상태, 제목, 요약, 인원·정원·일정) |
| Empty | 첫 페이지 0건 (`total == 0`) | `"아직 열린 스터디가 없어요"` (당겨서 새로고침 가능) |
| Failure | 첫 페이지 요청 실패, 또는 첫 응답 `items`가 0건인데 `offset < total` | `"목록을 불러오지 못했어요"` (재시도 버튼 없음, 당겨서 새로고침 가능) |
| Unavailable | `study.list-api` OFF (Real) | `"아직 제공되지 않는 기능이에요"` / `"스터디 목록은 준비 중이에요."` (API 미호출, 새로고침·페이징 없음) |

- 카드 요약 줄 수 제한(최대 2줄)은 `study.design-system` ON일 때만 적용한다(OFF에서는 줄 수 제한 없음).
- 카드 하단 인원·정원 표기는 `capacity`가 있으면 `"참여 N/M명"`, `nil`이면 `"참여 N명 · 정원 제한 없음"`을 표시하고, `schedule`이 비어 있지 않으면 뒤에 `" · <일정>"`을 덧붙인다.
- 이미 목록이 표시된 상태에서 추가 페이지 `items`가 0건인데 `offset < total`이면 기존 목록을 유지하고 자동 추가 요청을 멈춘다(새로고침 시에는 오류 안내 후 기존 목록 유지).
- 추가 페이지 실패 시 이미 불러온 목록과 현재 커서를 유지하고, 하단 푸터에서 같은 `offset` 재시도를 제공한다.
- 새로고침 실패 시 기존 목록과 커서를 유지하고 작은 오류 표시 후 인디케이터를 닫는다. 새로고침이 빈 배열(`total == 0`)로 성공하면 기존 목록과 선택 상태를 비운다.

## API · 데이터 매핑 (BE 정본 대비 모바일 차이만)

- `GET /api/studies?status=RECRUITING&offset={offset}&limit=20`을 인증 없이 호출한다.
- 기기 타임존이 서버 허용 목록(표준 IANA 지역 ID 또는 `UTC` 정규화 값)에 맞을 때만 `?timeZone=` 쿼리를 붙이고, 그 외 구식·고정 오프셋 ID는 생략해 서버 기본값(`Asia/Seoul`)을 쓰도록 한다.
- 다음 요청 오프셋은 중복 제거 후 카드 수가 아니라 응답의 `offset + items.count`로 계산한다.
- 페이지 안이나 페이지 사이에 같은 `studyId`가 다시 오면 처음 위치를 유지하고 최신 카드 값으로 교체한다.
- `currentApplicants`는 `main` 기준 정원 대상 `ACTIVE` 인원, `beta` 기준 `ACTIVE`·`COMPLETED` 합산값이 내려오며 클라이언트가 정원 초과 여부를 임의로 거절하거나 `phase`를 재계산하지 않는다.
- Debug `Mock` 모드에서 `study.list-api`가 OFF이면 샘플 첫 페이지만 1회 표시하고 새로고침과 페이징을 끈다.

## 플랫폼·OS 제약 (iOS / App Store)

- UIKit `UICollectionViewDiffableDataSource`와 self-sizing 카드 셀(`StudyCardCell`)을 사용한다.
- `study.design-system` ON에서는 OS 다크 모드와 무관하게 라이트 테마(Cobalt / Cool Slate)를 유지한다.
- 요청 Task를 하나만 보관해 새로고침 시 이전 추가 요청을 취소하고, 취소된 Task의 결과·오류·완료 처리가 현재 화면 상태를 덮어쓰지 않도록 막는다.

## 완료 기준 · 검증 (AC)

- [x] `study.list-api` ON/OFF에 따라 Real/Mock 목록, 페이징, 새로고침, 미제공 상태 분리 동작: `sc-92`·`sc-217` 단위 테스트 및 Simulator 확인.
- [x] 추가 페이지 실패 시 목록 유지 + 동일 오프셋 재시도, 새로고침 취소, 중복 ID 교체, 빈 결과 시 선택 초기화: `MainViewModelTests` 단위 테스트 및 Simulator 확인. (배포별 실서버 QA는 별도 확인 대상)

## 미확정

- 공통 `ErrorView`와 첫 페이지 실패 재시도 버튼은 별도 공통 UI 작업으로 미뤄져 있다.
