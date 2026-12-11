# SC-36 스터디 검색 Ready 전환 · 검증 증거

- **이슈**: ZAPP [`#36` [모바일앱] 스터디 검색](https://console.z-app.im/o/studyclub/projects/studyclub/issues/91db006e-2055-4660-a19e-9123287cc84b)
- **브랜치 / 기준**: `junsu/sc-36` (`origin/main` `f712c07` 위 1커밋)
- **Simulator**: `iPhone 17` / `iOS 27.2` (`C2C51011-7CBA-4989-AF20-D06861DFC118`)
- **실행 구성**: `Debug` (`life.studyclub.stage`), `MockRepository` 기본값, 앱 `UserDefaults` plist(`life.studyclub.stage.plist`) 제거 후 실행(저장 override 없음 — `study.search` `.ready` 기본 ON)

## 1. 이번 후보(`f712c07` + `study.search = .ready`)에서 직접 검증한 항목

### 빌드 & 직렬 단위 테스트
- **직렬 XCTest** (`xcodebuild ... -configuration Debug -destination 'platform=iOS Simulator,id=C2C51011-7CBA-4989-AF20-D06861DFC118' -parallel-testing-enabled NO test CODE_SIGNING_ALLOWED=YES CODE_SIGNING_IDENTITY=-`):
  - **269/269 통과, 실패 0, 건너뜀 0** (`StudySearchRepositoryTests` 2/2, `StudySearchViewModelTests` 9/9, `FeedCardsDensityTests`, `AppThemeTests`, `SettingAccountViewModelTests` 포함)
- **`Stage` Simulator 빌드**: `BUILD SUCCEEDED`
- **`Release` Simulator 빌드**: `BUILD SUCCEEDED`

### 기본 ON 노출 확인 (override 없음)
| 화면 | 검증 조건 | 캡처 |
|---|---|---|
| Main 기본 피드 + 검색창 | `f712c07` Design System v2.0 + `study.search = .ready`, `UserDefaults` override 없음 (`life.studyclub.stage.plist` 미존재) — `"스터디 검색"` 검색창 기본 노출 확인 | ![Main default search bar](01-main-default-search-bar.png) |

## 2. 검색 상태별 기존 Simulator 검증 참조 (`sc-76`, `sc-78`)

이번 호스트(Xcode 27.2 `Device Hub`)는 백그라운드 Accessibility 트리에 Main `UINavigationBar`/`UISearchBar`를 노출하지 않고, 포커스 없는 백그라운드 좌표 클릭을 Simulator 캔버스로 전달하지 않아 `--restore-window` 없이 실시간 검색바 입력/메뉴 조작을 재실행하지 않았다.

`SearchResultsViewController` 및 `StudySearchViewModel`의 검색 상태 동작과 레이아웃은 아래 기존 Simulator 증거 및 단위 테스트로 확인되어 있다.

- **[SC76 검색 구현·검증](../sc-76-search/README.md)**: 초기 빈 화면(`debug-real-initial.png`), 한국어 검색 결과(`debug-real-content.png`), 상태·분야 필터(`debug-real-filtered.png`), 0건 빈 상태(`debug-real-empty.png`), 검색 결과에서 상세 이동(`debug-real-closed-id86-detail.png`), 검색어 삭제 후 필터 유지(`debug-real-cleared-filters-retained.png`), 검색 취소 후 스크롤 복원(`debug-real-browse-before-search.png` / `debug-real-browse-after-cancel.png`), Release 검색 ON Main(`release-real-main-search-on.png`)
- **[SC78 검색 후속 네이티브 검증](../sc-78-search-qa/README.md)**: 두벌식 화면 키보드 입력·삭제(`korean-keyboard-study.png`, `korean-cleared.png`), Release 기본 OFF/ON 대조(`release-default-off.png`, `release-search-content.png`, `release-selected-detail.png`), 검색 전용 transport 실패·재시도(`search-transport-failure.png`, `search-deployed-retry-success.png`), 취소·상세 복귀 후 navigation title 복원
- **Design System v2.0 밀도·타이포 정렬(`f712c07` PR #33)**: `FeedCardsDensityTests`가 `StudyCardCell` 및 `ContentStateView` 레이아웃·타이포·탭 타겟을 검증

## 3. 미확인 / 후속 검증 범위

- **실기기 한국어 키보드 IME 및 배포 서버 QA**: 물리 기기에서의 한국어 키보드 조합·입력 반응과 실제 배포 서버 연동 QA는 **TestFlight 빌드(`#59`)**에서 확인할 예정이다.
