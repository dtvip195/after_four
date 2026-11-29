# AFTER FOUR — POS Milestone 2A Gate B Repository Evidence

**Document status:** ACTIVE

**Inspected:** 2026-11-27

**Branch:** `development`

**HEAD:** `7efb60b028de02126e8fc01762203f385005019e`

**External review bundle:** `POS-2A-B1-EXTERNAL-REVIEW-2026-11-27-R1`

**Purpose:** Primary-source implementation evidence for preparation of the POS Milestone 2A Gate B bounded implementation authorization package.

**Current Owner decision:** `APPROVE_B1_WITH_CONDITIONS` — Thanh Dat — 2026-11-27 — `Asia/Ho_Chi_Minh (UTC+7)`

**Current Gate status:** `GATE_B_B1_AUTHORIZED_WITH_CONDITIONS`

**Owner attestation:** I approve POS-2A B1 with conditions under ballot R2, and accept the recorded residual risks and conditions.

**Authority:** Read-only evidence. This document does not itself authorize change; the signed [Owner Risk Acceptance Ballot](../architecture/after_four_pos_milestone_2a_gate_b_owner_risk_acceptance_ballot.md) separately authorizes only the exact B1 controlled manifest under its recorded conditions. No Commercial work, schema, migration, package, endpoint, Audit producer, production runtime activation, deployment, production use, B2, or later-slice authority exists.

> **Historical evidence boundary:** This document records the pre-implementation B1 repository baseline. B1 was subsequently implemented in commit `8c217654c99688ad79f6e077e4c410ca0c601b14`, internally reviewed, and accepted by the Owner as `APPROVE_WITH_RECORDED_EXCEPTIONS` for the exact B1 attribution. Use the canonical POS status and the append-only ballot addendum for current governance state. This historical report grants no B2, activation, deployment or production authority.

## 1. Classification

| Classification | Meaning in this evidence record |
|---|---|
| `IMPLEMENTED_VERIFIED` | Source and focused specs exist at this HEAD. This does not claim newly executed tests. |
| `IMPLEMENTED_INSUFFICIENT` | A related implementation exists but does not satisfy the approved POS-2A design. |
| `DESIGNED_NOT_IMPLEMENTED` | An approved or proposed design exists, but corresponding source/schema was not found. |
| `MISSING` | Neither an implementation nor an approved executable Interface was found in the inspected repository scope. |
| `OWNER_DECISION_REQUIRED` | Gate A deliberately leaves a policy value unresolved. |
| `INDEPENDENT_WORKSTREAM_BLOCKED` | Activation depends on the separately governed Organization-Level Audit workstream. |
| `INDEPENDENT_REVIEW_REQUIRED` | Security or architecture review remains required and is not claimed complete. |

No test suite, migration, database, Packwerk, or security command was run for this research task. “Verified” below means verified by inspection of current primary source and existing test definitions.

## 2. Evidence summary

| Capability | Classification | Current evidence | Gate B consequence |
|---|---|---|---|
| Opaque server-side Identity Session | `IMPLEMENTED_VERIFIED` | Session issue/authenticate/revoke and 30-minute idle/12-hour absolute expiry exist. | Reuse the existing Session Module and trusted-context issuance seam. |
| Trusted Authorization Context | `IMPLEMENTED_VERIFIED` | Privately issued immutable User/Organization/Session evidence exists. | Do not add roles, Branches, or capabilities as cached client-derived context fields. |
| Capability registry and authorization | `IMPLEMENTED_INSUFFICIENT` | Only `identity.session.read_self` exists; authorization supports only own Session read. | POS capabilities and current-state evidence evaluation require new authorized Identity Application implementation. |
| Organization Brand ancestry | `IMPLEMENTED_VERIFIED` | Organization publishes typed Brand→Organization ancestry with sanitized failure states; Identity owns an Adapter. | Reuse the established cross-context Interface/Adapter pattern. |
| Organization Branch ancestry | `DESIGNED_NOT_IMPLEMENTED` | Branch persistence exists, but no published Branch ancestry query/contract/reader was found. | A new Organization Application Interface and provider Adapter are required before Branch authorization. |
| Workforce Employee identity | `IMPLEMENTED_VERIFIED` | Immutable Organization-scoped Employee identity, repository, schema, FK, optimistic locking, and tests exist. | Extend Workforce; do not duplicate Employee or expose its Infrastructure. |
| Employee Branch Assignment | `DESIGNED_NOT_IMPLEMENTED` | No Domain model, Application contract, repository, record, table, migration, or composition entry point exists. | Exact temporal integrity and eligibility Interface remain new work. |
| User–Employee relationship | `DESIGNED_NOT_IMPLEMENTED` | No link record/table/contract exists; current User and Employee are independent. | Add only the approved Identity-owned historical relation; do not add a nullable Employee column to User. |
| Role Assignment | `DESIGNED_NOT_IMPLEMENTED` | No assignment Domain model, contract, record, table, or migration exists. | Owner succession/emergency policy remains unresolved; mutation activation is Audit-blocked. |
| Cross-context assignment workflow | `MISSING` | No workflow owner, durable state, composition Module, or persistence mechanism exists. | A workflow owner is an architecture decision; do not assume a generic framework. |
| MFA/step-up | `DESIGNED_NOT_IMPLEMENTED` | Sessions have no factor, assurance, device, challenge, or step-up-proof fields or Modules. | Numeric/provider/fallback decisions and independent security review block executable manager/sensitive scope. |
| POS HTTP authorization | `MISSING` | Routes expose only Identity Sessions and health endpoints. | Business HTTP adapters belong to a later bounded slice unless explicitly authorized. |
| POS assignment/link audit producer | `INDEPENDENT_WORKSTREAM_BLOCKED` | No Identity/Workforce/Organization producer exists; Audit Foundation is design-only and externally unreviewed. | Mutation entry points must remain disabled. No interim producer is authorized. |

## 3. Identity implementation evidence

### 3.1 Session and authentication Module

`Identity::Infrastructure::Adapters::ActiveRecordSessionStore` implements the inward-owned `Identity::Application::Ports::SessionStore` Interface. It:

- creates an opaque cookie secret and stores only SHA-256 verifier digests;
- creates separate CSRF evidence;
- fixes idle lifetime at 30 minutes and absolute lifetime at 12 hours;
- authenticates under a row lock;
- fails for forged, revoked, idle-expired, absolute-expired, or inactive-User Sessions;
- renews idle expiry without extending absolute expiry; and
- derives `AuthenticatedActor` from server-side User and Session records.

Primary sources: [Session store Adapter](../../backend/app/contexts/identity/infrastructure/adapters/active_record_session_store.rb), [Session persistence record](../../backend/app/contexts/identity/infrastructure/persistence/authentication_session_record.rb), [session-store specs](../../backend/spec/domains/identity/infrastructure/session_store_spec.rb), and [Identity authentication migration](../../backend/db/migrate/20261126090000_create_identity_authentication_foundation.rb).

`Identity::Infrastructure::Persistence::UserRecord` is Devise-backed and Organization-scoped. It supports database authentication, recovery, locking, and timeout behavior. A password change revokes active Sessions. It has no Role Assignment, Employee link, MFA factor, PIN, or Branch association ([User record](../../backend/app/contexts/identity/infrastructure/persistence/user_record.rb)).

### 3.2 Trusted Authorization Context

`Identity::Application::Contracts::TrustedAuthorizationContext` is immutable and exposes only `user_id`, `organization_id`, and `session_id`. Ordinary construction is private and a private issuance marker distinguishes trusted values. `Identity::Application::UseCases::AuthenticateSession` issues it only from an `AuthenticatedActor` returned through the configured Session Store Interface ([trusted context](../../backend/app/contexts/identity/application/contracts/trusted_authorization_context.rb), [authentication use case](../../backend/app/contexts/identity/application/use_cases/authenticate_session.rb), [focused spec](../../backend/spec/domains/identity/application/authenticate_session_spec.rb)).

The HTTP concern derives this context from the server-side cookie and never accepts actor, Organization, role, Branch, or capability authority from request parameters ([Identity session concern](../../backend/app/controllers/concerns/identity_session_authentication.rb)).

### 3.3 Current capability and authorization depth

`Identity::Application::Contracts::CapabilityIdentifier` contains exactly one registered value: `identity.session.read_self`. Its constructor is private and unknown values resolve to `nil` ([capability contract](../../backend/app/contexts/identity/application/contracts/capability_identifier.rb)).

`Identity::Application::UseCases::Authorize` accepts only a trusted context and `AuthorizationRequest`; it permits only the registered self-session capability when Organization, User, and Session match and Branch is absent. Every other capability and every Branch-scoped request fails closed ([authorization use case](../../backend/app/contexts/identity/application/use_cases/authorize.rb), [authorization spec](../../backend/spec/domains/identity/application/authorize_spec.rb)).

This implementation proves the trust seam and deny-by-default behavior, but it is insufficient for POS authorization. It has no current-state Role Assignment reader, User–Employee link reader, Workforce eligibility Adapter, Branch ancestry Adapter, role/capability matrix, or assurance evaluator.

### 3.4 Composition and HTTP

`IdentityComposition` wires credential authentication, Session Store, Session authentication, sign-in/out, self-session authorization, and self-session read. It does not wire Organization ancestry, Workforce eligibility, Role Assignment, User–Employee linkage, MFA, step-up, or an assignment workflow ([Identity composition root](../../backend/app/composition/identity_composition.rb)).

`Identity::SessionPolicy` is a thin Pundit Adapter that calls Identity Application authorization. The only business-facing route is the Session resource under `/api/v1/auth/session`; no POS authorization, assignment, or Branch endpoint exists ([Session policy](../../backend/app/policies/identity/session_policy.rb), [Session controller](../../backend/app/controllers/api/v1/auth/sessions_controller.rb), [routes](../../backend/config/routes.rb)).

## 4. Organization implementation evidence

### 4.1 Reference foundation

Organization, Brand, and Branch tables are implemented with UUID primary keys, restrictive parent foreign keys, nonblank checks, optimistic-lock columns, and indexes. The Branch relation is physically Branch→Brand→Organization ([reference migration](../../backend/db/migrate/20261115200000_create_reference_foundation.rb), [current structure](../../backend/db/structure.sql)).

### 4.2 Existing published Application Interface

Organization currently publishes Brand ancestry, not Branch ancestry:

- `Organization::Application::Queries::ResolveBrandAncestry` validates a typed `BrandReference` and returns a closed result.
- `ResolveBrandAncestryResult` distinguishes `resolved`, `not_found`, `invalid`, `inconsistent`, and `unavailable`.
- `BrandAncestryReader` is the inward-owned persistence Interface.
- `ActiveRecordBrandAncestryReader` is the Infrastructure Adapter and maps timeout/connection failures to an opaque safe failure reference.
- `Identity::Infrastructure::Adapters::OrganizationScopeAdapter` translates the Organization result into Identity-owned evidence without referencing Organization Infrastructure.

Primary sources: [published query](../../backend/app/contexts/organization/application/queries/resolve_brand_ancestry.rb), [result contract](../../backend/app/contexts/organization/application/contracts/resolve_brand_ancestry_result.rb), [reader Interface](../../backend/app/contexts/organization/application/ports/brand_ancestry_reader.rb), [reader Adapter](../../backend/app/contexts/organization/infrastructure/persistence/active_record_brand_ancestry_reader.rb), [Identity Adapter](../../backend/app/contexts/identity/infrastructure/adapters/organization_scope_adapter.rb), [provider specs](../../backend/spec/domains/organization/application/queries/resolve_brand_ancestry_spec.rb), and [consumer Adapter specs](../../backend/spec/domains/identity/infrastructure/adapters/organization_scope_adapter_spec.rb).

No `ResolveBranchAncestry` query, Branch ancestry contract, reader Interface, Identity Branch Adapter, or provider/consumer contract spec was found. The physical Branch record is not a published Application Interface and must not be queried by Identity.

## 5. Workforce implementation evidence

### 5.1 Employee identity Module

`Workforce::Domain::Aggregates::Employee` is an immutable Organization-scoped identity with typed `EmployeeId`, typed `OrganizationReference`, and nonnegative optimistic-lock version. It deliberately has no status, User, or Branch state ([Employee aggregate](../../backend/app/contexts/workforce/domain/aggregates/employee.rb), [Domain specs](../../backend/spec/domains/workforce/domain/employee_spec.rb)).

`Workforce::Application::Ports::EmployeeRepository` exposes `add` and Organization-scoped `find`. `ActiveRecordEmployeeRepository` and `EmployeeMapper` are Infrastructure Adapters. No composition root exposes a general production Employee write workflow ([repository Interface](../../backend/app/contexts/workforce/application/ports/employee_repository.rb), [repository Adapter](../../backend/app/contexts/workforce/infrastructure/persistence/active_record_employee_repository.rb), [mapper](../../backend/app/contexts/workforce/infrastructure/persistence/employee_mapper.rb), [persistence specs](../../backend/spec/domains/workforce/infrastructure/employee_persistence_spec.rb)).

The `employees` table contains only `id`, `organization_id`, `lock_version`, and timestamps. It has a restrictive Organization FK, Organization index, and nonnegative-lock check. Existing specs cover schema details, scoped lookup, duplicate identity, FK restriction, optimistic locking, transaction rollback, and migration down/up parity ([Workforce migration](../../backend/db/migrate/20261126120000_create_workforce_employee_foundation.rb), [schema specs](../../backend/spec/domains/workforce/infrastructure/employee_schema_spec.rb), [migration lifecycle spec](../../backend/spec/integration/workforce_employee_migration_lifecycle_spec.rb)).

### 5.2 Missing assignment and eligibility capability

No Employee Branch Assignment aggregate/entity/value object, effective-eligibility Application contract/query, assignment repository, mapper, record, table, migration, command, composition root, or HTTP Adapter exists. The current Employee repository does not satisfy the cross-context eligibility Interface approved by Gate A.

## 6. Physical persistence evidence and gaps

### 6.1 Existing relevant relations

| Relation | Owner | Current relevant facts |
|---|---|---|
| `organizations` | Organization | UUID identity, name, lock version, timestamps. |
| `brands` | Organization | Required Organization FK and lock version. |
| `branches` | Organization | Required Brand FK, timezone, lock version. |
| `users` | Identity | Required Organization FK, username/email/status, Devise credential/lock fields, lock version. |
| `authentication_sessions` | Identity | Required User FK, opaque and CSRF verifier digests, authenticated/last-seen/idle/absolute times, optional revocation, lock version. |
| `employees` | Workforce | Required Organization FK, lock version, timestamps. |

Sources: [reference migration](../../backend/db/migrate/20261115200000_create_reference_foundation.rb), [Identity migration](../../backend/db/migrate/20261126090000_create_identity_authentication_foundation.rb), [Workforce migration](../../backend/db/migrate/20261126120000_create_workforce_employee_foundation.rb), and [current `structure.sql`](../../backend/db/structure.sql).

### 6.2 Absent relations and columns

At this HEAD there is no table for:

- Identity Role Assignments;
- Identity User–Employee links;
- Workforce Employee Branch Assignments;
- a cross-context assignment workflow;
- MFA factors or enrollments;
- step-up challenges/proofs; or
- POS device enrollment/trust.

There is no `employee_id` column on `users`, and none should be added as a shortcut under the approved Gate A design.

The database has no temporal-overlap exclusion constraints for the approved assignments/link because those relations do not exist. Application validation alone therefore cannot satisfy Gate A's concurrency requirements.

## 7. Packwerk and dependency evidence

| Package | Current strict dependencies | Consequence |
|---|---|---|
| `app/contexts/organization` | root only | Organization does not depend on Identity or Workforce. |
| `app/contexts/workforce` | root only | Workforce does not depend on Identity or Organization internals. |
| `app/contexts/identity` | root and Organization | Existing Identity→Organization dependency supports the Brand ancestry Adapter; no Workforce dependency is declared. |
| `app/contexts/platform` | none declared | Platform contains only database-readiness implementation; no Audit Evidence implementation exists. |

Sources: [Organization package](../../backend/app/contexts/organization/package.yml), [Workforce package](../../backend/app/contexts/workforce/package.yml), [Identity package](../../backend/app/contexts/identity/package.yml), and [Platform package](../../backend/app/contexts/platform/package.yml).

The architecture spec enforces framework-independent Application/Domain layers, prevents cross-context persistence access, requires inward-owned ports, keeps Identity behind future Workforce Application contracts, confirms Workforce is root-only, detects Membership/Employee-write shortcuts, and keeps Pundit at the HTTP edge ([I1 dependency spec](../../backend/spec/architecture/i1_dependency_spec.rb)).

A future Identity dependency on Workforce is not currently permitted by `package.yml`. If a Gate B package proposes it, the exact package manifest modification and Application-only dependency must be explicitly authorized; direct Workforce Infrastructure access remains prohibited.

## 8. Audit evidence and independent-workstream dependency

### 8.1 Existing legacy audit implementation

The root `AuditEvent` model and `audit_events` table are Branch-scoped legacy facilities. The model prevents ordinary update/destroy callbacks, while a database trigger prevents ordinary UPDATE/DELETE. The relation has no Organization-level producer contract suitable for POS-2A assignment/link mutations ([legacy model](../../backend/app/models/audit_event.rb), [current structure](../../backend/db/structure.sql), [Audit Foundation assessment](organization_level_audit_foundation_assessment.md)).

No Identity, Workforce, or Organization source currently writes `AuditEvent`, and none exposes a POS-2A audit producer Interface. Adding a fourth direct root-model writer would copy a known legacy seam and is not authorized.

### 8.2 Organization-Level Audit Foundation status

The independent workstream remains design-only. Its assessment verdict is `EXTERNAL_INDEPENDENT_REVIEW_REQUIRED`, with `EXTERNAL_REVIEW_NOT_YET_PERFORMED`. The proposed first slice has an empty catalog and no producer. Its Stage 1 still requires external independent disposition before bounded implementation authorization; its first human producer additionally requires exact event/failure/metadata/temporal/trust decisions ([assessment](organization_level_audit_foundation_assessment.md), [decision package](organization_level_audit_foundation_decision_package.md), [PostgreSQL design](organization_level_audit_postgresql_design.md), [security closure prerequisite matrix](organization_level_audit_security_design_closure.md#88-authoritative-prerequisite-matrix)).

Consequently:

- read/evaluation-only POS authorization work can be designed without creating a producer;
- Role Assignment, User–Employee link, and Employee Branch Assignment mutation entry points must remain disabled;
- no interim POS producer may be added;
- no Audit Foundation document, schema, function, role, catalog, or producer is part of POS-2A Gate B; and
- activation of any audited human mutation is a separately conditioned later slice.

## 9. Existing tests and exact gaps

### 9.1 Existing focused test surfaces

| Area | Existing test source |
|---|---|
| Trusted context issuance | [`authenticate_session_spec.rb`](../../backend/spec/domains/identity/application/authenticate_session_spec.rb) |
| Self-session authorization and fail-closed input | [`authorize_spec.rb`](../../backend/spec/domains/identity/application/authorize_spec.rb) |
| Session issue/expiry/revocation/CSRF | [`session_store_spec.rb`](../../backend/spec/domains/identity/infrastructure/session_store_spec.rb) |
| Session HTTP behavior | [`identity_sessions_spec.rb`](../../backend/spec/requests/identity_sessions_spec.rb) |
| Organization Brand ancestry provider contract | [`resolve_brand_ancestry_spec.rb`](../../backend/spec/domains/organization/application/queries/resolve_brand_ancestry_spec.rb) |
| Identity Organization Adapter mapping | [`organization_scope_adapter_spec.rb`](../../backend/spec/domains/identity/infrastructure/adapters/organization_scope_adapter_spec.rb) |
| Architecture/Packwerk-shaped dependency rules | [`i1_dependency_spec.rb`](../../backend/spec/architecture/i1_dependency_spec.rb) |
| Employee Domain identity | [`employee_spec.rb`](../../backend/spec/domains/workforce/domain/employee_spec.rb) |
| Employee persistence and concurrency | [`employee_persistence_spec.rb`](../../backend/spec/domains/workforce/infrastructure/employee_persistence_spec.rb) |
| Employee PostgreSQL schema | [`employee_schema_spec.rb`](../../backend/spec/domains/workforce/infrastructure/employee_schema_spec.rb) |
| Employee migration lifecycle | [`workforce_employee_migration_lifecycle_spec.rb`](../../backend/spec/integration/workforce_employee_migration_lifecycle_spec.rb) |

### 9.2 Missing required test surfaces

No current test covers:

- the approved POS capability catalog or role matrix;
- Owner versus Branch-scoped authorization;
- effective Role Assignment boundaries, overlap, revocation, or concurrency;
- effective User–Employee link boundaries or bidirectional uniqueness;
- Employee Branch Assignment primary/temporary overlap and eligibility;
- Organization Branch ancestry provider/consumer contracts;
- Workforce eligibility provider/consumer contracts;
- fail-closed cross-context evidence combinations;
- partial assignment workflow state, retry, recovery, or compensation;
- Branch Manager MFA;
- step-up Session/action/request-fingerprint binding, replay, or invalidation;
- assignment/link audit prerequisites; or
- POS business HTTP authorization.

These are new planned tests, not existing passing evidence.

## 10. Verified implementation inventory for manifest preparation

The following exact existing paths are relevant modification or reuse candidates. Inclusion in this inventory is not implementation authorization.

| Path | Status | Current responsibility |
|---|---|---|
| `backend/app/contexts/identity/application/contracts/trusted_authorization_context.rb` | Existing | Trusted User/Organization/Session evidence. |
| `backend/app/contexts/identity/application/contracts/capability_identifier.rb` | Existing | Single self-session capability registry. |
| `backend/app/contexts/identity/application/contracts/authorization_request.rb` | Existing | Current authorization request shape. |
| `backend/app/contexts/identity/application/use_cases/authorize.rb` | Existing | Self-session-only decision. |
| `backend/app/contexts/identity/infrastructure/adapters/active_record_session_store.rb` | Existing | Opaque Session persistence Adapter. |
| `backend/app/contexts/identity/infrastructure/persistence/user_record.rb` | Existing | Devise User persistence. |
| `backend/app/contexts/identity/infrastructure/persistence/authentication_session_record.rb` | Existing | Session persistence record. |
| `backend/app/contexts/identity/infrastructure/adapters/organization_scope_adapter.rb` | Existing | Brand ancestry consumer Adapter. |
| `backend/app/contexts/organization/application/queries/resolve_brand_ancestry.rb` | Existing | Brand ancestry published query. |
| `backend/app/contexts/organization/infrastructure/persistence/active_record_brand_ancestry_reader.rb` | Existing | Brand ancestry persistence Adapter. |
| `backend/app/contexts/workforce/domain/aggregates/employee.rb` | Existing | Employee identity aggregate. |
| `backend/app/contexts/workforce/application/ports/employee_repository.rb` | Existing | Employee repository Interface. |
| `backend/app/contexts/workforce/infrastructure/persistence/active_record_employee_repository.rb` | Existing | Employee repository Adapter. |
| `backend/app/composition/identity_composition.rb` | Existing | Identity authentication/session composition root. |
| `backend/app/contexts/identity/package.yml` | Existing | Strict root + Organization dependencies. |
| `backend/app/contexts/organization/package.yml` | Existing | Strict root-only dependency. |
| `backend/app/contexts/workforce/package.yml` | Existing | Strict root-only dependency. |
| `backend/db/migrate/20261126090000_create_identity_authentication_foundation.rb` | Existing migration | User and Session foundation. Do not modify an applied migration. |
| `backend/db/migrate/20261126120000_create_workforce_employee_foundation.rb` | Existing migration | Employee identity foundation. Do not modify an applied migration. |
| `backend/db/structure.sql` | Existing generated schema | Must change only through separately authorized migrations. |

No exact new source or migration path is established by current implementation. A Gate B package may propose exact paths, but must label them `new`, keep responsibilities in their owning layers, and separately list every migration. It must not use wildcards or imply authority over an entire context.

## 11. Findings that constrain a safe Gate B proposal

1. The current trusted Session context and deny-by-default authorization seam are reusable and should be deepened rather than replaced.
2. Organization's Brand ancestry Module demonstrates the correct published Application Interface and Identity-owned Adapter pattern; Branch ancestry is still missing.
3. Workforce Employee is intentionally minimal. Employee Branch Assignment must be a new Workforce-owned capability, not fields added to Employee or Identity.
4. The approved authorization decision depends on current Identity and Workforce evidence, so the capability catalog alone cannot safely activate any POS operation.
5. Owner succession/emergency replacement, temporary-assignment maximum duration, exact MFA fallback/provider/numerics, and some workflow ownership remain unresolved. Mutation and manager-assurance slices cannot be represented as unconditional implementation-ready scope.
6. The independent Audit workstream prevents activation of assignment/link mutation entry points and supplies no approved producer.
7. A smaller first Gate B limited to published read contracts, fail-closed evaluation contracts, and non-executable catalog definitions may be reviewable, but it cannot claim operational Branch authorization until required evidence exists.
8. Any Identity→Workforce dependency, schema relation, composition workflow owner, or HTTP Adapter must be named exactly and separately authorized.

## 12. Initial evidence verdict

`REPOSITORY_EVIDENCE_COMPLETE_FOR_GATE_B_PACKAGE_PREPARATION`

The repository supports an exact bounded proposal, but not an unconditional authorization of every Gate A design area. Audit-dependent mutations, unresolved Owner policies, and MFA/step-up provider/numeric decisions must remain conditional or excluded. No implementation has started.

## 13. Remediation verification baseline

| Item | Observed value |
|---|---|
| Branch | `development` |
| HEAD | `7efb60b028de02126e8fc01762203f385005019e` |
| Initial tracked change | `docs/architecture/after_four_pos_business_features_status.md` modified by the POS Gate B package-preparation task |
| Initial POS untracked files | Gate B package and this evidence appendix |
| Concurrent unrelated file | `docs/research/organization_level_audit_executable_acceptance_authorization_package.md`; preserved and not inspected as authority or modified |
| Staged files | None |
| Relevant-path conflict | None detected before verification |

The three POS documents were already owned by this workstream. No source, spec, migration, schema, package, composition, route, policy, frontend, runtime, or Audit Foundation file was edited.

## 14. Finding A — B1 non-activation and production reachability

### 14.1 Current repository reachability

At the inspected HEAD, `AuthorizeBusinessOperation`, `BusinessAuthorization`, `RoleAssignmentReader`, `UserEmployeeLinkReader`, `EmployeeBranchScope`, `SessionMfaAssurance`, and every proposed POS capability constant are absent. A bounded textual search of `backend/`, excluding temporary, log, storage, and coverage trees, found no reference to those proposed names or POS capability prefixes. This establishes absence within the searched backend text, not an exhaustive runtime or future production call graph.

Within the directly inspected `backend/app` and `backend/config` source, the current self-session call chain is narrower:

- [`IdentityComposition`](../../backend/app/composition/identity_composition.rb) constructs sign-in, Session authentication, sign-out, the existing self-session `Authorize`, and `ReadOwnSession`; it has no business-authorization registration.
- [`config/routes.rb`](../../backend/config/routes.rb) exposes only health and `/api/v1/auth/session` routes.
- [`SessionsController`](../../backend/app/controllers/api/v1/auth/sessions_controller.rb) creates only `SESSION_READ_SELF` requests.
- [`Identity::SessionPolicy`](../../backend/app/policies/identity/session_policy.rb) adapts only the existing self-session decision.
- The inspected job directory contains only the Application job base and unrelated Order-expiration job; no inspected controller, policy, job, callback, model, or composition source references a business-authorization Module.
- No production Adapter exists for the four deferred evidence Interfaces because neither the Interfaces nor Adapters exist.

This establishes the **current baseline**, not future B1 acceptance. Future unreachability remains `UNVERIFIED_FUTURE_IMPLEMENTATION` until the implemented B1 diff is inspected. Autoloadability or Ruby visibility would not prove non-activation.

### 14.2 Required B1 non-activation evidence

A future authorized B1 implementation is acceptable only if source inspection and architecture tests prove all of the following:

1. `IdentityComposition` and every other production composition root contain no construction or registration of `AuthorizeBusinessOperation`.
2. No production controller, route, Pundit policy, job, callback, model, command Adapter, or business use case references the Module, its allow result, or a factory that constructs it.
3. No production Adapter implements `RoleAssignmentReader`, `UserEmployeeLinkReader`, `EmployeeBranchScope`, or the narrowed `SessionMfaAssurance` Interface.
4. No production path can construct, receive, serialize, cache, or consume a `BusinessAuthorization` allow result.
5. No feature flag, initializer, constant lookup, generic container, callback registration, or alternate route activates the Module.
6. Application policy tests inject explicitly named test Adapters for all four deferred evidence Interfaces. Test Adapters live under spec support or inside the spec and are never required by production source.
7. Test policy results are classified as policy/contract behavior only, never production authorization evidence.

Required evidence is an implemented-diff source graph, explicit negative architecture specs, production eager-load inspection, route inspection, and test-support require inspection. Packwerk and comments are supplementary static evidence, not runtime security controls.

## 15. Finding B — preserve the self-session authorization Module

The existing [`CapabilityIdentifier`](../../backend/app/contexts/identity/application/contracts/capability_identifier.rb) is a closed self-session type:

- it registers exactly `identity.session.read_self`;
- `resolve` returns only the singleton `SESSION_READ_SELF`;
- construction is private; and
- [`Authorize`](../../backend/app/contexts/identity/application/use_cases/authorize.rb) requires object identity with that singleton before matching Organization, User, Session, and absent Branch.

The existing [authorization spec](../../backend/spec/domains/identity/application/authorize_spec.rb) verifies unknown strings resolve to `nil`, direct construction raises, Branch-scoped and unknown capabilities deny, and only the exact singleton is accepted.

Expanding this existing registry with POS values would make two Modules share an ambiguous capability type and enlarge the regression surface of self-session authorization. The safer B1 design is:

- leave `CapabilityIdentifier` unchanged;
- add a separate closed `Identity::Domain::ValueObjects::PosCapability` with exactly eleven privately registered values;
- require `BusinessAuthorizationRequest` and `PosCapabilityPolicy` to accept only `PosCapability` objects;
- never provide implicit/string conversion between the two types; and
- keep the existing self-session `AuthorizationRequest` and `Authorize` unchanged.

Future tests must prove:

1. arbitrary strings cannot construct or resolve a valid POS capability;
2. the existing self-session `Authorize` rejects every `PosCapability` object;
3. POS policy rejects `SESSION_READ_SELF` and every other non-`PosCapability` value;
4. neither Module performs wildcard or prefix matching;
5. every existing self-session allow/deny case remains unchanged; and
6. no implicit conversion, shared base type, duck-typed `value` acceptance, or equality across the two capability types exists.

Tradeoff: two closed types add an explicit mapping decision for any future caller that needs both Modules. That separation is intentional locality: self-session capability meaning stays isolated from POS business policy.

## 16. Finding C — exhaustive capability/role/scope/assurance classification

The remediated package §4.2 classifies each of the eleven approved Gate A capability identifiers independently for Owner, exact-Branch Branch Manager with and without Session MFA, exact-Branch Staff, wrong-Branch non-Owner, action-level step-up, and production availability. It uses only `ALLOW_IN_POLICY`, `DENY`, and `NOT_IMPLEMENTED`.

Repository inspection provides no production POS capability registry, caller, role/assignment reader, Workforce eligibility Adapter, or MFA Adapter. Consequently, every capability is `NOT_IMPLEMENTED` in production even where the proposed policy result is `ALLOW_IN_POLICY`. The table does not infer runtime permission from design approval and does not extend cash-only policy into bank, administrative, refund, discount, void, payout, or close-period capabilities.

This is a document-level completeness check. Future policy conformance remains `UNVERIFIED_FUTURE_IMPLEMENTATION` pending a table-driven spec over all capability/role/scope/assurance combinations.

## 17. Finding D — Branch Manager Session MFA boundary

The only assurance requirement included in B1 policy design is current MFA satisfaction for the exact trusted Branch Manager Session. The remediated `SessionMfaAssurance` Interface and `SessionMfaAssuranceEvidence` contract have no action or capability argument and do not establish:

- action-level step-up or a sensitive-action matrix;
- canonical request fingerprints, nonce/one-use, or replay protection;
- provider, fallback, factor enrollment, or PIN equivalence;
- freshness, retry, rate, or lockout numbers;
- device enrollment or trust;
- recovery methods; or
- credential, Session, role, device, or target-change invalidation rules.

Those concerns remain unresolved under `POS-2A-B-OD-06/07` and later B6/B7 review. A spec-local Adapter can test the policy branch, but cannot demonstrate that MFA exists, was performed, or is trustworthy in production.

## 18. Finding E — Branch ancestry evidence and limits

### 18.1 Current relational protection

The current migration enforces:

- `branches.brand_id NOT NULL` plus restrictive `fk_branches_brand`;
- `brands.organization_id NOT NULL` plus restrictive `fk_brands_organization`;
- UUID primary keys on Branch, Brand, and Organization; and
- one parent reference per child row.

These constraints prevent a normally committed Branch with no Brand, a Brand with no Organization, and duplicate/ambiguous parent rows. Rails associations mirror the relations, but the database constraints—not the associations—provide committed relational integrity ([reference migration](../../backend/db/migrate/20261115200000_create_reference_foundation.rb), [Branch record](../../backend/app/contexts/organization/infrastructure/persistence/branch_record.rb), [Brand record](../../backend/app/contexts/organization/infrastructure/persistence/brand_record.rb)).

A single joined SQL statement provides one statement-level read under PostgreSQL semantics. It does not itself prove integrity, prevent privileged constraint bypass/corruption, or solve future Employee/Branch Organization consistency.

### 18.2 Required result classification

| Case | Current schema prevention/detection | Required `ResolveBranchAncestry` outcome |
|---|---|---|
| Branch not found | Valid state | `not_found` |
| Branch exists but joined Brand missing | Prevented in ordinary committed data by non-null restrictive FK; still detect corrupted/disabled-constraint state with left join | `inconsistent`, never `not_found` or partial result |
| Brand exists but joined Organization missing | Prevented in ordinary committed data by non-null restrictive FK; still detect corrupted/disabled-constraint state | `inconsistent` |
| Session/request Organization differs from resolved Organization | Not a provider inconsistency; authoritative ancestry may belong to another Organization | Provider returns resolved ancestry; Identity Adapter/Application denies without disclosing foreign existence |
| Malformed input reference | UUID storage prevents malformed persisted IDs; typed input may still be invalid | `invalid` before persistence call |
| Stored/joined ID mismatch or malformed returned row | Normally prevented by UUID/FK/PK; Adapter must validate exact row shape and equality | `inconsistent` |
| Duplicate or ambiguous ancestry | Prevented by Branch/Brand/Organization primary keys and single FKs in ordinary committed data | `inconsistent` if an Adapter test double or corrupted result presents ambiguity |
| Connection timeout/failure or statement timeout | Not an ancestry fact | `unavailable` with opaque safe failure reference |
| Unexpected query/Adapter defect | Not a normal dependency-unavailable result | Sanitized Organization error, then sanitized Identity error; no partial evidence |

The proposed reader should follow the existing [`ActiveRecordBrandAncestryReader`](../../backend/app/contexts/organization/infrastructure/persistence/active_record_brand_ancestry_reader.rb) pattern: left joins for inconsistency detection, exact picked row shape, typed mapping, a narrow allowlist of availability exceptions, and sanitized unexpected failures in the published query. Provider and consumer tests must cover every row above.

## 19. Exhaustive B1 manifest path verification

`EXISTS` means present at the inspected HEAD. `MISSING` means the path is a proposed new path and does not currently exist. No row was `UNEXPECTED`, and no relevant path had a concurrent modification.

| Exact path | State | Owner / layer | Current dependency direction | Necessity / reuse finding | Conflict | Recommendation |
|---|---|---|---|---|---|---|
| `backend/app/contexts/organization/application/contracts/branch_reference.rb` | `MISSING` | Organization / Application | Application→root values | Needed; mirror `BrandReference` validation/equality conventions | None | `KEEP` |
| `backend/app/contexts/organization/application/contracts/branch_ancestry.rb` | `MISSING` | Organization / Application | Application→Organization contracts | Needed; mirror `BrandAncestry` immutable result | None | `KEEP` |
| `backend/app/contexts/organization/application/contracts/resolve_branch_ancestry_result.rb` | `MISSING` | Organization / Application | Application→Organization contracts | Needed; reuse existing closed-result conventions | None | `KEEP` |
| `backend/app/contexts/organization/application/ports/branch_ancestry_reader.rb` | `MISSING` | Organization / Application | Inward-owned persistence Interface | Needed; real and test Adapters justify the Seam | None | `KEEP` |
| `backend/app/contexts/organization/application/queries/resolve_branch_ancestry.rb` | `MISSING` | Organization / Application | Application→contracts/port | Needed; reuse `ResolveBrandAncestry` validation/sanitization shape | None | `KEEP` |
| `backend/app/contexts/organization/infrastructure/persistence/active_record_branch_ancestry_reader.rb` | `MISSING` | Organization / Infrastructure | Infrastructure→Organization Application Interface | Needed; use existing Branch/Brand/Organization records without Identity knowledge | None | `KEEP` |
| `backend/app/contexts/identity/application/contracts/identity_branch_reference.rb` | `MISSING` | Identity / Application | Application→root values | Needed; mirror Identity-owned Brand/Organization references | None | `KEEP` |
| `backend/app/contexts/identity/application/contracts/branch_scope_evidence.rb` | `MISSING` | Identity / Application | Application→Identity contracts | Needed; no foreign contract may escape Adapter | None | `KEEP` |
| `backend/app/contexts/identity/application/contracts/branch_scope_result.rb` | `MISSING` | Identity / Application | Application→Identity contracts | Needed; reuse `OrganizationScopeResult` state conventions | None | `KEEP` |
| `backend/app/contexts/identity/application/ports/branch_scope.rb` | `MISSING` | Identity / Application | Inward-owned Organization evidence Interface | Needed; real Organization and test Adapters justify the Seam | None | `KEEP` |
| `backend/app/contexts/identity/infrastructure/adapters/organization_branch_scope_adapter.rb` | `MISSING` | Identity / Infrastructure | Identity Infrastructure→Organization Application only | Needed; reuse `OrganizationScopeAdapter` mapping/sanitization pattern | None | `KEEP` |
| `backend/app/contexts/identity/domain/value_objects/pos_capability.rb` | `MISSING` | Identity / Domain | Domain→none | Needed as separate closed POS type | None | `KEEP` |
| `backend/app/contexts/identity/application/contracts/capability_identifier.rb` | `EXISTS` | Identity / Application | Existing self-session contract only | Must remain unchanged; do not share registry or map POS values | None | `KEEP` |
| `backend/app/contexts/identity/domain/value_objects/role_code.rb` | `MISSING` | Identity / Domain | Domain→none | Needed fixed role vocabulary | None | `KEEP` |
| `backend/app/contexts/identity/domain/entities/role_assignment.rb` | `MISSING` | Identity / Domain | Domain→RoleCode | Needed for read-only effective evidence; exclude mutation policy | None | `KEEP` |
| `backend/app/contexts/identity/domain/entities/user_employee_link.rb` | `MISSING` | Identity / Domain | Domain→none | Needed for read-only effective evidence; exclude relink behavior | None | `KEEP` |
| `backend/app/contexts/identity/domain/policies/pos_capability_policy.rb` | `MISSING` | Identity / Domain | Domain→RoleCode/PosCapability | Needed exhaustive matrix; no strings or self-session type | None | `KEEP` |
| `backend/app/contexts/identity/application/contracts/business_authorization_request.rb` | `MISSING` | Identity / Application | Application→trusted context/PosCapability/Branch ref | Revised manifest now depends directly on closed `PosCapability` with no action fingerprint | None | `KEEP` |
| `backend/app/contexts/identity/application/contracts/business_authorization.rb` | `MISSING` | Identity / Application | Application→Identity evidence values | Needed immutable allow result; private construction alone is not runtime isolation | None | `KEEP` |
| `backend/app/contexts/identity/application/contracts/business_authorization_result.rb` | `MISSING` | Identity / Application | Application→authorization contract | Needed closed allow/deny/dependency result | None | `KEEP` |
| `backend/app/contexts/identity/application/contracts/role_assignment_evidence.rb` | `MISSING` | Identity / Application | Application→Domain assignment | Needed safe evidence projection | None | `KEEP` |
| `backend/app/contexts/identity/application/contracts/user_employee_link_evidence.rb` | `MISSING` | Identity / Application | Application→Domain link | Needed safe evidence projection | None | `KEEP` |
| `backend/app/contexts/identity/application/contracts/employee_branch_scope_evidence.rb` | `MISSING` | Identity / Application | Application→Identity references | Needed abstract eligibility evidence; production provider excluded | None | `KEEP` |
| `backend/app/contexts/identity/application/contracts/session_mfa_assurance_evidence.rb` | `MISSING` | Identity / Application | Application→Session/safe evidence references | Revised from the original generic assurance path; Session MFA satisfaction only, excluding action/fingerprint/replay/device semantics | None | `KEEP` |
| `backend/app/contexts/identity/application/ports/role_assignment_reader.rb` | `MISSING` | Identity / Application | Inward-owned evidence Interface | Needed for policy tests; production Adapter prohibited in B1 | None | `KEEP` |
| `backend/app/contexts/identity/application/ports/user_employee_link_reader.rb` | `MISSING` | Identity / Application | Inward-owned evidence Interface | Needed for policy tests; production Adapter prohibited in B1 | None | `KEEP` |
| `backend/app/contexts/identity/application/ports/employee_branch_scope.rb` | `MISSING` | Identity / Application | Inward-owned Workforce evidence Interface | Needed for policy tests; production Adapter prohibited in B1 | None | `KEEP` |
| `backend/app/contexts/identity/application/ports/session_mfa_assurance.rb` | `MISSING` | Identity / Application | Inward-owned assurance Interface | Revised from the original generic assurance path; Session MFA only and production Adapter prohibited in B1 | None | `KEEP` |
| `backend/app/contexts/identity/application/use_cases/authorize_business_operation.rb` | `MISSING` | Identity / Application | Application→Domain policy/five evidence Interfaces | Revised deep Module consumes `PosCapability` and Session-MFA-only Interface with no runtime registration | None | `KEEP` |
| `backend/spec/domains/organization/application/queries/resolve_branch_ancestry_spec.rb` | `MISSING` | Organization / Test | Test→Organization Application | Needed; cover complete classification in §18.2 | None | `KEEP` |
| `backend/spec/domains/organization/infrastructure/persistence/active_record_branch_ancestry_reader_spec.rb` | `MISSING` | Organization / Test | Test→Organization Infrastructure | Needed; current directory convention exists for Brand reader | None | `KEEP` |
| `backend/spec/domains/identity/domain/pos_capability_policy_spec.rb` | `MISSING` | Identity / Test | Test→Identity Domain | Needed; exhaustive matrix plus cross-type rejection | None | `KEEP` |
| `backend/spec/domains/identity/domain/authorization_evidence_spec.rb` | `MISSING` | Identity / Test | Test→Identity Domain | Needed; effective interval/immutability only | None | `KEEP` |
| `backend/spec/domains/identity/application/authorize_business_operation_spec.rb` | `MISSING` | Identity / Test | Test→Identity Application | Revised manifest identifies all four test Adapters and disclaims production evidence | None | `KEEP` |
| `backend/spec/domains/identity/application/authorize_spec.rb` | `EXISTS` | Identity / Test | Test→existing Identity Application self-session Module plus new POS value object | Needed existing regression location for explicit cross-type rejection; production source remains unchanged | None | `KEEP` |
| `backend/spec/domains/identity/infrastructure/adapters/organization_branch_scope_adapter_spec.rb` | `MISSING` | Identity / Test | Test→Identity Infrastructure/Organization Application doubles | Needed; matches existing Adapter spec convention | None | `KEEP` |
| `backend/spec/architecture/pos_authorization_dependency_spec.rb` | `MISSING` | Root / Test | Static source/package graph inspection | Revised manifest includes negative production-reachability/Adapter/test-require assertions | None | `KEEP` |

Pre-remediation disposition was `KEEP=30`, `REVISE=7`, `REMOVE=0`, `BLOCKED=0`. After incorporating all seven corrections, the current manifest disposition is `KEEP=37`, `REVISE=0`, `REMOVE=0`, `BLOCKED=0`. All 37 manifest paths are accounted for, and the additional `authorize_spec.rb` row makes the required cross-type regression location explicit.

## 20. Exact unverified assertions

| Assertion | Status | Evidence required |
|---|---|---|
| Future B1 is unreachable from production | `UNVERIFIED_FUTURE_IMPLEMENTATION` | Implemented diff plus negative composition/caller/route/policy/job/callback/feature-flag/eager-load/test-require evidence |
| Future allow result cannot be consumed in production | `UNVERIFIED_FUTURE_IMPLEMENTATION` | Full call graph and serializer/cache/command search after implementation |
| Future tests use only test Adapters | `UNVERIFIED_FUTURE_IMPLEMENTATION` | Spec/support definitions and production require graph after implementation |
| Proposed Branch reader maps every persistence anomaly correctly | `UNVERIFIED_FUTURE_IMPLEMENTATION` | Provider/consumer tests and source review after implementation |
| Packwerk accepts proposed references | `UNVERIFIED_FUTURE_IMPLEMENTATION` | Later authorized `bin/packwerk validate` and `bin/packwerk check` |
| Policy matrix implementation matches the approved table | `UNVERIFIED_FUTURE_IMPLEMENTATION` | Exhaustive generated/table-driven test evidence after implementation |

These are not defects in current runtime because B1 does not exist. They are required implementation and Control Acceptance evidence, not claims established by this documentation task.

## 21. Independent review questions

This table is a readiness summary, not the normative reviewer questionnaire. Reviewers must answer every question and follow every competence, independence, findings-format, rejection, closure, bundle-digest, and aggregate-disposition requirement in primary package §§15.1–15.4.

| Reviewer | Exact design assertion to review | Evidence required | Failure condition |
|---|---|---|---|
| Architecture/DDD | B1 is a non-activating deep Module with one caller Interface and no production composition/caller/Adapter path. | §14 call-graph baseline, revised manifest, future negative architecture spec design, ADR-0011 and package graph | Any runtime registration/caller, production Adapter for a deferred Interface, foreign Infrastructure reference, or reliance on Ruby visibility/Packwerk as a security boundary |
| Architecture/DDD | Proposed Interfaces are demonstrated Seams rather than shallow pass-throughs. | Branch provider/test Adapter pair; role/link/eligibility/assurance test-Adapter use and later production-Adapter plan; deletion-test analysis | Interface complexity merely mirrors persistence or policy spreads into callers |
| Identity authorization/security | Closed `PosCapability` remains type-isolated from `CapabilityIdentifier`/`Authorize`. | Existing source/specs, revised manifest, six required cross-type regression expectations in §15 | Any arbitrary string, prefix/wildcard, implicit conversion, shared registry, duck typing, or POS value accepted by self-session `Authorize` |
| Identity authorization/security | B1 assurance represents only approved Branch Manager Session MFA and cannot pre-decide OD-07. | Revised Session-MFA Interface/result fields, policy matrix, absence of action/fingerprint/replay/provider/numeric/device/recovery concepts | Interface contains or implies unapproved step-up or treats abstract/test evidence as production MFA |
| Organization contract | One Branch query classifies missing/inconsistent/unavailable facts safely and exposes no Active Record object. | Current FK/PK constraints, proposed left-join mapping, §18.2 provider/consumer tests | Missing parent becomes `not_found`/success, partial ancestry escapes, unexpected error leaks, or foreign persistence is imported by Identity |
| Organization contract | Statement-consistent ancestry read is not overstated as cross-context integrity. | Contract wording and tests; explicit exclusion of Employee/Branch physical integrity | Package claims the query proves future assignment Organization consistency or replaces DB constraints |

No independent review has occurred. Codex source inspection is preparation evidence only.

## 22. Commands and scope controls

Executed read-only commands included:

- `git branch --show-current`, `git rev-parse HEAD`, `git status --short`;
- bounded `rg` searches across `backend/` for proposed B1 names/POS capability prefixes and current self-session capability/caller names, excluding `tmp`, `log`, `storage`, and `coverage` trees;
- a bounded `rg` search across `backend/app` and `backend/config` for job definitions;
- `sed` inspection of Identity capability/authorization/composition/package source and specs;
- `sed` inspection of Organization records, ancestry Adapter, migration, and architecture specs;
- `sed` inspection of Workforce Employee foundation and package; and
- file-existence and documentation link/whitespace checks reported below.

### 22.1 Search and direct-inspection scope

| Evidence activity | Actual scope |
|---|---|
| Reference search | `backend/`, excluding `tmp`, `log`, `storage`, and `coverage`; terms covered proposed B1 Module/result/Interface names and POS capability prefixes, followed by current `CapabilityIdentifier`, `SESSION_READ_SELF`, and `authorization_use_case` references. The proposed-name search returned no matches; the self-session search returned only the cited source/spec call chain. |
| Identity direct inspection | `capability_identifier.rb`, `authorization_request.rb`, `trusted_authorization_context.rb`, `authenticate_session.rb`, `authorize.rb`, `identity_composition.rb`, `session_policy.rb`, `sessions_controller.rb`, Identity `package.yml`, and their cited focused specs. |
| Organization direct inspection | Branch/Brand persistence records, the reference-foundation migration and `structure.sql`, Brand ancestry contracts/query/reader/Adapter, Organization `package.yml`, Identity's Organization Adapter, and cited provider/consumer and architecture specs. |
| Workforce direct inspection | Employee aggregate, repository Interface, mapper/Adapter, Employee migration/schema evidence, Workforce `package.yml`, and cited Domain/Infrastructure/integration specs. |
| Documentation inspection | The three POS documents, Gate A decision record and ballot, ADR-0009 through ADR-0012, and linked architecture evidence required to check authority and dependency direction. |

The search did not cover frontend source, dependency/vendor trees, temporary/log/storage/coverage directories, deployment or runtime injection outside `backend/`, repository history beyond the recorded HEAD, or the contents of the concurrent untracked Audit document. Textual search does not reproduce a production eager-load graph. No future B1 implementation diff exists to inspect. Therefore future caller reachability, eager-load behavior, production test-support isolation, Adapter completeness, Packwerk acceptance, and policy conformance remain `UNVERIFIED_FUTURE_IMPLEMENTATION` as listed in §20.

Exact additional reachability commands executed during external-review-readiness reconciliation:

```text
rg -n --hidden --glob '!tmp/**' --glob '!log/**' --glob '!storage/**' --glob '!coverage/**' 'AuthorizeBusinessOperation|BusinessAuthorization|RoleAssignmentReader|UserEmployeeLinkReader|EmployeeBranchScope|SessionMfaAssurance|pos\.(catalog|orders|payments|preparation)' backend
rg -n --hidden --glob '!tmp/**' --glob '!log/**' --glob '!storage/**' --glob '!coverage/**' 'CapabilityIdentifier|SESSION_READ_SELF|authorization_use_case' backend
rg -n --hidden --glob '!tmp/**' --glob '!log/**' --glob '!storage/**' --glob '!coverage/**' 'ApplicationJob|ActiveJob|class .*Job' backend/app backend/config
```

Deliberately not executed: RSpec, Packwerk commands, Rails runner, migrations, database commands, generators, frontend commands, dependency installation, builds, security tools, or any mutating Git command.

Final status observed by this verification pass:

```text
 M docs/architecture/after_four_pos_business_features_status.md
?? docs/architecture/after_four_pos_milestone_2a_gate_b_implementation_authorization_package.md
?? docs/research/organization_level_audit_executable_acceptance_authorization_package.md
?? docs/research/pos_milestone_2a_gate_b_repository_evidence.md
```

No file was staged. The Audit document is concurrent unrelated work and remained untouched. Final documentation validation resolved 105 local links, including one fragment anchor, with no errors; found no trailing whitespace; confirmed a final newline in all three POS documents; and confirmed that all 37 B1 manifest rows have one final recommendation.

## 23. External-review readiness reconciliation

### 23.1 Findings A–E

| Finding | Operative primary-package section | Evidence-appendix section | Status | Remaining correction |
|---|---|---|---|---|
| A — B1 non-activation and production reachability | §§5.1–5.1.1, 9.1–9.2, 12.1, 14.1, 15.1–15.2, and 17 | §§14, 20–22 | `INCORPORATED` | None for document readiness. Future implementation reachability remains `UNVERIFIED_FUTURE_IMPLEMENTATION` and requires the evidence in §20. |
| B — capability-type isolation | §§4, 6.2.1, 9.1, 12.1, and 15.3 | §§3.3, 15, 19–21 | `INCORPORATED` | None. `CapabilityIdentifier` and self-session `Authorize` remain unchanged; only the existing regression spec is proposed for modification. |
| C — exhaustive authorization matrix | §§4.1–4.2, 12.1, and 15.3 | §§16, 19–21 | `INCORPORATED` | None for document readiness. Future conformance requires exhaustive table-driven evidence before Control Acceptance. |
| D — Branch Manager Session MFA boundary | §§2.1, 6.2–6.3, 9.1, 15.3, and 16 | §§17, 19–21 | `INCORPORATED` | None. OD-06/07 remain unresolved and B1 contains no action-level assurance semantics. |
| E — Branch ancestry contract | §§6.1, 9.1, 11, 12.1, and 15.4 | §§4, 6, 18–22 | `INCORPORATED` | None for document readiness. Provider/consumer implementation evidence remains future Control Acceptance work. |

The status above means the primary package contains the operative design and acceptance conditions; it does not mean the future implementation assertion has been proved or independently accepted.

### 23.2 Exact 37-path manifest reconciliation

- Package §9.1 and evidence §19 contain the same 37 exact paths, in the same order, with no duplicates, wildcards, package-only paths, or evidence-only paths.
- Filesystem state matches all evidence classifications: two `EXISTS`, 35 `MISSING`, and zero `UNEXPECTED`.
- Owner/context/layer classifications match for all 37 rows.
- Pre-remediation recommendations were `KEEP=30`, `REVISE=7`, `REMOVE=0`, `BLOCKED=0`. Current post-remediation recommendations are `KEEP=37`, `REVISE=0`, `REMOVE=0`, `BLOCKED=0`.
- `backend/spec/domains/identity/application/authorize_spec.rb` is the explicit existing cross-type regression location.
- `backend/app/contexts/identity/application/contracts/capability_identifier.rb` is listed only as a protected regression boundary: it remains unchanged and is explicitly not authorized for modification.
- No §9.1 path contains a wildcard. Package prose does not imply an additional source, spec, migration, schema, package, composition, route, policy, frontend, or runtime modification. Existing regression files and commands named outside §9.1 are verification surfaces, not implied modification authority.

The seven prior `REVISE` findings are retained in the narrative/reconciliation history, not mislabeled as current recommendations. No manifest discrepancy remains.

## 24. Remediation evidence verdict

`READY_FOR_EXTERNAL_INDEPENDENT_REVIEW`

This evidence remains the inspected pre-implementation baseline for the non-activating B1 design. It does not independently establish implementation correctness, satisfy any Control Acceptance criterion, or grant deployment, production use, or Operational Acceptance. The signed Owner ballot separately records `APPROVE_B1_WITH_CONDITIONS`; implementation has not started, and no external independent review has occurred.

`GATE_A_APPROVED`

`GATE_B_B1_AUTHORIZED_WITH_CONDITIONS`

`IMPLEMENTATION_NOT_STARTED`

`CONTROL_ACCEPTANCE_NOT_STARTED`

`OPERATIONAL_ACCEPTANCE_NOT_STARTED`
