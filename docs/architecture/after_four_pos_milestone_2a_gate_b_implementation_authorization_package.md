# AFTER FOUR — POS Milestone 2A Gate B Bounded Implementation Authorization Package

**Document status:** ACTIVE

**Prepared:** 2026-11-27

**Repository branch:** `development`

**Repository HEAD:** `7efb60b028de02126e8fc01762203f385005019e`

**Owner risk-acceptance revision:** `POS-2A-B1-OWNER-RISK-ACCEPTANCE-2026-11-27-R2`

**Historical preparation baseline:** `POS-2A-B1-EXTERNAL-REVIEW-2026-11-27-R1`

**Gate A authority:** [`POS-2A-GATE-A-OWNER-DECISION-001`](after_four_pos_milestone_2a_gate_a_owner_decision.md)

**Package verdict:** `OWNER_DECISION_RECORDED — B1_AUTHORIZED_WITH_CONDITIONS`

**Package preparation:** `COMPLETE`

**Owner decision:** `APPROVE_B1_WITH_CONDITIONS` — Thanh Dat — 2026-11-27 — `Asia/Ho_Chi_Minh (UTC+7)`

**Gate status:** `GATE_A_APPROVED — GATE_B_B1_AUTHORIZED_WITH_CONDITIONS`

**Acceptance status:** `OWNER_CONTROL_ACCEPTANCE_GRANTED_WITH_RECORDED_EXCEPTIONS — OPERATIONAL_ACCEPTANCE_NOT_GRANTED`

**Implementation status:** `B1_IMPLEMENTATION_COMPLETED_WITHIN_EXACT_37_ENTRY_ATTRIBUTION — RUNTIME_INACTIVE`

**Authority boundary:** The signed [Owner Risk Acceptance Ballot](after_four_pos_milestone_2a_gate_b_owner_risk_acceptance_ballot.md) authorizes only the exact `POS-2A-B1` controlled manifest under its recorded conditions. This package defines that scope but grants no Commercial work, production activation, deployment, production use, Control Acceptance, Operational Acceptance, B2, or later-slice authority.

**Post-implementation reconciliation — 2026-11-28:** The exact B1-attributable implementation was completed in commit `8c217654c99688ad79f6e077e4c410ca0c601b14`. Internal review reported B1-CA-01 through B1-CA-17 passing. The Owner subsequently supplied `APPROVE_WITH_RECORDED_EXCEPTIONS` for that exact technical-evidence scope. The accepted evidence inventory is identified by gap-closure `SHA256SUMS` SHA-256 `46a8d925de7bb704ab709b83a0cd2164cc4fd95c45a3db6b16e15e9098836b90`. The recorded exceptions are that no external independent review occurred and static reachability evidence cannot guarantee every runtime behavior. This later acceptance does not authorize composition, routes, runtime activation, Operational Acceptance, deployment, production use, B2, or any later slice.

## 1. Executive summary

This package defines the bounded `POS-2A-B1` implementation scope authorized with conditions by the signed Owner ballot. Authorization does not establish implementation correctness, start implementation, satisfy any Control Acceptance criterion, or permit production activation. Repository inspection confirms that AFTER FOUR already has a trusted server-issued Identity Session context, one closed self-session capability, an Organization Brand-ancestry Application Interface, and a Workforce Employee identity foundation. It does not have Branch ancestry, Role Assignment, User–Employee linking, Employee Branch Assignment, POS business authorization, manager MFA/step-up assurance, or an approved Audit producer for assignment mutations.

The full Milestone 2A implementation is not safe to authorize as one package. Exact Owner succession, exceptional relinking, temporary-assignment duration, cross-context workflow ownership, assurance parameters, and Audit producer policy remain unresolved. Those gaps prevent an exact persistence/mutation manifest and prevent production capability activation.

The smallest coherent first Gate B proposal is `POS-2A-B1`: a **non-activating authorization kernel and Organization Branch-ancestry Interface**. It contains framework-independent authorization policy, exact capability definitions, injected evidence Interfaces, a real Organization Branch-ancestry provider and Identity Adapter, and tests. It deliberately has:

- no migration or `structure.sql` change;
- no production assignment/link persistence;
- no mutation command or workflow;
- no Workforce persistence Adapter;
- no MFA provider or factor integration;
- no composition-root wiring into runtime business workflows;
- no controller, route, Pundit policy, or frontend change; and
- no executable POS capability.

This slice can prove the decision algorithm and Seam direction without creating runtime authority or a dangerous partially enabled workflow. It does not complete Milestone 2A. Later slices require the Owner decisions in §16 and their applicable internal, delegated, or Owner-required external review evidence.

The historical R1 preparation baseline remains identifiable by its recorded bundle identifier and SHA-256 manifest in the optional reviewer-assignment documents and prior integrity report. This R2 revision changes the package and status content; the R1 hashes must not be used as hashes for these revised files. No R2 content hashes are claimed by this document.

## 2. Binding authority and interpretation

All eleven decisions and conditions in the [official Gate A record](after_four_pos_milestone_2a_gate_a_owner_decision.md) are binding. In particular:

- capability definition is separate from assignment, evaluation, and activation;
- catalog presence never makes an operation executable;
- Branch Manager Sessions require MFA, while action-level step-up remains unavailable until separately approved;
- User–Employee links and assignments preserve history and effective time;
- partial cross-context completion remains non-authorizing;
- Identity consumes Organization and Workforce only through published Application Interfaces and Identity-owned Adapters;
- assignment/link mutations remain disabled until the Audit producer dependency is independently approved; and
- exact schema, migrations, assurance parameters, implementation files, tests, rollback, and exclusions require Gate B approval.

All eleven Gate A ballot items remain `OWNER_DECIDED`. The seven items in §16 are additional Gate B design decisions needed to authorize later implementation slices; they do not reopen, contradict, or downgrade the Gate A record.

This package uses **Module**, **Interface**, **Seam**, and **Adapter** in their precise architectural senses. `AuthorizeBusinessOperation` is intended as one deep Module: callers learn one small Interface while Identity contains capability, scope, role, linkage, eligibility, and assurance evaluation.

### 2.1 Gate A traceability

| Gate A decision | Gate B treatment |
|---|---|
| `POS-2A-01` | B1 defines the exact catalog and policy only; every runtime capability and owning-use-case Adapter remains excluded. Cash-only scope and bank-transfer exclusion are explicit. |
| `POS-2A-02` | B1 requires Branch Manager assurance through an Interface; action-level step-up remains unavailable and no PIN equivalence exists. |
| `POS-2A-03` | B1 models read-only effective link evidence; schema, correction, replacement, relink, mutation, and audit are B3/B5 conditions. Owner needs no link. |
| `POS-2A-04` | B1 models the approved cardinality for evaluation; succession, recovery, emergency replacement, lockout protection, persistence, and mutation remain blocked. |
| `POS-2A-05` | Workforce remains the owner. B2 is conditional on interval, overlap, duration, correction, termination, and concurrency closure. Eligibility alone never authorizes. |
| `POS-2A-06` | No shared transaction or persistence bypass is proposed. B5 has no frozen path until workflow ownership/state/retry/recovery/cancellation are decided. Partial state denies. |
| `POS-2A-07` | B1 contains only the assurance Interface shape. Provider, fallback, proof storage, replay controls, numeric parameters, recovery, and runtime activation are B6 conditions. |
| `POS-2A-08` | Organization Branch ancestry is included through a published Application Interface and Identity Adapter. Workforce eligibility is B2. Foreign Infrastructure access is prohibited. |
| `POS-2A-09` | B1 emits no audit. Assignment/link mutation entry points and any interim producer are absent. B5 depends on the independent Audit gate. |
| `POS-2A-10` | B1 has no schema. Conditional relation design is documented, but no migration path or SQL is authorized while blocking choices remain open. |
| `POS-2A-11` | §9 freezes B1 paths and exclusions; later slices cannot borrow B1 authority. The statement in §18 requires a separate Owner act. |

## 3. Current implementation baseline

### 3.1 Verified as implemented

| Capability | Repository evidence | Classification |
|---|---|---|
| Opaque server-side Sessions with 30-minute idle and 12-hour absolute expiry | [`ActiveRecordSessionStore`](../../backend/app/contexts/identity/infrastructure/adapters/active_record_session_store.rb), [Identity migration](../../backend/db/migrate/20261126090000_create_identity_authentication_foundation.rb) | Implemented and tested |
| Privately issued trusted User/Organization/Session evidence | [`TrustedAuthorizationContext`](../../backend/app/contexts/identity/application/contracts/trusted_authorization_context.rb), [`AuthenticateSession`](../../backend/app/contexts/identity/application/use_cases/authenticate_session.rb) | Implemented |
| Exact self-session capability and fail-closed self-session authorization | [`CapabilityIdentifier`](../../backend/app/contexts/identity/application/contracts/capability_identifier.rb), [`Authorize`](../../backend/app/contexts/identity/application/use_cases/authorize.rb), [spec](../../backend/spec/domains/identity/application/authorize_spec.rb) | Implemented; insufficient for POS |
| Thin Pundit adaptation for self-session read | [`Identity::SessionPolicy`](../../backend/app/policies/identity/session_policy.rb), [policy spec](../../backend/spec/policies/identity/session_policy_spec.rb) | Implemented for one HTTP operation |
| Organization/Brand/Branch reference persistence | [Organization persistence](../../backend/app/contexts/organization/infrastructure/persistence), [reference migration](../../backend/db/migrate/20261115200000_create_reference_foundation.rb) | Implemented |
| Published Brand-to-Organization Application Interface and Identity Adapter | [`ResolveBrandAncestry`](../../backend/app/contexts/organization/application/queries/resolve_brand_ancestry.rb), [`OrganizationScopeAdapter`](../../backend/app/contexts/identity/infrastructure/adapters/organization_scope_adapter.rb) | Implemented pattern to extend |
| Organization-scoped Employee identity, repository, mapper, and schema | [`Employee`](../../backend/app/contexts/workforce/domain/aggregates/employee.rb), [repository](../../backend/app/contexts/workforce/infrastructure/persistence/active_record_employee_repository.rb), [migration](../../backend/db/migrate/20261126120000_create_workforce_employee_foundation.rb) | Implemented foundation only |
| Strict context packages and architecture guards | [Identity package](../../backend/app/contexts/identity/package.yml), [Organization package](../../backend/app/contexts/organization/package.yml), [Workforce package](../../backend/app/contexts/workforce/package.yml), [I1 architecture spec](../../backend/spec/architecture/i1_dependency_spec.rb) | Implemented |

### 3.2 Insufficient, designed, missing, or blocked

| Capability | Current state | Consequence |
|---|---|---|
| Branch-to-Brand-to-Organization resolution | Missing | POS Branch scope cannot yet be established authoritatively. |
| POS capability constants/matrix | Gate A design only | No POS capability can be resolved by current code. |
| Business-operation authorization | Missing | Current `Authorize` handles only own-session read. |
| Role Assignment | Missing | No Organization-wide Owner or Branch role evidence exists. |
| User–Employee link | Missing | Non-Owner User cannot resolve to Workforce Employee. |
| Employee Branch Assignment | Missing | Workforce cannot answer effective Branch eligibility. |
| Workforce published eligibility Interface | Missing | Identity cannot consume eligibility evidence. |
| Branch Manager MFA/step-up state | Missing and security-review gated | Manager operation must deny. PIN cannot substitute. |
| Cross-context provisioning workflow | Missing; owner and state model unresolved | No safe mutation orchestration can be authorized. |
| Assignment/link Audit producer | Blocked by independent Audit workstream | Mutation entry points must remain disabled. |
| Business HTTP/POS frontend | Later milestones | Not part of this Gate B proposal. |

The supporting [repository evidence appendix](../research/pos_milestone_2a_gate_b_repository_evidence.md) records the source-level findings without expanding implementation scope.

## 4. Capability catalog and activation boundary

All identifiers below are included in `POS-2A-B1` only as values of a new closed `Identity::Domain::ValueObjects::PosCapability` type and as policy inputs. They do not enter the existing `CapabilityIdentifier` self-session registry. Runtime activation is excluded.

`ALLOW_IN_POLICY` means only that the proposed pure policy maps the listed role, trusted scope, and assurance facts to a candidate allow. It is not production evidence and cannot be consumed in B1. `DENY` is a policy denial. `NOT_IMPLEMENTED/NOT_ACTIVATABLE` means no production path may execute the operation.

Common preconditions for every `ALLOW_IN_POLICY` cell are a genuine `TrustedAuthorizationContext`, a resolved exact Branch whose Organization equals the Session Organization, and the owning business Application Module's later resource-scope and Domain checks. Owner authority comes from an effective Organization-wide Owner Role Assignment and requires no Employee link or Workforce eligibility. Branch Manager and Staff require an effective exact-Branch Role Assignment, effective User–Employee link, and effective exact-Branch Workforce eligibility. Branch Manager additionally requires approved Session MFA evidence.

### 4.1 Capability and owning-use-case inventory

| Capability identifier | Meaning / owner | Required owning Application use case | Activation status |
|---|---|---|---|
| `pos.catalog.menu.read` | Active Branch menu / Catalog | New Catalog read query; missing | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.orders.read` | Read/search Branch Orders / Orders | New Orders read query; missing | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.orders.create` | Create priced Branch Draft / Orders | Existing `CreateDraft` is unsafe POS authority until Milestone 2C items/pricing | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.orders.confirm` | Confirm eligible Draft / Orders | Existing `Orders::Application::UseCases::Confirm` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.orders.hold` | Hold confirmed unpaid Order / Orders | Existing `Orders::Application::UseCases::Hold` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.payments.read` | Read Payment state/history / Payments | New Payments query; missing | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.payments.cash.confirm` | Exact-balance cash settlement / Payments | Existing `Payments::Application::UseCases::ConfirmSettlement` through cash composition | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.payments.review.read` | Read Branch Payment Review Cases / Payments | New Payments review query; missing | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.preparation.dispatch.read` | Read Dispatch queue/state / Preparation | New Preparation query; missing | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.preparation.dispatch.recover` | Request missing eligible Dispatch / Preparation | Existing `Preparation::Application::UseCases::RequestDispatch` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.preparation.dispatch.retry` | Retry pending Dispatch delivery / Preparation | Existing `Preparation::Application::UseCases::RetryDispatch` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |

### 4.2 Exhaustive capability × role × scope × assurance matrix

| Capability | Owner: Organization authority applied to resolved Branch | Branch Manager: exact assigned Branch + Session MFA | Branch Manager: Organization-only, wrong/unassigned Branch, or missing MFA | Staff: exact assigned Branch | Staff: Organization-only or wrong/unassigned Branch | Action-level step-up | Production activation |
|---|---|---|---|---|---|---|---|
| `pos.catalog.menu.read` | `ALLOW_IN_POLICY` | `ALLOW_IN_POLICY` | `DENY` | `ALLOW_IN_POLICY` | `DENY` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.orders.read` | `ALLOW_IN_POLICY` | `ALLOW_IN_POLICY` | `DENY` | `ALLOW_IN_POLICY` | `DENY` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.orders.create` | `ALLOW_IN_POLICY` | `ALLOW_IN_POLICY` | `DENY` | `ALLOW_IN_POLICY` | `DENY` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.orders.confirm` | `ALLOW_IN_POLICY` | `ALLOW_IN_POLICY` | `DENY` | `ALLOW_IN_POLICY` | `DENY` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.orders.hold` | `ALLOW_IN_POLICY` | `ALLOW_IN_POLICY` | `DENY` | `ALLOW_IN_POLICY` | `DENY` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.payments.read` | `ALLOW_IN_POLICY` | `ALLOW_IN_POLICY` | `DENY` | `ALLOW_IN_POLICY` | `DENY` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.payments.cash.confirm` | `ALLOW_IN_POLICY` | `ALLOW_IN_POLICY` | `DENY` | `ALLOW_IN_POLICY` | `DENY` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.payments.review.read` | `ALLOW_IN_POLICY` | `ALLOW_IN_POLICY` | `DENY` | `DENY` | `DENY` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.preparation.dispatch.read` | `ALLOW_IN_POLICY` | `ALLOW_IN_POLICY` | `DENY` | `ALLOW_IN_POLICY` | `DENY` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.preparation.dispatch.recover` | `ALLOW_IN_POLICY` | `ALLOW_IN_POLICY` | `DENY` | `DENY` | `DENY` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |
| `pos.preparation.dispatch.retry` | `ALLOW_IN_POLICY` | `ALLOW_IN_POLICY` | `DENY` | `DENY` | `DENY` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` | `NOT_IMPLEMENTED/NOT_ACTIVATABLE` |

Staff never inherits the three Branch Manager-only capabilities. Owner policy scope does not bypass the owning business Module's authoritative Branch/resource lookup or Domain invariants. Action-level step-up is unavailable; any future action classified as requiring it is `NOT_IMPLEMENTED/NOT_ACTIVATABLE`, not downgraded. Initial Payment remains exact-balance cash only. `pos.payments.bank_transfer.confirm`, assignment administration, refunds, review resolution, cash management, Catalog administration, Audit access/export, and wildcard/prefix capabilities remain excluded.

## 5. Proposed Gate B scope

### 5.1 Included proposal: `POS-2A-B1`

`POS-2A-B1` contains:

1. Organization `ResolveBranchAncestry` published Application Interface, persistence port, Active Record Adapter, and tests.
2. Identity-owned Branch-scope Interface and Organization Adapter.
3. A separate closed POS capability type and fixed role-to-capability policy that do not modify the existing self-session capability type.
4. Framework-independent Role Assignment and User–Employee link evidence models sufficient for read-only evaluation.
5. `AuthorizeBusinessOperation` with injected Interfaces for role, link, Workforce eligibility, Branch Manager Session MFA, Branch scope, and clock.
6. Immutable allow/deny results, with allow construction private to Identity Application.
7. Unit, contract, Adapter, architecture, and regression tests.

The Module is not added to `IdentityComposition`; the four deferred evidence Interfaces use explicit test Adapters local to the use-case spec. This is intentional non-activation, not incomplete wiring hidden as success.

#### 5.1.1 Policy tests, production evidence, and activation

- **Policy/contract behavior:** B1 tests may exercise `AuthorizeBusinessOperation` with explicit test Adapters for `RoleAssignmentReader`, `UserEmployeeLinkReader`, `EmployeeBranchScope`, and `SessionMfaAssurance`. This proves only deterministic policy behavior for supplied test facts.
- **Production authorization evidence:** B1 supplies none for those four Interfaces. No production Adapter, assignment/link relation, Workforce eligibility provider, or manager MFA implementation exists.
- **Production activation:** B1 supplies no composition registration, business caller, controller, route, Pundit policy, job, callback, feature flag, alternate route, or other runtime entry point. No allow result can be constructed or consumed through an approved production path.

At the current HEAD, source inspection finds only the existing self-session `Authorize` caller chain: `IdentityComposition.authorization_use_case`, `Identity::SessionPolicy`, and `Api::V1::Auth::SessionsController#show`. `AuthorizeBusinessOperation`, its four deferred Interfaces, and its allow result do not exist. That establishes current absence; it does not by itself prove that a future B1 patch remains unreachable.

Future B1 Control Acceptance must verify all of the following against the implemented diff and complete application autoload/call graph:

1. `IdentityComposition` has no B1 registration or factory method.
2. No business composition root, controller, route, Pundit policy, job, callback, initializer, middleware, or runtime Adapter references the B1 Module or result.
3. No production Adapter implements the four deferred evidence Interfaces.
4. No production path constructs or consumes `BusinessAuthorization` or an allow result.
5. No feature flag, constant lookup, alternate route, or dynamic registration activates it.
6. Every policy test injects explicit spec-local test Adapters; test constants are not autoloaded from production paths.
7. Repository-wide reference search and eager-load/architecture evidence agree with the manifest.

Until those checks are executed after implementation, future B1 production unreachability is `UNVERIFIED`. Ruby visibility, comments, and Packwerk are useful design and static controls, but none is treated as a runtime security boundary.

### 5.2 Conditional later slices

| Slice | Scope | Blocking condition |
|---|---|---|
| `POS-2A-B2` | Workforce effective-eligibility Domain/Application/Infrastructure read path | Exact Employee Branch Assignment schema, temporary-duration policy, Branch/Organization DB-integrity treatment |
| `POS-2A-B3` | Identity Role Assignment and User–Employee link persistence/read Adapters | Succession/lockout and exceptional-relink decisions; exact schema review |
| `POS-2A-B4` | Composition-root runtime wiring for read-only authorization | B2/B3 completed, real evidence Adapters, security review, explicit activation allowlist |
| `POS-2A-B5` | Assignment/link mutation commands and durable composition workflow | Audit producer approval; workflow owner/state/cancellation decisions; exact mutation authorization |
| `POS-2A-B6` | Branch Manager MFA and action-bound step-up | Provider/fallback and numeric security decisions; Owner-accepted specialist security evidence and any Owner-required external review |
| `POS-2A-B7` | Thin Pundit/HTTP Adapters for named business operations | Owning business use cases, B4/B6 controls, separate exact route/controller authorization |

### 5.3 Explicit exclusions

- every schema/migration/`structure.sql` change from B1;
- runtime composition and capability activation;
- production data creation or backfill;
- assignment/link mutation, provisioning, recovery, correction, or replacement;
- generic workflow infrastructure;
- MFA provider, fallback factor, PIN, device, or recovery implementation;
- Audit Foundation changes, event registration, producer Adapter, or append;
- new business-context consumer Adapter;
- controller, route, policy, serializer, or frontend work;
- Orders, Payments, Preparation, Catalog, Pricing, cash, reporting, or business-Domain redesign;
- bank-transfer exposure; and
- production configuration or deployment.

## 6. Application Interfaces and evidence semantics

### 6.1 Organization `ResolveBranchAncestry`

```text
call(BranchReference) -> ResolveBranchAncestryResult
```

- Input: canonical Organization-owned Branch UUID reference.
- Resolved value: immutable Branch, Brand, and Organization references.
- Normal statuses: `resolved`, `not_found`, `invalid`, `inconsistent`, `unavailable` with safe failure reference.
- Consistency: one SQL join gives one PostgreSQL statement snapshot for Branch → Brand → Organization; it does not create or prove relational integrity.
- Compatibility: additive result states require consumer tests; semantic/breaking change requires a new Interface version or coordinated change.
- Security: no authorization decision and no foreign-existence disclosure at HTTP.

Identity's `BranchScope` Interface maps all values into Identity-owned references. Its Adapter imports only Organization Application contracts and maps every unknown result to fail-closed `inconsistent` or sanitized unexpected failure.

Current schema evidence is stronger than query validation for ordinary committed rows: `branches.brand_id` and `brands.organization_id` are non-null, restrictive foreign keys; each relation has a UUID primary key. The expected result matrix is:

| Condition | Current schema prevention | Provider result / consumer behavior |
|---|---|---|
| Branch absent | Not prevented; valid lookup miss | `not_found`; Identity denies without disclosure |
| Brand missing for an existing Branch | Prevented for ordinary committed writes by `fk_branches_brand` and non-null `brand_id` | If observed after disabled constraints, corrupt restore, or malformed test Adapter: `inconsistent`, never partial ancestry |
| Organization missing for an existing Brand | Prevented by `fk_brands_organization` and non-null `organization_id` | If observed despite integrity controls: `inconsistent` |
| Branch resolves to another Organization than the Session | Valid ancestry may exist; Organization query does not know Session authority | Organization returns actual ancestry; Identity compares to trusted Session Organization and denies |
| Malformed input/reference | UUID columns protect stored types; typed contract protects input | `invalid` before persistence or `inconsistent` for malformed provider output |
| Duplicate/ambiguous ancestry | Primary keys plus many-to-one foreign keys prevent multiple parents in the current schema | Not possible under enforced schema; provider output outside the closed contract maps to `inconsistent` |
| Database connection/statement unavailable | Not a relational-integrity case | `unavailable` with safe opaque reference; Identity fails closed |
| Unexpected reader/query/Adapter defect | Not preventable by foreign keys | Sanitized context-owned unexpected failure; no raw SQL/error or authorization success |

Provider and consumer tests must cover every row, including fake or malformed results for states that current constraints normally prevent. This query does not solve future Employee/Branch or assignment/Branch Organization integrity.

### 6.2 `AuthorizeBusinessOperation`

```text
call(context:, request:) -> BusinessAuthorizationResult
```

The request contains a genuine `TrustedAuthorizationContext`, one closed `Identity::Domain::ValueObjects::PosCapability`, a typed requested Branch reference, an optional owning-context resource-scope fact, and a server correlation reference. It contains no self-session `CapabilityIdentifier`, free-form capability string, role, Employee, assignment, or assurance claim.

The allow result contains User, Session, Organization, Branch, exact capability, authority kind, safe evidence references, evaluation time, applicable assurance reference, and correlation reference. It is immutable and privately constructed. Denials expose only internal semantic categories: `unsupported_capability`, `organization_scope_denied`, `authority_absent`, `workforce_ineligible`, `assurance_insufficient`, and `dependency_unavailable`; Presentation must collapse these to non-disclosing responses.

Evaluation order is fail-closed:

1. verify the trusted context and typed request;
2. resolve Branch ancestry and require Session Organization match;
3. resolve the effective Role Assignment at injected UTC decision time;
4. verify exact capability mapping;
5. for Branch Manager only, require current Branch Manager Session MFA evidence;
6. allow effective Owner authority without Employee linkage;
7. otherwise resolve one effective link and exact-Branch Workforce eligibility;
8. reject absent, expired, future, ambiguous, conflicting, stale, or unavailable evidence; and
9. issue one operation-scoped immutable result.

Positive results are not browser tokens, are not cached permission grants, and do not prove an owning-context resource belongs to the Branch. The owning Application Module must still compare its authoritative resource scope and enforce its Domain rules.

#### 6.2.1 Self-session authorization isolation

Current `CapabilityIdentifier` is a closed Application contract with one privately constructed singleton, `SESSION_READ_SELF`. Current `Authorize` permits only object identity with that singleton. B1 therefore leaves both files unchanged and introduces a distinct closed `PosCapability` Domain type used only by `BusinessAuthorizationRequest` and `PosCapabilityPolicy`.

This design trades one shared registry for two explicit types. The extra type prevents POS catalog growth from changing the deployed self-session Interface and makes accidental cross-use a type error or denial. There is no implicit string, prefix, wildcard, coercion, or conversion path between them.

Future implementation tests must prove:

1. arbitrary strings cannot construct or resolve a `PosCapability`;
2. existing self-session `Authorize` rejects every `PosCapability` value;
3. `PosCapabilityPolicy` rejects `CapabilityIdentifier::SESSION_READ_SELF`;
4. neither type supports wildcard or prefix matching;
5. existing self-session allow/deny behavior is unchanged; and
6. no implicit conversion exists between the two types.

### 6.3 Evidence Interfaces

| Identity-owned Interface | Required result semantics | B1 Adapter |
|---|---|---|
| `BranchScope` | Resolved ancestry or not-found/invalid/inconsistent/unavailable | Real Organization Adapter included |
| `RoleAssignmentReader` | Exactly one effective assignment or absent/inconsistent/unavailable | Test Adapter only |
| `UserEmployeeLinkReader` | Exactly one effective bidirectional link or absent/inconsistent/unavailable | Test Adapter only |
| `EmployeeBranchScope` | Effective assignment evidence or not-effective/inconsistent/unavailable | Test Adapter only |
| `SessionMfaAssurance` | `satisfied` with opaque Session-bound evidence, `insufficient`, or `unavailable` for the exact trusted Branch Manager Session | Test Adapter only; production MFA excluded |

No Interface returns Active Record objects. A query's `unavailable` result carries only a safe opaque reference. Unexpected implementation defects are sanitized exceptions and never become authorization success.

The B1 assurance Interface models only the approved requirement that every Branch Manager Session has MFA. It has no capability/action argument and freezes no action-level step-up, canonical request fingerprint, replay-proof design, provider/fallback, freshness, retry/rate number, device enrollment, recovery method, invalidation matrix, or PIN equivalence. Those remain `POS-2A-B-OD-06/07` and later B6 work. An abstract test Interface is not evidence that manager MFA is implemented or satisfied in production.

## 7. Conditional Workforce published Interface

The B2 proposal, not B1, is:

```text
ResolveEffectiveEmployeeBranchAccess.call(
  employee_reference:,
  organization_reference:,
  branch_reference:,
  evaluated_at:
) -> ResolveEffectiveEmployeeBranchAccessResult
```

Normal results are `effective` with immutable assignment IDs/kinds/effective intervals, `not_effective`, `invalid`, `inconsistent`, or `unavailable`. It accepts no User, role, capability, Session, or client authority. Provider tests must prove `[effective_from, effective_until)` semantics, Organization/Employee/Branch consistency, no overlapping invalid facts, and fail-closed malformed persistence. Identity consumes it through `EmployeeBranchScope`; it never imports Workforce Infrastructure.

## 8. Physical database design and migration readiness

No database change is included in B1. The following conditional design is sufficiently concrete for review but is **not authorization-ready** because the blockers below change constraint and column choices.

### 8.1 Proposed common temporal rules

- PostgreSQL `timestamptz` (`timestamp(6) with time zone`) for `effective_from` and nullable `effective_until`.
- Half-open interval `[effective_from, effective_until)`.
- Named check: `effective_until IS NULL OR effective_until > effective_from`.
- UUID primary key with `gen_random_uuid()`.
- `lock_version integer NOT NULL DEFAULT 0` with nonnegative check.
- restrictive foreign keys; no cascading history deletion.
- PostgreSQL exclusion constraints for concurrent temporal integrity, requiring a separately reviewed `btree_gist` extension migration.
- stable lock order plus optimistic locking in mutation Application/Infrastructure code; Application validation does not replace constraints.

### 8.2 Conditional relation shapes

| Relation / owner | Proposed columns | Required integrity | Unresolved blocker |
|---|---|---|---|
| `user_employee_links` / Identity | `id`, `organization_id`, `user_id`, `employee_id`, `effective_from`, `effective_until`, reason, approval/audit reference, created/ended actor references, `lock_version`, timestamps | no overlapping link per Organization+User; no overlapping link per Organization+Employee; restrictive references; Organization-consistent User/Employee | Exact audit-reference type and exceptional correction/relink workflow; whether composite physical Employee FK is approved |
| `role_assignments` / Identity | `id`, `organization_id`, `user_id`, `role_code`, nullable `branch_id`, interval, reason, approval/audit reference, created/ended actor references, lock/timestamps | role/scope check; one overlapping Owner per Organization; one overlapping non-Owner role per User/Branch; Owner must not coexist with Branch roles | Succession/emergency/lockout policy; DB mechanism for Owner-versus-Branch-role exclusion; Branch-to-Organization physical integrity |
| `employee_branch_assignments` / Workforce | `id`, `organization_id`, `employee_id`, `branch_id`, `assignment_kind`, interval, reason, approval/audit reference, created/ended actor references, lock/timestamps | one overlapping primary per Employee; no duplicate overlapping same-Branch eligibility; exact Employee Organization; restrictive references | maximum temporary duration; correction/termination policy; Branch-to-Organization physical integrity; audit reference |

### 8.3 Exact migration manifest status

| Migration | Status | Reason |
|---|---|---|
| `btree_gist` enablement | `NO_PATH_FROZEN — EXCLUDED` | Extension ownership and deployment review are not complete. |
| Identity authorization relations | `NO_PATH_FROZEN — EXCLUDED` | Required columns/constraints depend on unresolved succession, relink, Audit-reference, and Branch-scope integrity decisions. |
| Workforce Branch assignments | `NO_PATH_FROZEN — EXCLUDED` | Temporary-duration and correction policies plus Branch Organization integrity remain unresolved. |
| `backend/db/structure.sql` | `EXCLUDED` | It changes only as the output of later authorized migrations. |

Using a timestamp placeholder or wildcard would create false precision. No migration is proposed for Owner authorization in this revision. After the decisions in §16, a revised Gate B package must name each final migration path, exact DDL, ordering, lock/statement-timeout plan, down/roll-forward behavior, and structure parity checks.

## 9. Exact B1 implementation manifest

The 37 rows below are the complete controlled B1 manifest. The signed Owner ballot authorizes the 35 new files, protects the existing `capability_identifier.rb` from modification, and permits only the specified cross-type regression additions to the existing `authorize_spec.rb`. Authorization remains subject to every package exclusion and ballot condition; no row represents completed implementation or production activation.

### 9.1 Source manifest

| Path | Status / package / layer | Purpose and change | Dependencies | Planned tests | Inclusion / reason |
|---|---|---|---|---|---|
| `backend/app/contexts/organization/application/contracts/branch_reference.rb` | New / Organization / Application | Typed canonical Branch input; add | Root only | Branch query spec | Included; published input |
| `backend/app/contexts/organization/application/contracts/branch_ancestry.rb` | New / Organization / Application | Immutable Branch/Brand/Organization fact; add | Organization references | Branch query spec | Included; result evidence |
| `backend/app/contexts/organization/application/contracts/resolve_branch_ancestry_result.rb` | New / Organization / Application | Closed semantic result states; add | Ancestry, safe reference | Branch query spec | Included; fail-closed Interface |
| `backend/app/contexts/organization/application/ports/branch_ancestry_reader.rb` | New / Organization / Application | Persistence Seam used by query; add | Contracts | Query/Adapter specs | Included; real Infrastructure Adapter varies from test Adapter |
| `backend/app/contexts/organization/application/queries/resolve_branch_ancestry.rb` | New / Organization / Application | Validate/map/sanitize one query; add | Reader Interface | Branch query spec | Included; published Module |
| `backend/app/contexts/organization/infrastructure/persistence/active_record_branch_ancestry_reader.rb` | New / Organization / Infrastructure | One joined authoritative read; add | Organization Application Interface, existing records | Reader spec | Included; real provider |
| `backend/app/contexts/identity/application/contracts/identity_branch_reference.rb` | New / Identity / Application | Identity-owned Branch reference; add | Root only | Branch Adapter/use-case specs | Included; prevents foreign value leakage |
| `backend/app/contexts/identity/application/contracts/branch_scope_evidence.rb` | New / Identity / Application | Mapped Branch/Brand/Organization evidence; add | Identity references | Adapter spec | Included |
| `backend/app/contexts/identity/application/contracts/branch_scope_result.rb` | New / Identity / Application | Identity-owned result states; add | Scope evidence, safe reference | Adapter/use-case specs | Included |
| `backend/app/contexts/identity/application/ports/branch_scope.rb` | New / Identity / Application | Organization evidence Interface; add | Identity contracts | Adapter/use-case specs | Included; inward-owned Seam |
| `backend/app/contexts/identity/infrastructure/adapters/organization_branch_scope_adapter.rb` | New / Identity / Infrastructure | Map Organization Application results; add | Organization Application only | Adapter spec | Included; no foreign Infrastructure |
| `backend/app/contexts/identity/domain/value_objects/pos_capability.rb` | New / Identity / Domain | Exact immutable 11-value POS capability vocabulary; add | None | Capability/policy specs | Included; single Domain source for POS capability meaning |
| `backend/app/contexts/identity/application/contracts/capability_identifier.rb` | Existing / Identity / Application | Preserve exactly the existing `SESSION_READ_SELF` registry and behavior; no change permitted | Existing self-session authorization only | Existing and cross-type regression specs | Protected; explicitly not authorized for modification, and POS values never enter this registry |
| `backend/app/contexts/identity/domain/value_objects/role_code.rb` | New / Identity / Domain | Fixed Owner/Branch Manager/Staff vocabulary; add | None | Policy spec | Included |
| `backend/app/contexts/identity/domain/entities/role_assignment.rb` | New / Identity / Domain | Immutable effective assignment evidence and interval rules; add | RoleCode | Domain/use-case specs | Included; read-only model, no repository |
| `backend/app/contexts/identity/domain/entities/user_employee_link.rb` | New / Identity / Domain | Immutable effective link evidence and interval rules; add | None | Domain/use-case specs | Included; no mutation policy |
| `backend/app/contexts/identity/domain/policies/pos_capability_policy.rb` | New / Identity / Domain | Exact role/capability matrix; add | RoleCode; PosCapability | Policy spec | Included; one deep policy Module |
| `backend/app/contexts/identity/application/contracts/business_authorization_request.rb` | New / Identity / Application | Typed operation request with no action fingerprint; add | Trusted context, closed `PosCapability`, Branch ref | Use-case spec | Included |
| `backend/app/contexts/identity/application/contracts/business_authorization.rb` | New / Identity / Application | Privately constructed immutable allow evidence; add | Identity evidence values | Use-case spec | Included |
| `backend/app/contexts/identity/application/contracts/business_authorization_result.rb` | New / Identity / Application | Allow/deny/dependency result without disclosure; add | Authorization contract | Use-case spec | Included |
| `backend/app/contexts/identity/application/contracts/role_assignment_evidence.rb` | New / Identity / Application | Safe role evidence projection; add | Domain assignment | Use-case spec | Included |
| `backend/app/contexts/identity/application/contracts/user_employee_link_evidence.rb` | New / Identity / Application | Safe link evidence projection; add | Domain link | Use-case spec | Included |
| `backend/app/contexts/identity/application/contracts/employee_branch_scope_evidence.rb` | New / Identity / Application | Identity-owned Workforce eligibility evidence; add | Identity references | Use-case spec | Included; provider deferred |
| `backend/app/contexts/identity/application/contracts/session_mfa_assurance_evidence.rb` | New / Identity / Application | Branch Manager Session MFA satisfaction evidence only; add | Session and safe evidence references | Use-case spec | Included; no action assurance or factor implementation |
| `backend/app/contexts/identity/application/ports/role_assignment_reader.rb` | New / Identity / Application | Effective-role evidence Interface; add | Identity contracts | Use-case test Adapter | Included; production Adapter excluded |
| `backend/app/contexts/identity/application/ports/user_employee_link_reader.rb` | New / Identity / Application | Effective-link Interface; add | Identity contracts | Use-case test Adapter | Included; production Adapter excluded |
| `backend/app/contexts/identity/application/ports/employee_branch_scope.rb` | New / Identity / Application | Workforce eligibility Interface; add | Identity contracts | Use-case test Adapter | Included; production Adapter excluded |
| `backend/app/contexts/identity/application/ports/session_mfa_assurance.rb` | New / Identity / Application | Branch Manager Session MFA Interface with no capability/action argument; add | Identity contracts | Use-case test Adapter | Included; production Adapter excluded |
| `backend/app/contexts/identity/application/use_cases/authorize_business_operation.rb` | New / Identity / Application | Deep fail-closed policy-decision Module; add | Closed `PosCapability`, Domain policy, real `BranchScope`, and four deferred evidence Interfaces | Use-case spec | Included; no composition wiring or production caller |
| `backend/spec/domains/organization/application/queries/resolve_branch_ancestry_spec.rb` | New / Organization / Test | Provider Interface/result behavior; add | Organization query | Self | Included |
| `backend/spec/domains/organization/infrastructure/persistence/active_record_branch_ancestry_reader_spec.rb` | New / Organization / Test | Join, isolation, unavailable mapping; add | Existing reference schema | Self | Included |
| `backend/spec/domains/identity/domain/pos_capability_policy_spec.rb` | New / Identity / Test | Exact matrix, no wildcard/prefix; add | Domain policy | Self | Included |
| `backend/spec/domains/identity/domain/authorization_evidence_spec.rb` | New / Identity / Test | Effective interval and immutability rules; add | Domain evidence | Self | Included |
| `backend/spec/domains/identity/application/authorize_business_operation_spec.rb` | New / Identity / Test | Full policy matrix using spec-local `RoleAssignmentReader`, `UserEmployeeLinkReader`, `EmployeeBranchScope`, and `SessionMfaAssurance` Adapters; add | Application Module | Self | Included; test evidence is not production evidence or activation |
| `backend/spec/domains/identity/application/authorize_spec.rb` | Existing / Identity / Test | Preserve self-session behavior and add cross-type rejection regression coverage; modify test only | Existing `Authorize`, `CapabilityIdentifier`, new `PosCapability` | Self | Included; production self-session source remains unchanged |
| `backend/spec/domains/identity/infrastructure/adapters/organization_branch_scope_adapter_spec.rb` | New / Identity / Test | Mapping and sanitized failures; add | Identity Adapter | Self | Included |
| `backend/spec/architecture/pos_authorization_dependency_spec.rb` | New / Root / Test | Layer/cross-context/Pundit guards plus negative composition, caller, production-Adapter, route/policy/job/callback/feature-flag, eager-load, and production test-require reachability assertions; add | Source inspection, Packwerk | Self | Included; future runtime unreachability remains unverified until implemented |

### 9.2 Existing files explicitly unchanged in B1

| Exact path | Reason |
|---|---|
| `backend/app/composition/identity_composition.rb` | No runtime wiring or activation. |
| `backend/app/contexts/identity/package.yml` | It already declares Organization; no Workforce source is consumed in B1. |
| `backend/app/contexts/workforce/package.yml` | Workforce is unchanged. |
| `backend/config/routes.rb` | No endpoint. |
| `backend/app/policies/identity/session_policy.rb` | Existing self-session behavior remains unchanged. |
| `backend/db/structure.sql` | No migration. |

### 9.3 Conditional exact source paths, not included in B1

The following individually named paths are grounded in the Gate A design, but every row is conditional and requires a revised, separately approved Gate B manifest.

| Path | Status / package / layer | Purpose and change | Dependencies | Planned tests | Conditional reason |
|---|---|---|---|---|---|
| `backend/app/contexts/workforce/domain/aggregates/employee_branch_assignment.rb` | New / Workforce / Domain | Effective assignment rules; add | Workforce value objects | Workforce Domain spec | B2; policy/schema decisions |
| `backend/app/contexts/workforce/domain/value_objects/employee_branch_assignment_id.rb` | New / Workforce / Domain | Typed assignment ID; add | None | Workforce Domain spec | B2 |
| `backend/app/contexts/workforce/domain/value_objects/branch_reference.rb` | New / Workforce / Domain | Workforce-owned Branch reference; add | None | Workforce Domain/query specs | B2 |
| `backend/app/contexts/workforce/application/contracts/effective_employee_branch_access.rb` | New / Workforce / Application | Immutable eligibility evidence; add | Workforce Domain values | Workforce query/contract specs | B2 |
| `backend/app/contexts/workforce/application/contracts/resolve_effective_employee_branch_access_result.rb` | New / Workforce / Application | Closed result states; add | Eligibility evidence | Workforce query/contract specs | B2 |
| `backend/app/contexts/workforce/application/ports/employee_branch_assignment_reader.rb` | New / Workforce / Application | Persistence Seam; add | Workforce contracts | Query/Adapter specs | B2; schema required |
| `backend/app/contexts/workforce/application/queries/resolve_effective_employee_branch_access.rb` | New / Workforce / Application | Published eligibility Module; add | Reader Interface | Query/contract specs | B2 |
| `backend/app/contexts/workforce/infrastructure/persistence/employee_branch_assignment_record.rb` | New / Workforce / Infrastructure | Namespaced record; add | Later authorized table | Persistence/schema specs | B2; migration required |
| `backend/app/contexts/workforce/infrastructure/persistence/employee_branch_assignment_mapper.rb` | New / Workforce / Infrastructure | Domain/persistence mapping; add | Record and aggregate | Persistence specs | B2 |
| `backend/app/contexts/workforce/infrastructure/persistence/active_record_employee_branch_assignment_reader.rb` | New / Workforce / Infrastructure | Effective-time provider Adapter; add | Workforce Application Interface | Persistence/concurrency specs | B2 |
| `backend/app/contexts/identity/infrastructure/persistence/role_assignment_record.rb` | New / Identity / Infrastructure | Role persistence record; add | Later authorized table | Identity persistence/schema specs | B3; succession/schema decisions |
| `backend/app/contexts/identity/infrastructure/persistence/user_employee_link_record.rb` | New / Identity / Infrastructure | Link persistence record; add | Later authorized table | Identity persistence/schema specs | B3; relink/schema decisions |
| `backend/app/contexts/identity/infrastructure/persistence/active_record_role_assignment_reader.rb` | New / Identity / Infrastructure | Effective-role Adapter; add | Identity reader Interface | Identity persistence/concurrency specs | B3 |
| `backend/app/contexts/identity/infrastructure/persistence/active_record_user_employee_link_reader.rb` | New / Identity / Infrastructure | Effective-link Adapter; add | Identity reader Interface | Identity persistence/concurrency specs | B3 |
| `backend/app/contexts/identity/infrastructure/adapters/workforce_employee_branch_scope_adapter.rb` | New / Identity / Infrastructure | Map Workforce Application evidence; add | Workforce Application only | Provider/consumer contract spec | B2/B4 |
| `backend/app/composition/identity_composition.rb` | Existing / Root / Composition | Wire real authorization Adapters; modify | B2/B3/B6 Modules | Composition/regression specs | B4; activation forbidden in B1 |
| `backend/app/contexts/identity/package.yml` | Existing / Identity / Package | Add demonstrated Workforce dependency; modify | `app/contexts/workforce` Application constants | Packwerk/architecture specs | B2/B4; no B1 Workforce source |
| `backend/app/policies/identity/business_operation_policy.rb` | New / Root / HTTP | Thin Pundit Adapter; add | Identity Application Interface | Policy/request specs | B7; no HTTP in B1 |
| `backend/spec/policies/identity/business_operation_policy_spec.rb` | New / Root / Test | Prove thin delegation/no role logic; add | Pundit Adapter | Self | B7 |
| `backend/spec/domains/workforce/domain/employee_branch_assignment_spec.rb` | New / Workforce / Test | Assignment kinds/intervals/eligibility | Workforce Domain | Self | B2 |
| `backend/spec/domains/workforce/application/queries/resolve_effective_employee_branch_access_spec.rb` | New / Workforce / Test | Query states/time/ownership | Workforce Application | Self | B2 |
| `backend/spec/domains/workforce/infrastructure/persistence/employee_branch_assignment_persistence_spec.rb` | New / Workforce / Test | Mapping/scoped read/malformed rows | Workforce Infrastructure | Self | B2 |
| `backend/spec/domains/workforce/infrastructure/persistence/employee_branch_assignment_concurrency_spec.rb` | New / Workforce / Test | Temporal write races | Workforce schema | Self | B2 |
| `backend/spec/domains/identity/domain/role_assignment_spec.rb` | New / Identity / Test | Role scope/cardinality/effective time | Identity Domain | Self | B3 |
| `backend/spec/domains/identity/domain/user_employee_link_spec.rb` | New / Identity / Test | Link cardinality/effective time | Identity Domain | Self | B3 |
| `backend/spec/domains/identity/infrastructure/persistence/authorization_evidence_persistence_spec.rb` | New / Identity / Test | Role/link persistence and malformed denial | Identity Infrastructure | Self | B3 |
| `backend/spec/domains/identity/infrastructure/persistence/authorization_evidence_concurrency_spec.rb` | New / Identity / Test | Role/link temporal races | Identity schema | Self | B3 |
| `backend/spec/integration/pos_authorization_schema_spec.rb` | New / Root / Test | Exact DDL integrity | Conditional migrations | Self | B2/B3 |
| `backend/spec/integration/pos_authorization_migration_lifecycle_spec.rb` | New / Root / Test | Migration rollback/roll-forward isolation | Conditional migrations | Self | B2/B3 |
| `backend/spec/integration/pos_authorization_schema_equivalence_spec.rb` | New / Root / Test | Migration/structure parity | Conditional migrations | Self | B2/B3 |
| `backend/spec/integration/pos_authorization_contract_spec.rb` | New / Root / Test | Workforce provider/Identity consumer compatibility | B2/B4 contracts | Self | B2/B4 |

No workflow-state file path is proposed: the owning Module has not been decided. No migration path is proposed for the reasons in §8.3. This incompleteness is a blocker, not permission to choose paths during implementation.

## 10. Slice dependency and acceptance plan

```text
POS-2A-B1 non-activating kernel + Organization Branch Interface
  ├──> B2 Workforce eligibility read model (Owner/DB decisions)
  ├──> B3 Identity role/link persistence (Owner/DB decisions)
  │      └──> B4 runtime read-only composition (security review)
  ├──> B6 MFA/step-up (security decisions + Owner-required specialist review)
  └──> B5 mutation workflow (B2+B3 + Audit producer approval + workflow decision)

B4 + B6 + owning business use case authorization
  └──> B7 named HTTP Adapter/capability activation
```

| Slice | Prerequisites | Schema | Audit | Rollback | Independently deliverable / acceptance |
|---|---|---|---|---|---|
| B1 | Gate B approval of exact manifest | None | None | Remove unused new Modules; existing behavior unchanged | Yes; unit/contract/Adapter/architecture tests pass and no runtime caller exists |
| B2 | temporary duration/correction and DB-integrity decisions | Employee Branch Assignment migration | Read-only no producer; mutations excluded | Safe only while empty; otherwise preserve history/roll forward | No activation; provider/consumer contract and constraint/concurrency evidence required |
| B3 | succession/relink and DB-integrity decisions | Role/link migration | Read-only no producer; mutations excluded | Safe only while empty; otherwise preserve history/roll forward | No activation; exact constraints and malformed-state denial required |
| B4 | B2+B3, real Adapters, security review | None beyond B2/B3 | None for reads | Remove composition wiring and keep deny-all | Yes only if activation remains off and regression evidence passes |
| B5 | workflow owner/state decision, Audit producer authorization | Workflow/mutation schema unknown | Mandatory | Compensation/roll-forward; history not destructively rolled back | No; currently blocked |
| B6 | factor/fallback/numeric/device/recovery decisions | Likely Identity schema, not yet designed | Security events separately gated | Credential-safe disablement and Session invalidation | No; currently blocked |
| B7 | B4/B6 and exact owning use case | None assumed | Operation-specific | Remove route/Adapter while preserving Domain state | No broad slice; authorize one operation at a time |

## 11. Focused threat model

| Threat / attack | Required control and enforcement layer | Failure behavior / tests | Residual risk | Required competence / Owner escalation |
|---|---|---|---|---|
| Client actor/Organization/role/capability spoofing | Private trusted context; code-owned capability object; Application rejects body/header authority | Deny; forged-context and free-string tests | Ruby reflection/runtime compromise | Identity security reviewer |
| Cross-Organization Branch | Organization ancestry Adapter plus Session Organization equality | Non-disclosing deny; mismatch/provider tests | Stale Organization data | Organization contract and Identity security reviewers |
| Cross-Branch access | Exact Branch in role, Workforce, authorization result, and owning resource check | Deny; cross-Branch and resource mismatch tests | Owning business Adapter is excluded until later review | Architecture/DDD and owning-context test reviewers |
| Revoked/stale Role Assignment | Evaluation-time read, half-open intervals, no positive cache | Deny on next operation; boundary-time tests | DB clock/application clock skew | Identity security and database reviewers |
| Overlapping role intervals | PostgreSQL exclusion plus stable locking in later slice | Write fails; concurrency tests | Schema is not yet approved | PostgreSQL integrity/concurrency reviewer |
| Link/relink abuse | Bidirectional exclusion, prohibited ordinary relink, audited exceptional workflow | Deny ambiguous link; overlap/relink tests | Exceptional policy is unresolved | Project Owner, Identity security, and Audit reviewers |
| Workforce assignment abuse | Workforce-owned query; exact Organization/Branch/interval; eligibility never grants capability | Deny absent/ambiguous; temporal/contract tests | Temporary duration is unresolved | Workforce contract and Identity security reviewers |
| Concurrent assignment changes | DB constraints, optimistic lock, stable lock order, revalidation before mutation commit | One writer fails/retries; race tests | Exact lock plan awaits mutation design | PostgreSQL integrity/concurrency reviewer |
| Partial cross-context workflow | Authorization requires all independent current facts; durable workflow later | Partial state denies; failure-point tests | Workflow owner/state is unresolved | Architecture/DDD, Identity, and Workforce reviewers |
| Session theft/replay | Opaque verifier, expiry/revocation, MFA for manager | Authentication/assurance deny; existing and new regression tests | Device/reauth rules are unresolved | Identity security reviewer |
| Step-up proof replay | Session+action+canonical-fingerprint binding, nonce/one-use state | Deny replay/changed request | Design is excluded until exact parameters/provider review | Identity security reviewer |
| Credential/Session/target change | Version/evidence binding and invalidation | Deny stale proof; invalidation tests | Invalidation event matrix is unresolved | Identity security reviewer |
| MFA recovery abuse | Owner-controlled recovery, reviewed fallback, Session revocation | Fail closed; recovery abuse tests | Provider/fallback and runbook are unresolved | Identity security reviewer |
| Owner lockout | Separately approved succession/recovery; one effective Owner invariant | Refuse unsafe transition | Succession policy is unresolved | Project Owner and Identity security reviewer |
| Foreign persistence access | Packwerk plus architecture spec; only published Application Interface | Build/check fails | Static checks cannot stop raw SQL | Architecture/DDD reviewer |
| Audit omission/spoofing | Mutations disabled until exact producer contract; trusted actor evidence | No mutation success without approved append later | Independent Audit review is incomplete | Audit workstream owner and qualified external reviewer |
| DB integrity bypass | Named FK/check/exclusion constraints and restricted runtime DB role | Database rejects; direct SQL tests | Role separation/DDL privilege requires operational evidence | PostgreSQL security/integrity reviewer |
| Organization/Workforce provider failure | Closed result types; unknown/unavailable/inconsistent deny | Dependency-unavailable denial; fault tests | Availability and monitoring policy remain later work | Organization, Workforce, and operational reviewers |

No test plan can independently establish security. The Owner must assess the evidence or explicitly delegate review to people with Identity/security, database/concurrency, and context-contract competence. External independent review remains available and may be made a specific condition, but Codex-assisted review is not independent review.

## 12. Test and verification matrix

### 12.1 B1 required tests

| Exact test file / command | Behavior proved | Existing/new |
|---|---|---|
| `backend/spec/domains/organization/application/queries/resolve_branch_ancestry_spec.rb` | Typed input, all result states, sanitized unexpected failures | New |
| `backend/spec/domains/organization/infrastructure/persistence/active_record_branch_ancestry_reader_spec.rb` | Exact join, missing/inconsistent/unavailable results, Organization isolation | New |
| `backend/spec/domains/identity/domain/pos_capability_policy_spec.rb` | Exact 11 identifiers, role mapping, no wildcard/prefix/free string | New |
| `backend/spec/domains/identity/domain/authorization_evidence_spec.rb` | Immutability and `[from, until)` evaluation | New |
| `backend/spec/domains/identity/application/authorize_business_operation_spec.rb` | Owner/no-Employee, non-Owner triple predicate, Branch Manager Session MFA, all denial/failure paths, and four explicitly spec-local deferred-evidence Adapters | New |
| `backend/spec/domains/identity/infrastructure/adapters/organization_branch_scope_adapter_spec.rb` | Foreign-contract mapping and sanitized failure | New |
| `backend/spec/architecture/pos_authorization_dependency_spec.rb` | No Domain/Application framework dependency, foreign Infrastructure access, Pundit in Application, production caller/composition/deferred Adapter, route/policy/job/callback/feature-flag activation, eager-load activation, or production require of spec/test support | New |
| `backend/spec/domains/identity/application/authorize_spec.rb` | Existing self-session authorization unchanged; all POS capability objects and implicit/duck-typed cross-use rejected | Existing regression, modified test only |
| `backend/spec/domains/identity/application/authenticate_session_spec.rb` | Trusted-context issuance unchanged | Existing regression |
| `backend/spec/domains/identity/infrastructure/adapters/organization_scope_adapter_spec.rb` | Existing Brand ancestry Adapter unchanged | Existing regression |
| `backend/spec/architecture/i1_dependency_spec.rb` | Existing context direction and Workforce isolation | Existing regression |
| `bin/packwerk validate` and `bin/packwerk check` from `backend/` | Declared package graph and constant references | Existing commands; not run in this task |
| full `bundle exec rspec` from `backend/` | Backend regression | Existing command; not run in this task |

### 12.2 Required before later slices

| Proposed exact test location | Behavior it must prove | Slice/status |
|---|---|---|
| `backend/spec/domains/workforce/domain/employee_branch_assignment_spec.rb` | Primary/temporary kinds, half-open intervals, exact Branch eligibility, invalid interval rejection | B2 conditional |
| `backend/spec/domains/workforce/application/queries/resolve_effective_employee_branch_access_spec.rb` | All result states, authoritative evaluation time, no authorization leakage | B2 conditional |
| `backend/spec/domains/workforce/infrastructure/persistence/employee_branch_assignment_persistence_spec.rb` | Mapping/reconstitution, scoped reads, malformed state, optimistic locking | B2 conditional |
| `backend/spec/domains/workforce/infrastructure/persistence/employee_branch_assignment_concurrency_spec.rb` | Concurrent primary and duplicate-Branch overlap rejection | B2 conditional |
| `backend/spec/domains/identity/domain/role_assignment_spec.rb` | Owner/non-Owner scope, effective interval, no implicit precedence | B3 conditional |
| `backend/spec/domains/identity/domain/user_employee_link_spec.rb` | Bidirectional effective-link rules and ordinary-relink prohibition | B3 conditional |
| `backend/spec/domains/identity/infrastructure/persistence/authorization_evidence_persistence_spec.rb` | Role/link mapping, Organization scoping, malformed persisted evidence denial | B3 conditional |
| `backend/spec/domains/identity/infrastructure/persistence/authorization_evidence_concurrency_spec.rb` | Role/link overlap races and optimistic locking | B3 conditional |
| `backend/spec/integration/pos_authorization_schema_spec.rb` | Exact columns, FK/check/exclusion/index names, direct-SQL rejection | B2/B3 conditional |
| `backend/spec/integration/pos_authorization_migration_lifecycle_spec.rb` | Empty up/down, data-bearing rollback refusal/roll-forward, unrelated-schema preservation | B2/B3 conditional |
| `backend/spec/integration/pos_authorization_schema_equivalence_spec.rb` | Migration and `structure.sql` semantic parity | B2/B3 conditional |
| `backend/spec/integration/pos_authorization_contract_spec.rb` | Workforce provider and Identity consumer compatibility, every failure state fail-closed | B2/B4 conditional |
| No path frozen | Partial workflow failure at each command, commit, retry, recovery, cancel/compensate point | B5 blocked until workflow owner/path decision |
| No path frozen | Enrollment/recovery, assurance, replay, fingerprint, invalidation, rate, device, and lockout | B6 blocked until security design/path decision |
| No path frozen | Mutation is unavailable without the exact approved Audit producer and append semantics | B5 blocked by independent Audit workstream |
| No path frozen | HTTP authentication, CSRF, non-disclosure, spoofing, and resource Branch match for one named operation | B7 deferred until exact controller/route is authorized |

No application, database, Packwerk, frontend, or security test was run while preparing this document.

## 13. Audit dependency

The Organization-Level Audit Foundation currently reports `EXTERNAL_REVIEW_NOT_YET_PERFORMED` and grants no implementation or producer authority ([assessment](../research/organization_level_audit_foundation_assessment.md), [security closure](../research/organization_level_audit_security_design_closure.md)). Its confirmed empty Slice 1 has no production catalog row or producer.

B1 is independent because it is read-only, non-activating, and emits no event. B2/B3 read models may be designed separately, but no production create/end/correct/relink command may exist. B5 is blocked until the independent Audit workstream approves:

- exact Identity/Workforce producer and event type/version;
- trusted human actor/Session evidence;
- metadata and privacy limits;
- stable attempt identity and failure class;
- transaction participation and append failure semantics; and
- producer activation authority.

No interim POS producer is proposed.

## 14. Rollout, rollback, and operational controls

### 14.1 B1

- Deployment is code-only and inert: no composition caller, feature flag, endpoint, schema, job, or data.
- Fail-closed is the default result for invalid or unavailable evidence.
- Existing Sessions and self-session read behavior remain compatible.
- Rollback removes unused new Modules; the existing self-session capability registry was never modified, and no data rollback exists.
- Monitoring is limited to ordinary test/build evidence because no runtime path is introduced.
- A source comment or catalog constant is not an activation control; runtime composition and owning-use-case Adapter require later explicit authorization.

### 14.2 Later slices

- Schema deploys before code reads it; code tolerates empty relations; mutations remain absent.
- Backfill is not currently defined because no authoritative assignment/link source is approved.
- Once history rows exist, destructive migration rollback is unsafe; preserve history and roll forward.
- Privilege reductions invalidate on the next operation; manager assurance changes may require Session revocation.
- Partial workflows stay visible and non-authorizing across deployment/rollback; exact procedure waits for the workflow-owner decision.
- Feature flags, monitoring, alert thresholds, and operational runbooks are not invented here because the relevant runtime infrastructure and parameters are unapproved.

## 15. Owner-led risk acceptance and review process

| Evidence or decision source | Purpose | Current state / authority |
|---|---|---|
| Repository evidence inspection | Establish current source, spec, schema, composition, and package facts at the recorded HEAD | Prepared; inspection evidence only, not implementation proof |
| Codex-assisted internal review | Reconcile design, manifest, risks, exclusions, and required evidence | Prepared; not independent review and cannot accept risk for the Owner |
| Automated and inspection evidence | Prove the authorized implementation matches the manifest and Control Acceptance checklist | Not run for B1; required after implementation and before Control Acceptance |
| Project Owner review and risk acceptance | Decide whether to approve, condition, remediate, defer, or reject the exact B1 slice | Completed: Thanh Dat recorded `APPROVE_B1_WITH_CONDITIONS` on 2026-11-27 in `Asia/Ho_Chi_Minh (UTC+7)`; B1 only is authorized under the ballot conditions |
| External independent review | Supply additional Architecture/DDD, Identity security, or Organization contract assurance when available or specifically required by the Owner | Optional for B1 unless the Owner makes it an approval condition; not performed |
| Later-slice specialist review | Assess PostgreSQL/concurrency, Workforce, MFA/step-up, Audit producer, or other later concerns | Remains required where the applicable later slice or independent workstream mandates it |

Codex preparation and self-check are not independent review.

### 15.1 Optional external-review protocol and findings format

If the Owner commissions external review, three prepared tracks are available: Architecture/DDD, Identity authorization/security, and Organization contract. External review is not a universal B1 prerequisite. One qualified reviewer may cover more than one commissioned track only after declaring competence and conflicts independently for each track. Before reviewing, each reviewer must:

1. identify the track and relevant competence without inventing or relying on a title alone;
2. disclose financial, reporting-line, delivery, authorship, or other conflicts that could impair independence;
3. confirm they did not author the reviewed design or any implementation submitted as evidence; and
4. state whether they can render an independent finding or must recuse.

Every commissioned track must return a written record with:

- reviewer identity, date, track, competence basis, conflict disclosure, and authorship-independence confirmation;
- one explicit answer to every required question below;
- findings identified as `BLOCKING`, `NON_BLOCKING`, or `OBSERVATION`, each citing the exact document section or source path, the violated assertion, required correction, and closure evidence;
- a track disposition of `ACCEPT`, `ACCEPT_WITH_NON_BLOCKING_FINDINGS`, or `REJECT`; and
- an explicit statement that document review is not Gate B authorization, implementation approval, Control Acceptance, or Operational Acceptance.

Any unanswered required question, undisclosed conflict, missing independence confirmation, or `BLOCKING` finding makes that track `REJECT`. A documentation finding closes only through an inspected document revision. A future implementation finding closes only through an inspected implementation diff plus the named source, architecture-test, call-graph, or execution evidence. The design author may respond but may not self-close an external finding.

No external independent review has yet occurred. No reviewer, qualification, approval, finding, or report is implied by this package.

At intake, the Project Owner or an explicitly delegated review coordinator must give every commissioned reviewer an integrity-identified bundle. The historical R1 instructions remain usable only for the exact R1 bytes recorded in those documents. A review of R2 requires a new integrity manifest; R1 hashes must not be reused. The coordinator and reviewer must record the applicable bundle identifier, repository HEAD, Git status, and SHA-256 digest of each received file before review begins.

The required review-record destinations are:

- `docs/research/pos_2a_b1_external_review_architecture_ddd.md`;
- `docs/research/pos_2a_b1_external_review_identity_security.md`; and
- `docs/research/pos_2a_b1_external_review_organization_contract.md`.

Those future records are not created or authorized by this package. Adding them requires receipt of actual reviewer-authored reports and confirmation that their recorded bundle digests match. If any bundle document changes after intake, the bundle revision must advance and affected reviewers must state whether they re-reviewed the complete revision or only an identified correction.

An external review condition is satisfied only for the tracks the Owner explicitly requires and only when those tracks return `ACCEPT` or `ACCEPT_WITH_NON_BLOCKING_FINDINGS`, no applicable `BLOCKING` finding remains open, all required questions are answered, all independence declarations are present, and every record identifies the same bundle bytes. Cross-track findings are logged by the coordinator and routed to every affected reviewer. External review does not itself authorize Gate B or implementation; the signed Owner ballot is the sole current B1 authorization record, and no external independent review has occurred.

### 15.2 Optional track 1 — Architecture/DDD

**Required competence:** practical review experience with Layered DDD modular monoliths, dependency inversion, deep Module/Interface design, Rails constant loading/composition, and Packwerk-style package enforcement.

**Required inspection:** §§2, 5, 9, 10, 12, 14, and 17 of this package; evidence appendix §§7, 14, 19, 20, and 22; ADR-0011 and ADR-0012; the Identity, Organization, and Workforce `package.yml` files; `identity_composition.rb`; `i1_dependency_spec.rb`; and every Architecture/DDD-relevant path in §9.1.

The reviewer must answer explicitly:

1. Does `AuthorizeBusinessOperation` earn its place as a deep Module, with policy/evidence complexity localized behind one small Interface, or would deletion merely remove pass-through code?
2. Is every proposed Interface located at the owning context's Seam, supported by real variation, and free of foreign Infrastructure leakage?
3. Do all dependency directions and proposed package references comply with ADR-0011/0012 without creating a hidden Identity→Workforce Infrastructure dependency?
4. Does B1 exclude every production composition registration, caller, deferred-evidence Adapter, route, policy, job, callback, feature flag, and alternate activation path?
5. Are spec-local Adapters isolated from production loading and clearly incapable of becoming production authorization evidence?
6. Are the negative architecture tests and post-implementation call-graph/eager-load checks sufficient without treating Ruby visibility, comments, autoloadability, or Packwerk as runtime security controls?

**Reject if:** any production activation path is included or implied; a deferred Interface has a production Adapter; test support can load into production; business rules escape into Presentation/composition; a context imports foreign Infrastructure; a proposed Seam is speculative/pass-through; or non-activation relies only on static visibility/package declarations.

**Closure evidence:** exact revised manifest/design sections for documentation findings; later, the complete authorized diff, negative architecture-test source/results, Packwerk results, production eager-load and reference graph, route/composition inspection, and proof that test-support constants are absent from production require paths.

### 15.3 Optional track 2 — Identity authorization/security

**Required competence:** practical authorization and authentication threat review in Ruby/Rails, capability-based access control, server-side Session trust, fail-closed evidence evaluation, and MFA assurance modeling.

**Required inspection:** §§3.1–3.2, 4, 5.1, 6.2–6.3, 9.1, 11, 12.1, 16, and 17 of this package; evidence appendix §§3, 9, 14–17, 19, and 20; `trusted_authorization_context.rb`, `authenticate_session.rb`, `capability_identifier.rb`, `authorization_request.rb`, `authorize.rb`, their focused specs and call sites, and the proposed Identity paths in §9.1.

The reviewer must answer explicitly:

1. Can only verified server-side Session evidence issue the trusted User/Organization/Session context, with no client-supplied role, Branch, capability, or assurance authority?
2. Is `PosCapability` a closed type isolated from `CapabilityIdentifier` and self-session `Authorize`, rejecting arbitrary strings, implicit conversion, shared registries, duck typing, prefixes, and wildcards?
3. Does the complete capability/role/scope/assurance matrix match Gate A, keep Owner and exact-Branch non-Owner requirements distinct, and prevent Staff from inheriting manager-only capabilities?
4. Are `ALLOW_IN_POLICY`, production evidence, and activation unambiguously distinct, with every B1 operation still non-activatable?
5. Does the fail-closed evaluation reject missing, ambiguous, stale, cross-Organization, cross-Branch, unavailable, malformed, or conflicting evidence without disclosing foreign existence?
6. Is `SessionMfaAssurance` limited to exact Branch Manager Session MFA satisfaction without pre-deciding step-up, request fingerprints, replay, provider/fallback, numeric parameters, device trust, recovery, invalidation, or PIN equivalence?

**Reject if:** client-derived authority can enter the trusted context; either capability type accepts or converts to the other; matrix cases are missing or broader than Gate A; Staff inherits manager authority; policy allow is described as production permission; evidence failure can allow or disclose; the abstract MFA Interface is treated as implemented assurance; or OD-06/07 is implicitly resolved.

**Closure evidence:** corrected contract/matrix/threat-model text for documentation findings; later, exact source diff and exhaustive table-driven, forged-context, cross-type, fail-closed, non-disclosure, and existing self-session regression results. Provider, replay, recovery, and numeric evidence cannot close in B1 because those designs remain excluded.

### 15.4 Optional track 3 — Organization contract

**Required competence:** practical Rails/PostgreSQL data-contract review, FK/PK and join semantics, Layered DDD published Application Interfaces, Adapter failure mapping, and cross-context contract testing.

**Required inspection:** §§3.1, 5.1, 6.1, 9.1, 11, and 12.1 of this package; evidence appendix §§4, 6, 14, 18–20, and 22; the reference-foundation migration and current `structure.sql`; Branch/Brand records; existing Brand ancestry contracts/query/reader/Adapter and provider/consumer specs; Identity's existing Organization Adapter; and every proposed Organization/Identity Branch-scope path in §9.1.

The reviewer must answer explicitly:

1. Does the published Branch ancestry Interface preserve Organization ownership and expose only typed Branch/Brand/Organization evidence rather than Active Record objects?
2. Do the reader/query/consumer distinguish `not_found`, `invalid`, `inconsistent`, `unavailable`, cross-Organization denial, and sanitized unexpected failure without collapsing partial ancestry into success?
3. Does the proposed left join detect missing Brand or Organization rows that ordinary enforced FKs prevent, while accurately attributing committed integrity to current FK/PK constraints rather than to the query?
4. Are duplicate/ambiguous, malformed, provider-unavailable, and unexpected-Adapter cases specified and testable at both provider and consumer sides?
5. Does the package avoid claiming that a statement-consistent joined read establishes future Employee/Branch or assignment/Branch Organization integrity?

**Reject if:** Identity reads Organization Infrastructure directly; partial/malformed ancestry can resolve successfully; missing parent rows become ordinary `not_found`; raw database errors or foreign existence escape; query consistency is overstated as relational or cross-context integrity; or any result-classification row lacks provider and consumer test coverage.

**Closure evidence:** corrected Interface/result matrix for documentation findings; later, the exact query/Adapter diff, SQL/join inspection, current constraint evidence, and provider/consumer tests covering every §6.1 classification and sanitized unexpected failure.

### 15.5 Owner Risk Acceptance decision gate

The [Owner Risk Acceptance Ballot](after_four_pos_milestone_2a_gate_b_owner_risk_acceptance_ballot.md) is the decision instrument for B1. Before choosing an approval option, the Owner must review:

- the exact 37-path §9.1 manifest and explicit exclusions;
- the complete categorized risk register and every `UNKNOWN` likelihood;
- the non-negotiable safety boundaries in §15.6;
- the internal Control Acceptance checklist and rollback evidence required after implementation;
- the seven unresolved decisions in §16 and their slice classifications;
- the consequences of proceeding without external review; and
- any internal or external findings the Owner chooses to require as conditions.

Owner risk acceptance is a governance decision under uncertainty. It is not independent verification, does not prove a control is implemented, and cannot waive a non-negotiable boundary. At the original authorization point, the Owner recorded `APPROVE_B1_WITH_CONDITIONS`; `GATE_B_B1_AUTHORIZED_WITH_CONDITIONS` and `IMPLEMENTATION_NOT_STARTED` were then binding concurrently. The dated post-implementation reconciliation above and the ballot's append-only addendum record the later implementation completion, technical evidence and separate Owner Control Acceptance without rewriting that original decision.

When authorized B1 implementation begins, Control Acceptance remains a separate mandatory gate. Test success supplies evidence but does not itself record acceptance. Operational Acceptance and every production activation remain outside B1.

### 15.6 Non-negotiable B1 safety boundaries

The following may not be accepted as residual risk. Failure to preserve any item blocks B1:

1. No client-supplied User, Organization, Branch, role, or capability is authoritative identity evidence.
2. `TrustedAuthorizationContext` remains the authority for the authenticated actor.
3. Existing self-session `CapabilityIdentifier` and `Authorize` behavior remains unchanged.
4. POS capabilities remain a separate closed type.
5. Unknown or unavailable authorization evidence fails closed.
6. Owner authorization does not bypass owning Domain business rules.
7. Non-Owner Branch access requires a valid role and effective Employee Branch eligibility.
8. Branch Manager Session MFA remains required according to Gate A.
9. Action-level step-up remains unimplemented and unauthorized until separately decided.
10. Test-only Adapters and results must not become production authorization evidence.
11. No assignment/link mutation producer exists until the independent Audit workstream approves the exact producer contract.
12. No schema or migration changes occur without separate exact authorization.
13. B1 changes no cash or Payment behavior.
14. B1 activates no bank-transfer capability.

The ballot supplies the exact internal Control Acceptance checklist. No checklist item is represented as passed before an authorized implementation and its evidence exist.

## 16. Unresolved Owner decisions and blocking design choices

| ID | Required decision | B1 classification | Required before |
|---|---|---|---|
| `POS-2A-B-OD-01` | Maximum temporary-assignment duration policy, including whether no fixed maximum is permitted | `NOT_REQUIRED_FOR_B1` | Workforce schema/B2 |
| `POS-2A-B-OD-02` | Owner succession, recovery, emergency replacement, and Organization-lockout prevention workflow | `NOT_REQUIRED_FOR_B1` | Role schema/mutations/B3/B5 |
| `POS-2A-B-OD-03` | Correction, replacement, and exceptional User–Employee relinking authority and semantics | `NOT_REQUIRED_FOR_B1` | Link schema/mutations/B3/B5 |
| `POS-2A-B-OD-04` | Owning Module and durable state model for cross-context provisioning, plus cancellation/compensation semantics | `NOT_REQUIRED_FOR_B1` | B5; no file path can be frozen |
| `POS-2A-B-OD-05` | Whether DB integrity uses reviewed composite FKs/unique keys, triggers, or another mechanism for User/Employee/Branch Organization consistency | `NOT_REQUIRED_FOR_B1` | B2/B3 migrations |
| `POS-2A-B-OD-06` | MFA provider/fallback, numeric freshness/retry/rate/device/recovery parameters, and exact invalidation matrix | `NOT_REQUIRED_FOR_B1` | B6 and manager activation |
| `POS-2A-B-OD-07` | Exact action-level step-up matrix and per-action canonical request-fingerprint contract | `NOT_REQUIRED_FOR_B1` | Future sensitive actions/B6/B7 |

All seven are `NOT_REQUIRED_FOR_B1` only because B1 remains non-activating, uses no production deferred-evidence Adapter, performs no mutation, and introduces no schema. Each is `REQUIRED_BEFORE_LATER_SLICE` at the point named above. If B1 scope expands into any affected capability, the applicable decision becomes `BLOCKS_B1`; risk acceptance cannot silently absorb that expansion.

Audit producer decisions are independently governed and are not relabeled as POS Owner decisions.

## 17. Residual risks

- B1 can prove policy behavior only with test Adapters for missing evidence providers; it is intentionally non-operational.
- Ruby visibility and Packwerk are not a security sandbox against arbitrary compromised runtime code.
- Organization/Branch consistency across future assignment tables lacks an approved physical enforcement mechanism.
- Effective-time correctness depends on authoritative clock handling and exact database constraints not included in B1.
- Full manager operation cannot exist without implemented MFA assurance, specialist security evidence, and explicit Owner acceptance; external review may be required by the Owner for that later slice.
- Assignment/link administration cannot exist without approved Audit evidence and workflow semantics.
- Existing root `AuditEvent` writers do not provide the required POS assignment producer contract.
- No production backfill source for Role Assignment, User–Employee link, or Employee Branch Assignment is approved.

## 18. Owner Risk Acceptance ballot

The [Owner Risk Acceptance Ballot](after_four_pos_milestone_2a_gate_b_owner_risk_acceptance_ballot.md) records the exact B1 scope, risks, non-negotiable boundaries, internal Control Acceptance evidence, rollback approach, unresolved decisions, and consequences of proceeding without external review.

The ballot records the completed Owner decision `APPROVE_B1_WITH_CONDITIONS`. The available Owner choices were:

- `APPROVE_B1_WITH_RECORDED_RISKS`;
- `APPROVE_B1_WITH_CONDITIONS`;
- `REQUEST_REMEDIATION`;
- `DEFER_B1`; and
- `REJECT_B1`.

Thanh Dat explicitly recorded the decision on 2026-11-27 in `Asia/Ho_Chi_Minh (UTC+7)` with the attestation: “I approve POS-2A B1 with conditions under ballot R2, and accept the recorded residual risks and conditions.” The authorization remains limited to the 37 controlled entries in §9.1 with their declared 35-new / one-protected / one-narrowly-modifiable disposition. It cannot waive §15.6, add a migration/schema/package/composition/HTTP/frontend/Audit/mutation/activation path, bypass post-implementation Control Acceptance, authorize B2, or grant deployment or production use.

## 19. Final status

`OWNER_RISK_ACCEPTANCE_RECORDED`

`GATE_A_APPROVED`

`GATE_B_B1_AUTHORIZED_WITH_CONDITIONS`

`B1_IMPLEMENTATION_COMPLETED_WITHIN_EXACT_37_ENTRY_ATTRIBUTION`

`OWNER_CONTROL_ACCEPTANCE_GRANTED_WITH_RECORDED_EXCEPTIONS`

`RUNTIME_ACTIVATION_NOT_AUTHORIZED`

`OPERATIONAL_ACCEPTANCE_NOT_GRANTED`

`DEPLOYMENT_NOT_AUTHORIZED`

`PRODUCTION_AUTHORIZATION_NOT_GRANTED`

The exact B1-attributable implementation was completed under the signed ballot conditions and 37-entry controlled manifest, and the Owner later granted Control Acceptance with the recorded exceptions. Runtime activation, Operational Acceptance, deployment and production use remain unauthorized. B2 has exact-specification approval with recorded limitations only; B2 implementation and every downstream B2 activity remain separately unauthorized.
