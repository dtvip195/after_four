# AFTER FOUR — Organization-Level Audit Executable Acceptance Authorization Package

**Document status:** ACTIVE

**Prepared:** 2026-11-27

**Repository branch:** `development`

**Repository baseline:** `7efb60b028de02126e8fc01762203f385005019e`

**Package status:** `OWNER_DECISIONS_RECORDED — AUTH-01_17_18_APPROVED_WITH_CONDITIONS — AUTH-02_TO_16_DEFERRED_NOT_AUTHORIZED`

**External-review lifecycle:** `EXTERNAL_REVIEW_NOT_YET_PERFORMED — OPTIONAL_UNDER_AUD-DEC-15`

**Execution status:** `INERT_ENVIRONMENT_PREPARATION_ONLY — EXECUTABLE_ACCEPTANCE_NOT_AUTHORIZED`

> **Owner authorization record — 2026-11-27.** The Owner approved `AUD-EA-AUTH-01` subject to its exact inert-environment conditions, selected `LOCAL_DOCKER_COMPOSE_POSTGRESQL_18_7_DISPOSABLE_RESTORE_TARGET` under `AUD-EA-AUTH-17`, and selected `DOCKER_COMPOSE_NETWORK_EXPOSURE_GATE` under `AUD-EA-AUTH-18`. AUTH-17/18 approve architecture/mechanism selection and acceptance-test design only. `AUD-EA-AUTH-02` through `16` remain Owner-deferred and `NOT_AUTHORIZED`. This decision record does not claim external independent review, close a finding, or grant provisioning, implementation, privileged operations, restore, scenario execution, promotion, retention, publication, deployment or Production Authorization.

> **Owner accepted-risk governance amendment — 2026-11-27 (`AUD-DEC-15`).** The Owner knowingly accepts the additional risk of continuing Organization-level Audit development without external independent review. External review is optional and may be commissioned later. Internal project/assistant security and architecture review, complete finding disposition, separately authorized executable tests/evidence, and every technical, privacy, integrity, deployment and operational safeguard remain mandatory. This amendment approves no additional `AUD-EA-AUTH-*` ballot, closes no finding, and grants no implementation or Production Authorization.

## 1. Purpose and authority boundary

This package translates the accepted design requirements for `ISR-AUD-036`, `ISR-AUD-039`, `ISR-AUD-040`, `ISR-AUD-041`, and `ISR-AUD-042` into a bounded executable-acceptance proposal for Owner review. It records no test result and grants no authority.

| Stage | Current state | What it permits | What it does not permit |
|---|---|---|---|
| Documentation/design verification | Completed internally for the current five-document package | Owner review of the design and this proposed acceptance scope | Executable acceptance, implementation, external-review credit, or production use |
| External independent review | `EXTERNAL_REVIEW_NOT_YET_PERFORMED — OPTIONAL_UNDER_AUD-DEC-15` | Nothing unless separately commissioned | Internal Codex work must not be described as external review; absence of external review does not waive mandatory internal review or evidence |
| Executable acceptance evidence | Proposed only; all scenarios below are blocked | Nothing until every applicable prerequisite and independent authorization is satisfied | Creating a harness, changing a database, executing tests, or treating expected results as observed results |
| Empty Slice 1 implementation | Not authorized | Nothing | Source, migration, SQL function, role, grant, schema, or runtime changes |
| Producer and catalog activation | Not authorized | Nothing | Catalog rows, producer wiring, appender membership, or production events |
| Deployment and Production Authorization | Not granted | Nothing | Deployment, production access, production credentials, production data, or operational traffic |

A future authorization for one row in the ballot does not authorize another row. In particular, permission to prepare a disposable environment does not authorize harness implementation, database mutation, scenario execution, evidence publication, Empty Slice 1, a producer, or deployment.

## 2. Authoritative sources and preserved decisions

This package is subordinate to:

- [Organization-Level Audit Foundation Assessment](organization_level_audit_foundation_assessment.md);
- [Organization-Level Logical Audit Contract Design](organization_level_audit_logical_contract_design.md);
- [Organization-Level Audit PostgreSQL Design](organization_level_audit_postgresql_design.md);
- [Organization-Level Audit Foundation Decision Package](organization_level_audit_foundation_decision_package.md); and
- [Organization-Level Audit Security Design Closure](organization_level_audit_security_design_closure.md).

Owner-confirmed local decisions `AUD-DEC-01` through `AUD-DEC-06` remain unchanged. They approve a bounded design direction only. `AUD-DEC-15` is an accepted-risk governance decision only. `AUD-DEC-07` through `AUD-DEC-11`, producer activation, qualified review, implementation authorization, and production authority remain outside this package.

The canonical prerequisite matrix requires traceable internal security/architecture disposition of all `ISR-AUD-001` through `ISR-AUD-042` and `AUD-SEC-01` through `AUD-SEC-14` before Empty Slice 1 implementation authorization. External independent disposition is optional under `AUD-DEC-15`. Every executable scenario remains `BLOCKED_PENDING_INTERNAL_REVIEW_AND_AUTHORIZATION`; provider-specific restore mechanisms and evidence add further blockers where stated.

## 3. Package-wide evidence rules

An executed scenario could count as acceptance evidence only when its record contains all applicable items below:

1. exact repository commit, dependency lockfile, Ruby/Rails/PostgreSQL/driver versions, and test-harness digest;
2. disposable environment identity and proof that it is not connected to production;
3. database identity, target generation, role identity, effective privilege snapshot, connection specification, pool, adapter/raw-connection identity, role/shard, transaction identity, Thread/Fiber identity, and attempt generation where applicable;
4. exact inputs and adversarial mutation, timestamps, stable attempt identity, expected result, actual result, structured SQLSTATE, exception chain, and transaction outcome;
5. independently observed before/after database state from a separate connection;
6. evidence that no receipt, committed result, later statement, fallback connection, duplicate acceptance, or unauthorized promotion occurred;
7. bounded concurrency schedule and complete participant outcomes for race tests;
8. reviewer identity, deviations, failed assertions, unresolved observations, and immutable evidence-artifact digests; and
9. explicit separation of an observed result from an inferred or provider-claimed guarantee.

Missing, contradictory, truncated, mixed-attempt, mixed-generation, or unverifiable evidence fails acceptance. A passing subset does not waive a required negative scenario.

## 4. Finding-specific executable acceptance matrix

### 4.1 `ISR-AUD-036` — wrapper ownership, connection identity, and atomicity

**Original claim:** Audit participation must use the same connection specification, pool, checked-out raw connection, and wrapper-opened database transaction as the business write. Subclassing `ActiveRecord::Base`, observing an open transaction, or matching only a pool does not prove atomicity.

**Current design disposition:** `DESIGN_REMEDIATED_RE_REVIEW_REQUIRED`. The designated wrapper holds one lease, proves the selected adapter is idle, opens and owns the supported outer transaction, and is the sole capability issuer. Arbitrary caller-owned or pre-existing ambient transaction support is not part of this design.

**Unproven executable claim:** Rails 8.1.4.1 and the exact application topology preserve the specified identities and atomic business/Audit commit or rollback without another pool, connection, or transaction.

**Required positive scenarios:**

1. On the primary-writing/default-shard path, prove the selected root/adapter/raw PostgreSQL connection is idle before wrapper entry.
2. Hold one `with_connection` lease throughout the operation; prove the wrapper opens the outer transaction and issues exactly one capability from its yielded transaction object.
3. Prove a joined inner service reuses that exact capability and the same specification, pool, adapter/raw connection, transaction object/UUID, role/shard, Thread/Fiber, and attempt generation.
4. Commit one business sentinel write and one Audit append; observe both from a separate connection only after known outer commit.
5. Force outer rollback after both writes; prove neither is visible and no committed result is emitted.

**Required adversarial/negative scenarios:**

- enter with a pre-existing ambient transaction;
- attempt nested capability issuance;
- use `requires_new`, a real savepoint, or a restarted parent;
- switch connection root, pool, role, shard, adapter, or raw connection;
- transfer the capability across Thread/Fiber or execution context;
- reuse it after rollback, retry replacement, `ensure`, connection check-in, reconnect, raw-connection replacement, connection failure, or unknown commit; and
- make any required identity predicate missing, contradictory, or unobservable.

Every negative scenario must fail before Audit SQL, produce no pending/committed receipt, and leave no Audit row. It must not fall back to another connection or infer wrapper ownership from transaction depth/state.

**Pass criteria:** all positive identity and atomicity assertions hold; all negative cases fail closed before Audit SQL; joined reuse succeeds only inside the wrapper-owned boundary; external success is emitted only after known commit.

**Fail criteria:** any ambient/nested/switched/stale capability reaches Audit SQL; business and Audit outcomes diverge; a joined service self-issues; a pending result is represented as committed; or identity/atomicity cannot be observed independently.

**Environment and isolation:** exact Rails 8.1.4.1 application topology; disposable PostgreSQL 18.7 database; bounded two-connection observation; test-only business sentinel; no production data or credentials.

**Dependencies and authorization:** `BLOCKED_PENDING_INTERNAL_REVIEW_AND_AUTHORIZATION`. Execution requires completed internal security/architecture review plus separate approval of the inert environment (`AUD-EA-AUTH-01`), Rails wrapper/capability harness (`AUD-EA-AUTH-03`), actual PostgreSQL function/schema artifacts (`AUD-EA-AUTH-04`), exact privileged commands where required (`AUD-EA-AUTH-13`), and the finding execution (`AUD-EA-AUTH-08`). Retention, if requested, requires `AUD-EA-AUTH-14`. Publication requires `AUD-EA-AUTH-15`; `AUD-EA-AUTH-14` is additionally required only when publication references evidence retained under it, otherwise `AUD-EA-AUTH-15` must name the independently authorized source artifacts, storage/access conditions and disclosure scope. It does not authorize arbitrary caller-owned transaction support; that would require a new, separately designed, reviewed, and approved protocol.

**Source anchors:** logical contract §§4.4 and 11; PostgreSQL design transaction rules; security closure §§2.2 and 8.4, plus `ISR-AUD-036` in §§7.2–7.3.

### 4.2 `ISR-AUD-040` — capability provenance and lifecycle invalidation

**Original claim:** A capability that merely records matching connection/transaction facts can be stale, transferred, reused after retry, or self-issued within an ambient transaction.

**Current design disposition:** `DESIGN_REMEDIATED_RE_REVIEW_REQUIRED`. The capability is opaque, one-attempt, wrapper-issued, non-transferable, bound to the supplied adapter and newly opened transaction, and invalidated at defined lifecycle boundaries.

**Unproven executable claim:** the implementation rejects every stale, transferred, nested, replaced, or identity-mismatched capability before SQL and cannot be reconstructed or reused by value.

**Required positive scenarios:**

1. Issue one capability from a fresh wrapper-owned transaction and use it once in the same lexical invocation.
2. Reuse it only through an ordinary joined inner scope that preserves every required identity.
3. Invalidate it in `ensure` after the owning invocation returns or raises.

**Required adversarial/negative scenarios:**

- direct/public construction, copying, serialization, equality-by-value, or producer access;
- second issuance in the same transaction;
- use across Thread/Fiber, role/shard switch, connection release/check-in, reconnect, raw replacement, retry generation, rollback, connection failure, or unknown commit;
- reuse from a prior transaction on a later checkout of the same pooled connection; and
- nested issuer, savepoint, restarted-parent, or pre-existing ambient entry.

**Expected evidence:** ordered validation trace without secret capability disclosure; identity/lifetime observations; proof that rejected cases execute no Audit SQL; invalidation trace; separate-connection row absence; and one fresh capability per whole-transaction retry.

**Pass criteria:** exactly the supported wrapper-owned and joined paths reach Audit SQL; all stale/transferred/nested/replaced cases are rejected before SQL; no capability can be reconstructed by producers.

**Fail criteria:** any prohibited case reaches SQL, emits a receipt, survives an invalidation boundary, or becomes valid merely because a pooled connection is later reused.

**Environment and isolation:** same Rails/PostgreSQL environment as `ISR-AUD-036`, with bounded Thread/Fiber and retry cases; no production topology.

**Dependencies and authorization:** `BLOCKED_PENDING_INTERNAL_REVIEW_AND_AUTHORIZATION`. Execution requires completed internal security/architecture review plus separate approval of the inert environment (`AUD-EA-AUTH-01`), Rails wrapper/capability harness (`AUD-EA-AUTH-03`), actual PostgreSQL function/schema artifacts needed to prove the supported Audit-SQL boundary (`AUD-EA-AUTH-04`), exact privileged commands where required (`AUD-EA-AUTH-13`), and the finding execution (`AUD-EA-AUTH-10`). Wrapper-only mocks or stubs are not end-to-end PostgreSQL evidence. Retention, if requested, requires `AUD-EA-AUTH-14`. Publication requires `AUD-EA-AUTH-15`; `AUD-EA-AUTH-14` is additionally required only when publication references evidence retained under it, otherwise `AUD-EA-AUTH-15` must name the independently authorized source artifacts, storage/access conditions and disclosure scope. Public Rails APIs do not prove arbitrary savepoint ancestry; an unsupported topology must be rejected rather than guessed.

**Source anchors:** security closure §§2.2, 7.2–7.3, 8.3–8.4 and staged-evidence requirements.

### 4.3 `ISR-AUD-039` — lifecycle-specific UTF-8 and restore evidence binding

**Original claim:** a UTF-8 check from one lifecycle stage, session, attempt, or target could be replayed as evidence for another, including a replaced restore target.

**Current design disposition:** design-level verification is preserved, but executable evidence remains mandatory. The design assigns distinct checks to database creation, migration, `structure.sql`, logical restore with/without `--create`, physical restore, Rails connection, append, service acceptance, and monitoring; evidence is bound to a non-reusable attempt, invocation, source, and target generation.

**Unproven executable claim:** every lifecycle path inspects the correct target/session, rejects non-UTF8 or stale/mismatched evidence, and cannot substitute another stage's evidence.

**Required scenarios:**

1. Accept a UTF8 disposable database at each applicable lifecycle stage.
2. Reject a non-UTF8 created/restored target before service acceptance.
3. Exercise `structure.sql` load, logical restore without `--create`, logical restore with `--create`, and isolated physical restore acceptance separately.
4. Verify server encoding independently from client encoding and reject a client-encoding mismatch at connection/use boundaries.
5. Bind every stage record to one non-reusable attempt, unique invocation, exact source artifact, target identity, and target generation.
6. Replace or mutate the target generation between preflight, completion, reconciliation, and promotion; prove stale evidence cannot authorize the replacement.
7. Present duplicated, replayed, mixed-attempt, mixed-source, incomplete, or wrong-target evidence; keep the target quarantined.

**Expected evidence:** command/tool identity and truthful aggregate status; worker evidence when available; source artifact digest; attempt/invocation ledger; server/client encoding observations from the exact target/session; target-generation observations at every gate; catalog/schema/data reconciliation; and service-acceptance denial/allow record from the separate enforcement component.

**Pass criteria:** each lifecycle stage proves its own exact target/session; non-UTF8 and mismatched evidence fail closed; no stale or cross-stage evidence promotes a target; service is unavailable until the complete acceptance record succeeds.

**Fail criteria:** one check substitutes for another; maintenance/unrelated/replaced database evidence is accepted; provider summary masks failed/unknown workers; or a target becomes serviceable with incomplete/mixed evidence.

**Environment and isolation:** disposable targets only; isolated restore environment; bounded artifacts containing no real data; separately controlled readiness/traffic enforcement; no production endpoint or credential.

**Dependencies and authorization:** `BLOCKED_PENDING_INTERNAL_REVIEW_AND_AUTHORIZATION`. Execution requires completed internal security/architecture review, including qualified internal review of the selected provider/orchestrator, restore mechanisms and readiness/traffic-enforcement component against their documented guarantees, limitations, failure modes, isolation boundaries and relevant `ISR-AUD-039` claims. It also requires separate approval of the inert environment (`AUD-EA-AUTH-01`), selections (`AUD-EA-AUTH-17/18`), provider-specific disposable infrastructure (`AUD-EA-AUTH-02`), `ISR-AUD-039` migration/schema/`structure.sql` artifacts and fixtures (`AUD-EA-AUTH-16`), restore-lifecycle harness and evidence instrumentation (`AUD-EA-AUTH-06`), the shared control-plane harness for generation fencing, quarantine, promotion and service-acceptance evidence (`AUD-EA-AUTH-07`), exact privileged commands (`AUD-EA-AUTH-13`), and the finding execution (`AUD-EA-AUTH-09`). Retention, if requested, requires `AUD-EA-AUTH-14`. Publication requires `AUD-EA-AUTH-15`; `AUD-EA-AUTH-14` is additionally required only when publication references evidence retained under it, otherwise `AUD-EA-AUTH-15` must name the independently authorized source artifacts, storage/access conditions and disclosure scope. Physical restore requires isolated infrastructure outside the repository-only environment; provider guarantees and restore safety remain unverified until executable evidence exists.

**Source anchors:** logical contract §4.4; security closure UTF-8 lifecycle matrix, §§7.2–7.3, 8.3 and 8.7–8.8.

### 4.4 `ISR-AUD-042` — exclusive restore ownership and atomic promotion

**Original claim:** partial, interrupted, superseded, or wrong-target restore evidence could be combined or replayed to promote a target that was never completely accepted.

**Current design disposition:** design-level verification is preserved, but executable evidence remains mandatory. One non-reusable attempt and unique invocation may own one fenced target generation; promotion is an atomic one-way `QUARANTINED -> ACCEPTED` transition.

**Unproven executable claim:** the selected control plane enforces at-most-one active owner, exact evidence scoping, honest completion, and atomic promotion under race, interruption, timeout, cancellation, supersession, replacement, and replay.

**Required positive scenarios:**

1. Start one attempt for one source and target generation; collect complete attempt-scoped evidence.
2. Revalidate generation at preflight, post-restore, pre-promotion, and inside promotion.
3. Promote exactly once from `QUARANTINED` to `ACCEPTED` only after all checks succeed.
4. Prove a read-only monitor cannot itself release traffic; the separately selected enforcement component acts on the accepted state.

**Required adversarial/negative scenarios:**

- concurrent second attempt for the same generation;
- attempt-ID or invocation reuse;
- failed, cancelled, timed-out, interrupted, or superseded attempt;
- stale or replaced target generation;
- duplicated, mixed, mismatched, incomplete, or replayed evidence;
- aggregate success with failed, missing, unknown, or still-running worker evidence;
- two concurrent promotion requests; and
- replay after successful promotion or after quarantine remains required.

**Expected evidence:** exclusive-ownership/fence records; attempt state history; aggregate and worker evidence; reconciliation output; before/after promotion state; race schedule; exactly one successful atomic transition or none; and proof that every failure leaves the target quarantined and unavailable.

**Pass criteria:** at most one active attempt owns a generation; exactly one valid atomic promotion can occur; every mismatch, incomplete status, supersession, or replay preserves quarantine; monitoring alone cannot release service.

**Fail criteria:** multiple active owners, evidence mixing, stale-attempt authority, promotion replay, a non-atomic check/transition gap, or availability while evidence is incomplete.

**Environment and isolation:** disposable restore target and control-plane test instance; bounded race participants; no external network side effects; independently observable state.

**Dependencies and authorization:** `BLOCKED_PENDING_INTERNAL_REVIEW_AND_AUTHORIZATION`. Execution requires completed internal security/architecture review, including qualified internal review of the selected provider/orchestrator, restore mechanisms and readiness/traffic-enforcement component against their documented guarantees, limitations, failure modes, isolation boundaries and relevant `ISR-AUD-042` claims. It also requires separate approval of the inert environment (`AUD-EA-AUTH-01`), selections (`AUD-EA-AUTH-17/18`), provider-specific disposable infrastructure (`AUD-EA-AUTH-02`), the shared control-plane harness (`AUD-EA-AUTH-07`), exact privileged commands (`AUD-EA-AUTH-13`), and the finding execution (`AUD-EA-AUTH-12`). Retention, if requested, requires `AUD-EA-AUTH-14`. Publication requires `AUD-EA-AUTH-15`; `AUD-EA-AUTH-14` is additionally required only when publication references evidence retained under it, otherwise `AUD-EA-AUTH-15` must name the independently authorized source artifacts, storage/access conditions and disclosure scope. Provider-specific exclusive ownership, generation identity, atomic transition, worker-status truth, and readiness enforcement remain unverified until selected, documented, internally reviewed and supported by executable evidence.

**Source anchors:** logical contract §4.4; security closure §§3.5, 7.2–7.3, 8.3 and 8.7–8.8.

### 4.5 `ISR-AUD-041` — pre-entry native failure versus in-function `AUE02`

**Original claim:** earlier wording could imply that every encoding-related failure reaches the PL/pgSQL function and raises project SQLSTATE `AUE02`, even though PostgreSQL can fail while parsing, resolving, binding, decoding, or converting arguments before function entry.

**Current design disposition:** `DESIGN_REMEDIATED_RE_REVIEW_REQUIRED`. Pre-entry failures retain structured native PostgreSQL state; after successful entry, the exact executing-session encoding assertion is the first function-body control and raises `AUE02` on mismatch.

**Unproven executable claim:** the exact driver/function/adapter stack distinguishes both paths, maps them safely, performs no later work, and unwinds the whole transaction without fallback.

**Path A — required pre-entry scenarios:**

1. Cause separate parse, function-resolution, parameter-bind/protocol-decode, and argument-conversion/coercion failures before entry where the driver permits deterministic construction.
2. Prove the PL/pgSQL body and encoding guard did not run.
3. Capture and preserve the native structured `PG_DIAG_SQLSTATE`; prove it is not reclassified as `AUE02`, policy denial, or success.

**Path B — required post-entry scenario:**

1. Begin from an accepted checkout, then create exact-session client-encoding drift using only an authorized disposable setup and arguments that successfully reach the function.
2. Prove the first function-body control checks exact `server_encoding` and `client_encoding` and raises `AUE02`.
3. Prove no argument validation, catalog lookup, replay lookup, or insert follows the failed guard.

**Shared adversarial assertions:** neither path may produce a receipt or successful Application result; no subsequent Audit/business statement may run; the whole transaction must unwind; no alternate connection or partial continuation may occur; and no retry may be used merely to bypass the control. Unknown/wrapped/missing SQLSTATE must fail closed rather than become success.

**Expected evidence:** function-entry marker or equivalent test evidence; structured driver diagnostics and exception chain; ordered statement trace; before/after row observations from a separate connection; transaction-abort and rollback evidence; and proof of no fallback checkout.

**Pass criteria:** Path A preserves native structured state and proves no function entry; Path B reaches the first guard and returns exact `AUE02`; both leave no receipt, row, later statement, or partial business write.

**Fail criteria:** pre-entry error is universally mapped to `AUE02`; Path B reaches catalog/replay/insert work; any path continues the failed transaction, switches connection, emits success, or leaves partial state.

**Environment and isolation:** exact PostgreSQL 18.7 function candidate, Rails 8.1.4.1 and driver/adapter versions in a disposable database; no production data, credentials, or network side effects.

**Dependencies and authorization:** `BLOCKED_PENDING_INTERNAL_REVIEW_AND_AUTHORIZATION`. Execution requires completed internal security/architecture review plus separate approval of the inert environment (`AUD-EA-AUTH-01`), exact PostgreSQL function/schema artifacts (`AUD-EA-AUTH-04`), driver/adapter harness (`AUD-EA-AUTH-05`), exact privileged commands where required (`AUD-EA-AUTH-13`), and the finding execution (`AUD-EA-AUTH-11`). Retention, if requested, requires `AUD-EA-AUTH-14`. Publication requires `AUD-EA-AUTH-15`; `AUD-EA-AUTH-14` is additionally required only when publication references evidence retained under it, otherwise `AUD-EA-AUTH-15` must name the independently authorized source artifacts, storage/access conditions and disclosure scope. Any server/client encoding manipulation must be limited to the disposable environment.

**Source anchors:** logical contract §§3.3 and 4.3–4.4; PostgreSQL design function order; security closure §§4.2.3, 4.3, 7.2–7.3 and 8.3–8.4.

## 5. Minimum isolated environment and safeguards

| Control | Required condition | Failure response |
|---|---|---|
| Isolation | Disposable, uniquely identified environment and databases with no route to production | Do not start or stop immediately |
| Versions | Exact authorized Ruby/Rails/PostgreSQL/driver/application commit recorded; PostgreSQL 18.7 and Rails 8.1.4.1 where required by the design | Evidence is non-accepting until version variance is reviewed |
| Credentials | Test-only principals and secrets; no production or reused credentials | Stop, revoke disposable credentials, report exposure |
| Data | Synthetic non-personal test data only; no real customer, employee, business, or secret data | Stop and follow separately approved incident handling |
| Database mutation | Only explicitly authorized test-only schema/function/role/grant/configuration changes in disposable targets | Deny undeclared mutation; preserve evidence without continuing |
| Restore safety | Destructive restore only against a positively identified disposable target held in quarantine | Wrong or uncertain target remains untouched/quarantined |
| Network | External egress and side effects disabled unless a later narrow authorization names an endpoint and purpose | Fail closed; do not simulate success |
| Concurrency/load | Fixed small participant count and bounded duration; no unbounded load, soak, or denial test | Abort the scenario without widening scope |
| Observation | Separate read-only observer where needed; evidence must not alter the tested transaction/control | Treat intrusive or incomplete observation as non-accepting |
| Cleanup | Cleanup plan and evidence-retention decision approved before execution; cleanup must not erase required evidence | Keep environment isolated pending Owner direction |

## 6. Prerequisites unavailable in the repository-only environment

The current repository alone cannot supply or prove:

1. mandatory internal security/architecture review and full finding disposition; optional external review has not been performed;
2. an authorized disposable Rails/PostgreSQL environment and its custody;
3. authorized test-only implementation of the wrapper, capability, exact append function, migrations/schema, roles, grants, and evidence instrumentation;
4. PostgreSQL privileged operations required to create test roles/functions, alter session encoding where allowed, or exercise restore paths;
5. physical and logical restore infrastructure, target-generation identity, exclusive fencing, aggregate/worker status evidence, and atomic promotion support;
6. written documentation of the selected provider/orchestrator, restore mechanisms and readiness/traffic-enforcement component, including guarantees, limitations, failure modes and isolation boundaries;
7. qualified internal review that specifically evaluates those selected components and their relevant `ISR-AUD-039/042` guarantees rather than relying only on provider-neutral design review; optional external review may be commissioned later;
8. a separate readiness/traffic enforcement component and its authority;
9. approved evidence-retention storage, readers, redaction and deletion controls when retention is requested;
10. for publication, either the separately approved retained evidence or exact independently authorized source artifacts with their storage/access conditions, recipients and disclosure scope; or
11. independent human interpretation of security-sensitive results.

These are prerequisites, not test results. Their absence must not be replaced with mocks while claiming end-to-end acceptance.

## 7. Mandatory internal review and optional external-review boundary

`EXTERNAL_REVIEW_NOT_YET_PERFORMED — OPTIONAL_UNDER_AUD-DEC-15`

Before executable work can be authorized or its output interpreted as sufficient acceptance evidence, qualified internal security/architecture reviewers must assess at least:

- the complete wrapper/capability trust boundary, use of Rails public APIs, unsupported topology rejection, and atomicity evidence design (`ISR-AUD-036/040`);
- the exact append-function order, structured SQLSTATE extraction, pre-entry versus in-function distinction, and no-fallback behavior (`ISR-AUD-041`);
- lifecycle-specific UTF-8 enforcement, restore target identity, source/attempt/invocation binding, and stale-evidence rejection (`ISR-AUD-039`);
- provider-specific attempt ownership, target-generation fencing, aggregate/worker truth, atomic promotion, and traffic-enforcement separation (`ISR-AUD-042`); and
- whether the proposed artifacts are sufficient to disposition the relevant finding without overstating provider, Rails, PostgreSQL, or operational guarantees.

The internal reviewers must also disposition the full canonical finding set required by the prerequisite matrix. A review of only these five findings does not by itself satisfy the Empty Slice 1 prerequisite. An optional external reviewer may later repeat or challenge this work, but no external review is represented as completed.

Provider-neutral internal review does not automatically satisfy provider-specific review. After `AUD-EA-AUTH-17/18` selection, written documentation must identify the selected provider/orchestrator, restore mechanisms and readiness/traffic-enforcement component, together with their guarantees, limitations, failure modes and isolation boundaries. Qualified internal reviewers must explicitly assess those selected components against the relevant `ISR-AUD-039/042` claims before `AUD-EA-AUTH-02`, provider-specific use of `AUD-EA-AUTH-06`, `AUD-EA-AUTH-07`, `AUD-EA-AUTH-09` or `AUD-EA-AUTH-12` can become operational. External review remains optional; provider guarantees, restore safety and promotion behavior remain unverified until the required executable evidence exists.

## 8. Proposed Owner authorization ballot

Every decision defaults to `NOT_AUTHORIZED`. Selecting one row does not select another. A dependency names a conjunctive use gate only: every named decision must be explicitly approved before the combined operation can occur, but no decision grants another. Artifact/harness scope and the exact privileged commands used to establish or observe it remain independent approvals; neither is a prerequisite for approving the other.

There are two privileged-command lifecycles. **Preparation use** may create or configure an already approved test artifact/harness only after mandatory internal review, `AUD-EA-AUTH-01`, `AUD-EA-AUTH-13`, and the corresponding artifact/harness decision are each explicitly approved; no finding-execution decision is required merely to prepare that authorized test surface. **Scenario use** additionally requires the applicable finding-execution decision and every artifact/harness decision named by that scenario. Artifact/harness approval never grants privileged commands, and `AUD-EA-AUTH-13` never grants artifact/harness scope or scenario execution.

The ballot contains **18 independent decisions**: preserved `AUD-EA-AUTH-01` through `15` plus new `AUD-EA-AUTH-16` through `18`.

**Recorded Owner decision for `AUD-EA-AUTH-01` — `APPROVED_WITH_CONDITIONS`:** approval is limited to preparing one empty, disposable Rails/PostgreSQL environment. It must be isolated from Production, use controlled access, and support teardown/disposal. It may contain no test schema, functions, roles, grants, harnesses, restore infrastructure or executable artifacts, and permits no privileged operation or scenario execution. Any activity outside this exact scope requires its own applicable authorization; `AUD-EA-AUTH-01` grants no dependent ballot.

**Recorded Owner decisions for `AUD-EA-AUTH-17/18` — `APPROVED_WITH_CONDITIONS — DESIGN_SELECTION_ONLY`:** AUTH-17 selects `LOCAL_DOCKER_COMPOSE_POSTGRESQL_18_7_DISPOSABLE_RESTORE_TARGET` with the four restore mechanism classes listed in its ballot row. AUTH-18 selects `DOCKER_COMPOSE_NETWORK_EXPOSURE_GATE` with deny-by-default, fail-closed, exact-generation-bound exposure. Both decisions are dated 2026-11-27. They authorize documentation and acceptance-test design only; no dependent ballot or executable work follows.

The selected topology, identity model, lifecycle, fencing requirements, exposure-gate contract, promotion failure windows, restore-class boundaries, evidence manifest and threat model are specified in [Organization-Level Audit Foundation — Security Design Closure §8.9](organization_level_audit_security_design_closure.md#89-auth-17auth-18-selected-disposable-acceptance-test-topology). That design specification does not authorize its own implementation or execution.

**Recorded Owner decisions for `AUD-EA-AUTH-02` through `16` — `DEFERRED — NOT_AUTHORIZED`:** all 15 decisions remain unauthorized. A deferred decision may be reconsidered only when its stated prerequisites and evidence are available. Deferral grants no implementation, provisioning, privileged-operation, restore, execution, retention, publication or production authority.

`AUD-EA-AUTH-01` remains the sole ballot that permits any environment preparation, limited to an **empty, inert** isolated Rails/PostgreSQL environment; it creates no test schema, roles, grants, functions, harnesses, restore infrastructure or executable artifacts. AUTH-17/18 select designs only. Every artifact, harness, provider-infrastructure, privileged-operation, restore and scenario-execution decision remains blocked until its mandatory internal review, technical prerequisites and separate Owner authorization are completed and recorded.

| Decision | Independent authorization question | Default | Exact prerequisite/condition | Explicitly does not authorize | Owner decision | Owner notes |
|---|---|---|---|---|---|---|
| `AUD-EA-AUTH-01` | Authorize creation of one empty, inert, isolated disposable Rails/PostgreSQL environment with no production connectivity, credentials or data? | `NOT_AUTHORIZED` | Environment identity, custody, network isolation and teardown plan; external review is optional and this inert scope does not depend on it | Test schema, roles, grants, functions, harnesses, restore infrastructure, privileged operations, executable artifacts or scenario execution | `APPROVED_WITH_CONDITIONS` | Owner approved 2026-11-27; exact inert scope above; grants no dependent ballot |
| `AUD-EA-AUTH-02` | Authorize provisioning of the selected provider-specific disposable restore infrastructure? | `NOT_AUTHORIZED` | `AUD-EA-AUTH-01`, `AUD-EA-AUTH-17` and `AUD-EA-AUTH-18`; written selected-component guarantees, limitations, failure modes and isolation boundaries; qualified internal review explicitly covering those selected components and relevant `ISR-AUD-039/042` guarantees; approved isolation, custody and teardown plan. Operational provisioning additionally requires the plan to name the separately approved relevant artifact/harness IDs from `AUD-EA-AUTH-06`, `07`, `16`; this is a conjunctive use gate, not a reverse approval dependency | Provider/component selection, test artifacts, harnesses, privileged operations, destructive restore, promotion, service release or scenario execution | `DEFERRED — NOT_AUTHORIZED` | Owner deferred 2026-11-27; reconsider only when stated prerequisites and evidence are available |
| `AUD-EA-AUTH-03` | Authorize implementation of the test-only Rails wrapper and capability harness for `ISR-AUD-036` and `ISR-AUD-040`? | `NOT_AUTHORIZED` | Applicable internal security/architecture review completed and recorded; `AUD-EA-AUTH-01`; approved exact diff | PostgreSQL artifacts, privileged commands, execution, production implementation or another finding | `DEFERRED — NOT_AUTHORIZED` | Owner deferred 2026-11-27; reconsider only when stated prerequisites and evidence are available |
| `AUD-EA-AUTH-04` | Authorize creation of test-only PostgreSQL function/schema artifacts needed to prove the actual Audit-SQL boundary for `ISR-AUD-036`, `ISR-AUD-040` and `ISR-AUD-041`? | `NOT_AUTHORIZED` | Applicable internal security/architecture review completed and recorded; `AUD-EA-AUTH-01`; approved exact SQL/migration diff | Privileged commands (`AUD-EA-AUTH-13` remains separate), scenario execution, production schema/migration/function changes or `ISR-AUD-039` artifacts | `DEFERRED — NOT_AUTHORIZED` | Owner deferred 2026-11-27; reconsider only when stated prerequisites and evidence are available |
| `AUD-EA-AUTH-05` | Authorize implementation of the PostgreSQL driver/adapter test harness required for `ISR-AUD-041`? | `NOT_AUTHORIZED` | Applicable internal security/architecture review completed and recorded; `AUD-EA-AUTH-01`; approved exact harness diff | Function/schema creation, privileged commands, execution or production adapter changes | `DEFERRED — NOT_AUTHORIZED` | Owner deferred 2026-11-27; reconsider only when stated prerequisites and evidence are available |
| `AUD-EA-AUTH-06` | Authorize implementation of the restore-lifecycle harness and evidence instrumentation for `ISR-AUD-039`? | `NOT_AUTHORIZED` | Canonical internal security/architecture review completed and recorded; `AUD-EA-AUTH-01`; approved exact provider-neutral harness/instrumentation scope. Provider-specific implementation additionally requires `AUD-EA-AUTH-17/18`, selected-component documentation and qualified internal review, plus `AUD-EA-AUTH-02` when it uses provisioned infrastructure | Provider/component selection, provider infrastructure, generation fencing, quarantine/promotion, readiness release, privileged operations or scenario execution | `DEFERRED — NOT_AUTHORIZED` | Owner deferred 2026-11-27; reconsider only when stated prerequisites and evidence are available |
| `AUD-EA-AUTH-07` | Authorize implementation of the shared restore control-plane harness for `ISR-AUD-039` and `ISR-AUD-042`, covering target-generation fencing, quarantine, pre-promotion checks, atomic promotion, readiness/traffic enforcement, service-acceptance denial and release evidence? | `NOT_AUTHORIZED` | `AUD-EA-AUTH-01`, `AUD-EA-AUTH-17` and `AUD-EA-AUTH-18`; written selected-component guarantees, limitations, failure modes and isolation boundaries; qualified internal review explicitly covering those selected components and relevant `ISR-AUD-039/042` guarantees; approved exact harness design. Implementation against provisioned infrastructure additionally requires `AUD-EA-AUTH-02`; privileged setup additionally requires `AUD-EA-AUTH-13`; these are conjunctive use gates, not reverse approval dependencies | Provider/component selection, infrastructure provisioning, privileged operations, destructive restore, scenario execution, actual service release or production control-plane authority | `DEFERRED — NOT_AUTHORIZED` | Owner deferred 2026-11-27; reconsider only when stated prerequisites and evidence are available |
| `AUD-EA-AUTH-08` | Authorize execution of the `ISR-AUD-036` scenario set? | `NOT_AUTHORIZED` | Applicable internal security/architecture review completed and recorded; `AUD-EA-AUTH-01`, `AUD-EA-AUTH-03`, `AUD-EA-AUTH-04` and `AUD-EA-AUTH-13` | Another finding, artifact/harness creation, retention, publication, implementation or production use | `DEFERRED — NOT_AUTHORIZED` | Owner deferred 2026-11-27; reconsider only when stated prerequisites and evidence are available |
| `AUD-EA-AUTH-09` | Authorize execution of the `ISR-AUD-039` lifecycle/restore scenario set? | `NOT_AUTHORIZED` | Applicable internal security/architecture and provider-specific review completed and recorded; `AUD-EA-AUTH-01`, `AUD-EA-AUTH-02`, `AUD-EA-AUTH-06`, `AUD-EA-AUTH-07`, `AUD-EA-AUTH-13`, `AUD-EA-AUTH-16`, `AUD-EA-AUTH-17` and `AUD-EA-AUTH-18` | Another finding, artifact/harness creation, production restore, actual service release, retention or publication | `DEFERRED — NOT_AUTHORIZED` | Owner deferred 2026-11-27; reconsider only when stated prerequisites and evidence are available |
| `AUD-EA-AUTH-10` | Authorize execution of the `ISR-AUD-040` scenario set, including independent observation of rejected pre-SQL paths and the supported path reaching the actual PostgreSQL Audit function/schema boundary? | `NOT_AUTHORIZED` | Applicable internal security/architecture review completed and recorded; `AUD-EA-AUTH-01`, `AUD-EA-AUTH-03`, `AUD-EA-AUTH-04` and `AUD-EA-AUTH-13` | Wrapper-only mock/stub evidence as end-to-end proof, another finding, artifact/harness creation, retention, publication or production use | `DEFERRED — NOT_AUTHORIZED` | Owner deferred 2026-11-27; reconsider only when stated prerequisites and evidence are available |
| `AUD-EA-AUTH-11` | Authorize execution of the `ISR-AUD-041` pre-entry/in-function scenario set? | `NOT_AUTHORIZED` | Applicable internal security/architecture review completed and recorded; `AUD-EA-AUTH-01`, `AUD-EA-AUTH-04`, `AUD-EA-AUTH-05` and `AUD-EA-AUTH-13` | Another finding, artifact/harness creation, retention, publication or production changes | `DEFERRED — NOT_AUTHORIZED` | Owner deferred 2026-11-27; reconsider only when stated prerequisites and evidence are available |
| `AUD-EA-AUTH-12` | Authorize execution of the `ISR-AUD-042` restore-fencing/promotion scenario set? | `NOT_AUTHORIZED` | Applicable internal security/architecture and provider-specific review completed and recorded; `AUD-EA-AUTH-01`, `AUD-EA-AUTH-02`, `AUD-EA-AUTH-07`, `AUD-EA-AUTH-13`, `AUD-EA-AUTH-17` and `AUD-EA-AUTH-18` | Another finding, provider/component selection, infrastructure/harness creation, actual service release, retention, publication or production promotion | `DEFERRED — NOT_AUTHORIZED` | Owner deferred 2026-11-27; reconsider only when stated prerequisites and evidence are available |
| `AUD-EA-AUTH-13` | Authorize only the exact named privileged PostgreSQL commands against specifically identified disposable targets? | `NOT_AUTHORIZED` | Approval prerequisites: applicable internal security/architecture review completed and recorded; `AUD-EA-AUTH-01`; exact commands, principals, targets, limits, rollback and observer plan. Preparation use must name one or more separately approved artifact/harness IDs from `AUD-EA-AUTH-03`, `04`, `05`, `06`, `07`, `16` and needs no execution ID. Scenario use must additionally name the applicable approved execution ID from `AUD-EA-AUTH-08`–`12` and every scenario-required artifact/harness ID. These are conjunctive use gates; neither side grants the other | Artifact/harness scope, provider infrastructure, scenario execution, general administration, production access or undeclared commands | `DEFERRED — NOT_AUTHORIZED` | Owner deferred 2026-11-27; reconsider only when stated prerequisites and evidence are available |
| `AUD-EA-AUTH-14` | Authorize retention of named test artifacts for a defined period with named readers and redaction controls? | `NOT_AUTHORIZED` | Security/privacy/evidence-handling review; named artifacts, storage, readers, retention and deletion controls | Scenario execution, publication, broader readership or indefinite retention | `DEFERRED — NOT_AUTHORIZED` | Owner deferred 2026-11-27; reconsider only when stated prerequisites and evidence are available |
| `AUD-EA-AUTH-15` | Authorize publication of a bounded acceptance report and named artifacts to named recipients? | `NOT_AUTHORIZED` | Completed evidence review; explicit recipients, disclosure scope and redactions. If publication references evidence retained under `AUD-EA-AUTH-14`, that decision must also be approved. Otherwise this decision must identify the exact independently authorized source artifacts and their storage/access conditions | Scenario execution, implementation, broader disclosure, production authority or any evidence retention | `DEFERRED — NOT_AUTHORIZED` | Owner deferred 2026-11-27; reconsider only when stated prerequisites and evidence are available |
| `AUD-EA-AUTH-16` | Authorize test-only migration artifacts, schema artifacts, `structure.sql` generation/loading and explicitly listed disposable test-data fixtures for `ISR-AUD-039` only? | `NOT_AUTHORIZED` | Applicable internal security/architecture review completed and recorded; `AUD-EA-AUTH-01`; approved exact artifact/fixture diff | Privileged commands, another finding, production schema/migrations/data, restore execution or scenario execution | `DEFERRED — NOT_AUTHORIZED` | Owner deferred 2026-11-27; reconsider only when stated prerequisites and evidence are available |
| `AUD-EA-AUTH-17` | Select a provider/orchestrator and the candidate provider-specific restore mechanisms for later documentation and internal review, with optional external review? | `NOT_AUTHORIZED` | Selected `LOCAL_DOCKER_COMPOSE_POSTGRESQL_18_7_DISPOSABLE_RESTORE_TARGET`; mechanism classes: fresh-target `structure.sql` load, logical restore without database creation, logical restore with database creation, and isolated physical restore into a newly created disposable data volume. Exact commands, archive formats, physical-backup creation method, principals, privileges, Docker Engine version and Compose version remain unspecified and require later documentation, review and applicable authorization | Provisioning, contract/purchase, credentials, privileged operations, restore, harness, scenario execution, promotion or service release | `APPROVED_WITH_CONDITIONS — DESIGN_SELECTION_ONLY` | Owner approved selection 2026-11-27; no dependent ballot or executable authority |
| `AUD-EA-AUTH-18` | Select the readiness/traffic-enforcement component and define its proposed scope for later documentation and internal review, with optional external review? | `NOT_AUTHORIZED` | Selected `DOCKER_COMPOSE_NETWORK_EXPOSURE_GATE`: deny-by-default and fail-closed; PostgreSQL/Rails targets publish no host ports; a separate gate alone may expose the acceptance endpoint; activation binds to the exact accepted target generation; health is observation only; stale, replayed, superseded, mixed-attempt and generation-mismatched requests are rejected. Exact gate/proxy implementation remains unresolved | Provisioning, implementation, traffic change, readiness release, promotion, privileged operations or scenario execution | `APPROVED_WITH_CONDITIONS — DESIGN_SELECTION_ONLY` | Owner approved selection 2026-11-27; no dependent ballot or executable authority |

Environment or selection authorization does not authorize schema/function changes, provider infrastructure, restore operations, privileged access, harness implementation or test execution. Artifact/harness authorization does not authorize the privileged commands used to establish it, scenario execution or production implementation. Privileged-operation authorization does not authorize artifact/harness scope or execution. Execution authorization does not authorize retention or publication. `AUD-EA-AUTH-14` never authorizes publication, and `AUD-EA-AUTH-15` never authorizes retention. No dependency grants another decision.

For approval-dependency and cycle analysis, the exact unconditional directed graph is: `01`, `14`, `15`, `17`, and `18` have no ballot-ID prerequisite; `02 -> 01,17,18`; `03 -> 01`; `04 -> 01`; `05 -> 01`; `06 -> 01`; `07 -> 01,17,18`; `08 -> 01,03,04,13`; `09 -> 01,02,06,07,13,16,17,18`; `10 -> 01,03,04,13`; `11 -> 01,04,05,13`; `12 -> 01,02,07,13,17,18`; `13 -> 01`; and `16 -> 01`. The graph is acyclic. The `AUD-EA-AUTH-15` publication-use gate conditionally also requires `AUD-EA-AUTH-14` only when retained evidence is referenced; without retained evidence, `15` instead requires exact independently authorized source artifacts and their storage/access conditions. This conditional use gate is not an unconditional `15 -> 14` approval edge.

Examples preserve the two privileged-command lifecycles: creating the approved Audit function for later `ISR-AUD-036/040/041` testing requires applicable internal review plus `01 + 04 + 13`, but not `08`, `10` or `11` until a scenario runs; creating the approved `ISR-AUD-039` schema/`structure.sql` surface requires internal review plus `01 + 16 + 13`, but not `09`; configuring an approved provider-specific control-plane harness with privileged commands requires the selected-component documentation/internal review plus `01 + 02 + 07 + 13`, but not `09` or `12`. When a scenario begins, its execution ID and every scenario-required artifact/harness ID become additional conjunctive gates. Neither side grants the other.

### 8.1 Complete finding-to-ballot cross-check

| Finding | Scenario groups | Environment | Provider infrastructure and selections | Artifact decisions | Harness decisions | Privileged operations | Required internal review / optional external review | Execution | Optional evidence handling |
|---|---|---|---|---|---|---|---|---|---|
| `ISR-AUD-036` | Idle-adapter proof; wrapper lease/ownership; joined reuse; atomic commit/rollback; ambient, nested, savepoint, switch, retry and context-change rejection; lifecycle invalidation | `AUD-EA-AUTH-01` | Not applicable | `AUD-EA-AUTH-04` | `AUD-EA-AUTH-03` | `AUD-EA-AUTH-13` | Canonical internal security/architecture review required and recorded; external review optional and not performed | `AUD-EA-AUTH-08` | Retention: `14`. Publication: `15`, plus `14` only when retained evidence is referenced; otherwise `15` names independently authorized source artifacts and storage/access conditions |
| `ISR-AUD-039` | Creation/migration/`structure.sql`; logical restore with/without `--create`; physical restore; server/client encoding; attempt/source/invocation/generation binding; stale/mixed/incomplete evidence rejection; quarantine, pre-promotion, promotion and service-acceptance evidence | `AUD-EA-AUTH-01` | `AUD-EA-AUTH-17`; `AUD-EA-AUTH-18`; `AUD-EA-AUTH-02` | `AUD-EA-AUTH-16` | Lifecycle/instrumentation `AUD-EA-AUTH-06`; shared control plane `AUD-EA-AUTH-07` | `AUD-EA-AUTH-13` | Canonical internal review plus qualified internal review explicitly covering selected provider/control-plane components; external review optional and not performed | `AUD-EA-AUTH-09` | Retention: `14`. Publication: `15`, plus `14` only when retained evidence is referenced; otherwise `15` names independently authorized source artifacts and storage/access conditions |
| `ISR-AUD-040` | Sole issuance; joined reuse; pre-SQL rejection; supported path reaching actual Audit SQL; invalidation; transfer, stale, retry, savepoint, check-in and reconnect rejection; independent boundary observation | `AUD-EA-AUTH-01` | Not applicable | `AUD-EA-AUTH-04` | `AUD-EA-AUTH-03` | `AUD-EA-AUTH-13` | Canonical internal security/architecture review required and recorded; external review optional and not performed | `AUD-EA-AUTH-10` | Retention: `14`. Publication: `15`, plus `14` only when retained evidence is referenced; otherwise `15` names independently authorized source artifacts and storage/access conditions |
| `ISR-AUD-041` | Pre-entry parse/resolve/bind/decode/coercion native errors; post-entry exact-session `AUE02`; no later statement; whole rollback; no alternate connection | `AUD-EA-AUTH-01` | Not applicable | `AUD-EA-AUTH-04` | `AUD-EA-AUTH-05` | `AUD-EA-AUTH-13` | Canonical internal security/architecture review required and recorded; external review optional and not performed | `AUD-EA-AUTH-11` | Retention: `14`. Publication: `15`, plus `14` only when retained evidence is referenced; otherwise `15` names independently authorized source artifacts and storage/access conditions |
| `ISR-AUD-042` | Exclusive attempt ownership; race/reuse/interruption/supersession; worker truth; generation fencing; quarantine; atomic promotion; replay rejection; readiness/traffic release evidence | `AUD-EA-AUTH-01` | `AUD-EA-AUTH-17`; `AUD-EA-AUTH-18`; `AUD-EA-AUTH-02` | No separate schema artifact established by the current scenario; any future artifact requires a new or amended independent decision | Shared control plane `AUD-EA-AUTH-07` | `AUD-EA-AUTH-13` | Canonical internal review plus qualified internal review explicitly covering selected provider/control-plane components; external review optional and not performed | `AUD-EA-AUTH-12` | Retention: `14`. Publication: `15`, plus `14` only when retained evidence is referenced; otherwise `15` names independently authorized source artifacts and storage/access conditions |

This ballot does not include or imply Empty Slice 1 implementation authorization, a producer, catalog population, runtime appender membership, deployment, production access, production implementation or Production Authorization.

## 9. Finding readiness summary

| Finding | Design status | Package readiness | Execution status | Principal blocker after package review |
|---|---|---|---|---|
| `ISR-AUD-036` | Design remediated; executable evidence absent | Scenario and evidence contract defined | `BLOCKED_PENDING_INTERNAL_REVIEW_AND_AUTHORIZATION` | Internal review, test-only wrapper/harness and executable evidence |
| `ISR-AUD-039` | Design-level verification preserved; executable evidence absent | Lifecycle/restore scenario contract defined | `BLOCKED_PENDING_INTERNAL_REVIEW_AND_AUTHORIZATION` | Internal/provider-specific review plus selected restore/fencing evidence mechanisms |
| `ISR-AUD-040` | Design-level verification preserved; executable evidence absent | Capability-lifecycle scenario contract defined | `BLOCKED_PENDING_INTERNAL_REVIEW_AND_AUTHORIZATION` | Internal review, test-only capability harness and executable evidence |
| `ISR-AUD-041` | Design remediated; executable evidence absent | Two-path error scenario contract defined | `BLOCKED_PENDING_INTERNAL_REVIEW_AND_AUTHORIZATION` | Internal review and exact function/adapter harness evidence |
| `ISR-AUD-042` | Design-level verification preserved; executable evidence absent | Restore race/promotion scenario contract defined | `BLOCKED_PENDING_INTERNAL_REVIEW_AND_AUTHORIZATION` | Internal/provider-specific review and unresolved ownership/fencing/atomicity evidence controls |

## 10. Package verdict

`OWNER_DECISIONS_RECORDED — AUTH-01_17_18_APPROVED_WITH_CONDITIONS — AUTH-02_TO_16_DEFERRED_NOT_AUTHORIZED`

The Owner approved only preparation of the empty, isolated, access-controlled, disposable environment described by `AUD-EA-AUTH-01` and the documentation/design selections in AUTH-17/18. AUTH-02 through AUTH-16 remain deferred and unauthorized. No infrastructure, artifact, harness, privileged operation, restore, scenario or promotion is authorized, and no expected observation is represented as an actual result. External independent review remains `EXTERNAL_REVIEW_NOT_YET_PERFORMED — OPTIONAL_UNDER_AUD-DEC-15`; mandatory internal review, every finding's evidence status, separate ballot prerequisite and provider-specific prerequisite remain in force.
