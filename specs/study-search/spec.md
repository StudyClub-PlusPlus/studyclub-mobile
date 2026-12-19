# 스터디 검색

> 상위 기획: [ST-006](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/stories/crew-browse-studies/PRD.md)
> 백엔드 계약: [specs/study/spec.md](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/study/spec.md)
> 디자인 기준: [DESIGN.md](../../DESIGN.md)
> ZAPP: `#I7` · `#36` · `#205` · `#217` · `#59`
> 피처 플래그: `study.search` (`Ready`, 기본 ON — UI 라벨은 `· 앱 재실행`이며, 앱 재실행과 `Repository`/`Mock 로그인 테스트` 변경에 따른 `installTabs()` 실행 시 메인 화면 생성과 함께 다시 읽음)
> 생성일: 2026-12-19 · 갱신일: 2026-12-19
> 상태: 구현완료

## WHAT

공개 스터디 전체를 대상으로 키워드 검색과 상태·분야 필터링을 제공하는 기능이다. 기본 탐색 목록(`study-browse`)과 데이터·필터·스크롤 상태를 완전히 분리해, 마감된 스터디도 검색 결과에서 바로 상세 화면으로 열 수 있다.

## 화면 흐름 · 진입 경로

- 스터디 탭 상단 `UISearchController` 검색창(플레이스홀더 `"스터디 검색"`)을 누르면 독립 결과 화면이 열린다.
- 로그인 상태나 `study.list-api` 플래그에 의존하지 않는다.
- 검색창 아래에 상태·분야 네이티브 메뉴 두 개가 있으며 기본값은 둘 다 `전체`다. 같은 결과 화면이 살아 있는 동안 고른 필터는 유지된다.
- 유효한 키워드를 입력하면 300ms 디바운스 후 자동 검색한다. 검색어 입력 중이거나 비어 있을 때는 필터 메뉴만 보여 주고 요청을 보내지 않는다.
- 결과 카드를 누르면 해당 `Study.ID`로 [스터디 상세](../study-detail/spec.md) 화면을 연다. 기본 목록에 없는 마감 스터디도 바로 열 수 있다.
- 취소 버튼을 누르면 검색어와 검색 결과만 비우고, 검색 전 스터디 목록의 스크롤 위치와 접혀 있던 내비게이션 바 제목 레이아웃을 복원한다.

## 화면 상태 계약

| 상태 | 조건 | 화면 동작 / 사용자 안내 |
|---|---|---|
| Idle | 빈 입력 또는 한글 조합 중 | 상태·분야 필터만 표시, API 미호출, EmptyView 미노출 |
| Loading | 유효 입력 후 디바운스·첫 요청 중 | 로딩 인디케이터 표시 |
| Content | 1건 이상 검색됨 | `StudyCardCell` 목록 + 다음 페이지가 있으면 하단 `"더 보기"` 버튼 |
| Empty | 유효 검색어 결과가 0건 | `"검색 결과가 없어요"` |
| Failure | 검색 요청 실패 | `"검색 결과를 불러오지 못했어요"` + `"다시 검색"` 버튼 |

- 다음 페이지 `"더 보기"` 버튼은 화면에 표시된 카드 수 기준이 아니라, 마지막 응답이 비어 있지 않고 원본 `offset + 반환 건수 < total`이어서 다음 오프셋이 존재할 때 표시한다(중복 제거로 화면 카드가 20건 미만이어도 다음 페이지가 있으면 노출).
- 추가 페이지 실패 시 기존 검색 결과를 유지하고 `"다음 결과 다시 시도"` 버튼으로 같은 `offset`을 다시 요청한다.
- 결과가 더 있는데 빈 페이지가 오면(`stalled`) 자동 진행을 멈추고 `"처음부터 다시 검색"` 버튼으로 초기 검색을 안내한다.
- 검색 결과를 스크롤하면 키보드가 자동으로 내려간다(`onDrag`).

## API · 데이터 매핑 (BE 정본 대비 모바일 차이만)

- 별도 검색 API 없이 공개 `GET /api/studies?keyword={keyword}&offset={offset}&limit=20`을 호출한다.
- `status` 필터 메뉴는 `전체`(미전송)·`모집 중`(`RECRUITING`)·`진행 중`(`ONGOING`)·`종료`(`CLOSED`)만 제공한다. 현재 운영(PROD) 서버가 `status=UPCOMING` 요청을 HTTP 400으로 거절하므로, PROD 배포 전까지 검색 필터에서 `UPCOMING`을 제외한다(단, 목록·상세 카드의 `시작 예정` 표시는 지원한다).
- `category` 필터 메뉴는 서버 `StudyCategory` 11종을 사용하며 `전체` 선택 시 파라미터를 생략한다.
- 기기 타임존 정규화(`?timeZone=`)와 응답 DTO·매퍼는 [스터디 둘러보기](../study-browse/spec.md)와 공유한다.
- 빈 키워드 입력이 ViewModel 경계 밖에서 호출되더라도 Real `Repository`는 `RepositoryError.invalidData`로 방어하고 네트워크 요청을 보내지 않는다. Debug `MockRepository`는 검색 화면의 빈 입력 차단에 의존한다.

## 플랫폼·OS 제약 (iOS / App Store)

- 한국어 키보드 입력(IME) 조합 중(`markedTextRange != nil`)에는 검색 요청을 시작하지 않고 조합 확정 후에만 디바운스를 시작한다.
- `UISearchController`가 활성화될 때 원래 목록의 `contentOffset`을 저장했다가 검색 취소 시 복원한다.

## 완료 기준 · 검증 (AC)

- [x] 빈 입력/조합(`markedTextRange != nil`) 중 무요청·300ms 디바운스·늦은 이전 응답 무효화: 제어 단위 테스트(`StudySearchViewModelTests` 등)로 확인. (`sc-78-search-qa` 실키보드 입력에서는 `markedTextRange`가 `nil`로 관측돼 `markedTextRange != nil` 경로는 단위 테스트 근거)
- [x] 독립 필터 유지, `CLOSED` 스터디 상세 진입 및 취소 후 스크롤·내비게이션 바 복원: 단위 테스트 및 `sc-76`/`sc-78`/`sc-36` Simulator 검증으로 확인.
- [ ] `#59` TestFlight 빌드에서 실기기 한국어 IME 조합 입력과 배포 서버 응답을 최종 확인한다. (공개 출시 전 필수 확인 조건)

## 미확정

- BE `UPCOMING` 상태 필터가 PROD에 배포된 뒤 검색 상태 메뉴에 `"시작 예정"`을 포함할지 여부는 배포 일정에 맞춰 결정한다.
