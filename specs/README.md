# Mobile Specs — StudyClub

StudyClub 모바일 앱(`studyclub-mobile`)의 기능별 Single Source of Truth(SSOT) 인덱스다.
엔지니어링 공통 규칙(아키텍처, UIKit, 상태·동시성, 테스트)은 [docs/engineering/INDEX.md](../docs/engineering/INDEX.md)를, 제품 전체 방향과 로드맵은 [MOBILE_PRD.md](../docs/product/MOBILE_PRD.md)를 참고한다.

## SSOT 경계 원칙

- 백엔드 API 스키마, 에러 코드, 도메인 정책의 정본은 [studyclub-engineering/specs](https://github.com/StudyClub-PlusPlus/studyclub-engineering/tree/beta/specs)다. 모바일 스펙에 서버 명세를 복사해 중복 관리하지 않는다.
- 모바일 스펙에는 앱의 화면 흐름, 진입·복귀 규칙, 상태별 UI, BE 정본과 다른 모바일 전용 차이(PROD/STAGE 하위 호환, 로컬 필터링 등), iOS/App Store 제약만 기록한다.
- 기능의 구현·배포 상태가 바뀌면 코드와 같은 PR에서 해당 `specs/<feature>/spec.md`와 아래 표를 함께 갱신한다.

## 기능 목록

| 기능 | 폴더 | 상태 | 피처 플래그 | ZAPP | 상위 기획 / BE 스펙 | 설명 |
|---|---|---|---|---|---|---|
| 스터디 둘러보기 | [study-browse/](./study-browse/spec.md) | 구현완료 | `study.list-api` (Ready) | `#32` · `#205` · `#217` | `ST-006` · `POL-0002` · `POL-0006` / [study](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/study/spec.md) | 비로그인 첫 진입 모집 중 스터디 목록, 무한 스크롤·당겨서 새로고침 |
| 스터디 검색 | [study-search/](./study-search/spec.md) | 구현완료 | `study.search` (Ready) | `#36` · `#205` · `#217` · `#59` | `ST-006` / [study](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/study/spec.md) | 독립 검색 결과 화면, 300ms 디바운스, 상태·분야 필터, 페이징 |
| 스터디 상세 | [study-detail/](./study-detail/spec.md) | 구현완료 | `study.detail-api` (Ready) | `#33` · `#205` · `#206` · `#218` | `ST-007` / [study](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/study/spec.md) | ID 기반 공개 상세 조회, 마크다운 본문·커리큘럼, 일정·타임존 |
| 로그인 · 온보딩 | [auth-onboarding/](./auth-onboarding/spec.md) | 구현완료 | `auth.google-login` (Ready) | `#35` · `#52` · `#90` · `#97` · `#203` · `#204` · `#219` | `ST-005` · `POL-0005` · `POL-0006` / [auth-google-login](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/auth-google-login/spec.md) · [auth-apple-login](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/auth-apple-login/spec.md) · [user-onboarding](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/user-onboarding/spec.md) | Google·Apple 로그인, 닉네임·타임존·약관 온보딩, Keychain 세션 및 동시 401 갱신 |
| 내 스터디 | [my-studies/](./my-studies/spec.md) | 구현완료 | `study.my-studies` (Ready) | `#55` · `#206` · `#217` | `ST-009` · `POL-0001` / [my-studies](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/my-studies/spec.md) | 참여 스터디 목록, 비회원 게이트, 역할·상태 표시 |
| 마이페이지 · Discord 연동 | [mypage-discord/](./mypage-discord/spec.md) | 구현중 | `account.mypage` (Ready) · `account.discord-link` (InProgress) | `#34` · `#83` · `#219` · `#236` | `ST-012` · `POL-0007` / [profile-edit](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/profile-edit/spec.md) · [study-application](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/study-application/spec.md) | 프로필 모달, Phase 1 웹 Discord 연결·해제·새로고침, Phase 2 네이티브 OAuth 예정 |
| 개발 설정 | [dev-settings/](./dev-settings/spec.md) | 구현완료 | — (Debug 전용) | `#37` · `#38` | — | Debug 전용 SwiftUI 모달, Mock/Real·Mock 세션·피처 플래그 전환 |
| 스터디 신청 | [study-application/](./study-application/spec.md) | 구현완료 | `study.application` (InProgress) | `#82` | `ST-008` · `POL-0004` / [study-application](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/study-application/spec.md) | PR 1(`91d714b`, PR #41)·PR 2(PR #43) 코드·XCTest·제어 Simulator 증거 완료 (실서버·실기기 QA 미포함) |

## 스펙 상태 라이프사이클

`스펙작성중` → `스펙확정` → `구현중` → `구현완료`

- `스펙작성중`: 기획·BE 스펙을 바탕으로 모바일 화면 흐름과 예외를 정리하는 단계
- `스펙확정`: 착수 전 미확정 항목이 닫히고 구현을 시작할 수 있는 단계
- `구현중`: 피처 플래그(`InProgress`) 뒤에 코드가 올라가고 있거나 단계별 PR이 진행 중인 단계
- `구현완료`: 목표 범위의 코드 구현과 해당 단위·Simulator 검증이 끝난 단계 (`Ready` 전환 기준, 제어 렌더/Mock/실서버·실기기 QA 범위와 한계는 각 스펙의 완료 기준에 구분 기록)

## 새 모바일 스펙 추가 방법

구현 브랜치를 파기 전에 아래 순서로 스펙을 먼저 만든다.

1. `mkdir -p specs/{feature-name}` 후 `cp specs/_templates/spec-template.md specs/{feature-name}/spec.md`로 문서를 생성한다.
2. 상위 기획(`ST-###`, `POL-####`)과 `studyclub-engineering/specs/...` 백엔드 계약 링크, ZAPP 이슈 번호를 채운다.
3. 모바일 화면 흐름, 상태별 동작, BE와 다른 클라이언트 차이만 간결하게 적고 위 기능 목록 표에 한 줄 추가한다.
