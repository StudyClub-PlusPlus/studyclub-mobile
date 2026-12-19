# Engineering document index

Start here after reading the root [AGENTS.md](../../AGENTS.md). Open only the documents listed for the work you will change. Add a document to a task's reading set only when its rules affect that change.

| Work | Required context | Read when relevant |
|---|---|---|
| Any iOS source change | [Architecture](ARCHITECTURE.md), [Coding conventions](CONVENTIONS.md) | Product contract and feature docs |
| Repository, API, DTO, mapping | Architecture, [API integration](API_INTEGRATION.md), [Testing](TESTING.md) | Relevant [feature spec](../../specs/README.md) and its linked BE contract; [Concurrency](CONCURRENCY.md) for async calls |
| ViewModel or async request behavior | Architecture, [Concurrency](CONCURRENCY.md), [UI state policy](UI_STATE_POLICY.md), Testing | Relevant [feature spec](../../specs/README.md) for the screen |
| UIKit screen or navigation | Architecture, [UIKit rules](UIKIT.md), [Design system](../../DESIGN.md) | [Design System v2.0 token map](../design/DS_V2_TOKEN_MAP.md); UI state policy; relevant [feature spec](../../specs/README.md) |
| SwiftUI Development Settings | Architecture, [SwiftUI rules](SWIFTUI.md), [Feature flags](FEATURE_FLAGS.md) | [Development Settings spec](../../specs/dev-settings/spec.md) |
| Feature flag change | Architecture, Feature flags, UI state policy | API integration or relevant [feature spec](../../specs/README.md) |
| New feature slice | Architecture, Coding conventions, [Feature guide](FEATURE_GUIDE.md), Task workflow | Only the relevant [feature spec](../../specs/README.md), API, flag, and state documents |
| Login or signup View | Architecture, [Auth & Onboarding spec](../../specs/auth-onboarding/spec.md), UIKit, Design | Linked backend auth/onboarding contracts |
| Tests or verification | [Testing](TESTING.md) | [Simulator storage policy](SIMULATOR_TESTING.md) when running XCTest; concurrency/UI state policy for affected behavior |
| Task, issue, commit, or PR | [Task workflow](TASK_WORKFLOW.md), [AI handoff](AI_HANDOFF.md) | Relevant [feature spec](../../specs/README.md) / design / API contract for the deliverable |

## Document ownership

- `ARCHITECTURE.md`: layers, dependencies, repository boundary, composition, and abstraction criteria.
- `CONVENTIONS.md`: naming, model flow, error ownership, and repository initialization conventions.
- `SWIFTUI.md`: the single SwiftUI exception and Observation rules.
- `CONCURRENCY.md`: async boundaries, cancellation, task lifetime, and actor ownership.
- `UIKIT.md`: UIKit construction, layout, binding, and navigation rules.
- `UI_STATE_POLICY.md`: user-visible screen states and per-screen request policy.
- `FEATURE_FLAGS.md`: stages, defaults, overrides, and release progression.
- `API_INTEGRATION.md`: API-specific implementation and dated integration evidence. The product API document remains the contract source.
- `TESTING.md`: unit-test scope, serial simulator policy, and manual checks.
- `SIMULATOR_TESTING.md`: simulator cloning, retained storage, and cleanup limits.
- `TASK_WORKFLOW.md` and `AI_HANDOFF.md`: work setup and evidence handoff.

Keep one rule in its owning document. Link to it elsewhere instead of copying it. Keep feature specs in `specs/<feature>/spec.md` (indexed in [specs/README.md](../../specs/README.md)), product overview/roadmap in [MOBILE_PRD.md](../product/MOBILE_PRD.md), and dated candidate evidence in `docs/evidence/`.
