# 스터디 목록·검색 분리 및 연결 계획

상태: SC36에서 Simulator 검색 QA를 거쳐 `study.search`를 Ready·기본 ON으로 전환했다. Ready는 기본 노출 결정이며, 실기기 한글 IME와 배포 서버 QA는 #59(TestFlight)에서 공개 배포 전에 확인한다. 아래 2026-09-18 계획은 역사 기록이며 현재 구현·배포 완료 기준으로 읽지 않는다.

## 2026-10-23 구현 계약 갱신 · #96 / SC74–76

검색은 로그인과 독립적이다. `study.search`는 Ready·기본 ON이며 목록·인증 플래그와 별도로 적용한다. 아래 2026-09-18의 OPEN/cohort 및 14개 카테고리 설명은 당시 소스 기록이다. 현재 요청은 `GET /api/studies?keyword=<text>&offset=0&limit=20`이고, 필터를 고르면 `status=RECRUITING|ONGOING|CLOSED`, `category=<11개 StudyCategory>`를 보낸다. 전체는 해당 파라미터를 생략한다. 인증 헤더·별도 검색 endpoint·DTO를 추가하지 않는다.

현재 서버 근거는 [main 61d46fb1의 Controller](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/61d46fb1d78a7b4744cb4aaa40c07ebfbc8791e7/backend/api/src/main/java/com/studyclub/api/study/StudyController.java), [DAO](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/61d46fb1d78a7b4744cb4aaa40c07ebfbc8791e7/backend/api/src/main/java/com/studyclub/api/study/StudyListJpqlDao.java), [카테고리](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/61d46fb1d78a7b4744cb4aaa40c07ebfbc8791e7/backend/domain/src/main/java/com/studyclub/domain/study/StudyCategory.java)다. 공개·숨김 아님·DRAFT 제외이며 최신 기수로 묶지 않는다. 키워드는 제목·한 줄 소개를 검색한다. 예전 최신 기수 제한 문제는 현재 소스에서 제거됐다. 소스 확인은 배포 API 검증과 구분한다.

기존 RepositoryProtocol/Repository와 page DTO·Mapper를 재사용한다. 검색은 offset 기반 20건 페이지를 사용하며 raw 응답 개수로 다음 offset을 계산한다. 필터 기본값은 전체다. 네이티브 메뉴 두 개를 검색창 아래에 두고 같은 컨트롤러가 살아 있는 동안 선택을 유지한다. 상태 메뉴는 전체·모집 중·진행 중·종료다. 기존 목록의 snapshot·필터·스크롤과 공유하지 않는다. 초기 빈 입력은 네트워크와 EmptyView를 만들지 않는다.

- [SC74 플래그](https://app.notion.com/p/benkang/bc3ca14ace214695b1f0f6fdc2a5d300)
- [SC75 API](https://app.notion.com/p/benkang/0a7a5b87384e449f927a571f25bc7f6b)
- [SC76 화면·연결](https://app.notion.com/p/benkang/b04d98d0e7434be9b8e54402acc2424a)

UISearchController 결과 화면·ViewModel·필터·snapshot을 구현했다. Main은 생성 시 플래그를 고정하며 변경은 앱 재실행 또는 기존 루트 재생성 후 적용한다. 검색 입력 시작 전에 원래 탐색 offset을 한 번 저장하고 취소 후 복원한다. 검색 결과의 ID는 모집 목록 조회 없이 Detail로 전달한다. 300ms 자동 갱신과 삭제·조합·필터 교체·종료의 취소 guard를 구현했다.

SC76 당시에는 Debug Real에서 인증 OFF 검색, 초기 빈 화면·0건·내용·상태/분야 필터·다음 페이지·종료 ID86 상세·지움·필터 유지와 취소 후 목록 위치를 확인했다. 한글 문자열은 AX setValue로 입력했으므로 당시에는 실제 markedTextRange 조합 검증이 아니었고, 실제 한글 IME 조합과 배포별 QA를 후속 조건으로 남겨 두었다. Mock·제어된 실패 화면·실제 공개 서버와 단위 테스트 근거를 구분한 당시 후보 기록은 `docs/evidence/sc-76-search/`에 두었으며 당시 구현 확인만으로 Ready 전환을 뜻하지 않았다.

SC78 후속에서 검색 취소 후 offset을 복원한 다음 navigation bar layout을 갱신해 접힌 제목도 복원한다. 실제17e 한국어 화면 키 입력·확정·삭제, ordinary Release의 override 없는 기본 OFF·검색 ON·상세 복귀, 검색 전용 client transport 실패와 동일 조건 실제 배포 재시도를 확인했다. 이 한국어 입력기는 updater·editingChanged·다음 실행 차례 모두 marked range를 nil로 제공했다. native marked!=nil·sub300ms 연타를 관측했다고 확대하지 않으며, 해당 취소/조합 guard는 deterministic 테스트와 구분한다. 상세 후보·관측 한계는 [SC78 증거](../evidence/sc-78-search-qa/README.md)를 따른다. 이후 SC36에서 Simulator QA를 마치고 Ready·기본 ON으로 전환했다. Ready는 기본 노출 결정이며, 실기기 한글 IME와 배포 서버 QA는 #59(TestFlight)에서 공개 배포 전에 확인한다.

## 이하 2026-09-18 초기 계획 · 역사 기록

## 1. 두 피처의 책임 분리

| 피처 | 담당 영역 및 책임 | 아키텍처 규칙 |
|---|---|---|
| 스터디 목록 | 모집 중 스터디 기본 표시(`?status=OPEN`), 기본 탐색 데이터·상태(loading/content/empty/failure), 스크롤 위치 및 기본 필터 상태 보존, 검색 진입점 제공. status는 코호트 모집 상태(DRAFT/OPEN/CLOSED) | UIKit MVVM + Repository 준수, DTO는 Data 내부에 격리 |
| 스터디 검색 | 전체 공개 스터디 대상(필터 기본값 '전체', 즉 status·category 파라미터 미전송), 독립 결과 VC 및 ViewModel, query 상태 및 디바운스 자동 갱신, 독자적 검색 필터 상태 관리(기본 탐색 필터와 분리·상호 영향 없음), 검색 결과 상태(loading/content/empty/failure), 항목 선택 시 Study.ID 전달. 카테고리 필터(`?category=<StudyCategory>`) BE 지원 확인. 모집 상태 필터(`?status=OPEN` 등) BE 지원 확인. 필터 범위는 모집 상태 + 카테고리. 선택 UI·레이블·배치만 미결정 | UIKit MVVM + Repository 준수, DTO는 Data 내부에 격리 |

## 2. 피처 간 연결 계약 초안

- **데이터 격리**: 검색 결과 데이터로 호스트(기본 목록)의 Diffable DataSource snapshot이나 items를 직접 덮어쓰지 않는다.
- **필터 상태 격리**: 검색의 필터 상태는 독자적으로 동작하며, 기본 탐색 목록의 필터 상태를 변경하거나 상속받지 않는다.
- **상세 이동 연결 및 Study.ID 직접 전달**: 검색 결과에서 특정 스터디 선택 시 `Study.ID`를 호스트 VC에 전달하여 Detail 화면으로 이동한다. 마감된 스터디 등 기본 탐색 목록(모집 중)에 존재하지 않는 항목도 `Study.ID`로 상세를 열 수 있어야 하며, 기본 탐색 ViewModel의 내부 목록 조회를 요구하지 않는다 (구체적인 callback/delegate 이름은 상세 설계 시 확정).
- **상태 보존 검증**: 검색 모드 종료(Cancel) 시 원래 탐색 목록의 필터와 스크롤 위치가 유지되는지 실제로 확인한다. `UISearchController`가 상태를 무조건 정확히 복원해 준다고 전제하지 않는다.
- **비동기 격리 및 늦은 응답 방지**: 빠른 입력 시 이전 검색의 늦은 응답(late earlier response)이 최신 결과를 덮어쓰지 못하도록 보장한다. 검색 종료 시 진행 중인(pending/in-flight) 검색 작업이 기본 탐색 목록의 상태를 변경하지 못하도록 요청 수명주기를 격리한다.

## 3. 두 피처 이슈 초안

- **스터디 목록 이슈 #92 (개발 중 상태 유지)**
  - **목적**: 모집 중 스터디 목록 기본 탐색 제공 (현재 진행 중인 #92에 합의 범위를 반영)
  - **포함 범위**: 기본 목록 UI, Repository 연동, 상태 전이(loading/content/empty/failure), 스크롤 및 기본 필터 보존
  - **검증 기준**: 목록 렌더링, 로딩/빈 상태/실패 경로 처리, 스크롤 동작 단위 및 UI 테스트
  - **후속 구체화**: 탐색 필터 세부 UI 정책. 새로고침·페이지네이션의 필요 여부와 방식은 API 연동 명세에서 정하며, 이 초안에서 구현이나 제외를 확정하지 않는다.
- **스터디 검색 이슈 #96 (기존 미착수 중복 상세 초안을 검색으로 변경)**
  - **목적**: 전체 공개 스터디 대상 키워드 검색 및 결과 확인
  - **포함 범위**: 독립 UISearchController 결과 VC/ViewModel, 검색 디바운스 입력 처리, 독자적 필터(기본값 '전체', 모집 상태·카테고리 필터 BE 확인), 초기 빈 검색어는 검색창 플레이스홀더+필터만 표시(EmptyView 미표시, 전체 스터디 네트워크 요청 미발생), 유효 검색어 0건 시에만 EmptyView 표시, 검색어 삭제 시 초기 상태 복귀 및 pending/in-flight 응답 무효화, 선택한 Study.ID의 호스트 전달 (탐색 목록 부재 항목 포함)
  - **검증 기준 (Acceptance)**:
    - 초기 진입(빈 검색어) 시 EmptyView가 노출되지 않으며 전체 스터디 조회 네트워크 요청이 발생하지 않음
    - 유효한 검색어 입력 후 결과 0건 시에만 '검색 결과 없음'(EmptyView)이 로딩/실패와 구분되어 표시됨
    - 검색어 삭제 시 초기 플레이스홀더/필터 상태로 정상 복귀하며 이전 지연 응답이 무효화됨
    - 빠른 입력 시 디바운스가 동작하며 Search 버튼 제출 없이 입력 일시 멈춤 시 자동 갱신
    - 한글 입력기(IME) 조합(composition) 중/완료 상태 처리 검증
    - 이전 검색의 늦은 응답이 최신 검색 결과를 덮어쓰지 않음
    - 검색 종료 시 pending/in-flight 작업이 원래 탐색 상태를 변경하지 않음
    - 마감 스터디 등 기본 목록에 없는 결과도 Study.ID를 통해 상세 화면 정상 진입
  - **미결정 사항**: 모집 상태·카테고리 필터 UI·레이블·배치, 재진입 시 변경된 필터 유지 여부 (빈 검색어 진입 동작은 결정 완료)
  - **구현 시 조정**: 디바운스 대기 시간은 입력 반응과 요청 빈도로 조정한다. 새로고침·페이지네이션의 필요 여부와 방식은 API 연동 명세에서 구체화한다.
- **연결 검증**: 두 피처 간 연결 확인은 별도의 거대한 제3의 피처로 부풀리지 않고, 통합 시점의 작은 후속 체크 태스크로 검증한다.

## 4. 자산 재사용 및 아키텍처 원칙

- 피처 분리가 별도의 target, package, 독립 네트워크 스택 또는 중복 Repository 생성을 의미하지 않는다.
- 공통 스터디 카드 UI 표현, Domain 모델(`Study`), 기존 Repository 및 `RepositoryFactory` 자산을 재사용한다.
- 새로운 공통 추상화 계층, UseCase, Coordinator, Router 등을 임의로 도입하지 않는다.
- 백엔드 명세에 없는 임의의 API 쿼리 파라미터나 DTO 필드를 임의로 발명하지 않는다.

## 5. Feature Flag 및 병행 개발 전략

- Feature Flag와 trunk 기반 개발을 통해 스터디 목록 피처 전체 완료를 기다리지 않고 검색 개발을 병행한다.
- 검색 플래그 OFF 상태에서 검색 진입 UI 비노출 및 불필요한 검색 네트워크 요청 억제를 확인한다 (플래그 명칭 미정).

## 6. 공통 참고자료 (원본 및 기준본)

- [FE 디자인 시스템 원본](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/develop/frontend/packages/design/docs/design-system.md) · [작업 기준본](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/94d6eb351dfef240d2c8ee2fd86152784fa0ae05/frontend/packages/design/docs/design-system.md)
- [FE 토큰 원본](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/develop/frontend/packages/design/tokens.css) · [작업 기준본](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/94d6eb351dfef240d2c8ee2fd86152784fa0ae05/frontend/packages/design/tokens.css)
- [Controller 최신](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/develop/backend/api/src/main/java/com/studyclub/api/web/StudyController.java) · [기준본](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/94d6eb351dfef240d2c8ee2fd86152784fa0ae05/backend/api/src/main/java/com/studyclub/api/web/StudyController.java)
- [StudyListResponse 최신](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/develop/backend/api/src/main/java/com/studyclub/api/study/StudyListResponse.java) · [기준본](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/94d6eb351dfef240d2c8ee2fd86152784fa0ae05/backend/api/src/main/java/com/studyclub/api/study/StudyListResponse.java)
- [FE 목록 mobile 캡처](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/94d6eb351dfef240d2c8ee2fd86152784fa0ae05/frontend/apps/core-front/e2e/screen-catalog/specs/__screenshots__/study-list--default--mobile.png) — 목록/default/mobile, FE fixture (실제 운영/앱 검색 완료 증거가 아니며, 별도 검색 API 존재나 배포를 단정하지 않음)

## 7. API 연동 시 확인할 차이

- BE 기준: develop 94d6eb351dfef240d2c8ee2fd86152784fa0ae05. category/status는 Controller → Service → Repository에 구현되어 있고 관련 통합 테스트 소스가 있다. 이번 문서 작업에서 테스트 실행이나 배포 서버 호출은 하지 않았다.
- 현재 Service는 최신 기수가 없는 공개 스터디를 목록에서 제외한다. 전체 공개 스터디 검색 정책을 임의로 좁히지 않고 BE와 확인한다.
- DRAFT enum의 존재를 앱 필터 선택지 노출 승인으로 해석하지 않는다. 요일·시간대 필터는 범위에서 제외한다.

## 8. 게시한 작업 이슈

- [Notion #92 스터디 목록](https://app.notion.com/p/benkang/3d283feabad380e995dbe12fc8ea2536)
- [Notion #96 스터디 검색](https://app.notion.com/p/benkang/3d283feabad38066a5f4de97e369b382)
- [Notion 모바일 PRD](https://app.notion.com/p/benkang/3c083feabad3810c9e56d9c2e4d329b5)

2026-09-18 합의와 본문·원본 링크를 게시하고 확인했다. 목록은 개발 중, 검색은 시작 전 상태를 유지한다.
