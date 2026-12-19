# SC-206 내 스터디 역할·상태 용어 통일 및 레거시 정리 · Visual Evidence

- Branch: `junsu/sc-206` (branched from `origin/main` `5a3d9b9`)
- Simulator: `iPhone 17` / `iOS 27.3` (`47561E8F-2B99-4584-99BA-8C2A65BDA4CE`)
- Build / Mode: `Debug` (`life.studyclub.stage`), `MockRepository`, `study.design-system` ON (default)
- XCTest: `xcodebuild test -project ios/studyclub.xcodeproj -scheme studyclub -configuration Debug -destination "id=47561E8F-2B99-4584-99BA-8C2A65BDA4CE" -parallel-testing-enabled NO` — **271/271 passed, 0 failures**
- Builds: `Stage` and `Release` Simulator builds both `BUILD SUCCEEDED`

## Scope Note

1. **Domain & Data (`MyStudy`, `MyStudyDTO`, `MyStudyMapper`, `MockRepository`)**:
   - `ParticipantStatus`: `PAUSED` 제거, `DELETED` 추가 (`ACTIVE` / `WITHDRAWN` / `COMPLETED` / `DELETED`), Data 매핑 경계에서 레거시 `"PAUSED"`는 `[MyStudyDTO]` 디코딩이 깨지지 않도록 `relation` 기준(`.completed`/`.withdrawn`/`.active`)으로 호환 매핑, `MyStudyMeetingDTO`는 레거시 PROD 킥오프 회차(`sequence == 0`) 허용(`sequence >= 0`)
   - `ParticipantRole`: `CO_LEADER` 제거 (`MEMBER` / `LEADER`)
   - `MyStudy`: `captain: Bool` 추가 (`MyStudyDTO`는 `Bool?` 디코딩 후 `captain ?? false` 매핑)
2. **Presentation Terminology & Filtering (`MyStudiesListViewModel`)**:
   - `participantStatus == .deleted` 항목은 카드 목록에서 제외(전체 `.deleted` 시 `.empty`)
   - 역할: `captain == true` → `"캡틴"`, `captain == false` & `.leader` → `"네비게이터"`, `.member` → `"크루"`
   - 참여 상태(`relation`): `.upcoming` → `"시작 전"`, `.ongoing` → `"참여 중"`, `.completed` → `"완주"`, `.withdrawn` → `"참여 중단"`
3. **Dead Code Removal**:
   - `MyStudiesViewController.swift`, `DeliveryFormat.swift`, `DeliveryFormat+DisplayText.swift` 삭제 및 `deliveryFormat` / `DeliveryFormat` 참조 전량 제거

## Simulator Captures

| Screen / State | Provenance | Capture |
|---|---|---|
| Main feed (installed Debug app) | Ordinary installed Debug app (`life.studyclub.stage`), `MockRepository`, guest (`01-main-default.png` via `xcrun simctl io screenshot`) | ![Main default](01-main-default.png) |
| MyStudies cards (controlled Simulator render) | Controlled Debug Simulator `UIWindow` render (`MyStudiesListViewController` + `MyStudiesListViewModel` + `MockRepository`, `02-mystudies-mock-cards.png`): `크루` · `참여 중`, `네비게이터` · `시작 전`, `캡틴` · `완주`, `크루` · `참여 중단` 확인 | ![MyStudies mock cards](02-mystudies-mock-cards.png) |
| Detail without `deliveryFormat` (controlled Simulator render) | Controlled Debug Simulator `UIWindow` render (`DetailViewController` + `DetailViewModel(studyID: "1")` + `MockRepository`, `03-detail-without-delivery-format.png`): `스터디  ·  정원 8명  ·  모집 중` 메타데이터 확인 | ![Detail without delivery format](03-detail-without-delivery-format.png) |

## Verification Boundaries & Unverified Interactive Paths

- **macOS screen lock (`screen_locked`)**: 캡처 시점에 Mac 화면이 잠겨 있어 `orca computer` / `Device Hub` 기반의 설치 앱 탭·카드 터치 내비게이션은 수행할 수 없었습니다(`--restore-window` 미사용 원칙 준수). 따라서 `02`/`03`은 임시 제어 호스트(최종 테스트·커밋 전 제거)로 동일 ViewController·ViewModel·`MockRepository`를 Simulator `UIWindow`에 렌더링해 확인한 화면입니다.
- **Live backend `/api/me/studies`**: 실제 배포 서버 응답 디코딩은 이번 Mock 검증 범위에 포함되지 않으며, `DELETED`·`captain`(`Bool?` 생략/`null` 기본 `false`)·레거시 `"PAUSED"` `relation` 호환 매핑·킥오프 `sequence == 0` 허용 및 `"CO_LEADER"` 거부 규칙은 `MyStudyMapperTests` / `MyStudiesListIntegrationTests` 단위 테스트로 검증했습니다.
