# StudyClub iOS Design System

## Brief

When `study.design-system` is ON, the app uses StudyClub Design System v2.0 (Cobalt `#5267D8` + Cool Slate surfaces, light-only appearance) with readable, self-sizing UIKit cards and Korean mobile-calibrated typography and layout tokens. UIKit navigation, system fonts (Dynamic Type via `UIFontMetrics`), and the existing display/data contracts remain in place; no screenshot, illustration, or generated image stands in for interface elements.

이번 PR(#215)은 팔레트를 v2.0 Cobalt/Cool Slate로 전환하고 타이포·레이아웃 토큰을 정의하며, 화면별 타이포·여백 적용은 후속 PR(#217·#218·#219)에서 순차 반영한다.

## Rollout boundary

`study.design-system` is Ready and defaults ON in Debug and Release after PR19. OFF preserves the previous system palette, category badge/separate status card, unlimited summary, Detail spacing/divider behavior and OS-adaptive appearance. ON enables the design described below, including light-only appearance.

AppTheme resolves the flag through the existing concrete DevelopmentSettingsStore once per app process. The same immutable decision gates palette, card anatomy, Detail polish and scene-window appearance. Changing the Debug switch or resetting flags affects the next cold launch; switching tabs, opening Detail or rebuilding the root after a Repository change does not mix designs in the current process. The switch name states that an app restart is required. No mutable theme override or new flag catalog is introduced.

## Design references

- Web Design System v2.0 Single Source of Truth (`StudyClub-PlusPlus/studyclub-engineering`: `frontend/packages/design/tokens.css`, `typography.css`, `buttons.css`): Cobalt primary `#5267D8`, Cool Slate surfaces (`#FBFCFF` canvas, `#FFFFFF` raised card, `#F7F5FB` subtle surface), Cool Ink text hierarchy, semantic status pairs, and weight discipline (`400` / `500` / `600`). Full CSS-to-iOS mapping is recorded in [the Design System v2.0 token map](docs/design/DS_V2_TOKEN_MAP.md); the earlier v1.0 Figma green/cream record is preserved in [the sc-116 token map](docs/design/SC_116_TOKEN_MAP.md).
- UIKit: Dynamic Type (`UIFontMetrics`), self-sizing cells, standard navigation and tab behavior, crisp 1px borders (`#E2E1E9`) and no default shadow.
- With the design flag ON, app appearance is light-only, owned by the scene window before root creation. A dark OS setting should still produce light app screens and hosted modals; this needs native observation. Window appearance does not establish launch-screen behavior.

## Tokens

Use the shared `AppTheme` source (`AppTheme.Palette`, `AppTheme.Typography`, `AppTheme.Layout`, `AppTheme.Spacing`, `AppTheme.Radius`) rather than one-off values. The selected values below are the v2.0 ON tokens; OFF returns the original dynamic UIKit colors.

- Brand / Accent: Cobalt `#5267D8` (`accent`), hover `#485BCB` (`accentHover`), pressed `#4053BF` (`accentPressed`), dark `#344183` (`accentDark`, required for text/links over `elevatedSurface`/`accentTint` `#E9ECFF`), tint `#E9ECFF` (`accentTint`), limited Tangerine highlight `#FF805C` (`highlight`, never for status)
- Surfaces: canvas `#FBFCFF` (`canvas`), raised card `#FFFFFF` (`surface`), subtle surface `#F7F5FB` (`subtleSurface`), disabled `#EFF0F5` (`disabledSurface`), pressed card highlight `#E9ECFF` (`elevatedSurface`)
- Text hierarchy: primary `#282A43` (`primaryText`), secondary `#626476` (`secondaryText`), muted `#6C6D7F` (`mutedText`), placeholder `#717384` (`placeholderText`), tertiary `#9798A8` (`tertiaryText`, decorative/disabled-only — `2.85:1` contrast, not for essential body or timestamp copy), disabled `#77798A` (`disabledText`)
- Borders: default `#E2E1E9` (`border`, full opacity and 1 physical pixel for cards), strong `#8D90A3` (`borderStrong`), interactive `#7A8BD8` (`borderInteractive`), secondary button `#CBCFE5` (`secondaryButtonBorder`)
- Semantic status pairs (`AppTheme.Palette.Tone` background / foreground): `success` (`#E6F4EC` / `#357553`), `warning` (`#FFF1D8` / `#8A5D18`), `danger` (`#FCE9E6` / `#A94740`, `error` maps to `danger.foreground`), `info` (`#E4F0F5` / `#356F86`), `neutral` (`#F0EFF4` / `#696A7C`)
- Spacing scale (`AppTheme.Spacing`): `4, 8, 12, 16, 20, 24, 32`
- Layout density (`AppTheme.Layout`): `screenHorizontal = 16`, `cardPadding = 16`, `sectionGap = 16`, `controlHeight = 48` (minimum height `minHeight`), `compactControlHeight = 44` (minimum height `minHeight`, >=44pt HIG tap target — allow controls/rows to expand with Dynamic Type), `readableMaxWidth = 560`
- Radius scale (`AppTheme.Radius`): `control = 8`, `button = 10` (for `48pt` mobile buttons), `card = 16`, `modal = 20`, `pill = 9999` (with `capsule(forHeight:)`)
- Type (`AppTheme.Typography`): Korean mobile-calibrated roles scaled via `UIFontMetrics`, strictly weights `400` (Regular), `500` (Medium), `600` (Semibold): `detailTitle` (`22pt` Semibold / `.title2`), `pageHeading` (`20pt` Semibold / `.title3`), `sectionTitle` & `cardTitle` (`16pt` Semibold / `.headline`), `body` (`15pt` Regular / `.subheadline`), `bodySmall` / `summary` (`14pt` Regular / `.footnote`), `helper` (`13pt` Regular / `.footnote`), `caption` (`12pt` Regular / `.caption1`), `meta` (`12pt` Medium / `.caption1`), `buttonLabel` (`15pt` Semibold / `.subheadline`), plus `attributedProse(...)` (~1.5x line height with `5pt` scaled `lineSpacing` and `.hangulWordPriority`).
- Shadow: none by default; surface contrast and 1px border establish hierarchy

## Main anatomy

- The app root has two native tabs: “스터디” and “설정”, each with its own navigation stack. Tab switching retains the Main → Detail stack.
- Setting contains a large “설정” title. `auth.google-login` OFF keeps the empty native list. ON shows the account display states described below. Study/Settings tabs and public Main → Detail stay unchanged.

- Large navigation title: “스터디”
- No added hero or introduction in this slice
- One-column adaptive card list with readable content margins
- Card: neutral, wrapping category/status text; full title; up to two lines of summary; wrapping member information and disclosure indicator
- Empty category/status parts omit their separator; empty summary closes its block and spacing. Status strings are not parsed into urgency or recruiting colors.
- Outer inset 16, inter-card gap 12, inner padding 20, radius 16. Title-to-summary gap 8; summary-to-footer gap 16. These are native adaptations using the existing spacing scale, not Figma mobile specs.
- Cell content is self-sizing

## State anatomy

Main list OFF omits pull-to-refresh, pagination and footer UI and keeps a one-request surface. Real OFF shows a neutral info symbol with “아직 제공되지 않는 기능이에요” and “스터디 목록은 준비 중이에요.”, separately from empty or failure. Debug Mock OFF shows its current trusted first-page samples. ON keeps pagination/refresh UI. Feature values are fixed when the screen is created. Detail Real OFF preserves its previous failure surface without an API request; Mock detail remains unchanged.

- Loading: centered activity indicator and short Korean status label
- Empty: neutral system symbol, “아직 열린 스터디가 없어요”, and supporting copy
- Failure: error system symbol, “목록을 불러오지 못했어요”, and supporting copy
- State surfaces replace the collection content and remain centered inside the safe content area
- Retry and reload controls are deferred to later common ErrorView work

## Detail anatomy

SC77 · #206: 공개 상세 응답에서 진행 방식 필드가 제거됨에 따라 Data·Domain·Presentation에서 `DeliveryFormat`을 완전히 제거했다. 온라인/오프라인을 추정하지 않으며 제목·설명·종류와 제공된 나머지 메타데이터(정원·모집 상태)는 유지한다.

- Standard back navigation and inline title
- Scrollable readable column
- Neutral wrapping category, full study title, existing kind/capacity/recruitment metadata (plus optional `recruitmentTimeZoneLabel`, using `StudyPhase.displayText` when `phase` is present and falling back to `recruitStatus` when `phase == nil`), optional schedule (period with `endDate`/`endAt - 1ms` `StudyDateInput.lastDayOf` fix, regular `schedule`, and `kickoffAtFormatted`), Markdown-rendered description and curriculum (read-only non-scrolling `UITextView` via `MarkdownRenderer` with tappable `http`/`https` links)
- Empty optional blocks close their spacing. Under `study.design-system` ON, the curriculum divider, heading and body are hidden together when curriculum is absent or renders to whitespace-only text (while OFF preserves the legacy divider).
- Content comes from the independently fetched Domain model for the selected ID.
- List summary and Detail description are separate values; Detail is not promised to recover the full list summary.
- Detail uses the existing state surface for loading, empty (“스터디를 찾을 수 없어요”) and failure with detail-specific Korean copy. Failure has no retry button and directs the user back; common ErrorView work is deferred. Content and state surfaces are mutually exclusive.

## Interaction

### 검색 · #96

`study.search`는 Ready·기본 ON이며 Main 생성 시 고정한다. 개발 설정의 변경은 앱 재실행 또는 기존 Repository 모드 변경에 따른 루트 재생성 후 적용한다. ON은 UISearchController로 독립 결과 화면을 연다. 로그인과 기본 목록 플래그에 의존하지 않는다.

검색창 플레이스홀더는 “스터디 검색”이다. 아래에는 상태·분야 네이티브 메뉴를 두고 기본값은 전체다. 상태 필터는 현재 PROD(`main`) 호환을 위해 전체·모집 중·진행 중·종료만 제공하며(`status=UPCOMING`은 PROD에서 400을 반환하므로 검색 메뉴에서 제외, 목록/상세 표시만 `시작 예정` 지원), 분야는 기존 11개 category를 사용한다. 같은 결과 컨트롤러 수명 동안 필터를 유지하며 취소는 검색어·결과만 지운다. 빈 입력과 IME 조합 중에는 필터만 표시하고 검색·EmptyView를 만들지 않는다.

유효 입력은 300ms 디바운스 뒤 자동 검색한다. 결과는 기존 StudyCardCell을 사용한다. 0건은 “검색 결과가 없어요”, 요청 실패는 “검색 결과를 불러오지 못했어요”와 다시 검색 버튼을 표시한다. 20건 다음 페이지는 “더 보기”로 요청하며 실패는 해당 offset을 다시 시도한다. 진행할 수 없는 빈 페이지는 처음부터 다시 검색한다. 키보드는 결과 스크롤로 닫을 수 있다.

결과의 Study.ID를 직접 상세로 전달한다. 검색 snapshot은 Main과 분리되며 취소·선택 후 Main의 원래 스크롤 위치를 복원한다. 검색 중에는 Main의 자동 추가 페이지 요청을 시작하지 않는다. 앱 화면·IME·스크롤과 필터 유지 확인은 후보별 신선 캡처로 증명하며 이 문단 자체는 QA 결과가 아니다.

- In Debug builds only, holding the Main tab item for 0.7 seconds opens Development Settings in a modal navigation stack with a Close button. Normal taps and holding Setting do not open it. Release compiles out the gesture and screen.

- Main and Detail each start one request when their ViewModel is initialized.
- Tapping any visible card pushes exactly that item’s Detail.
- Use standard navigation transitions and system highlight behavior. Do not add decorative entrance animations.

## Current accessibility scope

Custom accessibility labels, traits, announcements, special large-text layouts, and dedicated accessibility QA are deferred. Preserve native control behavior and existing system fonts. Do not add accessibility identifiers; verify native controls manually on Simulator.

## Visual QA contract

Enumerate and capture these surfaces after the last UI edit. These are acceptance targets, not a record that QA has passed:

1. Main content
2. Detail for the second study
3. Main empty
4. Main failure
5. Main loading
6. Main Real list OFF unavailable and Debug Mock list OFF content, with no refresh or footer
7. Detail empty, failure and loading
8. With the design flag ON, light appearance under dark OS settings, including Setting, navigation/tab chrome and the Debug hosted modal/alert
9. With the design flag OFF, original card/detail layout and dynamic system palette under light and dark OS settings; toggle/reset must take effect only after cold launch
10. Release also reads saved overrides; without one, the design system defaults ON

Check safe areas, card alignment, long Korean title/metadata wrapping, empty summary, state exclusivity, optional Detail blocks, pressed feedback and stable-ID navigation. Record exact source candidate, bundle/device/OS, input provenance and captures. Controlled component renders establish only that surface; they do not establish live API transitions or installed-app navigation. Do not add permanent scenarios, verification-only flags or automatic UI/internal-settings tests for this verification. Any blocking finding must be fixed and re-captured before completion.

## Accepted debt

- No bespoke imagery or remote image loading in the architecture scaffold.
- No iPad-specific multi-column composition yet; the one-column layout remains readable in regular width.

## 설정 계정 영역 View · SC-56

`SettingViewController`는 큰 “설정” 제목과 네이티브 insetGrouped 목록을 사용한다. (`auth.google-login`은 SC-56 당시 InProgress·기본 OFF였으나 현재 `Ready`·기본 ON이다. 최신 동작은 [로그인·온보딩 스펙](specs/auth-onboarding/spec.md)을 따른다.) OFF에서는 계정 그룹과 로그인 진입을 숨긴다. ON에서는 기존 ViewModel의 표시 상태를 읽는다.

- 비회원은 설명과 이동 표시가 있는 로그인 행을 표시한다. 확인 중에는 이름 없이 상태 설명과 네이티브 진행 표시를 보여 준다. 상태 확인 실패는 설명과 “다시 확인”을 같은 그룹에 둔다.
- 회원은 확인된 닉네임과 “로그인됨”을 계정 그룹에 표시한다. 이름 행은 이동 표시·아바타·편집 동작이 없다. “로그아웃”은 제목이 없는 별도 행동 그룹이다.
- 로그아웃 실패는 회원 정보를 유지한다. 별도 행동 그룹에 실패 설명과 “로그아웃 다시 시도”를 표시한다. 로그아웃 확인은 네이티브 알림의 취소·파괴적 로그아웃 동작을 유지한다.
- 행은 내용에 맞춰 높이가 늘어나며 이름과 상태 문구는 여러 줄을 허용한다. section과 행은 안정적인 diffable 식별자를 사용한다. 선택은 현재 식별자로 처리하고 실행 전에 인증 플래그와 허용 동작을 다시 확인한다.
- 디자인 플래그 ON은 AppTheme의 Cool Slate 배경(`#FBFCFF`)·흰 그룹(`#FFFFFF`)·Cobalt(`#5267D8`) 강조를 사용한다. OFF는 시스템 light/dark 색상을 따른다. 네이티브 목록·진행 표시·알림을 재사용한다.

설정 화면은 로그인·다시 확인·로그아웃 콜백을 `SettingAccountViewModel`에 연결한다. 플래그가 켜져 있고 사용자가 로그인을 누르면 기존 로그인 화면을 전체 화면 모달로 연다. 가입이 필요하면 같은 내비게이션의 루트를 기존 가입 화면으로 바꾼다. 완료된 회원은 모달을 닫고 닉네임만 표시한다. 확인된 무효 세션은 비회원이며 로그인 화면을 자동으로 열지 않는다. Real과 Release는 약관 본문이 현재 약관임이 확정되지 않으면 동의 스위치와 가입 제출을 막는다. Debug Mock 구성만 테스트 동의와 제출을 허용하며 로그인·가입 화면에서 실제 Google 계정·서버·법적 승인을 사용하지 않는다고 짧게 안내한다. 약관 원문은 보존한다. `auth.google-login`은 InProgress/OFF다. 실제 OAuth·서버 설정이 없으면 Real 인증은 시작되지 않는다.

## Development Settings

Mock 모드의 기타 그룹에는 `Mock 로그인 테스트`가 표시된다. 비회원·비로그인 또는 회원·로그인을 고르면 기존 화면 재구성 경로로 탭을 새로 만들고 스터디 탭으로 돌아간다. 선택 창은 실제 로그인이 아니라는 점, 재실행 유지와 별도 기능 플래그 설정을 설명한다. Real에서는 이 행을 숨기며 실제 인증을 유지한다.

Debug-only SwiftUI modal hosted by UIHostingController, with its own NavigationStack title and Close button. Use an inset-grouped SwiftUI List with “기타”, “Ready”, “InProgress” headers. The miscellaneous section has a Repository button displaying Mock/Real and a separate Reset Flag to Default button. Repository opens a mode alert; a changed selection closes the modal and recreates the tab navigation stacks on Main. The saved mode applies to Debug only, while Release always uses Real. Flag rows use a wrapping name on the left and a labeled switch on the right; the full row is also tappable. Ready defaults ON and InProgress defaults OFF. Empty flag sections keep their headers. Reset updates switches in place without recreating the app root.

## 가입 정보 입력 View · SC-55

`OnboardingViewController`는 로그인 플래그 ON에서 신규 회원 분기에 연결된 UIKit 화면이다. 닉네임·시간대·동의를 하나의 스크롤 폼에 표시한다. AppTheme 색상과 간격, 최대 560pt 읽기 폭, 키보드 위 스크롤 영역을 사용한다. 입력·주요 버튼은 최소 50pt, 문서 버튼은 최소 44pt다.

승인된 B 방향에 따라 닉네임과 시간대를 하나의 테두리 그룹에 두고 구분선으로 나눈다. 필수 동의와 선택 동의는 제목과 그룹을 각각 가진다. 각 동의는 줄바꿈하는 문구와 네이티브 UISwitch로 표시하며 문서 버튼은 해당 행 아래의 독립된 동작이다. 행 높이는 문구에 맞춰 늘어난다. 닉네임 오류는 입력 바로 아래에 기호와 설명으로 표시한다. 폼 끝의 상태 영역은 처리·재확인·실패 설명을 표시하고, 내용이 없으면 접힌다. 글꼴은 preferred text style, 색상은 AppTheme ON의 Cobalt/Cool Slate와 OFF의 동적 시스템 색상을 사용한다. 시간대 목록도 같은 표면·문구·선택 색상을 사용한다.

- 추천 닉네임은 서버가 내려준 `suggestedNickname`을 우선 사용하고, 값이 없으면 하드코딩한 `스터디친구`를 기본값으로 둔다. 시간대는 현재 `TimeZoneCatalog`의 4개 허용 목록(`America/Los_Angeles`, `America/New_York`, `America/Vancouver`, `Asia/Seoul`)만 선택지로 제공하며, 기기 타임존이 목록에 없으면 선택하지 않은 상태(`""`)로 두고 선택을 안내한다(과거 SC-55의 `Etc/UTC` 폴백은 `#203`에서 대체됨, [로그인·온보딩 스펙](specs/auth-onboarding/spec.md)). 시간대 목록은 안정적인 식별자로 선택한다.
- 필수 연령·이용약관·개인정보 동의와 선택 마케팅 동의는 모두 OFF로 시작한다. 필수 항목과 공백이 아닌 닉네임이 있어야 제출할 수 있다. 닉네임에 정규식·길이 제한·자동 공백 제거를 적용하지 않는다. 입력 중 한글 조합을 다시 대입하지 않는다.
- 별도 문서 버튼은 `AuthDocuments`가 연결하는 웹 약관·개인정보 처리방침 페이지(`StudyClubWebHost`의 `/ko/terms`, `/ko/privacy`)를 열고, 마케팅 안내는 이메일 수신 문구를 표시한다(과거 인앱 전문 표시는 웹 링크 방식으로 전환됨). 화면은 입력·상태·콜백을 소유하고 API와 인증 저장은 AuthRepository가 소유한다. Debug Mock은 입력·동의·완료 회원을 현재 Repository 메모리에서만 다루며 서버나 법적 동의 기록을 만들지 않는다.
- `OnboardingViewModel`은 편집·제출 중·완료 여부 불확실·재확인 중·닫힘을 표시한다. 제출 중에는 입력을 잠근다. 불확실하면 “다시 확인”만 제공하고 재제출하지 않는다. 명확한 실패 또는 미완료 확인을 전달받으면 입력을 유지한 편집 화면으로 돌아간다.
- 변경된 입력이나 제출 상태에서 닫기는 확인 창을 표시한다. 닫으면 입력을 지우고 닫힘 상태로 바꾸며 이후 표시 결과를 받지 않는다. 확인 창은 이미 보낸 요청의 취소를 약속하지 않는다.

SC-52는 `onSubmit(Input)`·`onRecheck()`·`onClose()`를 공유 계정 모델과 AuthRepository에 연결했다. 현재 `AuthDocuments.allowsConsentAndSubmit`는 `true`로 설정돼 있어 Real·Release에서도 연결된 웹 약관 페이지를 기준으로 동의·제출을 허용한다(과거 SC73의 Mock 한정 제한은 해제됐으며, 이와 별개로 실제 OAuth·법적 승인 검증 근거를 대체하지 않는다). 리드는 같은 최종 후보의 diff와 시각 자료를 검토한다.

## MyPage preview · #94

`account.mypage`는 현재 `Ready`·기본 ON이다(과거 #94 preview 당시에는 InProgress·기본 OFF였다). ON은 스터디/내 스터디 두 탭과 양 루트의 우측 프로필 버튼을 제공한다. 프로필은 별도 UINavigationController로 fullScreen 표시하며 닫으면 원래 탭·탐색 스택을 유지한다. 비회원도 프로필을 열 수 있고 명시적으로 로그인한다. 프로필에서 시작한 로그인 성공·취소는 프로필에 남으며, 내 스터디의 로그인 안내에서 시작하면 완료·안전한 취소 뒤 원래 목록으로 돌아간다.

기존 AppTheme·시스템 글꼴·스크롤 카드·최대 560pt 읽기 폭·시스템 프로필 심볼을 유지한다. 닉네임은 확인된 값만 표시하고 별도 이메일·데모 계정 정보를 만들지 않는다. SC52의 hidden/guest/checking/connectionFailure/member/logoutFailure와 로그인·가입·정리 처리를 공유한다. 로그아웃 실패는 닉네임과 재시도를 유지한다. 원격 이미지·편집·캘린더는 제외한다. OFF는 기존 Main/Setting 구조다. 이 설명은 신선 화면 QA 완료를 뜻하지 않는다. [마이페이지 스펙](specs/mypage-discord/spec.md).
