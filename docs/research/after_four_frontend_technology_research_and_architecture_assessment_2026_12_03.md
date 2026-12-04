# AFTER FOUR — Frontend Technology Research and Architecture Assessment

**Document status:** ACTIVE

**Governance state:** Independent research evidence except for the Owner-directed adoption guardrails and Library-First, Evidence-Driven Engineering principle recorded below; those Owner directions are authoritative constraints, not dependency approval, implementation authorization, production acceptance, or Milestone 2B authorization

**Research date:** 2026-12-03 (Asia/Tokyo)

**Scope:** Repository reconnaissance and primary-source research for the React/TypeScript frontend ecosystem. This report does not install, remove, upgrade, select, or authorize any technology.

## 1. Executive assessment

AFTER FOUR is no longer an empty frontend scaffold. It has a working Vite/React application shell, declarative routes, source-owned shadcn/Radix UI components, a same-origin `fetch` adapter, a session-authentication context, authenticated Catalog/POS reads and Catalog mutations, route-level lazy loading, and Playwright tests against the real Rails API. Those facts are implementation evidence, not proof that every installed package is an Owner-approved technology decision.

The confirmed technology baseline remains only React, TypeScript, Vite, Tailwind CSS through `@tailwindcss/vite`, shadcn/ui with Radix primitives, Lucide React, and npm. React Router, Playwright, Oxlint, font packages, and the other direct dependencies are installed implementation facts. This report neither ratifies nor rejects them.

The most material frontend risks are architectural rather than visual:

1. Remote data is managed by bespoke `useEffect`/`useState` hooks with no shared cache, invalidation, cancellation, request deduplication, stale-data policy, or race policy.
2. API payloads are asserted as TypeScript types after `response.json()`. TypeScript is erased at runtime, and the repository has no machine-readable OpenAPI contract from which types or validators can be generated.
3. The API client omits canonical error fields such as `request_id` and `field_errors`, and it does not expose `Retry-After`, response validation, cancellation, or content-type policy.
4. Browser E2E coverage exists, but there is no frontend unit/component test runner, Testing Library layer, API-interception layer, automated accessibility scan, or error-boundary test.
5. Permission-aware UI, browser support, localization, observability/privacy, performance budgets, real-time transport, offline behavior, and POS hardware/printing remain decisions rather than library-selection exercises.

A proportionate architecture can remain modest: local React state for local UI state, one explicit server-state approach when the real data surface grows, the existing same-origin HTTP boundary unless evidence requires another transport, schema validation at untrusted boundaries, and tests at several levels. Redux-like global state, Axios, AG Grid Enterprise, WebSockets, a PWA/offline command queue, and a second component system are not automatically necessary.

## 2. Authority, method, and limitations

### 2.1 Decision boundary

The assessment follows the [Owner Decision Baseline](../architecture/after_four_owner_decision_baseline.md), [ADR-0011](../architecture/adr/0011-project-wide-layered-ddd.md), [Business Domain Model](../architecture/after_four_business_domain_model.md), [API Contract](../architecture/after_four_api_contract.md), and [API Error Catalog](../architecture/after_four_api_error_catalog.md). The Rails API remains authoritative for authentication, authorization, prices, totals, transitions, idempotency, concurrency, and business rules. Hiding a button, protecting a route, or retaining a Branch selection in the browser is never security enforcement.

### 2.2 Research method

- Inspected the branch, worktree, `frontend/` source, package manifest and lockfile, TypeScript/Vite/Playwright/Oxlint configuration, UI primitives, feature adapters/hooks, Rails routes/controllers, API/authentication architecture, and CI workflows.
- Compared relevant capabilities against official documentation, official package metadata, specifications, and first-party repositories.
- Recorded stable versions observed on the research date. Registry versions are evidence as of that date, not proposed constraints; they must be rechecked at an adoption gate.
- Did not install, upgrade, remove, scaffold, configure, or run the application/database.

### 2.3 Verification limitation

The host's default Homebrew Node 25.6.0 executable fails before startup because `libsimdjson.29.dylib` is missing. The configured Node 24.22.1 runtime is available and was independently identified by repository reconnaissance, but application checks were intentionally not run because this is a documentation-only task. No claim in this report means that a candidate dependency was installed or tested with AFTER FOUR.

## Owner-Directed Frontend Dependency Adoption Guardrails

**Owner direction recorded:** 2026-12-04 (Asia/Tokyo)

This section records explicit Owner direction and therefore governs future frontend dependency research and adoption proposals. It converts the conditional conclusions already supported by §§5–8 into project-level guardrails and records the complementary Library-First, Evidence-Driven Engineering principle. The guardrails are not permanent prohibitions: new evidence may justify an exception proposal, but the proposal must document that evidence and return to the Owner for approval before the dependency or platform capability is adopted.

Current status was reverified against the direct dependency lists in `frontend/package.json:16-42`, the lockfile root in `frontend/package-lock.json:7-36`, the full resolved lockfile, and production/test source and configuration under `frontend/`. “Evaluated candidate only” means the technology appears in this research document but is neither installed nor referenced by executable repository code. None of the seven is present as production, development-only, or test-only usage.

| Technology or practice | Owner-directed guardrail | Existing research rationale | Current repository status and required action | Evidence required for an exception proposal |
|---|---|---|---|---|
| Axios | Do not replace Fetch API solely to use Axios. | The browser Fetch API already supports the same-origin JSON, credentials, headers, streams and abort capabilities needed here, and `frontend/src/lib/api-client.ts:36-72` already supplies the application HTTP seam. Axios would otherwise overlap that seam and add migration/maintenance cost. | **Evaluated candidate only; no action.** Axios is absent from the manifest and resolved lockfile, and no production/test import or reference was found. Production API traffic actively uses Fetch; tests also use Fetch directly. A future adoption still requires Owner approval. | Demonstrate a concrete requirement—such as adapter, progress, interceptor or timeout behavior—that the existing Fetch boundary cannot satisfy proportionately; compare migration, bundle, security and maintenance effects against improving the current seam. |
| Redux / Zustand | Do not introduce a generic global state store without demonstrated need. | React local state, reducers and Context already cover local and small cross-tree state. A generic store can create global ceremony, retain sensitive/stale state, or duplicate Rails-authoritative server truth. | **Evaluated candidates only; no action.** Redux Toolkit, Redux, React Redux and Zustand are absent from the manifest/lockfile and no executable reference was found. React state and Context are actively used, including `frontend/src/features/auth/auth-context.ts:1-20` and `frontend/src/features/auth/auth-provider.tsx:11-61`. A future adoption still requires Owner approval. | Identify concrete cross-feature client-owned state whose coordination, debugging or performance cost cannot be handled cleanly by existing React capabilities or the separately chosen server-state approach; define ownership, persistence and invalidation boundaries. |
| AG Grid Enterprise | Do not adopt without proven requirements that justify its complexity and cost. | Enterprise grid capability adds conceptual/UI footprint, licensing and operational obligations; server pagination/export/authorization remain backend concerns, and virtualization can complicate accessibility and printing. | **Evaluated candidate only; no action.** No AG Grid package, import or executable configuration is present. The repository currently owns semantic table primitives at `frontend/src/components/ui/table.tsx:4-113`. A future adoption still requires Owner approval. | Prove spreadsheet-like editing, pivoting/grouping, licensed export/support or measured large-grid requirements that simpler semantic/shadcn or headless-table approaches cannot meet; include license, accessibility, performance, styling and total-cost evidence. |
| WebSocket / SSE | Do not introduce without a clear realtime requirement. | Polling/refetch works over the accepted REST/session topology; streaming transports add authorization, connection lifecycle, ordering, duplicate tolerance, reconnect/resynchronization and infrastructure concerns. | **Platform candidates only; no action.** No frontend WebSocket, EventSource, event-stream dependency, source use or configuration was found; current production communication is request/response Fetch. Rails' meta-gem contributes locked `actioncable` and `websocket-driver` transitive gems (`backend/Gemfile.lock:6-10,235-236,365-368`), but `backend/config/application.rb:18` leaves the Action Cable engine disabled. That backend lock presence is not active realtime capability or frontend adoption. A future adoption still requires Owner approval. | Establish a measurable freshness/latency requirement and show why bounded polling is insufficient; define directionality, scope, event identity/versioning, reconnect/resync behavior, authorization changes and operational ownership. |
| PWA / offline command queue | Do not introduce without established offline operational requirements. | Generic offline replay is unsafe for Orders, Payments, Preparation, prices and other concurrent workflows because it can duplicate or misorder authoritative commands. Offline behavior requires a bounded protocol, not a library toggle. | **Platform candidates only; no action.** No web-app manifest, service worker, Workbox package/configuration, background-sync API or offline command queue was found. A future adoption still requires Owner approval. | Identify exact offline reads/commands and operating conditions; define the command allowlist, device trust, local encryption/retention, idempotency lifetime, conflicts, audit attribution, logout/offboarding, schema migration and unknown-outcome reconciliation. |
| Sentry / OpenTelemetry | Do not introduce before privacy, telemetry, data handling and operational policies are defined. | External telemetry's principal risk is data egress and accidental sensitive-data capture. Residency, retention, redaction, consent, sampling, source-map custody, vendor/export topology, cost and incident ownership precede SDK selection. | **Evaluated candidates only; further policy decisions required before any proposal.** Neither ecosystem is present in the manifest/lockfile or executable code. The only observed client diagnostic is `console.error` in `frontend/src/features/auth/auth-provider.tsx:21-24`; there is no production telemetry pipeline. | First approve privacy/data classification, allowed attributes, redaction, residency, retention, access, sampling, source-map, vendor/export and operational-response policies; then compare a minimal internal boundary with the exact proposed SDK and obtain Owner approval. |
| React Hook Form | Adopt only if actual form complexity justifies it. | Native forms, controlled inputs, local state and `FormData` remain proportionate for current forms. The library becomes valuable for demonstrated field arrays, complex touched/dirty/error/focus behavior or repeated form orchestration, while Rails remains authoritative for business validation. | **Evaluated candidate only; no action.** The package is absent from the manifest/lockfile and no import/reference was found. Current forms use native `<form>`, React state and `FormData`, for example `frontend/src/features/auth/pages/sign-in-page.tsx:13-53` and `frontend/src/features/catalog/components/catalog-master-data-panel.tsx:139-220`. A future adoption still requires Owner approval. | Measure actual form complexity and repetition; show why native/local patterns are insufficient; define server `field_errors` mapping, accessibility/focus behavior, unsaved-change and double-submit policy, runtime validation interaction, bundle impact and acceptance tests. |

### Library-First, Evidence-Driven Engineering

**Owner-approved principle.** When a concrete AFTER FOUR requirement justifies the capability, prefer a suitable, mature and well-maintained third-party library over reimplementing common technical infrastructure. This is neither unconditional library adoption nor a custom-code default. The project must not automatically reject third-party libraries, automatically build everything internally, add dependencies for hypothetical future needs, or reimplement complex and well-solved infrastructure without a demonstrated reason. The decision must be evidence-driven and remain subject to the guardrails above.

#### A. Prefer suitable existing libraries

When a real requirement arises, first investigate whether an established library already solves it reliably. Relevant capability categories can include HTTP/request lifecycle utilities, runtime data validation, complex form management, complex table behavior, server-state management, date/time handling, accessibility utilities and testing infrastructure. These are examples of technical capabilities to research, not approval to install any package.

#### B. Avoid unnecessary reinvention

Do not build custom infrastructure merely to avoid a dependency. Before selecting a custom implementation, assess whether a suitable library exists, whether it satisfies the actual requirement, whether integrating it is simpler and safer than owning equivalent code, and whether custom code would create disproportionate correctness or long-term maintenance risk. A custom solution remains valid when evidence shows that platform capabilities are sufficient, the behavior is genuinely small, the requirement is business-specific, or library adoption would add greater security, operational, licensing, performance or integration cost.

#### C. Require evidence before adoption

Evaluate each candidate against:

1. Functional fit.
2. Compatibility with the existing React, TypeScript, Vite and Rails architecture.
3. Maintenance activity and project maturity.
4. Security posture and vulnerability history.
5. Performance and bundle impact.
6. Accessibility support where relevant.
7. Licensing and commercial implications.
8. Integration and migration cost.
9. Long-term maintenance burden.
10. Testability and failure behavior.

#### D. Keep business-specific logic under AFTER FOUR control

Libraries may supply presentation or technical infrastructure, but they must not become the authority for AFTER FOUR business rules. Application and Rails domain authority retain:

- authentication and authorization;
- trusted Organization/Brand/Branch scope;
- Product and pricing rules;
- commercial calculations and authoritative quotes;
- business lifecycle transitions;
- inventory and operational rules;
- idempotency and persisted command outcomes; and
- other AFTER FOUR-specific workflows.

A library may execute or present a technical concern, but it must not override Rails authority or turn client state into authoritative business truth.

#### E. Avoid unnecessary vendor lock-in

Where it creates a meaningful seam, keep library-specific behavior within an application-level interface or the owning feature boundary. Do not add wrappers or abstraction layers mechanically: introduce a boundary only when it reduces coupling, improves testability, protects business semantics or preserves a realistic replacement option.

#### Relationship to the existing guardrails

All seven Owner-directed guardrails above remain intact. They constrain speculative or unjustified adoption; they do not require AFTER FOUR to reimplement equivalent technical infrastructure from scratch:

- Keeping Fetch does not mean building a custom HTTP framework.
- Avoiding a generic global store does not reject a purpose-built server-state tool when its requirement is demonstrated.
- Deferring React Hook Form does not require custom form infrastructure to grow indefinitely.
- Avoiding AG Grid Enterprise does not reject every table library.

#### Library-or-custom decision process

1. Identify a concrete requirement.
2. Inspect current application capabilities.
3. Research suitable existing libraries.
4. Compare library adoption with a custom implementation.
5. Document functional, architectural, security, operational and maintenance trade-offs.
6. Identify Rails/backend coordination and Owner approval requirements.
7. Recommend an option with supporting evidence.
8. Wait for the required approval before introducing a dependency or changing implementation.

### Reusable dependency adoption standard

Before introducing a frontend dependency or platform capability, the supporting research must establish:

1. The concrete problem in AFTER FOUR that needs solving.
2. Evidence that the problem exists in the current application or an approved roadmap.
3. Why current platform capabilities and existing dependencies are insufficient.
4. The integration impact on the Rails API and existing frontend architecture.
5. Runtime, bundle-size, performance, security, privacy and maintenance implications where relevant.
6. Operational complexity and long-term maintenance cost.
7. A measurable acceptance criterion.
8. Whether Owner approval is required before adoption.

Popularity, ecosystem size and general industry recommendations are not sufficient justification on their own. An exception proposal must also identify the exact package/capability and version, compare the minimum internal or existing-platform solution, and record evidence for the applicable exception threshold above.

This Owner-direction update removes no dependency, approves no installation, selects no future technology, and authorizes no source, test, Rails, database, CI, deployment or runtime change.

## 3. A. Current baseline assessment

### 3.1 Repository and build baseline

| Evidence | Current repository state | Assessment |
|---|---|---|
| Application | `frontend/`, React 19, TypeScript 7, Vite 8 | Real client application, not a generic template |
| Package management | npm lockfile v3; CI uses `npm ci` on Node 24 | Reproducible lockfile-based CI |
| TypeScript | Strict, bundler resolution, `noEmit`, unused checks, ES2023/DOM | Strong compile-time baseline; `noUncheckedIndexedAccess` and `exactOptionalPropertyTypes` are not enabled |
| Vite | React and Tailwind plugins; `@` alias; development `/api` proxy | Development same-origin shape aligns with the intended production topology |
| Styling | Tailwind v4, CSS variables, shadcn source components, Radix umbrella package | Editable primitives and semantic tokens already exist |
| Routing | Installed `react-router`; `BrowserRouter`, nested routes, redirects, protected route, lazy page chunks | Implemented, but not among the seven decisions confirmed by the research brief |
| HTTP | Custom `fetch` wrapper with JSON, cookies, CSRF header, normalized `ApiError` | Useful seam; incomplete canonical error and cancellation support |
| Authentication | Session restore/sign-in/sign-out context; protected routes; `401` expiry event | Consumes opaque same-origin server sessions; frontend is not the authorization boundary |
| Server data | Feature adapters plus bespoke hooks | No shared cache/invalidation/staleness model |
| Testing | Playwright 1.65.0; four E2E/support files; real Rails API in CI; pure pagination checks also run in Playwright | Valuable coverage, but no dedicated unit/component/integration toolchain |
| Quality | Typecheck, Oxlint, build, Playwright in GitHub Actions | No formatter check, frontend audit step, unit/component test step, or bundle budget |
| Deployment | Vite static output; Rails API is separately served in development/CI | Production static hosting, SPA fallback, edge routing, headers, and asset rollback remain deployment work |

### 3.2 Resolved direct dependency inventory

Exact resolved versions come from `frontend/package-lock.json`, not from version-range inference.

| Group | Resolved direct packages |
|---|---|
| Confirmed baseline implementation | `react` 19.3.1, `react-dom` 19.3.1, `typescript` 7.0.2, `vite` 8.3.8, `@vitejs/plugin-react` 6.3.0, `tailwindcss` 4.3.5, `@tailwindcss/vite` 4.3.5, `shadcn` 4.23.0, `radix-ui` 1.8.1, `lucide-react` 1.72.0 |
| Installed application/support packages | `react-router` 8.5.1, `class-variance-authority` 0.7.1, `cmdk` 1.1.1, `cn` 0.5.2, `tw-animate-css` 1.4.0, `vaul` 1.1.2, `@fontsource/be-vietnam-pro` 5.3.0, `@fontsource-variable/geist-mono` 5.3.0 |
| Installed development packages | `@playwright/test` 1.65.0, `oxlint` 1.93.0, `@types/node` 24.19.2, `@types/react` 19.3.0, `@types/react-dom` 19.3.0 |

The manifest ranges currently resolve beyond the literal lower versions for Vite, its React plugin, and Oxlint. This is normal lockfile behavior, but it means reviews should use the resolved graph, not only `package.json`.

### 3.3 Existing strengths

- Feature code is mostly grouped under `src/features/`, while business-agnostic primitives remain under `src/components/ui/`.
- Pages are lazy-loaded, producing separate chunks for major screens.
- The API client sends cookies with `credentials: "include"`, keeps the opaque session cookie outside JavaScript, and sends explicit CSRF evidence for unsafe requests.
- The API adapter understands idempotency and optimistic concurrency headers for Catalog mutations.
- Real API E2E tests exercise sign-in, sign-out, protected-route redirect, authenticated Catalog behavior, and cursor pagination safety.
- HTML language is Vietnamese; many components include semantic elements, accessible names, focus styles, status roles, and live-region behavior.
- CI pins GitHub Actions by commit and runs typecheck, lint, build, and Chromium E2E.

### 3.4 Current gaps and inconsistencies

- `AuthSession` exposes User and Organization only; it does not provide a canonical capability/Branch presentation model. Permission-aware UI therefore has no complete trusted input.
- `apiRequest<T>` casts parsed JSON to `T`; malformed successful payloads can cross the boundary undetected.
- `ApiError` drops `request_id` and `field_errors`, both required by the canonical error contract, and has no structured representation for `Retry-After` or concurrency metadata.
- Requests cannot receive an `AbortSignal`. Effect cleanup prevents some stale state writes but does not cancel network work or define last-request-wins behavior.
- Session CSRF evidence is stored in `sessionStorage`; multi-tab behavior and token recovery after a page reload need an explicit contract because `GET /auth/session` does not return a new token in the inspected adapter.
- The two Catalog-context hooks duplicate loading/error/reload logic, increasing drift risk.
- Catalog and POS types use hand-authored snake-case transport shapes mixed with camel-case view shapes. There is no documented mapping/validation policy.
- Date handling uses raw `Date`, UTC wall-time reconstruction, and `toLocaleString`; branch timezone identifiers exist, but temporal semantics are not centralized.
- Money is correctly transported as decimal strings such as `amount_minor`, while demo POS calculations use JavaScript `number`. Production money policy must not inherit demo arithmetic.
- `console.error` is the only observed client error reporting. No render error boundary or privacy-reviewed telemetry exists.
- The only configured Playwright project is desktop Chromium at 1440×900. Tablet/touch, Firefox/WebKit, 200% zoom, screen reader, reduced-motion, and automated axe coverage are absent.
- Explicit demo data and demo behavior remain inside normal `src/features/pos` and `src/features/upstairs-delivery` modules. That is visible prototype evidence, not production business behavior, and conflicts with the repository rule that production modules must not contain mock business logic.
- No explicit supported-browser policy, Browserslist target, performance budget, bundle report, dependency-update policy, or frontend vulnerability-check step is present.

## 4. B. Frontend ecosystem map

| Concern | Why it matters to AFTER FOUR | Timing/classification |
|---|---|---|
| Routing and navigation | Authenticated shell, nested operational areas, deep links, not-found behavior | Essential; implementation exists, approval status separate |
| Local UI state | Dialogs, selections, drafts, filters, transient POS interaction | Essential; React state/reducer/context may be sufficient |
| Server state | Frequent reads/mutations, caching, invalidation, polling, race handling | Essential before broad live feature growth |
| HTTP and API contracts | Cookies, CSRF, errors, request IDs, idempotency, `If-Match`, cancellation | Essential now |
| Runtime validation/type generation | TypeScript cannot validate network data; contract drift is high-risk | Essential architectural decision before scale |
| Forms | Catalog, workforce, inventory, payroll, and settings will contain complex validation | Useful soon; essential when those forms are authorized |
| Authentication UI | Sign-in/session expiry/reauthentication/step-up state | Essential; server remains authoritative |
| Authorization-aware presentation | Safely show or disable actions without treating UI as security | Essential before multi-role screens |
| UI/design system | Accessible, reusable, feature-neutral primitives and semantic tokens | Essential; strong baseline exists |
| Tables/virtualization | Catalog, orders, staff, inventory, reporting, audit views | Useful soon; grid choice should follow proven requirements |
| Money/date/time | VND integer semantics, Branch timezones, effective periods, operating days | Essential domain-boundary concern |
| Internationalization | Vietnamese UI today; future language policy is unknown | Optional until Owner confirms languages, but hardcoded copy creates migration cost |
| Feedback/notifications | Inline validation, mutation result, transient acknowledgement, persistent failures | Essential pattern; toast library optional |
| Error handling/observability | Operator recovery, request correlation, production diagnosis, privacy | Essential design; external vendor optional |
| Testing | Pure logic, components, API adapters, real browser workflows | Essential layered capability |
| Accessibility | POS keyboard/touch use, back-office tables/forms, inclusive operation | Essential; automated checks are only partial evidence |
| Performance | Peak operations, low-powered POS hardware, large lists, interaction latency | Essential budgets; optimization libraries only as demonstrated |
| Real-time updates | Preparation/delivery/order state may change elsewhere | Useful when latency requirements are confirmed |
| Offline/PWA | Network interruptions can affect POS, but unsafe replay can duplicate money/order commands | High-risk Owner/architecture decision; unnecessary now without a bounded protocol |
| Browser/device support | Managed POS devices may differ from back-office browsers | Essential Owner/operations policy |
| Printing/hardware | Receipts, preparation tickets, drawers, scanners, printers | Separate integration architecture; browser library alone cannot decide reliability |
| Build/deployment/supply chain | Same-origin routing, SPA fallback, CSP, source maps, rollback, advisories | Essential before production |

## 5. C. Technology research inventory

### 5.1 Routing

**Current evidence.** `react-router` 8.5.1 is installed and used in declarative SPA mode. The official registry listed 8.5.3 as current stable on the research date. React Router supports declarative, data, and framework modes; AFTER FOUR currently uses the smallest declarative mode. [React Router documentation](https://reactrouter.com/home) · [official npm package](https://www.npmjs.com/package/react-router)

**Assessment.** The implementation already solves nested shell composition, redirects, protected-route presentation, and lazy screen chunks. Moving to data/framework mode would be a migration, not a free upgrade: loaders/actions, error handling, and data ownership would change. TanStack Router is a viable type-oriented alternative, but introducing a second router or migrating without a demonstrated gap would have high churn and little current value. Routing selection remains an Owner/architecture ratification question because the brief did not confirm it.

### 5.2 Local client state

React's `useState`, `useReducer`, and Context are first-party tools and already cover local selection, dialog, draft, filter, shell, and session-presentation state. [React state documentation](https://react.dev/learn/managing-state)

| Option | Strengths | Costs/risks | AFTER FOUR fit |
|---|---|---|---|
| React local state/reducer/context | No new dependency; ownership stays near feature; easy for backend-oriented team | Context can cause broad updates; ad hoc patterns can drift | Default for local UI and small cross-tree state |
| Zustand 5.1.0 | Minimal API, selectors, vanilla stores, no mandatory provider | Unopinionated; persistence can accidentally retain sensitive/stale state | Candidate only for demonstrated cross-feature client state; not a server cache |
| Redux Toolkit 2.16.0 | Explicit actions, reducers, DevTools, strong conventions; RTK Query included | More concepts and global ceremony; risks duplicating server truth | Candidate if complex cross-feature workflows, audit/debug needs, or RTK Query justify it |

Sources: [Redux Toolkit](https://redux-toolkit.js.org/) and [official package](https://www.npmjs.com/package/%40reduxjs/toolkit); [Zustand documentation](https://zustand.docs.pmnd.rs/getting-started/introduction) and [official package](https://www.npmjs.com/package/zustand).

No global state library is essential at the current scale. Server responses, permissions, and business lifecycle state must not be copied into an independent client store without a cache/invalidation contract.

### 5.3 Server state and API data management

| Option | Capabilities | Trade-offs | Suitability |
|---|---|---|---|
| Bespoke hooks (current) | Maximum control, no dependency | Repeats loading/error/race logic; no cache, dedupe, invalidation, focus refetch, retry policy, or devtools | Acceptable for a few endpoints; cost rises quickly |
| TanStack Query 5.108.0 | Transport-neutral cache, query keys, mutations, invalidation, cancellation, pagination, polling, stale/garbage timing | Requires query-key discipline and explicit mutation/concurrency rules; does not validate payloads or replace the API client | Strong candidate for frequent REST reads/mutations if adopted deliberately |
| RTK Query (Redux Toolkit) | Cache and endpoint model integrated with Redux; generated hooks | Pulls the application toward Redux and centralized API definitions | Viable if Redux Toolkit is independently justified; disproportionate only for cache |

Sources: [TanStack Query overview](https://tanstack.com/query/latest/docs/framework/react/overview), [official package](https://www.npmjs.com/package/%40tanstack/react-query), and [RTK Query overview](https://redux-toolkit.js.org/rtk-query/overview).

Whichever approach is chosen needs AFTER FOUR-specific defaults: GET retries only when safe; no blind retry for payments or unknown outcomes; mutation retry must preserve the same idempotency key for the same intent; `409`/`412` causes refetch-and-reconcile, not replay; `401` expires the session; query keys include Organization/Brand/Branch scope; and logout clears any user-scoped cache.

### 5.4 HTTP communication

The browser Fetch API is standardized and already sufficient for same-origin JSON, credentials, headers, streams, and abort signals. Axios 1.22.0 adds interceptors, default transforms, timeout/error conventions, progress, and adapters, but it would overlap the current wrapper and add migration work. [WHATWG Fetch Standard](https://fetch.spec.whatwg.org/) · [MDN Fetch API](https://developer.mozilla.org/en-US/docs/Web/API/Fetch_API) · [Axios documentation](https://axios-http.com/docs/intro) · [official Axios package](https://www.npmjs.com/package/axios)

**Neutral conclusion:** Axios is not necessary merely to centralize headers or errors; the existing wrapper already provides that seam. It becomes a defensible candidate only if its interceptors, progress, adapter behavior, or standardized timeouts materially reduce proven complexity. Fetch plus `AbortController` is the lower-footprint path.

The HTTP boundary eventually needs:

- an `AbortSignal` and explicit timeout/cancellation classification;
- guarded parsing by status and content type;
- full canonical error mapping (`code`, `message`, `request_id`, `retryable`, `details`, `field_errors`);
- `Retry-After`, ETag/version, and response-header access;
- runtime decoding for untrusted success/error payloads;
- request correlation in operator-facing errors;
- preservation of idempotency keys across safe retry/reconciliation;
- an explicit no-cache or cache policy for sensitive session/authorization responses.

### 5.5 Runtime schemas and API type generation

| Option | Current stable observed | Primary capability | Trade-offs |
|---|---:|---|---|
| Handwritten type guards | n/a | No dependency; exact control | Repetitive and easy to under-validate |
| Zod | 4.6.7 | TypeScript-first schemas, inference, transforms, broad ecosystem | Runtime/bundle cost; schema duplication unless generated |
| Valibot | 1.5.0 | Modular, tree-shakeable runtime schemas with inference | Smaller ecosystem and different composition model |
| Ajv | 8.20.0 | Compiles JSON Schema/OpenAPI-compatible schemas | More schema-centric; TypeScript inference requires additional tooling |
| `openapi-typescript` | 7.13.0 | Generates TypeScript types from OpenAPI 3.x | Types only; no runtime validation or full client by itself |
| Orval | 8.51.0 | Generates clients, types, query hooks, mocks, and optional validators from OpenAPI | Larger generated surface and configuration; generated-code ownership and upgrade diffs need policy |

Sources: [Zod](https://zod.dev/) and [official package](https://www.npmjs.com/package/zod); [Valibot](https://valibot.dev/) and [official package](https://www.npmjs.com/package/valibot); [Ajv](https://ajv.js.org/) and [official package](https://www.npmjs.com/package/ajv); [OpenAPI Specification](https://spec.openapis.org/oas/latest.html); [`openapi-typescript`](https://openapi-ts.dev/) and [official package](https://www.npmjs.com/package/openapi-typescript); [Orval](https://orval.dev/overview) and [official package](https://www.npmjs.com/package/orval).

The blocking fact is not library compatibility: AFTER FOUR has a canonical Markdown API contract but no inspected OpenAPI document. Generating a client before identifying the authoritative machine-readable contract would automate drift. The architecture decision is first whether Rails-owned OpenAPI becomes canonical/generated/verified, which endpoints are runtime-validated, and whether generated code is committed. A runtime schema library can still validate a few critical boundaries without OpenAPI, but it must not silently become a second business-rule source.

### 5.6 Forms and validation

Current forms largely use controlled inputs and local state. Native HTML plus small feature-specific reducers remains appropriate for simple forms. React Hook Form 7.92.0 is a mature candidate for larger forms, field arrays, touched/dirty state, and minimizing controlled-input rendering; it integrates with schema validators through `@hookform/resolvers`. [React Hook Form documentation](https://react-hook-form.com/get-started) · [official package](https://www.npmjs.com/package/react-hook-form)

Client validation improves feedback but cannot own business rules. The server's `field_errors` paths and codes need a deterministic mapping to fields and a form-level fallback. Concurrency conflicts, approval requirements, lifecycle errors, and permission errors are not ordinary field validation. Complex form adoption should prove keyboard order, focus-on-error, screen-reader labels, unsaved-change policy, double-submit prevention, and idempotency-key ownership.

### 5.7 Authentication and authorization presentation

The current same-origin session model aligns with the repository's implemented opaque server session: the browser sends the HttpOnly cookie, while JavaScript holds only CSRF evidence and a minimal session projection. The client must not adopt browser-stored bearer tokens or duplicate Rails policy decisions.

Future permission-aware UI needs a server-defined presentation contract such as effective capabilities and safe scopes, versioned with the authenticated session/authorization context. UI rules may:

- hide actions the server says are unavailable;
- disable actions when the operator needs context or step-up authentication;
- explain why an action cannot proceed when safe;
- handle `401`, non-disclosing `404`, `403`, and step-up outcomes distinctly.

They may not infer authority from role labels, selected Branch, route access, or cached records. React Router protected routes are navigation UX, not access control.

### 5.8 UI components, styling, and design system

The existing source-owned shadcn components, Radix primitives, Tailwind utilities, semantic CSS variables, and Lucide icons are coherent. Official guidance emphasizes that shadcn provides source code rather than a packaged black-box component library. [shadcn/ui documentation](https://ui.shadcn.com/docs) · [Radix Primitives](https://www.radix-ui.com/primitives/docs/overview/introduction) · [Tailwind CSS with Vite](https://tailwindcss.com/docs/installation/using-vite) · [Lucide React](https://lucide.dev/guide/packages/lucide-react)

Adding Material UI, Ant Design, Chakra, another icon family, CSS-in-JS, or a second token system would overlap the confirmed baseline and should require explicit approval. Feature components should compose `components/ui` primitives while retaining feature state/adapters under their owning feature. A component explorer such as Storybook could become useful for isolated states and accessibility, but it is optional until the component catalog and collaboration needs justify its configuration and maintenance.

### 5.9 Tables and data-intensive interfaces

| Option | Current stable observed | Strengths | Costs/fit |
|---|---:|---|---|
| Semantic/shadcn table | Existing | Minimal, fully styled in-house, accessible HTML | Manual sorting/filtering/selection/virtualization; best for simple tables |
| TanStack Table | 9.3.1 | Headless sorting, filtering, grouping, pagination, selection; works with design system | Team owns markup, accessibility details, and server-state integration | Strong candidate for medium/complex tables |
| AG Grid React | 36.3.0 | Full data-grid behavior, editing, virtualization, server-side models; Community and Enterprise tiers | Larger conceptual/UI footprint; some advanced features and support are commercial; can conflict visually with shadcn | Candidate only when spreadsheet/grid requirements are proven |

Sources: [TanStack Table](https://tanstack.com/table/latest/docs/introduction) and [official package](https://www.npmjs.com/package/%40tanstack/react-table); [AG Grid React](https://www.ag-grid.com/react-data-grid/) and [official package](https://www.npmjs.com/package/ag-grid-react).

Server pagination, sorting, filtering, authorization, and export remain API responsibilities for large datasets. Virtualization should be driven by measured row/column counts and device performance. It can improve rendering but complicates focus, screen readers, variable heights, and printing.

### 5.10 Money, date, time, and timezone handling

The API already represents monetary minor units as strings. Production code should preserve integer semantics across the transport boundary and format only at presentation time with `Intl.NumberFormat`; it should not use binary floating-point for totals. `Intl.NumberFormat` is standardized by ECMA-402 and accepts locale/currency options. [ECMA-402](https://tc39.es/ecma402/) · [MDN `Intl.NumberFormat`](https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Intl/NumberFormat)

For date/time, separate concepts must remain explicit: UTC instant, Branch-local wall time, calendar date, Operating Day, and duration are not interchangeable. Native `Intl` may be sufficient for formatting. date-fns 4.4.0 adds modular manipulation and timezone-aware APIs, while Temporal offers clearer types but still requires a browser-support/polyfill decision. [date-fns documentation](https://date-fns.org/) and [official package](https://www.npmjs.com/package/date-fns); [Temporal proposal documentation](https://tc39.es/proposal-temporal/docs/).

A date library is useful only after the application defines canonical parse/serialize rules and how IANA `timezone_name` values affect inputs. Library adoption cannot resolve operating-day or effective-period business policy.

### 5.11 Internationalization

The document language is Vietnamese and many strings are hardcoded in Vietnamese, with some English operational terms. Native `Intl` handles number/date/list/plural formatting but not translation-resource management. i18next 27.2.10 plus react-i18next 18.0.3 provides keys, namespaces, interpolation, pluralization, lazy resources, and React bindings; official metadata requires React 18+ for the current React binding. [i18next](https://www.i18next.com/overview/getting-started) · [react-i18next](https://react.i18next.com/) · [official i18next package](https://www.npmjs.com/package/i18next) · [official react-i18next package](https://www.npmjs.com/package/react-i18next)

If Vietnamese-only operation is confirmed, a full i18n runtime may be unnecessary now; a centralized copy convention and `Intl` formatting may suffice. If English or another language is planned, delaying extraction increases migration cost. Language set, fallback language, translation ownership, backend message/code localization, and whether operator-entered content is translated are Owner decisions.

### 5.12 Notifications and feedback

Inline field errors, persistent page alerts, loading/skeleton states, confirmation dialogs, and non-blocking transient acknowledgements are different patterns. A toast must never be the only place for a payment-unknown, authorization, destructive-action, or recoverable concurrency result.

Sonner 2.0.8 is a focused React toast candidate and is also represented in the shadcn ecosystem. It adds a global toaster and imperative API but still requires accessibility, deduplication, duration, sensitive-content, and error-severity policy. [Sonner documentation](https://sonner.emilkowal.ski/) · [official package](https://www.npmjs.com/package/sonner)

### 5.13 Render errors, API errors, logging, and observability

React error boundaries catch render-tree failures and provide a fallback; they do not catch event-handler, async callback, server-rendering, or all external errors. Route/screen boundaries should preserve navigation and offer safe recovery without exposing internals. [React error-boundary documentation](https://react.dev/reference/react/Component#catching-rendering-errors-with-an-error-boundary)

Client logging must correlate the server `request_id`, route template, release/build identifier, safe User/session/Branch identifiers, and error code while excluding credentials, cookies, CSRF tokens, payment/bank data, payroll, customer phone numbers, and arbitrary API payloads.

Sentry React 11.20.0 is a mature hosted/self-hostable SDK candidate for errors, traces, replay, and source-map integration, but vendor, residency, sampling, retention, cost, privacy, source-map custody, and redaction are operational decisions. OpenTelemetry JavaScript offers vendor-neutral telemetry primitives, but browser instrumentation and backend export architecture add operational complexity. [Sentry React](https://docs.sentry.io/platforms/javascript/guides/react/) and [official package](https://www.npmjs.com/package/%40sentry/react); [OpenTelemetry JavaScript browser guidance](https://opentelemetry.io/docs/languages/js/getting-started/browser/).

No external observability dependency should be selected until the Owner approves data handling and the backend/edge correlation strategy.

### 5.14 Testing

| Layer | Current state | Candidate tools and current stable observed | Intended evidence |
|---|---|---|---|
| Pure unit | Limited pure pagination checks run under Playwright; no dedicated unit runner | Vitest 5.1.2 | Money/date adapters, reducers, pagination, mappings, policies that are truly client-owned |
| Component | Absent | React Testing Library 16.3.3 with Vitest | User-visible forms, dialogs, tables, error/focus states without implementation-detail assertions |
| API integration in JS | Absent | Mock Service Worker 3.0.8 | API adapter/schema/query behavior for success, error, delay, cancellation, malformed payload, race |
| Browser E2E | Present | Playwright 1.65.0 installed | Real Rails/session/authorization/critical workflows |
| Accessibility automation | Absent | `@axe-core/playwright` 4.14.1 | Detect a subset of WCAG violations in meaningful states |
| Manual accessibility | Unrecorded for current scope | Keyboard, zoom, contrast, screen reader, touch device | Issues automation cannot decide |

Sources: [Vitest](https://vitest.dev/guide/) and [official package](https://www.npmjs.com/package/vitest); [React Testing Library](https://testing-library.com/docs/react-testing-library/intro/) and [official package](https://www.npmjs.com/package/%40testing-library/react); [Mock Service Worker](https://mswjs.io/docs/) and [official package](https://www.npmjs.com/package/msw); [Playwright](https://playwright.dev/docs/intro); [Deque axe Playwright package](https://www.npmjs.com/package/%40axe-core/playwright).

Vitest is aligned with Vite's transformation/configuration model. Testing Library encourages behavioral tests. MSW intercepts at the network boundary so production adapters remain unaware of mocks. None replaces real Rails request tests or the existing real-API E2E tests. An adoption decision must define which fixtures are generated from the API contract and prevent mocks from becoming a second backend.

### 5.15 Code quality and formatting

Oxlint 1.93.0 is installed; official package metadata listed 1.96.0 as current stable. The configured rules cover React hooks and fast-refresh export behavior, but linting is not formatting and the inspected config is intentionally small. [Oxlint documentation](https://oxc.rs/docs/guide/usage/linter) · [official package](https://www.npmjs.com/package/oxlint)

Prettier 3.10.1 is a mature formatter candidate with TypeScript/JSX/CSS/JSON/Markdown support. ESLint 10.16.0 provides the broadest plugin/rule ecosystem but would overlap Oxlint and add parser/plugin configuration. [Prettier documentation](https://prettier.io/docs/) and [official package](https://www.npmjs.com/package/prettier); [ESLint documentation](https://eslint.org/docs/latest/) and [official package](https://www.npmjs.com/package/eslint).

The project needs a formatting policy more than it needs two linters. Any missing semantic rule should be identified before adding ESLint alongside Oxlint. CI, editor, and pre-commit behavior should share one command and version.

### 5.16 Accessibility

WCAG 2.2 is the appropriate normative baseline, but conformance level, applicable legal obligations, and device/assistive-technology matrix require Owner/legal/operational decisions. [W3C WCAG 2.2](https://www.w3.org/TR/WCAG22/)

Current primitives provide useful keyboard/focus foundations, but component-library accessibility is not application accessibility. Critical POS checks include touch-target size, keyboard-only order entry, visible focus, dialog return focus, live-region noise, color-independent status, zoom/reflow, reduced motion, table semantics, error association, and operation under high-frequency updates. Automated axe findings are partial; official axe documentation states that manual review remains necessary.

### 5.17 Performance

Current lazy route chunks are a sound baseline. The next step is a measurable budget, not speculative memoization. Candidate metrics include initial JS/CSS, per-route chunks, LCP, INP, CLS, request waterfall, API latency, and list-rendering time on the actual managed POS device/network.

`web-vitals` 6.2.3 can collect field metrics, but collection requires a privacy-reviewed destination and sampling policy. [web-vitals package](https://www.npmjs.com/package/web-vitals) · [Core Web Vitals](https://web.dev/articles/vitals)

Virtualization, image optimization, prefetching, workers, or memoization should follow profiles. A bundle visualizer can assist during review, but a hard budget in CI is more durable than occasional screenshots. Accessibility and operability must be tested when virtualizing large tables or rapidly updating queues.

### 5.18 Real-time update transport

| Approach | Strengths | Risks/operations | Likely fit |
|---|---|---|---|
| Refetch/polling | Works over existing REST and auth; simple recovery; easy to bound | Repeated load and freshness interval | First candidate for preparation/delivery/status screens when seconds-level freshness is acceptable |
| Server-Sent Events | One-way server→browser stream, event IDs/reconnect, ordinary HTTP | Connection/proxy limits, resume semantics, authorization, tab lifecycle | Candidate for one-way operational feeds |
| WebSocket | Full duplex, low latency | Stateful infrastructure, reconnect/order/backpressure/auth complexity | Only if verified bidirectional latency needs exceed REST commands plus one-way updates |

Sources: [MDN Server-Sent Events](https://developer.mozilla.org/en-US/docs/Web/API/Server-sent_events), [HTML EventSource specification](https://html.spec.whatwg.org/multipage/server-sent-events.html), and [WebSockets Standard](https://websockets.spec.whatwg.org/).

Real-time notification never replaces the canonical REST read or command. Every event needs Organization/Branch scope, monotonic/version identity, reconnect/resync behavior, duplicate tolerance, and permission change handling. Payment commands still require idempotency and unknown-outcome reconciliation.

### 5.19 Offline and PWA

Service workers can cache assets and intercept requests, but generic offline mutation queues are dangerous for Orders, Payments, Preparation dispatch, prices, and other concurrent workflows. [Service Workers specification](https://www.w3.org/TR/service-workers/)

Offline operation is not a library checkbox. It needs an Owner-approved command allowlist, device identity/trust, local data encryption and retention, idempotency lifetime, clock assumptions, conflict/reconciliation UX, audit attribution, logout/offboarding behavior, schema migration, and guarantees for unknown payment outcomes. Until those are designed, a service worker may at most be considered for bounded static-asset resilience; background replay of business commands is unnecessary and high risk.

### 5.20 Browser, device, printing, and hardware policy

Vite produces modern browser assets, but the repository declares no exact support policy. The Owner/operations team must decide whether POS is a managed Chromium appliance, which tablet/desktop OS and versions are supported, whether back-office browsers include Firefox/Safari, and what touch/keyboard/scanner/printer devices form the acceptance matrix. That decision controls transpilation, polyfills, test projects, upgrade cadence, and support cost.

`window.print()` only opens the browser print workflow; it is not reliable silent receipt/ticket control. WebUSB/WebSerial and vendor SDKs have browser, permission, driver, and security constraints. The canonical model already treats Print Job as separate from payment/preparation. Hardware architecture should therefore decide among server-side/network printing, a managed local bridge/agent, OS kiosk integration, or a reviewed browser/device API. Printer failure must remain separately retryable and never rewrite payment truth.

Sources: [MDN `window.print`](https://developer.mozilla.org/en-US/docs/Web/API/Window/print), [WebUSB API specification](https://wicg.github.io/webusb/), and the repository's [API Error Catalog](../architecture/after_four_api_error_catalog.md#10-printing-reservation-and-feedback).

### 5.21 Build, deployment, and supply chain

Vite's official guide describes a static production build, while AFTER FOUR's accepted/proposed repository architecture requires a same-origin browser and `/api/v1` topology. [Vite guide](https://vite.dev/guide/) · [authentication/session topology](../architecture/adr/0006-authentication-session-topology.md)

Production design still needs:

- SPA history fallback without intercepting `/api`, health, or static-asset paths;
- immutable hashed-asset caching and non-stale `index.html` rollout/rollback;
- CSP and other security headers compatible with the chosen fonts, telemetry, and source maps;
- build/release identity surfaced to telemetry and support;
- secrets excluded from `VITE_*` client variables and bundles;
- private source-map upload/access policy;
- dependency advisory/update cadence and lockfile review;
- bundle budgets and optional generated-client drift checks;
- a compatibility plan for frontend/backend deployments around `/api/v1` additive and breaking changes.

The installed Vite 8.3.8 was one patch line behind the 8.4.1 stable registry observation on the research date. That is not an upgrade recommendation; it demonstrates why adoption and maintenance decisions must separate installed, allowed-range, and latest versions.

## 6. D. Comparative conclusions

### 6.1 Minimum-dependency path versus structured ecosystem path

| Capability | Minimum-dependency path | Structured candidate path | Trigger for structured path |
|---|---|---|---|
| Server state | Harden feature hooks around existing `fetch` | TanStack Query | Repeated cache/invalidation/polling/pagination/race needs |
| Client state | React state/reducer/context | Zustand or Redux Toolkit | Cross-feature state with demonstrated coordination/debug cost |
| HTTP | Existing Fetch wrapper | Axios | Proven interceptor/progress/adapter/timeout value beyond wrapper |
| Forms | Native controls + local reducer | React Hook Form + chosen schema library | Field arrays, complex dirty/error/focus behavior, repeated forms |
| Runtime contract | Handwritten guards at critical endpoints | Zod/Valibot/Ajv; possibly generated | Number/complexity of untrusted DTOs makes manual guards error-prone |
| API types | Handwritten adapters | `openapi-typescript` or Orval | Rails-owned machine-readable contract exists and drift checks are agreed |
| Tables | Semantic table + server pagination | TanStack Table | Repeated sort/filter/selection/grouping requirements |
| Grid | Headless table | AG Grid | Spreadsheet-like editing/pivot/export/very large grid requirements justify footprint/licensing |
| Feedback | Inline/alert/live regions | Sonner for transient success/info | Repeated transient feedback with approved accessibility policy |
| Observability | Safe console/dev diagnostics | Sentry or OpenTelemetry pipeline | Production support/privacy/retention/vendor decisions completed |

The minimum path reduces dependencies but can create internal framework code if taken too far. The structured path reduces repeated mechanics but creates APIs, upgrade work, bundle weight, training, and operational policy. The correct adoption point is when a demonstrated repeated capability is cheaper and safer through the library.

### 6.2 Technologies not justified by current evidence

- A second router, component library, CSS system, icon library, or test browser framework.
- GraphQL/tRPC as a replacement for the accepted REST/JSON `/api/v1` contract.
- Redux plus Zustand together, or a client store that duplicates the server-state cache.
- Axios solely to replace the word `fetch`.
- AG Grid Enterprise before advanced licensed features and cost are required.
- WebSockets before a latency/duplex requirement is measured.
- A generic offline mutation queue or background payment retry.
- Client-side authorization engines that reproduce Rails policy.

## 7. E. AFTER FOUR contextual architecture assessment

### 7.1 Layer and feature responsibilities

ADR-0011 applies project-wide without requiring speculative empty layers. A practical frontend interpretation is:

- **Presentation:** pages, feature components, accessible controls, formatting, and route composition.
- **Application:** feature hooks/use cases that coordinate user intent, request lifecycle, query invalidation, and presentation outcomes.
- **Domain:** only genuinely client-owned domain concepts or pure view calculations; authoritative business invariants remain in Rails Domain/Application layers.
- **Infrastructure:** HTTP adapters, runtime decoders, generated transport types, telemetry adapters, browser storage, and device bridges.

Feature folders should align with owning Bounded Contexts where useful—Identity, Catalog, Sales, Payments, Preparation, Workforce—while cross-feature UI composition consumes explicit application/transport contracts rather than importing another feature's internal store.

### 7.2 POS-specific state partition

| State example | Correct owner |
|---|---|
| Open dialog, search text, selected row, draft input before submit | Local component/feature state |
| Current authenticated session projection | Auth application context backed by server session |
| Catalog/menu/order/preparation records | Server-state cache/read model; Rails authoritative |
| Price, total, permission, lifecycle transition, payment result | Rails only; frontend presents returned truth |
| Mutation pending and idempotency key for one operator intent | Application request coordinator |
| Unknown payment result | Durable server attempt/reconciliation state, never a local boolean |
| Branch selection | UI context constrained and revalidated by authoritative server scope |

### 7.3 High-risk workflows

- Payments require exact idempotency, disabled double-submit, unknown-outcome presentation, reconciliation, and no automatic new charge.
- Preparation dispatch failure must preserve successful payment and present retry/recovery separately.
- Catalog mutations require `If-Match`, refetch/reconcile, and safe field/concurrency error mapping.
- Session expiry must clear sensitive caches/drafts according to policy, return to sign-in safely, and preserve only explicitly permitted recovery context.
- Workforce/payroll/customer data require stricter redaction, navigation caching, screen privacy, and telemetry policy than ordinary catalog data.
- Reporting/export may require streaming/download behavior, file naming, authorization, and audit rather than loading all data into a grid.

## 8. F. Dependency assessment

### 8.1 Existing overlap

- `radix-ui`, `cmdk`, and `vaul` support shadcn-derived primitives; they should be treated as one UI foundation, not invitations to duplicate controls.
- React Context and a future server-state tool solve different problems. Neither makes a general global store mandatory.
- Fetch and Axios overlap heavily; only one application HTTP abstraction should own credentials, CSRF, errors, and cancellation.
- TanStack Table and AG Grid overlap at data-table capability but have different headless versus integrated-grid ownership.
- Oxlint and ESLint overlap; formatting is a separate concern best solved by one formatter.
- Runtime schema libraries overlap; adopting Zod, Valibot, and Ajv together without distinct generated-schema needs would create drift.

### 8.2 Maintenance, license, security, and footprint register

This is an adoption-screening register, not a dependency approval. Maintenance observations use official registry release recency and first-party changelogs/repositories as of 2026-12-03. "Low/moderate/high graph" is a comparative signal from direct dependency metadata and expected peers/plugins, not a measured installed size. Exact transitive package count, unpacked/bundled bytes, install scripts, provenance, license closure, and advisories require an approved candidate lockfile diff.

| Candidate family | Maintenance/ecosystem evidence | License | Footprint signal | Security/adoption observation |
|---|---|---|---|---|
| TanStack Query 5.108.0 | Active v5 releases and first-party changelog; React 18/19 peer range | MIT | Low: React adapter plus Query core; Devtools optional | Use the exact scoped package `@tanstack/react-query`; bare-name lookalikes and legacy `react-query` create supply-chain/migration risk. Lockfile advisory status unverified. |
| Redux Toolkit 2.16.0 / Zustand 5.1.0 | Both actively released; Redux has long-lived governance/conventions, Zustand has a mature focused store ecosystem | MIT | Redux moderate (six direct dependencies in registry metadata); Zustand low/zero runtime dependencies | Persist middleware can retain sensitive/stale state. Advisory status for the proposed resolved graph is unverified. |
| Axios 1.22.0 | Active high-cadence v1 line and maintained first-party documentation | MIT | Low-to-moderate: three direct dependencies, overlapping Fetch capability | Historical package advisories mean exact-version/adapter review matters; current candidate graph was not installed or audited. |
| React Hook Form 7.92.0 | Mature v7 with frequent releases; v8 remained prerelease in observed metadata | MIT | Low: zero runtime dependencies; resolver/schema packages add peers | GitHub Advisory Database search found `GHSA-w8j3-qvc3-h56f` for 7.73.0, but it was withdrawn as a false positive. That does not prove 7.92.0 or its future graph advisory-free. |
| Zod 4.6.7 / Valibot 1.5.0 / Ajv 8.20.0 | Maintained stable majors; Zod has broad TS ecosystem, Valibot is newer/modular, Ajv has long-lived JSON Schema usage | MIT | Zod/Valibot low and dependency-light; Ajv small multi-package runtime graph | An official GitHub/npm discussion records that malicious Zod repository changes were blocked before npm publication in 2026. This is supply-chain evidence, not an advisory against the listed release. Exact versions remain unverified against a lockfile audit. |
| `openapi-typescript` 7.13.0 / Orval 8.51.0 | Active code-generation projects; Orval had very frequent releases | MIT | `openapi-typescript` focused; Orval high CLI graph (26 direct dependencies in observed metadata) and potentially large generated output | Prefer dev-only execution, pinned generation, reviewed diffs, and provenance controls. Generated output does not inherit security merely from the schema. Advisory status unverified. |
| TanStack Table 9.3.1 | Active first-party changelog; v9 is a recent major with a migration guide | MIT | Low: React adapter plus table core | Recent major increases migration/change risk; virtualization is separate. Exact graph advisory status unverified. |
| AG Grid React 36.3.0 | Actively maintained commercial/open-source product with documented Community/Enterprise split and an LTS tag | Community MIT; Enterprise commercial | Moderate runtime/product footprint: React adapter plus Community core; Enterprise adds modules and license operations | License entitlement, CSP, bundle/module registration, export behavior, and advisory status require product-specific review. |
| Vitest 5.1.2 / React Testing Library 16.3.3 | Active first-party projects aligned with Vite/modern React | MIT | Vitest high dev graph (13 direct dependencies observed); RTL low plus DOM/React peers | Dev-only reduces browser runtime footprint but not CI supply-chain exposure. Verify Vite 8/Node 24 peers and audit the approved dev lockfile. |
| MSW 3.0.8 | Active project; recent v3 major | MIT | Moderate dev graph (12 direct dependencies observed); browser worker artifact when used outside Node tests | Worker/update provenance and mock drift need controls. A test dependency can still run install/build code; audit status unverified. |
| `@axe-core/playwright` 4.14.1 | Active Deque-maintained binding tracking axe-core 4.14 | MPL-2.0 | Low incremental graph: axe-core dependency plus existing Playwright | Automated coverage is partial; review MPL obligations and exact resolved advisory status. |
| i18next 27.2.10 / react-i18next 18.0.3 | Active releases and migration guides; current binding supports React 18+ and TypeScript 7 | MIT | Low-to-moderate core/binding graph; loaders/detectors/TMS adapters add packages and external services | Translation content is untrusted text; interpolation/HTML policy and any remote translation service require security/privacy review. Exact graph status unverified. |
| Sonner 2.0.8 | Stable focused v2 package, maintained within the shadcn-adjacent ecosystem | MIT | Low/zero runtime dependencies | Toast content can leak sensitive detail or create inaccessible timing; exact advisory status unverified. |
| Sentry React 11.20.0 / OpenTelemetry JS | Active first-party SDK ecosystems with rapid releases and documented React/browser integration | Sentry SDK MIT; OpenTelemetry Apache-2.0 | Moderate-to-high modular graph; source-map uploader/exporter/instrumentation add build and operational dependencies | Highest risk is data egress and accidental capture, not only CVEs. Vendor endpoint, redaction, consent, residency, retention, sampling, install scripts, and exact advisory graph require formal review. |

The advisory lookup used the official GitHub Advisory Database by exact package names plus first-party security/release material. Search results cannot establish absence: aliases, transitive packages, newly published advisories, withdrawn records, and the not-yet-resolved candidate graph limit the result. Because installing candidates is prohibited in this task, `npm audit` could not evaluate a candidate lockfile. At an authorized adoption gate, use the exact proposed version and integrity-resolved lockfile, inspect install scripts and licenses, run the repository's approved advisory scanner, and record unresolved findings before installation. [GitHub Advisory Database](https://github.com/advisories) · [npm audit documentation](https://docs.npmjs.com/cli/v11/commands/npm-audit) · [withdrawn React Hook Form advisory](https://github.com/advisories/GHSA-w8j3-qvc3-h56f) · [npm/Zod blocked-publication discussion](https://github.com/orgs/community/discussions/208477)

### 8.3 Compatibility and migration risk

No fundamental incompatibility was identified between the researched current candidates and the confirmed modern React 19/TypeScript 7/Vite 8 baseline, but no candidate was installed or executed. Exact peer ranges, Node engines, ESM behavior, tree shaking, license, security advisories, and lockfile footprint must be rechecked at adoption time.

The highest migration risks are behavioral:

- router mode or router-product migration changes loading/error/data ownership;
- introducing a server-state cache changes freshness and mutation behavior;
- generated API clients can produce wide diffs and hide bespoke CSRF/idempotency rules unless configured around the existing boundary;
- form/schema adoption can duplicate Rails validation and alter error focus;
- date libraries cannot safely migrate ambiguous existing wall-time assumptions automatically;
- grid adoption can replace semantic markup and introduce licensing/accessibility constraints;
- observability can leak sensitive data if added before redaction and data-governance decisions.

### 8.4 Capability priority

| Priority | Capabilities | Dependency implication |
|---|---|---|
| Essential now/next | Complete error model, request IDs, cancellation/races, runtime boundary validation strategy, layered tests, browser/device policy, money/time policy | May be partly internal; select libraries only after seams are defined |
| Useful soon | Server-state cache, complex forms, headless tables, transient notifications, automated axe | Adopt when authorized feature pressure proves need |
| Optional/later | i18n runtime, field telemetry, advanced grid, SSE/WebSocket, component explorer | Owner/product/operations requirements first |
| Unnecessary/high-risk now | Generic offline commands, background payment replay, second UI system, client authorization engine | Do not infer from modern-frontend convention |

## 9. G. Architecture decisions that remain open

1. Ratify, replace, or explicitly classify the already installed React Router and Playwright choices.
2. Choose the server-state pattern and default freshness/retry/invalidation/cancellation rules.
3. Decide whether the canonical API contract will gain a Rails-owned OpenAPI artifact, how it is verified, and whether generated code is committed.
4. Choose one runtime-validation approach and identify which endpoints are critical enough to decode.
5. Define the permission/capability projection for presentation without exposing or duplicating policy internals.
6. Define money, instant, wall-time, calendar-date, Branch-timezone, and Operating-Day frontend types.
7. Define form architecture and server `field_errors` mapping before complex CRUD workflows proliferate.
8. Define the browser/OS/device matrix and managed POS upgrade policy.
9. Define production observability, privacy/redaction, data residency, retention, source maps, and cost.
10. Define real-time freshness requirements and resynchronization semantics before selecting polling, SSE, or WebSocket.
11. Decide whether any offline capability is in scope and authorize a bounded protocol before introducing service-worker command replay.
12. Select the hardware/printing topology separately from UI technology.
13. Define performance/bundle budgets and the target device/network used to enforce them.
14. Decide the supported language set and translation ownership.
15. Define formatter and dependency-maintenance/advisory policy.

## 10. H. Gaps and risks

| Risk | Evidence | Consequence | Research disposition |
|---|---|---|---|
| Static types mistaken for runtime proof | Generic cast after JSON parsing | Contract drift becomes late UI failure | Runtime validation/type-generation decision required |
| Duplicate/stale remote work | Bespoke effects without abort/cache | Races, excess calls, stale Branch data | Define cancellation and server-state policy |
| Incomplete error contract | Request ID/field errors omitted | Poor operator recovery and support correlation | Extend boundary in a future authorized slice |
| UI authorization inference | Minimal session projection | Hidden controls may drift from server capability | Define safe capability presentation contract |
| Payment retry misuse | Generic retry libraries can replay | Duplicate/unknown financial operation | Per-operation retry and idempotency policy mandatory |
| Date/money ambiguity | Raw `Date`; demo number arithmetic | Incorrect effective periods or totals | Introduce explicit value semantics before feature growth |
| Test pyramid inversion | E2E only | Slow, coarse feedback and missed component/race cases | Add authorized unit/component/integration layers |
| Accessibility false confidence | Good primitives but one Chromium project, no axe/manual matrix | Operational exclusion and regressions | Adopt WCAG-based acceptance evidence |
| Demo logic leakage | Demo modules under normal feature source | Prototype behavior can be mistaken for production | Separate dev fixtures/stories in future authorized work |
| No browser/device policy | No explicit target matrix | Unbounded support or untested POS environment | Owner/operations decision |
| No production frontend telemetry | `console.error` only | Failures difficult to diagnose | Privacy-reviewed observability decision |
| Hardware assumptions | Browser UI separated from print reliability only in domain docs | Payment/printing coupling or unreliable kiosk behavior | Dedicated print/device architecture |
| Supply-chain drift | Ranges resolve newer patches; no frontend advisory job observed | Unexpected behavior/advisory lag | Define update, audit, and review cadence |

## 11. I. Open questions for the Owner

1. Are POS devices centrally managed, and what exact browser/OS/tablet/desktop matrix must be supported?
2. Is Vietnamese the only required UI language for the foreseeable product, or must English/another language be planned now?
3. What freshness is required for Orders, Preparation, and upstairs delivery: seconds, near-real-time, or manual refresh?
4. Is any operation expected to work without network access? If so, which exact read and command capabilities—not “the POS” generally?
5. Which printers, cash drawers, scanners, and device models are in scope, and is silent printing required?
6. May a third-party observability provider receive pseudonymous operational telemetry, and under what residency/retention/redaction rules?
7. Should React Router and Playwright be formally accepted as project choices, or treated as provisional implementation dependencies?
8. Does the Owner want a machine-readable OpenAPI contract to become a maintained API artifact, and who owns its drift checks?
9. Are advanced grid features such as inline bulk editing, grouping, pivoting, Excel export, or licensed support actually required?
10. What failure behavior should preserve an operator's unsent draft after session expiry, permission change, or deployment?
11. Which accessibility conformance level and manual assistive-technology/device checks form release acceptance?
12. What performance limits are acceptable on the real POS device at peak load?

## 12. J. Neutral conclusion

The confirmed React/TypeScript/Vite/Tailwind/shadcn-Radix/Lucide/npm baseline is technically capable of supporting AFTER FOUR. The repository already demonstrates routing, session integration, feature-local organization, real API consumption, accessible primitives, lazy page chunks, and end-to-end browser tests.

The evidence does not support adopting a broad “standard React stack” all at once. The most defensible near-term decisions concern seams and policies: distinguish local from server state; validate untrusted API data; preserve Rails authority; carry canonical errors and correlation IDs; define cancellation, concurrency, retry, money, and time semantics; establish layered testing; and set browser/device/accessibility/performance expectations. Libraries such as TanStack Query, React Hook Form, a single schema validator, TanStack Table, Vitest/Testing Library/MSW, and axe are credible candidates when their capabilities are authorized and demonstrated. Axios, Redux/Zustand, AG Grid, i18next, Sonner, Sentry/OpenTelemetry, real-time transports, and service-worker/offline tooling remain conditional rather than default.

No researched option is approved by this report. A future adoption proposal should name the demonstrated requirement, compare the minimum internal solution with one mature dependency, recheck exact current compatibility/license/security/maintenance, define operational ownership and migration cost, and obtain the required Owner approval before changing the frontend dependency graph.

## 13. Primary-source version register

Versions below were observed from official npm package metadata on 2026-12-03 and are deliberately not proposed constraints.

Official registry/repository metadata showed active releases for the candidates examined. Release recency is a maintenance signal, not a security guarantee; the adoption-screening limitations in §8.2 still apply.

| Package | Stable observed | Package source |
|---|---:|---|
| React | 19.3.1 | [npm](https://www.npmjs.com/package/react) |
| React DOM | 19.3.1 | [npm](https://www.npmjs.com/package/react-dom) |
| TypeScript | 7.0.2 | [npm](https://www.npmjs.com/package/typescript) |
| Vite | 8.4.1 | [npm](https://www.npmjs.com/package/vite) |
| Vite React plugin | 6.3.0 | [npm](https://www.npmjs.com/package/%40vitejs/plugin-react) |
| Tailwind CSS | 4.3.5 | [npm](https://www.npmjs.com/package/tailwindcss) |
| Tailwind Vite plugin | 4.3.5 | [npm](https://www.npmjs.com/package/%40tailwindcss/vite) |
| shadcn CLI | 4.23.0 | [npm](https://www.npmjs.com/package/shadcn) |
| Radix umbrella package | 1.8.1 | [npm](https://www.npmjs.com/package/radix-ui) |
| Lucide React | 1.72.0 | [npm](https://www.npmjs.com/package/lucide-react) |
| React Router | 8.5.3 | [npm](https://www.npmjs.com/package/react-router) |
| TanStack Query | 5.108.0 | [npm](https://www.npmjs.com/package/%40tanstack/react-query) |
| Redux Toolkit | 2.16.0 | [npm](https://www.npmjs.com/package/%40reduxjs/toolkit) |
| Zustand | 5.1.0 | [npm](https://www.npmjs.com/package/zustand) |
| Axios | 1.22.0 | [npm](https://www.npmjs.com/package/axios) |
| React Hook Form | 7.92.0 | [npm](https://www.npmjs.com/package/react-hook-form) |
| Zod | 4.6.7 | [npm](https://www.npmjs.com/package/zod) |
| Valibot | 1.5.0 | [npm](https://www.npmjs.com/package/valibot) |
| Ajv | 8.20.0 | [npm](https://www.npmjs.com/package/ajv) |
| `openapi-typescript` | 7.13.0 | [npm](https://www.npmjs.com/package/openapi-typescript) |
| Orval | 8.51.0 | [npm](https://www.npmjs.com/package/orval) |
| TanStack Table | 9.3.1 | [npm](https://www.npmjs.com/package/%40tanstack/react-table) |
| AG Grid React | 36.3.0 | [npm](https://www.npmjs.com/package/ag-grid-react) |
| date-fns | 4.4.0 | [npm](https://www.npmjs.com/package/date-fns) |
| i18next | 27.2.10 | [npm](https://www.npmjs.com/package/i18next) |
| react-i18next | 18.0.3 | [npm](https://www.npmjs.com/package/react-i18next) |
| Sonner | 2.0.8 | [npm](https://www.npmjs.com/package/sonner) |
| Sentry React | 11.20.0 | [npm](https://www.npmjs.com/package/%40sentry/react) |
| Vitest | 5.1.2 | [npm](https://www.npmjs.com/package/vitest) |
| React Testing Library | 16.3.3 | [npm](https://www.npmjs.com/package/%40testing-library/react) |
| Mock Service Worker | 3.0.8 | [npm](https://www.npmjs.com/package/msw) |
| Playwright Test | 1.65.0 | [npm](https://www.npmjs.com/package/%40playwright/test) |
| axe Playwright | 4.14.1 | [npm](https://www.npmjs.com/package/%40axe-core/playwright) |
| Oxlint | 1.96.0 | [npm](https://www.npmjs.com/package/oxlint) |
| ESLint | 10.16.0 | [npm](https://www.npmjs.com/package/eslint) |
| Prettier | 3.10.1 | [npm](https://www.npmjs.com/package/prettier) |
| web-vitals | 6.2.3 | [npm](https://www.npmjs.com/package/web-vitals) |
