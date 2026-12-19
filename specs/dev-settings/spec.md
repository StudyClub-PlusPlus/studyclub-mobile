# 개발 설정 (Development Settings)

> 상위 기획: — (Debug 전용 내부 도구)
> 백엔드 계약: —
> 디자인 기준: [DESIGN.md](../../DESIGN.md) · [SWIFTUI.md](../../docs/engineering/SWIFTUI.md)
> ZAPP: `#I7` · `#37` · `#38`
> 피처 플래그: — (모든 피처 플래그를 조회·토글·초기화하는 관리 화면)
> 생성일: 2026-12-19 · 갱신일: 2026-12-19
> 상태: 구현완료

## WHAT

Debug 빌드에서 서버 없이도 `Mock`/`Real` 데이터 소스, `Mock` 로그인 상태(비회원/회원), 각 기능의 피처 플래그를 앱 안에서 바로 바꿔 볼 수 있는 개발·QA용 설정 화면이다. Release 빌드에는 포함하지 않는다.

## 화면 흐름 · 진입 경로

- Debug 빌드에서 하단 탭 바의 첫 번째 탭(`스터디`)을 0.7초 이상 길게 누르면 `Development Settings` 모달이 열린다. 일반 탭이나 다른 탭 길게 누르기에서는 열리지 않는다.
- 상단 우측 `"닫기"` 버튼으로 모달을 닫는다.
- `기타` 섹션에서 `Repository`(`Mock`/`Real`), `Mock 로그인 테스트`(`Mock` 모드일 때만 노출), `Reset Flag to Default`를 선택할 수 있다.
- **탭 루트 재구성 기준**:
  - `Repository` 모드는 **현재와 다른 모드**로 바꿀 때만 모달을 닫고 두 탭의 내비게이션 스택을 처음부터 다시 만들어 `스터디` 탭으로 돌아간다(같은 모드를 다시 선택하면 재구성하지 않는다).
  - `Mock 로그인 테스트`는 **이미 선택된 상태를 다시 골라도** 모달을 닫고 탭 루트를 재구성한다(Mock 로그아웃 후 저장된 회원 시드를 다시 적용하기 위함).
  - 재구성 중 기존 계정 작업 정리(`invalidate`)가 실패하면 기존 화면을 유지하고 재시도 알림을 띄운다.

## 화면 상태 계약

| 섹션 | 항목 | 동작 |
|---|---|---|
| 기타 | `Repository` (`Mock` / `Real`) | 선택 알림 후 변경 시 탭 루트 재구성 (`Debug` 기본 `Mock`) |
| 기타 | `Mock 로그인 테스트` | `Mock` 모드에서만 표시. `비회원 · 비로그인` / `회원 · 로그인`(기본 닉네임 `"테스트 회원"`) 선택, 동일 항목 재선택 시에도 재구성 |
| 기타 | `Reset Flag to Default` | 저장된 모든 플래그 override 삭제 후 섹션 즉시 다시 표시 (`Repository`·Mock 세션은 유지) |
| `Ready` | `study.list-api`, `study.detail-api`, `study.search`, `study.design-system`, `account.mypage`, `auth.google-login`, `study.my-studies` | 기본 ON. 행 전체 또는 스위치 탭으로 토글 |
| `InProgress` | `account.discord-link`, `study.application` | 일반 Debug·Release 기본 OFF, `STAGE` 기본 ON |

- `Ready` / `InProgress` 섹션이 비어 있더라도 섹션 헤더는 유지한다.
- UI 라벨상 `· 앱 재실행`이 붙은 플래그(`study.search`, `study.design-system`, `account.mypage`) 중 `study.design-system`은 프로세스 시작 시 1회 고정돼 앱을 완전히 종료한 뒤 다시 실행해야 반영되지만, `study.search`와 `account.mypage`는 `Repository` 모드 또는 `Mock 로그인 테스트` 변경으로 `installTabs()`가 실행될 때도 다시 읽힌다.

## API · 데이터 매핑 (BE 정본 대비 모바일 차이만)

- 설정을 저장하거나 초기화하는 동작 자체는 별도 API 요청을 보내지 않고 `DevelopmentSettingsStore`가 `UserDefaults` 값을 읽고 쓴다(단, `Real` 모드로 탭 루트를 재구성하거나 `auth.google-login` 플래그를 변경하면 새 화면의 목록 조회나 세션 복원 요청이 시작될 수 있다).
- **저장 키 우선순위**:
  - 피처 플래그 override는 `development.featureFlags` 딕셔너리에 안정적인 문자열 ID(`study.list-api` 등)를 키로 저장한다. Debug와 Release 모두 stage 기본값(`Ready` ON, `InProgress` OFF, `STAGE` 전부 ON)보다 저장된 override를 먼저 읽는다.
  - `Repository` 모드는 Debug에서만 저장값을 읽고, **Release는 저장값과 무관하게 항상 `Real`**을 사용한다.
- **플래그 반영 시점 차이**:
  - `study.design-system`: 프로세스 시작 시 `AppTheme`이 1회 고정(앱을 완전히 종료한 뒤 다시 실행 시 반영).
  - `study.search`, `account.mypage`, `study.list-api`, `study.detail-api`, `study.my-studies`: 앱을 다시 실행할 때뿐 아니라 `Repository` 모드 또는 `Mock 로그인 테스트` 변경으로 `installTabs()`가 실행될 때도 새 화면·`Repository`를 생성하며 다시 읽는다.
  - `auth.google-login`: 토글/리셋 시 콜백으로 설정 화면에 즉시 알림.
  - `account.discord-link`: 다음 프로필 모달 열기 시 반영.
  - `study.application`: 요청 진입과 `401` 재시도 직전에 실시간 확인(이미 커밋된 서버 응답은 가리지 않음).
  - `Reset Flag to Default`는 사용하지 않게 된 이전 플래그 ID까지 딕셔너리에서 깔끔히 제거하고, `InProgress` 플래그(`account.discord-link`, `study.application`)도 저장된 override를 지워 stage 기본값으로 되돌린다.

## 플랫폼·OS 제약 (iOS / App Store)

- 앱 전체에서 유일하게 허용된 **SwiftUI + `@Observable`** 예외 화면이며, UIKit `UIHostingController`에 담아 표시한다(`#if DEBUG`로 Release 빌드에서 컴파일 제외).
- 탭 바의 `스터디` 아이템은 UIKit 공개 뷰 계층에서 현재 탭 제목 레이블을 포함하는 `UIControl` 좌표로 판별해, 비공개 API(KVC)나 화면 비율 추정에 의존하지 않는다.

## 완료 기준 · 검증 (AC)

- [x] `스터디` 탭 0.7초 롱프레스로만 모달이 열리고, Release 빌드에는 진입점과 화면 코드가 포함되지 않는다.
- [x] `Repository` 전환, `Mock 로그인 테스트` 재선택 시드 복구, 플래그 토글·리셋, 재실행 후 설정 유지: `sc-37`/`sc-38`/`sc-70` Simulator 수동 검증으로 확인.

## 미확정

- 없음
