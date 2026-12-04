# AFTER FOUR — Frontend Architecture Gap Assessment

**Document status:** ACTIVE

**Assessment state:** COMPLETE

**Assessment date:** 2026-12-04 (Asia/Tokyo)

**Assessed research report:** `docs/research/after_four_frontend_technology_research_and_architecture_assessment_2026_12_03.md`

**Authority:** Evidence and recommendations only. This document does not select a dependency, authorize implementation, change an Owner decision, accept Milestone 2B, grant Operational Acceptance, or grant Production Authorization.

## 1. Executive summary

The research report is directionally accurate: AFTER FOUR has a real React application with a useful same-origin API seam, authenticated Catalog/POS behavior, conservative server-authoritative commercial logic, route-level lazy loading, accessible source primitives, and browser tests against Rails. It also correctly identifies missing runtime validation, incomplete canonical error handling, bespoke remote-data management, a shallow test pyramid, and unresolved product/operations policies.

Source inspection sharpens that assessment in four important ways:

1. The most urgent frontend defect is not merely the absence of a cache library. `CatalogAdminPage` and `PosPage` allow an older Brand/Branch request to resolve after a newer selection and write the older scope's data into the current UI. Catalog mutation completion can also reload the scope captured before the operator changed scope. This is a presentation-integrity defect; Rails remains the authorization boundary.
2. Ordinary same-tab reload is not broken. The real-API test reloads midway through an authenticated mutation flow and continues successfully. The actual inconsistency is a new tab/browser context: the cookie-backed session can be restored by `GET /auth/session`, but that response omits CSRF evidence while the client keeps CSRF only in tab-scoped `sessionStorage`. Unsafe requests, including logout, then fail locally; the logout provider still clears local state while leaving the server session alive, so a subsequent session restore can sign the UI back in.
3. Cursor pagination is stronger than the high-level research summary suggests. The implementation already rejects Branch drift, duplicate Variant IDs, inconsistent completeness metadata, repeated cursors, later-page failure, and more than 100 pages. Most of these behaviors have tests, but the duplicate-Variant and inconsistent-metadata guards do not.
4. Catalog/POS money transport is appropriately string/`BigInt` based and server quotes remain authoritative. Number-based payment arithmetic is confined to explicit demo modules. The defect is that directly reachable fixture behavior still exists in the protected `/upstairs-delivery` route, and demo modules remain in normal production source.

Highest-priority later work, if separately authorized, is to make scoped request results generation-safe/cancellable, repair the CSRF restoration contract, decode untrusted API payloads, carry the full canonical error envelope, and add focused tests for those failure modes. No evidence supports adopting a broad frontend stack now.

## 2. Baseline and method

### 2.1 Fixed repository baseline

| Item | Recorded value |
|---|---|
| Branch | `fix/pos-2c-pr186-security-authority-audit-ddd` |
| HEAD | `19e540bee740ff525bef08755b5bb485d4f13cb9` |
| Initial worktree | Exactly one pre-existing untracked file: `docs/research/after_four_frontend_technology_research_and_architecture_assessment_2026_12_03.md` |
| Assessment output | This file only |

The untracked technology research report is preserved as pre-existing evidence and is not treated as an accepted architecture decision.

### 2.2 Evidence rules

- **Verified fact** means directly supported by the fixed source, configuration, test, or canonical architecture documents.
- **Defect/gap** means current behavior fails an established contract or permits internally inconsistent UI state.
- **Inferred risk** means the source makes the failure credible, but the repository has no reproducing test or an operating requirement is unresolved.
- **Undefined requirement** means no current Owner/product/operations decision supplies an acceptance target; it is not scored as an implementation defect.
- **Future recommendation** is non-authorizing and must pass a separate requirement/dependency decision.

The status vocabulary is restricted to `IMPLEMENTED`, `PARTIAL`, `MISSING`, `INCONSISTENT`, and `NOT_VERIFIABLE`.

### 2.3 Authority invariant

Rails remains authoritative for authentication, authorization, trusted Organization/Brand/Branch scope, capabilities, business rules, lifecycle transitions, money and totals, concurrency, idempotency, and command outcomes. `ProtectedRoute`, hidden/disabled controls, selected Branch IDs, locally cached responses, and browser calculations are presentation behavior only. This follows the accepted API decision at `docs/architecture/adr/0009-api-conventions-versioning.md:14-20` and canonical API contract at `docs/architecture/after_four_api_contract.md:118-137`.

## 3. Current architecture map

| Layer / responsibility | Current implementation | Direction and assessment |
|---|---|---|
| Browser bootstrap | `frontend/src/main.tsx:1-20` composes StrictMode, BrowserRouter, AuthProvider, TooltipProvider, and App | Small composition root; implemented |
| Routing / presentation composition | `frontend/src/App.tsx:12-99` lazy-loads page chunks and nests protected routes under AppShell | Useful presentation seam; no render error boundary |
| Feature presentation | `frontend/src/features/{auth,catalog,pos,upstairs-delivery}` | Mostly feature-local; Catalog imports a formatter owned by POS |
| Local UI state | Page/component `useState`, `useMemo`, and Context | Appropriate for transient selection/forms; mixed with remote orchestration in pages |
| Remote orchestration | `useCatalogContexts`, `usePosCatalogContexts`, `CatalogAdminPage`, `PosPage` | Bespoke effects and callbacks; no shared cancellation, generation, dedupe, or invalidation policy |
| HTTP boundary | `frontend/src/lib/api-client.ts` | Central credentials/CSRF/error seam; unchecked decoding and incomplete canonical metadata |
| Transport adapters | `frontend/src/features/catalog/catalog-api.ts`, `frontend/src/features/auth/auth-api.ts` | Handwritten DTOs and mapping; no runtime decoder or machine-readable contract |
| Authoritative application/domain behavior | Rails controllers/application/domain layers | Correct authority location; client sends intent/evidence, not trusted actor/totals |
| Shared UI | `frontend/src/components/ui/` | shadcn/Radix primitives remain business-agnostic |
| Verification | Playwright against Rails plus typecheck/lint/build in CI | Strong end-to-end baseline; shallow component/contract/a11y/race coverage |

Data flow today is:

`route/page -> feature hook or feature API adapter -> apiRequest -> /api/v1 -> Rails authorization/application/domain -> explicit JSON DTO -> unchecked TypeScript cast -> page state`

The two unsafe seams are the unchecked DTO crossing and page-level request completion writing state without proving that the selected scope is still the request scope.

## 4. Findings

### A. Application composition, routing, and feature boundaries

#### A-01 — Composition and route splitting

- **Area:** Bootstrap, providers, routing
- **Status:** `IMPLEMENTED`
- **Evidence:** `frontend/src/main.tsx:1-20`; `frontend/src/App.tsx:12-99`, especially lazy imports at lines 12-34, protected nesting at 63-98, and loading status at 36-48.
- **Observed behavior:** The application has a small provider composition root, declarative routes, authenticated shell nesting, redirects, not-found handling, and lazy page chunks.
- **Expected responsibility/layer:** Presentation/application composition owns providers and route assembly; it must not enforce server authority.
- **Impact:** A sound baseline exists and should be preserved; a router migration is not justified by this assessment.
- **Confidence:** `HIGH`

#### A-02 — No render error containment

- **Area:** Failure containment
- **Status:** `MISSING`
- **Evidence:** `frontend/src/main.tsx:10-20` renders the tree without an error boundary; `frontend/src/App.tsx:50-100` supplies Suspense fallbacks but no route or application error element; repository search found no ErrorBoundary implementation.
- **Observed behavior:** A render/lazy-decoding exception has no feature- or route-level recovery UI.
- **Expected responsibility/layer:** Presentation composition should contain unexpected render failures and expose a safe recovery/correlation path without leaking details.
- **Impact:** One malformed response or component defect can replace the operational UI with an unrecoverable blank/crash state.
- **Confidence:** `HIGH`

#### A-03 — Reachable fixture workflow in the protected application

- **Area:** Production/demo separation
- **Status:** `INCONSISTENT`
- **Evidence:** `/upstairs-delivery` is a protected route at `frontend/src/App.tsx:63-72`; its page imports demo data/hook at `frontend/src/features/upstairs-delivery/pages/upstairs-delivery-page.tsx:9-21`, mutates local fixture state at 58-62, and explicitly labels all records fixtures at 68-85. POS demo modules also remain under `frontend/src/features/pos/`, while the current `/pos` page itself uses real Catalog APIs.
- **Observed behavior:** An authenticated operator can directly navigate to a local-fixture operational prototype inside the normal application route tree.
- **Expected responsibility/layer:** Development fixtures and prototype behavior should be isolated from production modules/routes; real workflows must go through their authorized Application/API boundary.
- **Impact:** Prototype state can be mistaken for operational truth. This does not prove the fixture page is shipped to production, because deployment routing is not evidenced.
- **Confidence:** `HIGH`
- **Open question:** Should the prototype remain accessible only in a development/story environment, or is a clearly isolated evaluation route an Owner-approved requirement?

#### A-04 — Cross-feature utility ownership

- **Area:** Feature boundaries
- **Status:** `INCONSISTENT`
- **Evidence:** `frontend/src/features/catalog/components/catalog-commercial-panel.tsx:11-18` imports `formatVnd` from `@/features/pos/lib/format-vnd`; `frontend/src/features/pos/pages/pos-page.tsx:11-17` imports Catalog API, hook, component, and transport types directly.
- **Observed behavior:** Catalog depends on a utility owned by POS, while POS consumes Catalog internals as its commercial read model.
- **Expected responsibility/layer:** A genuinely shared presentation value formatter should live in a shared, domain-neutral seam; cross-feature consumption should use a deliberate public feature contract rather than another feature's internals.
- **Impact:** Ownership becomes cyclic/conceptually inverted and later feature changes can create incidental coupling.
- **Confidence:** `HIGH`

#### A-05 — Public design-system route

- **Area:** Route exposure
- **Status:** `NOT_VERIFIABLE`
- **Evidence:** `frontend/src/App.tsx:53-62` places `/design-system` outside `ProtectedRoute`.
- **Observed behavior:** The design-system page is publicly routable in the SPA.
- **Expected responsibility/layer:** Presentation/deployment policy should decide whether development/reference surfaces exist in production builds.
- **Impact:** No data-authority defect is shown, but production surface area and intended audience are undefined.
- **Confidence:** `HIGH` that the route is public; `LOW` that this is unwanted.
- **Open question:** Is public production exposure intended, or should the route be development-only/protected?

### B. Client state, server state, and request races

#### B-01 — Duplicated bespoke context-fetch lifecycle

- **Area:** Server-state ownership
- **Status:** `PARTIAL`
- **Evidence:** `frontend/src/features/catalog/hooks/use-catalog-contexts.ts:8-53` and `frontend/src/features/catalog/hooks/use-pos-catalog-contexts.ts:8-49` independently implement nearly identical directory/loading/error/reload effects. Their cleanup flags at 30-51 and 26-47 suppress writes only after unmount; reload paths at 13-28 and 13-24 have no such guard.
- **Observed behavior:** Initial reads, manual reads, errors, and loading are implemented, but no shared freshness, dedupe, invalidation, cancellation, or last-request-wins policy exists.
- **Expected responsibility/layer:** Feature application hooks may own remote orchestration, but should make request identity, cancellation, cache scope, and mutation invalidation explicit.
- **Impact:** Repetition increases behavioral drift and makes scope/race defects easier to introduce.
- **Confidence:** `HIGH`

#### B-02 — Catalog administration can render an older scope under a newer selection

- **Area:** Brand/Branch request integrity
- **Status:** `INCONSISTENT`
- **Evidence:** `frontend/src/features/catalog/pages/catalog-admin-page.tsx:56-72` captures `brandId`/`branchId` and writes any completed response to `snapshot`; scope handlers clear state at 121-136 but do not cancel/invalidate the older request. Mutation orchestration at 74-90 calls the `reload` captured by that render. `CatalogContextPanel` has no `busy` prop and leaves Brand/Branch selection enabled according only to loading/directory state at `frontend/src/features/catalog/components/catalog-context-panel.tsx:12-21,51-86`.
- **Observed behavior:** If request A is slow, the operator selects scope B, and request B finishes before A, A can later overwrite the B UI. During a mutation the operator can change scope; completion can then reload A and write A under selected B.
- **Expected responsibility/layer:** Presentation/application orchestration must bind every result to its request scope/generation and ignore or cancel obsolete completions. Rails continues to authorize each endpoint independently.
- **Impact:** High operator-confusion and wrong-scope presentation risk; a subsequent command chosen from stale UI is still subject to server authorization but may target unintended data.
- **Confidence:** `HIGH`

#### B-03 — POS menu and quote completions are not scope/current-item safe

- **Area:** POS remote state
- **Status:** `INCONSISTENT`
- **Evidence:** `frontend/src/features/pos/pages/pos-page.tsx:50-68` starts a Branch read and always calls `setMenu`/`setLoading` when it settles; scope handlers at 90-104 only clear current state. Quote submission at 278-290 captures `branchId`, `item`, and `selections`, then always calls `onQuote` on completion.
- **Observed behavior:** A slower Branch A menu can overwrite Branch B after a rapid switch. A quote initiated for an earlier Branch/Variant can replace the selected commercial detail after the current selection changed.
- **Expected responsibility/layer:** POS presentation orchestration must use request generation/scope identity and cancellation where supported; server quote remains authoritative for the exact request.
- **Impact:** High stale-context risk at a future transaction entry point, even though current POS 2C explicitly has no cart/order/payment (`pos-page.tsx:83-87`).
- **Confidence:** `HIGH`

#### B-04 — No shared cache/invalidation policy

- **Area:** Server-state architecture
- **Status:** `MISSING`
- **Evidence:** Remote data is held directly in hook/page state (`use-catalog-contexts.ts:8-53`, `catalog-admin-page.tsx:25-104`, `pos-page.tsx:19-78`); `frontend/package.json:16-41` has no server-state dependency.
- **Observed behavior:** Reads refetch per mount/action; mutation success manually reloads; there is no scoped cache clearing on logout, staleness window, request dedupe, or focus/reconnect policy.
- **Expected responsibility/layer:** The frontend application layer needs an explicit policy; that can be a small internal implementation or an approved server-state library.
- **Impact:** Cost and inconsistency grow as live endpoints expand. Current small surface does not by itself mandate a library.
- **Confidence:** `HIGH`

#### B-05 — Draft Price idempotency key is tied to an attempt, not a durable intent

- **Area:** Mutation/idempotency lifecycle
- **Status:** `INCONSISTENT`
- **Evidence:** `frontend/src/features/catalog/components/catalog-commercial-panel.tsx:65-84` creates `crypto.randomUUID()` inside each form submission; the API contract requires idempotent Draft Price creation at `docs/architecture/after_four_api_contract.md:173,187`, and global replay semantics are at lines 136-137.
- **Observed behavior:** A retry after an uncertain network outcome creates a new key for the same user intent, defeating server replay/reconciliation. Rapid submissions before `busy` propagates can also create distinct keys.
- **Expected responsibility/layer:** Presentation/application orchestration should create one key per immutable command intent, retain it through uncertain outcomes, and rotate it only after a known terminal result/new intent.
- **Impact:** Duplicate Draft Price records or ambiguous operator recovery despite a correct server idempotency contract.
- **Confidence:** `HIGH`

#### B-06 — Pessimistic mutation behavior is a strength, but recovery is incomplete

- **Area:** Mutation UX
- **Status:** `PARTIAL`
- **Evidence:** `frontend/src/features/catalog/pages/catalog-admin-page.tsx:74-90` waits for the server, reports success only after completion, then reloads authoritative state; controls receive `busy` throughout Catalog panels. `CatalogFeedback` shows a stable error message at `frontend/src/features/catalog/components/catalog-feedback.tsx:6-26`.
- **Observed behavior:** There is no optimistic fabrication of business truth, which is correct. However, uncertain outcomes, field-level errors, focus recovery, and conflict reconciliation are not modeled.
- **Expected responsibility/layer:** Presentation should display authoritative results and structured recovery; Application/API remains the source of mutation truth.
- **Impact:** Good integrity baseline, but coarse failure UX and duplicate-retry risk remain.
- **Confidence:** `HIGH`

### C. API contract, decoding, errors, concurrency, and pagination

#### C-01 — Successful payloads cross the trust boundary unchecked

- **Area:** Runtime API validation
- **Status:** `INCONSISTENT`
- **Evidence:** `frontend/src/lib/api-client.ts:65-72` casts parsed JSON to generic `T`; handwritten envelope and transport types are declared at `frontend/src/features/catalog/catalog-api.ts:11-32` and accessed directly at 34-55 and 112-145. ADR-0009 states fixture types are not API contracts at `docs/architecture/adr/0009-api-conventions-versioning.md:41-43`.
- **Observed behavior:** A malformed success payload, HTML served with a 2xx status, missing property, or incompatible additive/change can reach components as if valid TypeScript.
- **Expected responsibility/layer:** Infrastructure/API adapters should verify status/content type and decode untrusted external representations before mapping them to feature/application types.
- **Impact:** Runtime exceptions, partial/stale UI, or wrong presentation semantics at an authority boundary.
- **Confidence:** `HIGH`

#### C-02 — Canonical error information is dropped

- **Area:** API error mapping
- **Status:** `INCONSISTENT`
- **Evidence:** `frontend/src/lib/api-client.ts:1-26` models only code/message/retryable/details. Canonical errors require `request_id` and field validation details at `docs/architecture/after_four_api_contract.md:77-94` and `docs/architecture/after_four_api_error_catalog.md:36-47`; Rails emits them at `backend/app/controllers/concerns/api_error_rendering.rb:4-14`.
- **Observed behavior:** Operators cannot surface a request correlation ID, forms cannot map canonical `field_errors`, and response header policy such as `Retry-After` is inaccessible.
- **Expected responsibility/layer:** HTTP infrastructure should preserve canonical metadata; presentation decides safe display/focus behavior without branching on free text.
- **Impact:** Lower supportability, weak validation UX, and unsafe generic retry decisions.
- **Confidence:** `HIGH`

#### C-03 — HTTP parsing and cancellation policy is incomplete

- **Area:** HTTP adapter
- **Status:** `PARTIAL`
- **Evidence:** `frontend/src/lib/api-client.ts:29-34` has no `signal`; fetch at 55-60 has no timeout/cancellation; parsing at 65 catches every JSON error as `{}` without checking `Content-Type`; 204 is handled at 61-63.
- **Observed behavior:** Credentials, JSON request headers, CSRF, 204, 401 notification, and a normalized error class exist, but callers cannot cancel and malformed media is collapsed into an unknown payload.
- **Expected responsibility/layer:** HTTP infrastructure should accept `AbortSignal`, classify cancellation/timeout, enforce media policy, and preserve response metadata.
- **Impact:** Wasted work, race amplification, and poor diagnosis of proxy/server representation failures.
- **Confidence:** `HIGH`

#### C-04 — Concurrency and pagination defenses are substantially implemented

- **Area:** API command/read integrity
- **Status:** `IMPLEMENTED`
- **Evidence:** `frontend/src/features/catalog/catalog-api.ts:57-71` sends optional `If-Match` and `Idempotency-Key`; lines 74-110 enforce Branch consistency, unique Variants, coherent completeness metadata, unique cursors, all-or-nothing completion, and a 100-page bound. The canonical endpoint responsibility is `docs/architecture/after_four_api_contract.md:173-178`.
- **Observed behavior:** The client preserves server concurrency headers where supplied and refuses incomplete/cross-scope/repeating menu page streams.
- **Expected responsibility/layer:** API adapter owns transport invariants; Rails owns versions, idempotency, scope, and commercial truth.
- **Impact:** Important integrity behavior should be preserved through any server-state or generated-client change.
- **Confidence:** `HIGH`

#### C-05 — Pagination guard tests lag two implemented invariants

- **Area:** Contract tests
- **Status:** `PARTIAL`
- **Evidence:** Tests cover multi-page collection, exact/empty terminal pages, later-page failure, scope drift, repeated cursors, and safety bound at `frontend/tests/e2e/catalog-pagination.spec.ts:35-136`. No test exercises duplicate Variant rejection (`catalog-api.ts:87-93`) or inconsistent `hasMore`/`nextCursor` combinations (`catalog-api.ts:95-103`).
- **Observed behavior:** Strong pure behavior tests exist inside the Playwright runner, but two material guards can regress silently.
- **Expected responsibility/layer:** Fast API-adapter tests should cover every fail-closed pagination invariant.
- **Impact:** A regression could produce duplicate items or incorrectly accept an incomplete menu.
- **Confidence:** `HIGH`

#### C-06 — Contract is canonical Markdown, not machine-readable

- **Area:** Contract ownership/tooling
- **Status:** `PARTIAL`
- **Evidence:** The canonical v1 rules and endpoint surface are detailed in `docs/architecture/after_four_api_contract.md`; repository file search found no OpenAPI/Swagger artifact. Transport types are handwritten in `frontend/src/features/catalog/types/catalog.ts` and `catalog-api.ts:11-32`.
- **Observed behavior:** Human-readable governance is strong, but frontend DTOs/decoders cannot be generated or mechanically drift-checked from a Rails-owned schema.
- **Expected responsibility/layer:** Contract ownership is a cross-runtime architecture decision; generation must not erase bespoke CSRF, idempotency, concurrency, or redaction behavior.
- **Impact:** Manual type drift and duplicated review effort.
- **Confidence:** `HIGH`
- **Open question:** Does the Owner want a Rails-owned machine-readable contract, and who owns compatibility/drift checks?

### D. Authentication, session, authorization-aware presentation

#### D-01 — Server-authoritative session boundary is implemented

- **Area:** Authentication and route UX
- **Status:** `IMPLEMENTED`
- **Evidence:** Client requests use cookies with `credentials: "include"` at `frontend/src/lib/api-client.ts:55-60`; `ProtectedRoute` provides loading/redirect UX at `frontend/src/features/auth/components/protected-route.tsx:6-21`. Rails authenticates the opaque cookie and verifies CSRF/origin at `backend/app/controllers/concerns/identity_session_authentication.rb:10-43`; cookie flags are set at `backend/app/controllers/api/v1/auth/sessions_controller.rb:65-72`.
- **Observed behavior:** Browser routing improves UX while Rails authenticates and authorizes every business request.
- **Expected responsibility/layer:** Presentation reflects session state; Identity/Application remains authoritative.
- **Impact:** Correct trust direction; must be preserved.
- **Confidence:** `HIGH`

#### D-02 — New-tab CSRF restoration and logout are internally inconsistent

- **Area:** Session/CSRF lifecycle
- **Status:** `INCONSISTENT`
- **Evidence:** CSRF is stored only in `sessionStorage` at `frontend/src/lib/api-client.ts:10,42-53,75-81`; sign-in stores it but `readSession` only maps User/Organization at `frontend/src/features/auth/auth-api.ts:5-37`. Rails `show` passes `nil` CSRF at `backend/app/controllers/api/v1/auth/sessions_controller.rb:27-42,75-83`, while the cookie uses path `/` at 65-72. Missing CSRF causes a local 422 before fetch (`api-client.ts:42-51`). `AuthProvider` clears local session in `finally` even when server signout failed (`auth-provider.tsx:49-55`).
- **Observed behavior:** In a new tab in the same browser profile, `GET /auth/session` can restore the shared cookie session but cannot restore tab-scoped CSRF evidence. Every unsafe request, including logout, fails locally. Logout then clears local UI state while the server cookie remains; later restore can authenticate again.
- **Expected responsibility/layer:** Identity session contract must provide a safe CSRF bootstrap/rotation mechanism for every authenticated browsing context, or the client must fail closed without pretending server logout succeeded.
- **Impact:** Operators can appear signed out when the server session remains active and cannot use unsafe authenticated actions in a restored new tab.
- **Confidence:** `HIGH` as an inferred platform/source behavior; no repository test reproduces the new-tab scenario.
- **Open question:** Which server-approved CSRF bootstrap/rotation contract should apply to restored sessions and multiple tabs?

#### D-03 — Same-tab reload works and must not be mislabeled as broken

- **Area:** Session regression evidence
- **Status:** `IMPLEMENTED`
- **Evidence:** The real-API flow reloads at `frontend/tests/e2e/catalog-real-api.spec.ts:61-69` and immediately performs another unsafe Catalog create. Browser `sessionStorage` persists across same-tab reload, matching the implementation.
- **Observed behavior:** Authenticated mutation behavior survives ordinary page reload in the same tab.
- **Expected responsibility/layer:** Tests should preserve this behavior while a separate new-tab test defines the missing contract.
- **Impact:** Prevents an over-broad or misleading remediation.
- **Confidence:** `HIGH`

#### D-04 — Session projection is insufficient for permission-aware presentation

- **Area:** Authorization-aware UI
- **Status:** `PARTIAL`
- **Evidence:** `frontend/src/features/auth/types/auth.ts:1-10` carries only User and Organization; `auth-api.ts:13-17` discards any other session facts. The canonical target says `/me` is authoritative for effective roles, Branch scopes, capabilities, and expiry at `docs/architecture/after_four_api_contract.md:118-127`.
- **Observed behavior:** Current Catalog access is correctly discovered by calling scoped endpoints and displaying 403/empty results; there is no complete presentation capability model for future control visibility/step-up/expiry.
- **Expected responsibility/layer:** Identity/Application should issue a safe presentation projection; UI visibility remains convenience and never grants access.
- **Impact:** Future multi-role screens may show unusable actions or infer policy from error responses.
- **Confidence:** `HIGH`
- **Open question:** What exact safe capability/scope/session-expiry projection is authorized for the frontend?

#### D-05 — Cross-tab expiry/signout synchronization is undefined

- **Area:** Multi-tab session UX
- **Status:** `NOT_VERIFIABLE`
- **Evidence:** `frontend/src/features/auth/auth-provider.tsx:35-42` listens only to an in-document custom event. No `BroadcastChannel` or storage-event synchronization exists.
- **Observed behavior:** A 401 clears the current document's session; the repository does not define how another open tab should react until its next request.
- **Expected responsibility/layer:** Identity/product policy should define whether immediate cross-tab synchronization is required; Rails revocation remains authoritative on the next request.
- **Impact:** Potential stale authenticated chrome in another tab, without evidence of server access bypass.
- **Confidence:** `HIGH` about implementation; `LOW` about required immediacy.
- **Open question:** Must session expiry/signout update all tabs immediately, or is fail-on-next-request sufficient?

### E. Forms, money, time, tables, and domain-facing UI

#### E-01 — Forms have basic controls but no canonical field-error mapping

- **Area:** Forms and validation
- **Status:** `PARTIAL`
- **Evidence:** Sign-in uses labels, required fields, autocomplete, and submitting disablement at `frontend/src/features/auth/pages/sign-in-page.tsx:41-95`; Catalog forms use native `required`, `pattern`, and `busy` controls, for example `catalog-commercial-panel.tsx:65-107`. `ApiError` cannot represent `field_errors` (`api-client.ts:1-26`), and feedback is one general alert (`catalog-feedback.tsx:6-26`).
- **Observed behavior:** Basic browser validation/loading/error feedback exists, but Rails field errors cannot be attached to controls, announced, or focused. Unsaved/dirty navigation policy is absent.
- **Expected responsibility/layer:** Presentation maps stable server field paths/codes to accessible controls while Rails retains business validation authority.
- **Impact:** Operators must infer which input failed; complex forms will scale poorly.
- **Confidence:** `HIGH`

#### E-02 — Authoritative money handling is preserved; demo arithmetic is isolated but risky if reused

- **Area:** Money
- **Status:** `IMPLEMENTED`
- **Evidence:** API contract requires decimal strings at `docs/architecture/after_four_api_contract.md:104-116`; `frontend/src/features/pos/lib/format-vnd.ts:5-11` validates canonical strings and formats with `BigInt`; Catalog types/API carry `amount_minor` strings and server quotes (`catalog-api.ts:132-145`). Number arithmetic exists in explicitly demo-named `frontend/src/features/pos/lib/payment-calculations.ts:1-28`.
- **Observed behavior:** Live Catalog/POS does not calculate authoritative totals in the browser; server quote evidence is displayed. Demo payment helpers use safe integers only.
- **Expected responsibility/layer:** Rails owns financial truth; frontend may format canonical values. Demo number helpers must not migrate into live Order/Payment flows.
- **Impact:** Strong current boundary with a clear future contamination risk.
- **Confidence:** `HIGH`

#### E-03 — Time semantics are explicit UTC here but not centralized

- **Area:** Date/time
- **Status:** `PARTIAL`
- **Evidence:** `frontend/src/features/catalog/components/catalog-commercial-panel.tsx:32-38` reconstructs `datetime-local` as UTC; its field label and display explicitly say UTC at 97-103 and 115-120. Canonical contract distinguishes UTC instants and IANA Branch timezone at `docs/architecture/after_four_api_contract.md:104-116`.
- **Observed behavior:** This form does not silently pretend the value is Branch local time, but raw `Date`/string conventions are feature-local and no value-type/mapping policy exists.
- **Expected responsibility/layer:** API adapter/application types should distinguish instant, local date, wall time, Branch timezone, and operating day before more temporal workflows appear.
- **Impact:** Future effective periods or operating-day views could apply the wrong timezone despite this screen's correct UTC label.
- **Confidence:** `HIGH`
- **Open question:** Should operators enter Price effective time in UTC or Branch-local time with explicit conversion?

#### E-04 — Collection rendering is bounded but not designed for proven large-data requirements

- **Area:** Tables/lists/virtualization
- **Status:** `PARTIAL`
- **Evidence:** Menu collection follows at most 100 pages of 50 at `frontend/src/features/catalog/catalog-api.ts:74-110,112-129` and renders card grids at `frontend/src/features/pos/pages/pos-page.tsx:115-179`. Administration bounds are server-declared in the API contract at `docs/architecture/after_four_api_contract.md:187`.
- **Observed behavior:** Current simple lists/grids are semantically adequate and fail closed, but POS loads the whole bounded menu before display and has no virtualization.
- **Expected responsibility/layer:** Product performance requirements should drive pagination/windowing/grid choices; server bounds remain authoritative.
- **Impact:** Potential latency/memory/render cost at upper bounds, but no measured threshold or target-device failure exists.
- **Confidence:** `MEDIUM`
- **Open question:** What are real maximum rows, target POS hardware, interaction latency, and advanced grid requirements?

### F. Tests, CI, and quality gates

#### F-01 — Real-API E2E and fail-closed pagination tests are valuable

- **Area:** Verification strengths
- **Status:** `IMPLEMENTED`
- **Evidence:** `frontend/tests/e2e/authentication.spec.ts:5-32` covers sign-in failure/MFA gate/signout/absent session; `catalog-real-api.spec.ts:11-158` covers real Catalog mutation/read, same-tab reload, responsive overflow, scoped Staff reads, cross-Branch 404, revocation, and unassigned Staff; `catalog-pagination.spec.ts:35-136` covers key pagination invariants. CI prepares Rails/PostgreSQL and runs Chromium at `.github/workflows/quality.yml:119-172`.
- **Observed behavior:** Browser tests exercise the actual trust boundary rather than a mocked happy path.
- **Expected responsibility/layer:** Preserve these as end-to-end acceptance evidence; complement rather than replace them with faster layers.
- **Impact:** Strong regression protection for current authorized behavior.
- **Confidence:** `HIGH`

#### F-02 — No dedicated unit/component/API-interception layer

- **Area:** Test pyramid
- **Status:** `MISSING`
- **Evidence:** `frontend/package.json:6-14,32-41` contains only Playwright test scripts/dependency; no Vitest/Jest, Testing Library, or MSW dependency/config is present. Pure pagination tests run under Playwright.
- **Observed behavior:** Small adapter/component/state/error cases require the browser runner or remain untested.
- **Expected responsibility/layer:** Fast tests should cover pure values/decoders/request generations; component tests should cover accessible form/error/loading behavior; real E2E retains trust-boundary coverage.
- **Impact:** Slow/coarse feedback and missed deterministic race/contract cases.
- **Confidence:** `HIGH`

#### F-03 — Critical failure-mode coverage is absent

- **Area:** Regression coverage
- **Status:** `MISSING`
- **Evidence:** Existing specs listed above do not test out-of-order Brand/Branch responses, stale quote completion, new-tab CSRF restoration/logout, malformed success payload/media type, canonical `request_id`/`field_errors`, uncertain idempotent mutation recovery, duplicate Variant pages, completeness mismatch, or render-boundary recovery.
- **Observed behavior:** Happy paths and authorization failures are strong; frontend boundary/race failures are not executable specifications.
- **Expected responsibility/layer:** Each P0/P1 contract/race finding should gain a deterministic regression test in the narrowest appropriate layer.
- **Impact:** High-severity client integrity defects can recur undetected.
- **Confidence:** `HIGH`

#### F-04 — Accessibility automation and browser/device matrix are absent

- **Area:** Accessibility/browser verification
- **Status:** `MISSING`
- **Evidence:** Playwright config has one desktop Chromium project at `frontend/playwright.config.ts:20-28`; the responsive test only changes viewport sizes at `frontend/tests/e2e/catalog-real-api.spec.ts:106-119`. No axe dependency/script exists in `frontend/package.json:32-41`.
- **Observed behavior:** Semantic labels/focus/live regions are present, but there is no automated rule scan or Firefox/WebKit/tablet/touch/zoom/assistive-technology matrix.
- **Expected responsibility/layer:** Release policy should define supported environments and WCAG/manual evidence; automation supplies partial regression coverage only.
- **Impact:** Accessibility and compatibility regressions can escape despite good primitives.
- **Confidence:** `HIGH`
- **Open question:** What browsers/devices and accessibility conformance/manual checks are release requirements?

#### F-05 — CI baseline is strong but lacks frontend supply-chain/performance gates

- **Area:** CI/quality
- **Status:** `PARTIAL`
- **Evidence:** CI runs npm install, typecheck, lint, build at `.github/workflows/quality.yml:99-117` and real browser tests at 119-172. No frontend audit, formatter check, unit/component job, bundle budget, or performance measurement is present.
- **Observed behavior:** Compile/lint/build/E2E regressions are gated; dependency advisories and asset/performance growth are not.
- **Expected responsibility/layer:** CI gates should follow an approved dependency-maintenance, formatting, browser, and performance policy.
- **Impact:** Supply-chain/performance drift may be detected late.
- **Confidence:** `HIGH`

### G. Operational resilience, offline, hardware, and recovery

#### G-01 — Offline command behavior is undefined and must not be inferred

- **Area:** Offline/PWA
- **Status:** `NOT_VERIFIABLE`
- **Evidence:** No service worker/offline queue exists in the frontend; canonical command contracts require idempotency/concurrency and can have unknown outcomes (`docs/architecture/after_four_api_contract.md:129-137`).
- **Observed behavior:** The current application requires network access; no unsafe command replay is implemented.
- **Expected responsibility/layer:** Owner/product/operations must identify exact offline reads or commands and a reconciliation protocol before any service-worker queue is considered.
- **Impact:** Lack of offline support may or may not be a business gap; generic replay would be high risk for Orders/Payments.
- **Confidence:** `HIGH` about implementation; requirement `NOT_VERIFIABLE`.
- **Open question:** Which exact operations, if any, must work during a network outage?

#### G-02 — Printing and POS hardware topology are undefined

- **Area:** Device integration
- **Status:** `NOT_VERIFIABLE`
- **Evidence:** No printer, scanner, cash-drawer, kiosk, or hardware adapter appears in `frontend/package.json:16-41` or current feature adapters.
- **Observed behavior:** The browser UI has no evidenced device-integration boundary.
- **Expected responsibility/layer:** Hardware reliability, silent printing, local agent/native bridge, retry, audit, and failure recovery require a separate architecture and operating-device decision.
- **Impact:** Cannot assess launch readiness for receipt/preparation/device workflows.
- **Confidence:** `HIGH` about absence; requirement `NOT_VERIFIABLE`.
- **Open question:** Which devices and reliability requirements are in scope?

#### G-03 — No explicit uncertain-outcome recovery model

- **Area:** Operational recovery
- **Status:** `MISSING`
- **Evidence:** `CatalogAdminPage` treats action resolve as success and any rejection as a general error at `frontend/src/features/catalog/pages/catalog-admin-page.tsx:74-90`; errors expose `retryable` but UI does not use structured reconciliation (`api-client.ts:12-26`, `catalog-feedback.tsx:6-26`). Draft Price creates a new key per resubmit (B-05).
- **Observed behavior:** The client cannot distinguish definite rejection, transport failure with unknown server outcome, retry-later, or conflict requiring refetch/review.
- **Expected responsibility/layer:** API/Application contracts define outcome/reconciliation; presentation retains intent/key and guides safe retry without claiming failure or success prematurely.
- **Impact:** Duplicate commands or operator uncertainty as mutation surface expands.
- **Confidence:** `HIGH`

### H. Accessibility, localization, performance, and observability

#### H-01 — Semantic accessibility baseline exists, acceptance evidence does not

- **Area:** Accessibility
- **Status:** `PARTIAL`
- **Evidence:** Sign-in labels/autocomplete at `frontend/src/features/auth/pages/sign-in-page.tsx:61-95`, POS search label and focus ring at `frontend/src/features/pos/pages/pos-page.tsx:117-149`, semantic fieldsets at 246-270, and delivery live regions at `frontend/src/features/upstairs-delivery/pages/upstairs-delivery-page.tsx:98-104`. No automated/manual acceptance matrix exists (F-04).
- **Observed behavior:** Components show deliberate semantic/focus/status work, but correctness at zoom, keyboard-only, touch, screen reader, and dynamic-error focus is unverified.
- **Expected responsibility/layer:** Presentation owns semantic behavior; release governance defines measurable conformance evidence.
- **Impact:** Good foundation, incomplete confidence.
- **Confidence:** `HIGH`

#### H-02 — Localization policy is undefined

- **Area:** Language/content
- **Status:** `NOT_VERIFIABLE`
- **Evidence:** Document language is Vietnamese at `frontend/index.html:1-10`; UI strings are hardcoded in components, including English domain labels mixed with Vietnamese. No i18n runtime exists in `frontend/package.json:16-41`.
- **Observed behavior:** Vietnamese-first UI works without a translation layer; copy ownership and additional languages are undefined.
- **Expected responsibility/layer:** Product policy should decide supported languages and translation ownership before selecting a runtime.
- **Impact:** Hardcoded copy raises later migration cost only if more languages are required.
- **Confidence:** `HIGH` about current state; requirement `NOT_VERIFIABLE`.
- **Open question:** Is Vietnamese the only supported language for the foreseeable product?

#### H-03 — Lazy routes exist; performance budgets do not

- **Area:** Performance
- **Status:** `PARTIAL`
- **Evidence:** Major pages are lazy chunks at `frontend/src/App.tsx:12-34`; CI builds at `.github/workflows/quality.yml:114-117`. No bundle-size limit, Web Vitals measurement, target device/network profile, or performance test is configured.
- **Observed behavior:** An appropriate first optimization exists, but performance cannot be judged against a measurable acceptance target.
- **Expected responsibility/layer:** Product/operations define target hardware/network and budgets; build/CI enforces them.
- **Impact:** Regressions or oversized future dependencies can land without a gate.
- **Confidence:** `HIGH`
- **Open question:** What interaction/startup/bundle limits apply on the actual POS device and network?

#### H-04 — Client observability is console-only and privacy policy is absent

- **Area:** Observability
- **Status:** `MISSING`
- **Evidence:** Auth restore logs only `console.error` at `frontend/src/features/auth/auth-provider.tsx:21-24`; the client drops server request IDs (C-02); no telemetry dependency/config is present in `frontend/package.json:16-41`.
- **Observed behavior:** Production client failures cannot be correlated with Rails request IDs or aggregated, and no redaction/data-egress rules exist.
- **Expected responsibility/layer:** First preserve request correlation locally; any external telemetry requires privacy, residency, retention, redaction, sampling, source-map, and operational ownership decisions.
- **Impact:** Slow diagnosis; an unreviewed SDK could create a larger privacy/security risk than it solves.
- **Confidence:** `HIGH`
- **Open question:** May third-party telemetry receive any operational data, under what constraints?

## 5. Prioritized gap register

Severity here is architecture-assessment priority, not production incident classification: **P0** blocks safe expansion of the current authorized slice; **P1** is a high-value near-term correction; **P2** should be resolved before related feature growth; **P3** is policy/quality debt or conditional work.

| Priority | Finding(s) | Rationale |
|---|---|---|
| P0 | B-02, B-03 | Verified out-of-order responses can show scope A under selected scope B. This is the clearest current presentation-integrity defect. |
| P0 | D-02 | Restored new-tab session and tab-only CSRF lifecycle disagree; local logout can claim signout while the server session survives. |
| P0 | C-01 | Untrusted 2xx payloads are treated as typed domain-facing data; malformed responses can crash or corrupt presentation state. |
| P1 | C-02, E-01 | Canonical request correlation and field errors are discarded despite explicit backend/contract support. |
| P1 | B-05, B-06, G-03 | One-key-per-attempt behavior defeats Draft Price replay semantics; the otherwise sound pessimistic mutation flow still lacks structured unknown-outcome/conflict recovery. |
| P1 | A-02 | No render containment for an operational SPA, especially while network decoding is unchecked. |
| P1 | F-03, C-05 | High-risk race/session/contract paths and two pagination guards lack deterministic tests. |
| P2 | B-01, B-04, C-03 | Remote orchestration lacks a shared cancellation/freshness/invalidation policy; fix the seam before scaling endpoints. |
| P2 | A-03, A-04 | Fixture route and cross-feature utility ownership conflict with repository structure rules. |
| P2 | D-04 | Future permission-aware UI lacks a safe canonical presentation projection. |
| P2 | F-02, F-04, H-01 | No component/adapter test layer or accessibility/browser matrix; good semantic markup is not release-acceptance evidence by itself. |
| P2 | H-04 | No request-ID-aware client diagnosis; external telemetry remains a separate governed decision. |
| P3 | C-06, E-03, E-04, F-05, H-02, H-03 | Important scaling/governance decisions, but not all are present defects. |
| Decision gate | A-05, D-05, G-01, G-02 | Requirements are undefined; implementation must not be inferred. |

## 6. Traceability matrix

| Research-report claim | Source evidence | Canonical API/architecture contract | Existing test evidence | Assessment |
|---|---|---|---|---|
| Bespoke server-state hooks lack cancellation/race policy | `use-catalog-contexts.ts:8-53`; `use-pos-catalog-contexts.ts:8-49`; `catalog-admin-page.tsx:56-104`; `pos-page.tsx:50-68` | ADR-0011 Presentation/Application direction; API scope remains server-owned | No out-of-order test | Confirmed and elevated to P0 for concrete cross-scope races (B-02/B-03) |
| API payloads are only statically typed | `api-client.ts:65-72`; `catalog-api.ts:11-55,112-145` | ADR-0009:14-20,41-43 | No malformed payload/media test | Confirmed (C-01) |
| Client omits canonical error fields | `api-client.ts:1-26`; Rails renderer `api_error_rendering.rb:4-14` | API contract:77-94; Error catalog:36-47 | No request-ID/field-error test | Confirmed (C-02) |
| Multi-tab/CSRF behavior needs a contract | `api-client.ts:10,42-53,75-81`; `auth-api.ts:20-43`; Rails session show `sessions_controller.rb:27-42,75-83` | API contract:118-127 | Same-tab reload works at `catalog-real-api.spec.ts:61-69`; no new-tab test | Refined: reload is good; new-tab unsafe requests/logout are inconsistent (D-02/D-03) |
| Pagination safety needs care | `catalog-api.ts:74-110` | API contract:178 | `catalog-pagination.spec.ts:35-136` | Mostly implemented; only two guard cases lack tests (C-04/C-05) |
| Money must remain server authoritative | `format-vnd.ts:5-11`; `catalog-api.ts:132-145`; demo-only `payment-calculations.ts:1-28` | API contract:104-116,173,178-179 | Real API shows large string amount at `catalog-real-api.spec.ts:121-133` | Implemented for live slice; preserve isolation (E-02) |
| Test pyramid is E2E-heavy | `package.json:6-14,32-41`; Playwright config:1-45 | No conflict; contract tests remain required by ADR-0009:41-43 | Real API and pure pagination tests exist | Confirmed, while explicitly preserving real-API strength (F-01/F-02) |
| Accessibility/browser support incomplete | Playwright config:20-28; responsive test:106-119; semantic component evidence in H-01 | Browser/WCAG policy unresolved | No axe/manual matrix | Confirmed as missing verification plus undefined acceptance policy (F-04/H-01) |
| Demo behavior remains in production modules | App route:63-72; upstairs page:9-21,68-85; demo POS modules under feature source | Repository agent rule prohibits mock business logic in production modules | No route-environment exclusion test | Confirmed for reachable upstairs route; dead POS demo components not overstated (A-03) |
| Broad library adoption is not warranted | Current manifest lacks candidate stack; current small live surface and targeted defects above | Dependency additions require approval; Rails authority invariant | N/A | Confirmed; candidates remain conditional (§10) |

## 7. Existing capabilities to preserve

1. Same-origin cookie authentication, explicit CSRF headers, and Rails-side origin/CSRF/session checks.
2. Server-derived Catalog/POS scope and cross-Branch non-disclosure; the browser selection never grants authority.
3. Pessimistic Catalog mutations and authoritative reload rather than optimistic fabrication of lifecycle/price truth.
4. Decimal-string/`BigInt` money formatting and server-authoritative quote evaluation.
5. `If-Match` and `Idempotency-Key` header support at the API adapter.
6. Fail-closed complete menu pagination: Branch binding, duplicate rejection, completeness consistency, repeated-cursor detection, later-page all-or-nothing, and safety bound.
7. Real Rails/PostgreSQL browser tests for authentication, MFA gating, Catalog mutation/read, Branch scoping, revocation, same-tab reload, and responsive overflow.
8. Source-owned shadcn/Radix primitives, Lucide-only icons, semantic labels/focus/status behavior, and route-level lazy loading.
9. Feature-local organization and business-agnostic shared UI primitives, correcting only demonstrated ownership leaks.
10. The explicit statement that POS 2C has no cart, Order, or Payment behavior.

## 8. Contradictions, risks, and clarifications

### 8.1 Research report versus source

- The report's broad “pagination safety” concern is not wrong, but source is stronger: most critical guards are already implemented and tested. The remaining gap is narrow test coverage for duplicate Variants and inconsistent completeness metadata.
- The report says CSRF recovery after reload needs a contract. Source/test evidence shows same-tab reload works. The accurate gap is a new tab/browser context and any context that restores the cookie without existing `sessionStorage` CSRF evidence.
- The report groups demo logic under POS and upstairs delivery. The current `/pos` route uses real Catalog APIs. Unreferenced POS demo components remain architecture debt, while `/upstairs-delivery` is the verified directly reachable fixture route.
- The report correctly says permission-aware UI lacks a complete session model, but current endpoint authorization is not bypassed; the server returns safe directories/denials and remains authoritative.

### 8.2 Internal contradictions

- Rails supplies canonical `request_id` and `field_errors`, but the shared client deletes them.
- The server supplies Draft Price replay protection, but the client rotates the key on every submission attempt.
- Scope selectors are labeled “server confirmed,” but page request completion is not bound to the currently selected scope.
- Logout means server session invalidation in the API contract, but the provider clears local state even when the DELETE never reaches the server.
- Repository guidance forbids mock business logic in production modules, but a fixture workflow is in a protected normal route.

### 8.3 Inferred risks, not proven defects

- Loading the entire bounded menu may be too slow only if real size/device/network budgets prove it.
- Hardcoded Vietnamese copy is migration cost only if additional languages are required.
- Lack of immediate cross-tab UI synchronization is a UX/security-display risk, not a server authorization bypass.
- Public `/design-system` is not a data leak based on current evidence; its production exposure policy is simply undefined.

## 9. Undefined requirements and Owner decisions

1. Exact browser, OS, tablet/desktop, touch, zoom, assistive-technology, and managed-upgrade matrix.
2. Whether `/design-system` and `/upstairs-delivery` prototypes may exist in a production build/route map.
3. Safe CSRF bootstrap/rotation for restored sessions and multi-tab behavior; expected cross-tab signout/expiry UX.
4. The safe Identity presentation projection for capabilities, Branch scopes, session expiry, MFA/step-up, and reauthentication.
5. Whether a Rails-owned OpenAPI artifact is desired, its compatibility rules, and generation/drift ownership.
6. Whether Price effective-time entry is UTC or Branch local, and the general instant/wall-time/operating-day type policy.
7. Exact offline reads/commands, if any; reconciliation and prohibited replay behavior.
8. Printing, scanner, cash-drawer, kiosk, and local/native bridge requirements.
9. Supported UI languages and translation/content ownership.
10. Accessibility conformance target and required manual evidence.
11. Target device/network and measurable startup/interaction/bundle budgets.
12. Client observability data classes, redaction, residency, retention, sampling, source-map access, and vendor allowance.
13. Whether installed React Router and Playwright are to be formally ratified or treated as provisional implementation dependencies.
14. Exact large-list/grid needs: row counts, editing, grouping, export, virtualization, and licensing/support requirements.

None of these open decisions authorizes Milestone 2B or a dependency change.

## 10. Technology candidate evaluation where evidence warrants it

This section narrows the existing research; it does not approve installation.

| Demonstrated need | Minimum internal option | Candidate from the research report | Assessment / gate |
|---|---|---|---|
| Request generation, cancellation, scoped cache/invalidation | Add `AbortSignal`, request-generation tokens, explicit scoped keys, and logout clearing to existing hooks/client | TanStack Query | Strong candidate only when repeated live reads/mutations justify cache semantics. A library does not automatically fix wrong query keys, idempotency, or runtime decoding. |
| Runtime decoding | Handwritten narrow decoders for critical envelopes | One of Zod or Valibot; Ajv if a JSON Schema/OpenAPI path is Owner-approved | Essential capability; choose exactly one approach after contract ownership is decided. |
| Fast adapter/component tests | Use Playwright runner for a few pure tests temporarily | Vitest + React Testing Library; MSW only for boundary/interception cases | Evidence supports a dedicated fast layer. Preserve real-API E2E; do not replace it with mocks. |
| Accessibility regression scan | Small Playwright helper if dependency-free checks suffice | `@axe-core/playwright` | Useful after conformance policy; automated results are partial evidence and require human/device checks. |
| Complex field mapping and dirty-state forms | Internal form conventions for current small forms | React Hook Form plus the selected schema adapter | Conditional on authorized complex forms. It cannot replace Rails validation or business rules. |
| Data lists | Semantic HTML and current grids | TanStack Table; virtualization separately | No current evidence for AG Grid Enterprise or a general grid migration. Requirements must prove advanced features/licensing value. |
| Client diagnosis | Preserve/display request ID; structured internal event seam | Sentry React or OpenTelemetry browser stack | External telemetry is blocked on privacy/security/operations decisions; do request-ID support first. |
| Dates/time | Explicit branded TS types and `Intl` | date-fns or another focused library | A library cannot choose UTC versus Branch-local semantics; settle types/policy first. |

Not warranted by current evidence: Axios merely to replace Fetch, Redux/Zustand as a general store, AG Grid Enterprise, a second component system, WebSocket/SSE, PWA/offline command queues, Sonner as a substitute for structured error UX, or i18n runtime before language policy. Any material frontend runtime dependency still requires user approval under repository rules.

## 11. Suggested later sequence

This is a dependency-aware recommendation, not implementation authorization.

1. **Specify invariants and regression cases:** current scope must equal response scope; one idempotency key per intent; logout success means server invalidation; restored session has usable CSRF evidence; malformed payloads fail safely.
2. **Repair the HTTP/session seam:** complete canonical errors, media checks, cancellation, runtime decoding for critical session/Catalog envelopes, and an approved CSRF restore contract.
3. **Repair scoped orchestration:** add generation/scope checks and cancellation to Catalog/POS reads, quotes, previews, and post-mutation reloads; prevent or safely handle scope changes during mutations.
4. **Add focused tests:** deterministic out-of-order responses, new-tab/session restoration, uncertain Draft Price outcomes, malformed envelopes, request/field errors, both missing pagination cases, and render containment.
5. **Separate prototypes and feature seams:** remove/gate the reachable fixture route as decided, keep mock data in explicit development fixtures/stories, and move shared money formatting to an appropriate neutral seam.
6. **Choose server-state/runtime-schema tooling only if the repaired internal seam proves insufficient:** record compatibility, license, maintenance, security, footprint, migration, cache/clear/retry defaults, and approval.
7. **Define release policies:** browsers/devices, accessibility, performance, languages, observability/privacy, offline behavior, and hardware/printing.
8. **Scale forms/tables/realtime only with authorized business requirements:** preserve Rails authority, explicit integration contracts, and the real-API browser suite.

## 12. Completion and authorization status

- Assessment completed against branch `fix/pos-2c-pr186-security-authority-audit-ddd` at `19e540bee740ff525bef08755b5bb485d4f13cb9`.
- The pre-existing untracked technology research report was preserved.
- No frontend, backend, database, authentication, authorization, deployment, dependency, or business-workflow implementation was performed.
- No application or database command was run for this documentation-only task.
- No candidate technology is selected or approved.
- Milestone 2B remains unauthorized.
- Operational Acceptance and Production Authorization remain ungranted.

ASSESSMENT_COMPLETE — IMPLEMENTATION_NOT_AUTHORIZED
