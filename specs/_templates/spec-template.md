# {기능명}

> 상위 기획: [{ST-###}](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/stories/{story-name}/PRD.md) · [{POL-####}](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/01-planning/_registry/policies/{policy-file}.md)
> 백엔드 계약: [specs/{domain}/spec.md](https://github.com/StudyClub-PlusPlus/studyclub-engineering/blob/beta/specs/{domain}/spec.md)
> 디자인 기준: [DESIGN.md](../../DESIGN.md)
> ZAPP: `#I7` · `#{이슈번호}`
> 피처 플래그: `{flag.id}` (`InProgress` / `Ready`) — 동작 요약
> 생성일: {YYYY-MM-DD} · 갱신일: {YYYY-MM-DD}
> 상태: 스펙작성중

## WHAT

이 기능이 모바일 앱에서 해결하는 문제와 이번에 다루는 범위·제외 범위를 2~4줄로 적는다.

## 화면 흐름 · 진입 경로

- 진입 경로(탭, 버튼, 게이트, 딥링크 등)와 이탈·복귀 후 상태를 적는다.
- 단순 분기나 복귀 규칙이 있으면 짧은 불릿으로 정리한다.

## 화면 상태 계약

| 상태 | 조건 | 화면 동작 / 사용자 안내 |
|---|---|---|
| Loading | 요청 중 | 진행 표시 |
| Content | 정상 응답 | 표시 구성 요소 |
| Empty | 결과 없음 / 미존재 | 빈 상태 안내 문구 |
| Failure | 요청·서버 실패 | 오류 안내 및 재시도 여부 |
| Unavailable | 피처 플래그 OFF (Real) | 준비 중 안내, API 미호출 |

## API · 데이터 매핑 (BE 정본 대비 모바일 차이만)

- 백엔드 스펙과 동일한 필드·오류 코드는 다시 적지 않고 위 백엔드 계약 링크를 정본으로 삼는다.
- 여기에는 모바일 전용 매핑, 하위 호환(PROD/STAGE 차이), 숨김·제외 필드, 캐시·취소·재시도 규칙만 적는다.

## 플랫폼·OS 제약 (iOS / App Store)

- iOS 프레임워크 제약(UIKit, `UISearchController`, `SFSafariViewController`, `AuthenticationServices`, 키보드 IME, Keychain 등)이나 App Store 심사 기준(4.8, 5.1.1(v) 등)이 있을 때만 적는다.

## 완료 기준 · 검증 (AC)

- [ ] 이 기능 고유의 핵심 사용자 시나리오와 엣지케이스가 동작한다.
- [ ] 플래그 ON/OFF 경계와 오류·취소 경로를 단위 테스트와 Simulator에서 확인했다.

## 미확정

- 없음 (또는 미확정 정책·후속 이슈를 적는다)
