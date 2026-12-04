# AFTER FOUR — Frontend Critical Invariants and Regression Specification

**Document status:** PROPOSED SPECIFICATION

**Specification date:** 2026-12-04 (Asia/Tokyo)

**Source assessment:** `docs/research/after_four_frontend_architecture_gap_assessment_2026_12_03.md`

**Authority:** Evidence-backed planning only. This document does not authorize implementation, select a dependency, change a Rails security contract, decide an Owner policy, grant Operational Acceptance, or grant Production Authorization.

## 1. Purpose, scope, and authority boundaries

This document converts the assessed P0/P1 frontend findings into stable system invariants, deterministic regression cases, contract dependencies, and a dependency-aware proposed sequence. It is deliberately technology-neutral. Later implementation may use existing platform capabilities, a small internal mechanism, or a separately approved dependency, but no choice is made here.

The authority boundary is invariant:

| Responsibility | Authority |
|---|---|
| Authentication and session validity; CSRF/origin enforcement | Rails/Identity |
| Authorization, Organization/Brand/Branch scope, capabilities and MFA | Rails/Identity/Application |
| Lifecycle rules, concurrency, idempotency and persisted command outcome | Rails/Application/Domain/PostgreSQL |
| Money, totals, commercial Price resolution and quotes | Rails/Catalog |
| Current selection, loading/error presentation, focus and recovery controls | Frontend presentation/application orchestration |
| Network payload acceptance into trusted frontend state | Frontend HTTP/feature adapter, against the Rails-owned API contract |

Frontend selection, disabled controls, cached data, request IDs, idempotency keys and client calculations never grant authority. A passing frontend regression proves presentation behavior only; it is not evidence of backend authorization. This direction is established by ADR-0009 (`docs/architecture/adr/0009-api-conventions-versioning.md:14-20,33-43`) and the API contract (`docs/architecture/after_four_api_contract.md:30-41,118-137`).

POS 2C remains read/quote-only. It has no cart, Order or Payment workflow (`frontend/src/features/pos/pages/pos-page.tsx:83-87`; `docs/architecture/after_four_api_contract.md:178-185`). Nothing below introduces those capabilities.

## 2. Repository and worktree baseline

Observed before this work:

| Item | Observed value |
|---|---|
| Repository | `/Users/tad/project/after_four` |
| Branch | `development` |
| HEAD | `e79c839c3f4adce82704b65cb0572f341feafd45` |
| Tracked/staged changes | None reported by `git status --short --branch`, `git diff --name-status`, or `git diff --cached --name-status` |
| Pre-existing untracked files | `docs/research/after_four_frontend_architecture_gap_assessment_2026_12_03.md`; `docs/research/after_four_frontend_technology_research_and_architecture_assessment_2026_12_03.md` |
| Authorized output | This document only |

The two untracked research documents are preserved as pre-existing user work. Their presence is not evidence that their recommendations are accepted decisions.

## 3. Evidence methodology and limitations

### 3.1 Evidence states

- **VERIFIED:** directly established by current source, executable test, route, controller, or canonical contract.
- **SOURCE-INFERRED:** a failure follows from current code/platform semantics, but no repository regression reproduces it.
- **MISSING EVIDENCE:** neither a deterministic test nor sufficient operational evidence exists.
- **OPEN CONTRACT:** implementation cannot safely start until an API, security, product, or Owner boundary is clarified.

Material conclusions were rechecked against current source rather than copied from the assessment. Principal evidence includes:

- request parsing and CSRF state: `frontend/src/lib/api-client.ts:1-81`;
- session mapping/logout: `frontend/src/features/auth/auth-api.ts:5-43`, `frontend/src/features/auth/auth-provider.tsx:11-61`;
- Catalog scope/mutation orchestration: `frontend/src/features/catalog/pages/catalog-admin-page.tsx:26-106`;
- POS menu/quote orchestration: `frontend/src/features/pos/pages/pos-page.tsx:19-68,202-295`;
- transport/pagination/idempotency: `frontend/src/features/catalog/catalog-api.ts:11-145`, `frontend/src/features/catalog/hooks/use-catalog-administration-mutations.ts:25-180`;
- Rails session behavior: `backend/app/controllers/api/v1/auth/sessions_controller.rb:8-83`;
- canonical errors: `backend/app/controllers/concerns/api_error_rendering.rb:4-14`, `docs/architecture/after_four_api_contract.md:77-94`, `docs/architecture/after_four_api_error_catalog.md:36-47,227-238`;
- current Catalog error mappings: `backend/app/controllers/api/v1/catalog_administration_controller.rb:373-415`;
- current tests: `frontend/tests/e2e/authentication.spec.ts`, `catalog-real-api.spec.ts`, `catalog-pagination.spec.ts`, and `catalog-frontend-architecture.spec.ts`.

No application, browser, Rails, database, or container command was run. Therefore this specification does not claim that an untested failure was reproduced. In particular, the new-tab CSRF scenario is **SOURCE-INFERRED, NOT REPRODUCED**: the cookie path is `/`, `GET /auth/session` restores User/Organization without CSRF, CSRF exists only in tab-scoped `sessionStorage`, and no dedicated new-tab test exists (`backend/app/controllers/api/v1/auth/sessions_controller.rb:27-42,65-83`; `frontend/src/lib/api-client.ts:10,42-53,75-81`; `frontend/tests/e2e/catalog-real-api.spec.ts:61-69`).

## 4. P0 invariant specifications

### 4.1 `FE-INV-P0-CAT-SCOPE-001` — Catalog selected-scope integrity (B-02)

**Verified current behavior.** `CatalogAdminPage.reload` captures `brandId`/`branchId` and commits every completion with `setSnapshot`; selection handlers clear current data but do not invalidate older requests. Mutation completion calls the `reload` captured by its render. Brand/Branch selectors remain enabled by directory/loading state rather than mutation `busy` (`frontend/src/features/catalog/pages/catalog-admin-page.tsx:57-106,123-140`; `frontend/src/features/catalog/components/catalog-context-panel.tsx:12-21,51-86`).

**Invariant.** Catalog state displayed under selected scope `S_current = (brandId, branchId)` must have been produced for exactly `S_current`. A read, error, loading completion, preview, success message, or mutation-triggered reload associated with obsolete scope `S_old` must not overwrite, clear, relabel, or mark complete the state for `S_current`. Whether an implementation cancels old work, uses generations, or temporarily disables switching is open; correctness must still hold while selectors are enabled.

**Regression cases.** `FE-REG-CAT-SCOPE-001` proves out-of-order read completion; `FE-REG-CAT-SCOPE-002` proves mutation/reload completion after a scope change. Rails still authorizes each request independently. Scope protection in the browser is presentation integrity, not authorization.

**Boundary:** frontend-only orchestration against established scoped endpoints. Rails coordination is required only if response DTOs stop carrying their scope identity.

### 4.2 `FE-INV-P0-POS-SCOPE-001` — POS menu and quote selection integrity (B-03)

**Verified current behavior.** Branch menu effects commit every result and every `finally` completion. Quote submission captures `branchId`, `item` and `selections`, then commits any eventual quote with `onQuote` (`frontend/src/features/pos/pages/pos-page.tsx:50-68,202-295`).

**Invariant.** Displayed Branch menu data must match the currently selected Branch. Displayed quote/commercial detail must match the current Branch, Variant, selection set and quote request generation. An obsolete menu or quote may not replace current data, clear a current error, end a current loading indicator, or present stale price/sellability/modifier evidence as current.

**Regression cases.** `FE-REG-POS-SCOPE-001` controls Branch menu completion order; `FE-REG-POS-SCOPE-002` controls quote completion after Branch/Variant/selection change. Assertions stop at menu and quote presentation; they do not invent cart, Order or Payment behavior.

**Boundary:** frontend-only orchestration. Rails remains the sole commercial quote and Branch-authorization authority (`backend/app/controllers/api/v1/catalog_controller.rb:58-115`; `docs/architecture/after_four_api_contract.md:178-185`).

### 4.3 `FE-INV-P0-SESSION-001` — Restored-session/CSRF/logout consistency (D-02)

**Verified current behavior.** Sign-in stores CSRF in `sessionStorage`; `readSession` maps only User/Organization; Rails `show` deliberately passes `nil` CSRF; missing CSRF prevents fetch locally. `AuthProvider.signOut` clears session in `finally`, including when DELETE failed (`frontend/src/lib/api-client.ts:42-53,75-81`; `frontend/src/features/auth/auth-api.ts:5-43`; `frontend/src/features/auth/auth-provider.tsx:44-58`; `backend/app/controllers/api/v1/auth/sessions_controller.rb:27-52,75-83`). Same-tab reload is existing positive evidence because `sessionStorage` survives it (`frontend/tests/e2e/catalog-real-api.spec.ts:61-69`). Logout success is covered (`frontend/tests/e2e/authentication.spec.ts:29-31`). New-tab and logout-failure cases are not covered.

**Invariant.** Every browsing context that Rails recognizes as authenticated must either obtain server-approved usable CSRF evidence before offering unsafe actions, or remain explicitly unable to perform them without claiming full session readiness. Logout success may be shown only after Rails confirms current-session invalidation. If logout fails or its outcome is unknown, the UI must not claim that the server session was invalidated: it must preserve or enter an explicit indeterminate/locked recovery state, expose a safe retry/reconciliation path, avoid unsafe commands, and never silently restore into a contradictory “signed back in” state.

The exact CSRF bootstrap/rotation mechanism, cross-tab notification behavior and failed-logout recovery presentation are **OPEN CONTRACTS** (`FE-CON-SESSION-001`, `FE-CON-LOGOUT-001`). They require Rails/Identity/security coordination; this specification does not choose them.

**Regression cases.** `FE-REG-SESSION-001` preserves same-tab reload; `FE-REG-SESSION-002` defines new-tab restoration; `FE-REG-SESSION-003` defines failed logout; `FE-REG-SESSION-004` defines the minimum multi-tab server-authority behavior.

### 4.4 `FE-INV-P0-DECODE-001` — Untrusted response containment (C-01)

**Verified current behavior.** `apiRequest<T>` parses JSON, swallows parse failure to `{}`, casts it to `T`, does not check `Content-Type`, and returns it to adapters. Catalog adapters dereference assumed envelope fields directly (`frontend/src/lib/api-client.ts:36-72`; `frontend/src/features/catalog/catalog-api.ts:11-55,112-145`). TypeScript types therefore do not validate runtime input.

**Invariant.** No external payload may cross into trusted application state as a DTO until the expected status/media/envelope and endpoint-required fields/types have been verified. Validation failure must be classified as a representation/contract failure, contain the invalid body, preserve safe correlation metadata when available, avoid partial state commits, retain the last known state only when explicitly safe, and expose a recoverable generic UI. Additive optional fields must remain compatible under ADR-0009; “unexpected shape” means a wrong envelope/required contract, not automatic rejection of every unknown member (`docs/architecture/adr/0009-api-conventions-versioning.md:18-20`).

For error responses, a valid canonical error must be preserved; an invalid/malformed error body must become a safe generic error without trusting its fields. The implementation capability may be handwritten or separately selected later; no library is selected.

**Regression cases.** `FE-REG-DECODE-001` covers missing/wrong required members and wrong root shape; `FE-REG-DECODE-002` covers 2xx HTML/media mismatch; `FE-REG-DECODE-003` covers empty/malformed 2xx bodies and legitimate 204; `FE-REG-DECODE-004` covers canonical and malformed error envelopes.

**Boundary:** frontend adapter work plus Rails contract coordination for exact response schemas/media behavior. Rails must continue returning explicit DTOs; frontend validation does not validate server business truth.

## 5. P1 invariant specifications

| Invariant / finding | Current observed behavior | Required invariant | Deterministic failure scenario and test | Expected result | Rails/API dependency | Work boundary |
|---|---|---|---|---|---|---|
| `FE-INV-P1-ERROR-001` — C-02 | `ApiError` retains status/code/message/retryable/details only; it never reads `request_id`, `field_errors` or `Retry-After` (`frontend/src/lib/api-client.ts:1-26,65-72`). The shared Rails renderer can emit request/field data, but the current Catalog controller supplies field errors as `{field,message}` rather than canonical `{path,code,message}`, emits `stale_record`/`conflict` rather than canonical conflict codes, and emits no Retry-After for `service_unavailable` (`backend/app/controllers/concerns/api_error_rendering.rb:4-14`; `backend/app/controllers/api/v1/catalog_administration_controller.rb:373-415`). | Preserve canonical code, request ID, retryability, allowlisted details, field errors and parsed Retry-After without branching on message text. Invalid metadata must fail safely. Rails/API must first resolve the recorded shape/code/header drift rather than making the frontend guess aliases. | `FE-REG-ERROR-001`: return `422 validation_failed` with canonical request/field data. `FE-REG-ERROR-002`: return `429/503` with Retry-After. | Correlation is displayable/copyable; fields map deterministically; retry timing remains metadata, never automatic authority. | Canonical envelope is established (`docs/architecture/after_four_api_contract.md:77-94`), but current Catalog mapping and Retry-After emission require Rails clarification/correction before dependent frontend behavior is fixed. | Backend-coordinated contract alignment, then frontend mapping. |
| `FE-INV-P1-IDEMPOTENCY-001` — B-05 | Draft Price creates `crypto.randomUUID()` inside each `createPrice` invocation (`frontend/src/features/catalog/hooks/use-catalog-administration-mutations.ts:127-136`), so resubmission changes identity. | One immutable command intent owns one key across send, timeout/unknown result, safe retry and replay. Rotate only after authoritative terminal result or material intent change. | `FE-REG-IDEMPOTENCY-001`: server commits then response is lost; retry same unchanged intent. `FE-REG-IDEMPOTENCY-002`: change an intent field after recovery/new command. | Same request body uses same key and resolves original result; changed/new intent uses a new key. Rapid duplicate submission cannot mint parallel keys. | Draft Price replay contract is established (`docs/architecture/after_four_api_contract.md:173,187`). | Frontend intent lifecycle plus real Rails replay integration. |
| `FE-INV-P1-RECOVERY-001` — B-06/G-03 | Mutations wait for server and reload, which correctly avoids optimistic business truth, but every rejection becomes one general error; conflicts/unknown outcomes have no model (`frontend/src/features/catalog/pages/catalog-admin-page.tsx:75-90`; `frontend/src/features/catalog/components/catalog-feedback.tsx:6-26`). Current Catalog conflict codes also differ from the canonical catalog (`backend/app/controllers/api/v1/catalog_administration_controller.rb:384-397`). | Distinguish definite rejection, validation, conflict, retry-later and unknown outcome. Never announce success/failure without evidence, blind-retry a conflict, or create a second command identity to resolve uncertainty. | `FE-REG-RECOVERY-001`: after contract alignment, return canonical `409 concurrent_modification` with current version. `FE-REG-RECOVERY-002`: drop response after an idempotent commit, then reconcile/replay. | Conflict refetches authoritative state and asks the operator to reconcile retained intent; unknown outcome is labeled unknown and reconciled using same identity/authoritative read. | Stable codes and retry guidance exist (`docs/architecture/after_four_api_error_catalog.md:94-105,227-238`), but actual Catalog codes/details/status lookup require Rails coordination. | Backend-coordinated recovery contract and frontend presentation. |
| `FE-INV-P1-RENDER-001` — A-02 | Root uses Suspense only; no error boundary exists (`frontend/src/main.tsx:10-20`; `frontend/src/App.tsx:36-100`). | A render, lazy-load or decoded-data exception must be contained at an intentional boundary with safe messaging and recovery. It must not expose secrets, report a business command outcome, or destroy server session truth. | `FE-REG-RENDER-001`: inject a deterministic route-child render throw. `FE-REG-RENDER-002`: reject a lazy route module. | Safe fallback replaces only the owned region; operator can retry/reload/navigate; request ID is shown only when one exists. | None for containment; support/correlation policy may coordinate with Rails/operations. | Frontend-only, with product/design review for final recovery UX. |
| `FE-INV-P1-COVERAGE-001` — F-03/C-05 | Existing real-API tests are strong, but no deterministic race/session/decoder/recovery/render tests exist. Pagination tests omit duplicate Variant and inconsistent completeness cases (`frontend/tests/e2e/catalog-pagination.spec.ts:35-136`; `frontend/src/features/catalog/catalog-api.ts:87-103`). | Every critical invariant in this document must have a deterministic regression at the narrowest suitable layer; pagination must remain all-or-nothing and fail closed for every implemented guard. | `FE-REG-PAGINATION-001`: duplicate Variant across pages. `FE-REG-PAGINATION-002`: both inconsistent `hasMore`/cursor combinations. `FE-REG-COVERAGE-001`: execute the complete critical-ID set without arbitrary sleeps. | Duplicate/incomplete streams reject and commit no menu; all required test IDs are green at the correct layer. | Current pagination API is established (`docs/architecture/after_four_api_contract.md:178`). | Pagination tests are frontend-only; full critical matrix spans frontend and real Rails. |

## 6. Deterministic regression test matrix

All controllable races use deferred promises, request interception, barriers, or explicit server fixtures. Arbitrary sleeps are prohibited. “No commit” means no stale payload, error, success, or loading completion is allowed to mutate the currently owned state.

| Test ID | Finding | Preconditions and initial state | Ordered actions/events and request sequence | Expected UI/state and stale/invalid-state assertions | Expected API interaction | Required layer | Current coverage/gap |
|---|---|---|---|---|---|---|---|
| `FE-REG-CAT-SCOPE-001` | B-02 | Authorized directory with scopes A and B; A selected. | Hold GET administration A; select B; return GET B; then release A. Repeat with A failing after B succeeds. | Selection and snapshot remain B; A content/error is absent; A cannot clear B loading/success or commit any obsolete state. | Exact scoped GETs are issued for A and B; Rails independently authorizes both responses. | Isolated frontend with controllable transport; one real-API smoke case optional. | Missing. B-02 source-verified race. |
| `FE-REG-CAT-SCOPE-002` | B-02 | Scope A selected; selectors remain enabled; mutation A can be delayed. | Start mutation A; select B; complete/load B; resolve mutation A and any A reload after B. | B snapshot remains; no A success is presented as a B result; obsolete A mutation/reload completion cannot commit. | Mutation and any resulting reload retain scope A; no browser scope claim grants access. | Isolated frontend; real Rails authorization covered separately. | Missing. |
| `FE-REG-POS-SCOPE-001` | B-03 | POS directories expose Branch A/B; A initially selected. | Hold menu A; select B; return all pages for B; then return A. Reverse success/failure order in a second case. | Menu/search/detail remain B; A items/error/loading completion never commit under B; no partial old stream is displayed. | Branch-bound page requests retain the correct Branch; every page accepted into the B stream identifies B. | Isolated frontend plus existing pure pagination seam. | Missing. |
| `FE-REG-POS-SCOPE-002` | B-03 | Branch A Variant X selected with selections SX. | Hold quote A/X/SX; switch to Branch B and Variant Y/SY; return current B/Y/SY quote; then A/X/SX quote. Also change selections within the same Variant before old completion. | Detail remains B/Y/SY and shows only its current authoritative quote; stale price, sellability, modifiers and accepted state never commit. | Each quote request carries its captured Branch, Variant and selections; Rails supplies the commercial result for each request. | Isolated frontend; real Rails quote contract test for authority. | Missing. No cart/order/payment assertion permitted. |
| `FE-REG-SESSION-001` | D-02 | Real Rails login succeeded; CSRF stored in the same tab. | Reload the same tab; allow `GET /auth/session` to succeed; perform one authorized unsafe request. | Session remains usable and no false signed-out/not-ready transition occurs. | Session read succeeds; unsafe request reaches Rails with valid CSRF and receives an authoritative response. | Browser + real Rails. | Partial existing evidence: `catalog-real-api.spec.ts:61-69`; should become explicit. |
| `FE-REG-SESSION-002` | D-02 | One browser context has a valid cookie session; create a fresh page/tab in that same context so the cookie is shared and explicitly arrange that the page has no tab CSRF state. | New tab loads; `GET /auth/session` returns authenticated identity; attempt one unsafe action only after the approved CSRF bootstrap contract runs. | Target behavior: the tab becomes fully ready with server-approved CSRF, or remains explicitly read-only/not-ready. It must not claim full readiness and then fail every unsafe action locally. | Rails supplies only the approved bootstrap/session response; no unsafe request is sent without approved CSRF evidence. | Browser + real Rails; blocked until `FE-CON-SESSION-001` is settled. | Missing; **SOURCE-INFERRED, NOT REPRODUCED** today. |
| `FE-REG-SESSION-003` | D-02 | Authenticated page with visible protected state. | Force logout DELETE network failure and, separately, a structured 5xx; observe state; invoke approved retry/reconciliation; allow `GET /auth/session`. | No logout-success claim; session is retained or explicit outcome-unknown/locked state is shown; unsafe commands are blocked if state is indeterminate; restoration cannot silently contradict prior UI. | Failed/unknown DELETE is not treated as 204; reconciliation uses the contractually approved session read/action and trusts Rails result. | Isolated frontend plus Rails contract case. | Missing. Current `finally` clear is source-verified. |
| `FE-REG-SESSION-004` | D-02 | Two tabs share one valid cookie session and each has valid CSRF under the approved contract. | Tab 1 logout returns 204; Tab 2 makes its next protected request. | Tab 1 shows signed out only after 204. Tab 2 clears protected UI after authoritative rejection. Immediate cross-tab broadcast is asserted only if separately decided. | DELETE invalidates the server session; Tab 2's protected request receives authoritative 401. | Browser + real Rails, two pages. | Missing. |
| `FE-REG-DECODE-001` | C-01 | Adapter call with controlled 2xx JSON. | Supply a missing required member, wrong primitive/array/null type, and wrong root/resource envelope in parameterized cases. | Adapter rejects before feature state; invalid payload cannot partially commit; safe contract error is shown. Extra optional fields alone remain accepted. | Controlled 2xx responses reach the runtime representation boundary but are not returned as trusted DTOs. | Isolated adapter/component. | Missing. |
| `FE-REG-DECODE-002` | C-01 | Endpoint expects a JSON resource. | Return 200 HTML and, separately, incompatible `Content-Type` with a JSON-looking body. | Representation is rejected and contained; HTML never reaches DOM/state as a DTO; prior valid state follows the explicit preservation policy. | Media/status mismatch is classified before DTO acceptance; safe correlation is retained from headers if present. | Isolated HTTP adapter. | Missing. |
| `FE-REG-DECODE-003` | C-01 | One endpoint contracts a JSON representation; logout legitimately contracts 204. | Return empty 200, malformed JSON 200, and valid 204 for the endpoint that permits it. | First two reject without state commit; legitimate 204 succeeds only where no representation is contracted. | Parser/decoder distinguishes malformed or missing contracted bodies from endpoint-specific no-content success. | Isolated HTTP adapter. | Missing. Current parser collapses failures to `{}`. |
| `FE-REG-DECODE-004` | C-01 | Controlled non-2xx responses. | Return a valid canonical error, then malformed JSON, HTML and a wrong-shaped error. | Valid fields are preserved; malformed bodies become generic safe errors; no free-text branching, raw-body display or invalid field commit occurs. | HTTP status and safe header correlation remain available; only a validated canonical error envelope crosses the adapter boundary. | Isolated HTTP adapter. | Missing. |
| `FE-REG-ERROR-001` | C-02 | Form command with deterministic `422 validation_failed`; Rails mapping aligned to the canonical field-error shape. | Return canonical `request_id`, details and multiple `{path,code,message}` field errors; separately return malformed/unknown field paths. | Presentation maps/focuses only known fields, gives a safe summary for unknown paths, and never branches on message text. | Adapter retains stable code, request ID and validated field paths from the canonical response. | Isolated adapter/component plus Rails contract test. | Missing; current Catalog `{field,message}` shape is a recorded contract gap, not frontend authority to invent a mapping. |
| `FE-REG-ERROR-002` | C-02 | Retryable 429 and 503 cases after route header behavior is defined. | Return canonical envelope plus valid Retry-After delta/date, absent header, then malformed header. | Valid timing is available as guidance; absent/malformed is unknown, not zero/immediate; no automatic command retry occurs. | Adapter preserves request ID and valid header timing without treating malformed metadata as authoritative. | Isolated adapter; Rails response-header contract. | Missing; current Catalog `service_unavailable` sets retryable but no Retry-After. |
| `FE-REG-IDEMPOTENCY-001` | B-05 | Immutable Draft Price intent I with key K; real server can commit and replay. | Send I/K; make the response outcome unknown after server commit; retry unchanged I; return the server replay. | One logical result/record is shown; the UI never reports definite failure before reconciliation and accepts the replay exactly once. | Every unchanged retry sends the same body/key K; Rails returns the original result/replay evidence. | Isolated intent test + real Rails/PostgreSQL integration. | Missing. Rails replay behavior already implemented separately. |
| `FE-REG-IDEMPOTENCY-002` | B-05 | Intent I/K is terminally resolved or the user materially edits amount/Variant/effective time. | Start a new immutable intent I2 and submit it; also cause a cosmetic rerender before submission. | New intent state is distinct; cosmetic rerender/retry cannot rotate an existing intent's identity. | I2 receives K2; K is never reused for a different request fingerprint. | Isolated frontend. | Missing. |
| `FE-REG-RECOVERY-001` | B-06 / G-03 | Editable Catalog intent and current snapshot version V. | Return `409 concurrent_modification` with current version; provide refetch result V+1. | No blind retry; authoritative V+1 is loaded; operator intent is retained separately and review is required before a new command. | Client performs only the contractually defined authoritative refetch; any resubmission uses the reviewed version/key rules. | Isolated component + Rails contract test. | Missing. |
| `FE-REG-RECOVERY-002` | B-06 / G-03 | Command request can be accepted before response loss. | Trigger a deterministic post-accept disconnect; show unknown state; reconcile through same-key replay or authoritative read according to the command contract. | Neither success nor definite failure is shown prematurely; no second identity is created; terminal response transitions once and clears recovery state. | Reconciliation uses the established command endpoint/read; commands lacking a defined path remain blocked from automatic retry. | More than one layer; real Rails for acceptance/replay truth. | Missing; exact non-Price contracts remain open. |
| `FE-REG-RENDER-001` | A-02 | Authenticated route with a test child that throws synchronously after render begins. | Trigger the throw; activate the recovery action; then render a healthy child. | Owned fallback appears instead of a blank whole app; no stack/sensitive payload or fabricated business outcome appears; retry/navigation works. | No business request is inferred from the render failure; support correlation is shown only when actually available. | Isolated component/browser. | Missing. |
| `FE-REG-RENDER-002` | A-02 | Lazy route load is controllably rejected. | Navigate to the route; reject module load; retry or navigate away. | Loading ends; safe fallback and recovery appear; shell/session state survives at the chosen boundary. | A module-load failure is not reclassified as a Rails/business failure and triggers no unsafe command. | Browser/isolated frontend. | Missing. |
| `FE-REG-PAGINATION-001` | F-03 / C-05 | Two Branch-menu pages share a Variant ID. | Resolve page 1, then page 2 with the duplicate. | Entire collection rejects; no partial or duplicate menu is returned or committed. | Page sequence uses the supplied cursor; duplicate Variant identity fails the all-or-nothing collection contract. | Pure adapter test. | Guard exists at `catalog-api.ts:87-93`; test missing. |
| `FE-REG-PAGINATION-002` | F-03 / C-05 | Controlled page reader. | Case A: return `hasMore=false` with non-null cursor. Case B: return `hasMore=true` with null cursor. | Both cases reject with completeness failure; no partial menu enters page state. | No further request is issued from inconsistent metadata; the page sequence is rejected. | Pure adapter test. | Guard exists at `catalog-api.ts:95-103`; test missing. |
| `FE-REG-COVERAGE-001` | F-03 / C-05 | All preceding test IDs are mapped to an approved test layer. | Run the critical set with request barriers/deferred completions and real Rails fixtures where specified. | Every P0/P1 ID executes; no arbitrary sleeps; failures identify the invariant; frontend success is never labeled backend-authorization evidence. | Real-API cases exercise Rails explicitly; isolated cases use controlled doubles and make no server-authority claim. | Multi-layer verification gate. | Missing as a suite; existing E2E/pagination coverage must be preserved. |

## 7. Rails/API contract clarification register

| Contract ID | Already established by current code/contract | Ambiguous or missing | Coordination / Owner decision | Must settle before |
|---|---|---|---|---|
| `FE-CON-SESSION-001` — restored-session CSRF lifecycle | Unsafe cookie requests require origin/CSRF; sign-in returns a token; cookie session can be read (`docs/architecture/after_four_api_contract.md:118-127`; `backend/app/controllers/api/v1/auth/sessions_controller.rb:14-52`). | Safe bootstrap/rotation for a fresh tab; token lifetime/rotation; whether session-read may return it or a separate operation is required. | Rails/Identity/security coordination required. Exact mechanism needs explicit security authority approval; this document does not classify it as an already-made Owner decision. | New-tab session implementation and `FE-REG-SESSION-002/004`. |
| `FE-CON-LOGOUT-001` — failed logout | Rails 204 means current session invalidated; API contract says logout invalidates current session (`docs/architecture/after_four_api_contract.md:123`). | UI/session state after network/5xx/unknown response; reconciliation endpoint/action; cross-tab notification expectation. | Rails semantics plus frontend/product/security decision. | Logout remediation and `FE-REG-SESSION-003/004`. |
| `FE-CON-DECODE-001` — runtime representation boundary | Canonical REST/JSON envelopes and additive compatibility are accepted (`docs/architecture/adr/0009-api-conventions-versioning.md:18-20`; `docs/architecture/after_four_api_contract.md:43-94`). | Endpoint-by-endpoint required/optional fields, media mismatch classification, safe preservation policy after decode failure, machine-readable ownership. | Frontend can decode current documented DTOs; Rails coordination required for ambiguous fields/compatibility. Machine-readable contract remains OPEN, not assumed. | Decoder implementation and `FE-REG-DECODE-*`. |
| `FE-CON-ERROR-001` — error/correlation/retry | Canonical error has code/message/request_id/retryable/details/field_errors; the shared Rails renderer can emit them (`backend/app/controllers/concerns/api_error_rendering.rb:4-14`). | Current Catalog field errors use `{field,message}`, conflict codes are `stale_record`/`conflict`, and `service_unavailable` has no Retry-After (`backend/app/controllers/api/v1/catalog_administration_controller.rb:373-415`). Correlation header/body precedence and unknown field paths also need rules. | Rails/API coordination must resolve shape/code/header drift and add route contract tests before frontend branches on the canonical values. This is a technical contract gap, not an Owner policy decision. | C-02 remediation and recovery UX. |
| `FE-CON-IDEMPOTENCY-001` — intent identity | Draft Price exact same-key/fingerprint replay is established (`docs/architecture/after_four_api_contract.md:173,187`). | Frontend immutable-intent lifetime/persistence; behavior across navigation/reload; which other current commands are safely retryable. | Price frontend lifecycle would be technically unblocked after the UX decision, but still requires separate implementation authorization; any broader command behavior requires a Rails contract. | B-05 and uncertain-outcome implementation. |
| `FE-CON-RECOVERY-001` — conflict/unknown outcome | Stable conflict codes and general retry guidance exist (`docs/architecture/after_four_api_error_catalog.md:94-105,227-238`). | Current Catalog safe details, authoritative lookup/replay path for each command, operator workflow for retained edits, timeout classification. | Rails/Application and frontend coordination; detailed operator UX may require Owner/product input. | B-06/G-03 implementation. |
| `FE-CON-SCOPE-001` — scope identity/freshness | Administration snapshot carries `brand_id`/`branch_id`; commercial menu/items carry Branch identity (`frontend/src/features/catalog/types/catalog.ts:127-178`). | Whether scope switching stays enabled during mutation is UX policy; correctness cannot depend on disabling alone. | No Rails change needed for current DTOs. UX choice can remain implementation-neutral. | B-02/B-03 remediation. |
| `FE-CON-PAGINATION-001` — cursor completeness | Branch-bound cursor, `has_more`, terminal cursor and maximum page size are established (`docs/architecture/after_four_api_contract.md:178`; `backend/app/controllers/api/v1/catalog_controller.rb:58-93,181-208`). | Production snapshot drift behavior is `menu_snapshot_changed`; client recovery presentation needs explicit handling. | Existing missing guard tests are frontend-only; recovery may coordinate with Rails. | Pagination/recovery tests. |
| `FE-CON-RENDER-001` — containment/recovery | No current boundary or recovery contract. | Boundary granularity, reset conditions, safe support/correlation text and preserved shell/session state. | Frontend technical/design decision; Owner input only if operational support policy or user-facing recovery workflow changes. | A-02 implementation/tests. |

## 8. Frontend-only versus backend-coordination matrix

| Work package | Frontend-only evidence/work | Rails/backend coordination | Owner/security/product input | Status |
|---|---|---|---|---|
| Catalog/POS stale-result rejection | Request scope/generation, cancellation capability, commit guards, deterministic race tests | None for existing DTOs; Rails authorization tests remain separate | Selector-disable UX optional, not a correctness substitute | Specification ready; implementation unauthorized |
| Success/error runtime decoding | Media/envelope/field validation and containment | Confirm ambiguous DTO optionality and compatibility; preserve canonical Rails envelopes | Technology selection, if any, is separate | Contract partly established |
| Canonical error preservation | Map request ID, field errors and Retry-After | Header emission and endpoint contract tests | Presentation/focus policy may need design input | Partly established |
| Session restoration/CSRF | Frontend readiness states and browser tests after contract | Safe CSRF bootstrap/rotation and logout reconciliation | Security authority must approve contract; cross-tab UX may require product input | **Blocked on contract** |
| Draft Price idempotency | Intent/key lifecycle and duplicate-submit prevention | Real replay integration and authoritative result | Persistence across navigation/reload is UX decision | Price server contract established; client policy open |
| Conflict/unknown outcome recovery | Retain intent, display state, no blind retry | Exact details/reconciliation path per command | Operator workflow may need Owner/product input | Partly open |
| Render containment | Boundary/fallback/recovery tests | None unless server correlation/support contract changes | Boundary/recovery UX | Open frontend design |
| Pagination missing guards | Two pure tests | None | None | Specified; implementation unauthorized |
| Full release verification | Deterministic frontend suite | Real Rails/browser cases for authority and session/replay | Approval gates remain external | Future verification only |

## 9. Dependency-aware proposed remediation sequence

This is a technical dependency proposal, not an approved execution plan.

1. **Clarify blocking contracts.** Resolve `FE-CON-SESSION-001`, `FE-CON-LOGOUT-001`, Retry-After/error metadata, and command-specific unknown-outcome paths. Runtime validation must also record required/optional DTO fields. Dependent implementation cannot guess these security/API semantics.
2. **Choose test capabilities only after the cases are fixed.** Decide how to execute isolated adapter/component/race cases while retaining real Rails browser coverage. Current tooling can execute some pure/browser cases; evidence is insufficient to approve a new dependency. The acceptance criterion is deterministic barriers and the stable test IDs above, not a tool name.
3. **Harden the HTTP/representation seam.** Establish media, parsing, runtime decoding, canonical error metadata and cancellation/signal capability. Scoped orchestration and recovery should consume trusted results and classified failures rather than generic casts.
4. **Implement independent frontend scope integrity.** Catalog/POS generation/scope guards and their tests can proceed without changing Rails once the HTTP seam can identify/cancel work. This phase prevents obsolete reads, quotes and mutation reloads from committing.
5. **Implement the coordinated session/logout contract.** Rails supplies the approved CSRF restoration/invalidation behavior; frontend exposes readiness/indeterminate states. Execute same-tab, new-tab, failure and multi-tab tests against real Rails.
6. **Implement idempotency and recovery state.** Bind keys to immutable intent, preserve them across unknown outcomes, distinguish conflicts/retry-later/unknown, and use authoritative replay/refetch. This depends on canonical errors and command-specific Rails contracts.
7. **Add render containment and complete pagination guards.** These are largely frontend-only and can be developed independently, but final recovery text/correlation uses the established error/support contract.
8. **Run layered regression verification.** Execute isolated race/decoder/component tests, pure pagination tests, and real Rails browser tests. Record frontend presentation results separately from Rails authorization/idempotency evidence.
9. **Defer non-critical architecture cleanup.** Broader cache/state abstractions, feature-boundary cleanup, fixture-route separation, forms/tables, observability and other P2/P3 work can wait. None is required to define or prove these P0/P1 invariants.

## 10. Open decisions requiring Owner or delegated authority input

| Decision ID | Open decision | Required authority | Why it cannot be inferred here |
|---|---|---|---|
| `FE-DEC-SESSION-001` | Approved CSRF bootstrap/rotation contract for restored and multiple-tab sessions | Owner-delegated security/Identity authority; Owner if governance requires | Current `GET /auth/session` omits CSRF, and changing security semantics is outside frontend authority. |
| `FE-DEC-LOGOUT-001` | Operator-visible failed/unknown logout behavior and any cross-tab notification expectation | Security plus product/operations | Minimum “do not claim server logout” is invariant; exact lock/retain/retry UX is not decided. |
| `FE-DEC-RECOVERY-001` | Required operator workflow for conflict and unknown outcomes per Catalog command | Product/operations with Rails/Application input | Generic retry would violate idempotency/concurrency semantics. |
| `FE-DEC-IDEMPOTENCY-001` | How long immutable Draft Price intent/key survives navigation, reload or abandoned forms | Product/security/application authority | Same-intent retry rule is clear; persistence duration and abandonment UX are not. |
| `FE-DEC-RENDER-001` | Error-containment granularity and operator recovery/support presentation | Product/design/operations | Technical containment is required, but safe recovery UX and support policy are not established. |
| `FE-DEC-TECH-001` | Whether current capabilities suffice or an approved testing/validation/request-management dependency is justified | Owner under repository dependency policy | Requirements are now stated; no comparative dependency decision was authorized. |

No decision above authorizes Product lifecycle, Price publication/cancellation, Order/Payment/Preparation mutation, Milestone 2B expansion, deployment, or production activation.

## 11. Explicit exclusions and non-authorizations

- No frontend, backend, database, migration, test, dependency, package manifest, lockfile, CI, deployment or runtime change is authorized or performed.
- No validation, request-management, testing, form, table, telemetry or other library is selected, recommended as winner, or approved.
- No CSRF/session design is chosen. No frontend token store is treated as security authority.
- No automatic retry is authorized for unsafe commands, conflicts or unknown outcomes.
- No client-authored money, total, quote, capability, role, Organization, Brand or Branch value becomes authoritative.
- No cart, Order, Payment, Preparation, offline command queue, realtime transport or hardware capability is introduced.
- No passing frontend test may be cited as proof of Rails authorization, persisted truth, idempotent replay, or commercial correctness unless the test actually exercises that Rails contract.
- The unresolved Catalog decisions `ODB-CAT-39_PRODUCT_LIFECYCLE_POLICY` and `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY` remain unchanged.

## 12. Final status and recommended next action

All four required P0 findings and the specified P1 findings have explicit invariants, deterministic scenarios, stable test IDs, expected UI/API assertions, evidence state, layer classification and dependency boundaries. The new-tab CSRF case remains source-inferred rather than reproduced. Production performance, browser/device policy, accessibility acceptance, production session topology and operator recovery procedures are outside the available evidence.

**Recommended next action:** obtain a focused Rails/Identity/security contract decision for `FE-CON-SESSION-001` and `FE-CON-LOGOUT-001`, and an API/Application review of `FE-CON-ERROR-001`, `FE-CON-IDEMPOTENCY-001` and `FE-CON-RECOVERY-001`. Then approve a separate, bounded regression-test implementation task using the stable IDs in §6 before authorizing remediation code.

`SPECIFICATION_COMPLETE — IMPLEMENTATION_NOT_AUTHORIZED`
