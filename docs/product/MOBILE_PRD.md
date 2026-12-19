# 모바일 앱 PRD — 결정된 방향과 남은 선택

상태: 사용자와 함께 구체화 중. 이 문서는 제품 의도를 기록하며 기능의 구현·배포 완료를 뜻하지 않는다.

## 제품 목적

디스코드에 익숙하지 않거나 UX 적응에 어려움을 느끼는 한국어권 사용자가 스터디를 쉽게 발견하고 이용할 수 있도록 진입 장벽을 낮춘다. 이는 리드가 제시한 제품의 출발점이며 사용자 전체에 대한 측정 결과를 뜻하지 않는다.

## 웹·앱과 디스코드의 역할

- 웹·앱은 서비스의 진입점이다. 스터디 탐색·검색·정보 확인·신청·관리를 가능한 한 웹이나 앱에서 처리하는 것이 목표다.
- 디스코드는 실제 스터디 활동이 이루어지는 장소로 둔다.
- 이 방향은 앱 내 채팅·음성 기능 구현을 승인한 것이 아니다. 디스코드 연결·입장 과정과 세부 관리 기능은 각각 범위를 정한다.
- 모든 웹 기능을 첫 앱 배포에 포함해야 한다는 의미는 아니다. 웹과 앱이 맡을 세부 기능은 서비스 흐름과 준비 상황에 맞춰 정한다.

## 결정된 앱 방향

| 항목 | 결정 |
|---|---|
| 중심 경험 | 스터디 탐색 |
| 초기 진입 | 비로그인 상태에서 스터디 목록으로 시작 |
| 기본 스터디 목록 | 모집 중인 스터디 기본 표시 (`?status=RECRUITING`, 기본 탐색 목록의 노출 범위) |
| 하단 탭 | 스터디 / 내 스터디 2탭 |
| 비로그인 내 스터디 진입 | 내 스터디 화면에서 기능 안내와 로그인 버튼을 표시. 탭 선택만으로 로그인 화면을 자동으로 열지 않음 |
| 프로필·설정 진입 | 별도 프로필 버튼으로 진입. 설정이 늘어나면 독립 탭 분리를 재검토 |
| 탐색 방식 | 목록 둘러보기(모집 중 기본, `?status=RECRUITING`)와 검색(전체 공개 스터디 대상, 필터 기본값 전체, 상태 + 카테고리 필터, 300ms 입력 디바운스 자동 갱신). 목록의 UISearchController에서 독립 결과 VC로 진입하며 기존 목록을 유지한다. 현재 status는 StudyPhase(RECRUITING/ONGOING/CLOSED)다. 상세 계약·과거 cohort 기록은 [검색 계획](STUDY_LIST_SEARCH_PLAN.md)에서 구분한다. 검색은 로그인과 독립적인 Ready(기본 ON) 플래그를 사용한다 |
| 내 스터디·MyPage | 범위에 포함. 두 기능의 세부 경계는 논의 중 |
| 내 스터디 보기 방식 | 내 스터디 화면 안에서 참여 스터디 목록 / 캘린더 두 보기로 전환하는 내부 탭 구성 |
| My Calendar | 내가 참여한 스터디 일정 표시. 독립 하단 탭으로 두지 않고 내 스터디 내부에 배치 |
| 로컬 알림 | 참여 일정에 연결하는 기능. 세부 예약·권한·변경 정책은 논의 중 |
| 신청 | `study.application` 피처 플래그(InProgress, 일반 Debug/Release 기본 OFF, STAGE 기본 ON) 뒤에서 v1 신청 폼 조회·내 신청 여부 조회·신청 제출을 지원 (PR 1 계약·기반 완료, UI는 PR 2에서 연결 예정) |
| 현재 제공 범위 | 탐색·검색·상세·내 스터디/프로필 관리·참여 일정. 스터디 신청 v1은 PR 1 계약·기반만 포함하며 UI·사용자 진입 경로는 PR 2 완료 후 노출 |

스터디 신청 v1은 폼 조회, 내 신청 여부 확인, 신규 제출만 포함한다. 신청 수정·취소·철회는 v1 범위에서 제외한다. 현재 사용자에게는 아직 노출되지 않으며(PR 2 UI 예정), 기능 플래그 역시 계정 Discord 연동(`account.discord-link`)과 신청(`study.application`)으로 분리되어 있다. 신청 제출 시에는 로그인과 Discord 계정 연동이 필요하고, 네이티브 Discord OAuth(#236) 전환 전까지는 기존 웹 연동 안내 흐름을 사용한다. 탐색·관리 기능의 완료를 신청 기능에 의존시키지 않는다.

내 스터디의 리스트는 참여 스터디별 항목을 보여준다. 캘린더는 그 스터디들의 모임 일정을 모아 보여준다. 두 보기는 항목 단위가 다르며, 모임 일정 목록을 별도 보기로 추가하지 않는다. 내부 전환 컨트롤의 최종 디자인·표시 이름·기본 선택·선택 유지 정책은 아직 정하지 않았다.

하단 탐색 구조는 스터디 / 내 스터디 2탭으로 정했다. 프로필·설정은 별도 프로필 버튼에서 진입하며 버튼의 정확한 위치와 비로그인 시 동작은 후속 설계에서 정한다. 설정이 늘어나면 독립 탭이 필요한지 다시 검토한다. 현재 구현의 Main/Setting 구성이 이 결정대로 변경됐다는 의미는 아니다.

비로그인 상태에서도 내 스터디 탭에 진입할 수 있다. 이곳에서 참여 스터디와 일정을 확인할 수 있다는 안내와 로그인 버튼을 제공하고, 사용자가 버튼을 눌렀을 때 로그인 흐름을 시작한다. 이 안내는 로그인한 사용자에게 참여 스터디가 없는 빈 상태와 구분한다. 프로필 버튼의 비로그인 동작과 로그인 완료·취소·실패 이후 흐름까지 함께 확정한 것은 아니다.

초기 검색 진입(빈 검색어)은 검색창 플레이스홀더와 필터 영역만 표시하며, EmptyView 노출 및 전체 스터디 조회 요청을 발생시키지 않는다. 실제 검색어가 입력되어(디바운스 경과) 결과가 0건일 때만 '검색 결과 없음' EmptyView를 표시하며 로딩·실패 상태와 분리한다. 검색어를 모두 지우면 초기 플레이스홀더/필터 상태로 복귀하고 진행 중인 이전 요청 응답을 무효화한다.

## 필터와 BE 연동 확인

필터 범위는 모집 상태 + 카테고리로 제한한다. 요일·시간대 필터는 현재 범위에 넣지 않는다. 목록의 모집 상태 기본값은 모집 중이며, 검색 필터는 전체로 시작한다. 두 피처의 필터 상태는 독립적이다.

2026-10-23 재확인한 서버 main61d46fb1은 11개 category와 StudyPhase 상태를 사용하며 숨김·DRAFT를 제외한 공개 스터디를 기수로 묶지 않고 반환한다. 별도 검색 API나 인증 헤더는 없다. 2026-09-18의 OPEN/cohort·최신 기수 제한은 과거 계약이며 현재 요청에 적용하지 않는다. 공개 배포 검색 응답과 현재 DTO/Mapper 디코딩을 확인했다. 이 확인과 배포별 Ready QA는 별도다.

검색 필터는 검색창 아래의 네이티브 상태·분야 메뉴다. 상태는 전체·모집 중·진행 중·종료이며 분야는 기존 11개 category다. 같은 결과 컨트롤러 수명 동안 필터를 유지하고 종료 시 검색어·결과만 지운다. 초기 빈 입력은 필터만 표시한다. Simulator 검색 QA를 거쳐 `study.search`를 Ready로 전환했다. Ready는 기본 노출 결정이며, 실기기 한글 IME와 배포 서버 QA는 #59(TestFlight)에서 공개 배포 전에 확인한다.

## 기존 작업과의 연결

- 완료된 Mock 이슈는 완료로 유지하고 API 연결·디자인 개선은 후속 이슈로 연결한다.
- 각 이슈에는 관련 API·DTO 원본과 기준 버전, 디자인 시스템, 화면 캡처, 참고 구현을 연결한다.
- Feature Flag와 trunk-based 개발로 병행한다. 공통 정책·인터페이스를 맞추되 모든 화면을 순차 작업으로 묶지 않는다.
- 이슈는 에픽으로 사용하고, 구현은 기존 Notion 작업 DB에 등록해 이슈와 연결한다. 브랜치 `junsu/sc-{작업 ID}`와 커밋·PR 제목 `[sc-{작업 ID}]`는 실제 작업 ID를 기준으로 한다.
- 피처 플래그 생성 → 화면 구현 → API 작업 → 화면 API 연결 → Ready 전환을 출발점으로 삼는다. 화면은 View별로 나누고, 독립 기능 구현이 필요하면 별도 작업을 추가한다. 작업 본문은 할 일·완료 조건과 이슈 PRD 링크로 짧게 적는다. 공통 운영 문서에서 의존 관계를 관리하고 최종 1 PR 1 commit을 지향한다. 플래그 등록 후 API와 각 View는 병렬로 진행하고, 연결 작업은 양쪽 결과에 의존한다. 구체 규칙은 [작업 운영 원칙](../engineering/TASK_WORKFLOW.md)을 따른다.
- PRD는 ASD-STE100의 명료한 글쓰기 원칙을 한국어에 맞춰 약 80% 적용한다. 사용자 흐름·상태·의존 관계는 Mermaid, 비교는 표로 표현한다. 공식 표준 준수나 렌더 검증을 자동으로 뜻하지 않는다.

## 다음에 정할 내용

한 번에 하나씩 논의하고, 답변 전에는 추천을 결정으로 기록하지 않는다.

- 검색: Ready는 기본 노출 결정이며, 실기기 한글 IME와 배포 서버 QA는 #59(TestFlight)에서 공개 배포 전에 확인한다.
- 프로필 버튼의 후속 위치·확장
- 로그인 진입·취소·성공·온보딩·세션 만료 시 흐름
- 스터디 활동을 시작할 때 디스코드로 이어지는 방식

- 스터디 신청 v1(PR 2): 상세 진입 UI, 폼 입력·검증·제출 상태 전환, Discord 미연동 유도, `APPLICATION_FORM_CHANGED` 재로드 시 답변 보존 UX

디바운스 대기 시간은 구현 시 입력 반응과 요청 빈도를 확인해 조정한다. 사용자에게 별도로 선택받아야 하는 제품 결정으로 두지 않는다.

## 관련 문서

### Notion 디바이스팀 이슈 인덱스
- [Notion #92 스터디 리스트](https://app.notion.com/p/benkang/3d283feabad380e995dbe12fc8ea2536) — 개발 중 (JunSu Yun)
- [Notion #93 스터디 상세](https://app.notion.com/p/benkang/3d283feabad380b78cabc8be96f79990) — 시작 전 (boa kim)
- [Notion #94 My Page](https://app.notion.com/p/benkang/3d283feabad38098a5c9fb0d420ac198) — 시작 전 (boa kim)
- [Notion #95 간편 로그인](https://app.notion.com/p/benkang/3d283feabad380e68548d0d557eefbf7) — 시작 전 (JunSu Yun)
- [Notion #96 스터디 검색](https://app.notion.com/p/benkang/3d283feabad38066a5f4de97e369b382) — 시작 전 (JunSu Yun)
- [Notion #97 Feature Flag Base 구현](https://app.notion.com/p/benkang/3d283feabad380939badea0d11d1f835) — 개발완료 (JunSu Yun)
- [Notion #98 Development Setting View](https://app.notion.com/p/benkang/3d283feabad380549534cddee16ee57e) — 개발완료 (JunSu Yun)
- [Notion #115 앱 진입·로그인 동선](https://app.notion.com/p/benkang/3df83feabad38047b93ffd2aefcc6d57) — 시작 전
- [Notion #116 디자인 토큰 적용·첫 화면 예제](https://app.notion.com/p/benkang/3df83feabad380b1a859e42cf4cb7650) — 시작 전
- [Notion #117 협업 시작 가이드·기능 예제](https://app.notion.com/p/benkang/3df83feabad38035adf3e16ca46514a2) — 시작 전
- [Notion #118 내 스터디 (참여 목록)](https://app.notion.com/p/benkang/3df83feabad38013923cfe8af588ac30) — 시작 전
- [Notion #119 내 스터디 캘린더](https://app.notion.com/p/benkang/3df83feabad380cab5facee564f7c538) — 시작 전
- [Notion #120 캘린더 기반 로컬 알림](https://app.notion.com/p/benkang/3df83feabad3804fb9fcf2133d11f229) — 시작 전
- [Notion #121 디바이스팀 PR 알림 Discord 연동](https://app.notion.com/p/benkang/3df83feabad3808bb6ebc6d1905ea0f8) — 시작 전
- [Notion #122 내부 배포 (후속 검토/범위 미정)](https://app.notion.com/p/benkang/3df83feabad38039b06bd17c93613101) — 시작 전 (후속 검토)

### 내부 설계 및 규칙 문서
- [스터디 목록·검색 분리 및 연결 계획](STUDY_LIST_SEARCH_PLAN.md)
- [기존 Main·Detail 구현 계약](MAIN_DETAIL_SPEC.md)
- [Development Settings 계약](DEVELOPMENT_SETTINGS_SPEC.md)
- [디자인 규칙](../../DESIGN.md)
- [기능 구현 가이드](../engineering/FEATURE_GUIDE.md)
- [Feature Flag 규칙](../engineering/FEATURE_FLAGS.md)
- [AI 인계 형식](../engineering/AI_HANDOFF.md)
- [Notion 11 모바일 앱](https://app.notion.com/p/benkang/11-3c083feabad3810c9e56d9c2e4d329b5) — 2026-09-18 합의 내용 게시 및 본문 확인.
