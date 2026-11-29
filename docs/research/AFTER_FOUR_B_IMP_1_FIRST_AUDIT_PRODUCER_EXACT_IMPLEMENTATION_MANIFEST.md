# AFTER FOUR — B-IMP-1 First Organization Audit Producer Exact Implementation Manifest

**Document status:** PROPOSED

> **Status:** `REVIEW_READY_MANIFEST_ONLY — NOT IMPLEMENTATION AUTHORIZATION — NOT REGISTERED — NOT ACTIVE`
> **Manifest:** `B-IMP-1`, version `1.1`, prepared 2026-11-28
> **Implementation baseline:** integrated `development` commit `815614660c27504b3f834b9572d4e79503228d8f`, subject to §14 repository reconciliation.

## 1. Authority, tuple and exclusions

The Owner-approved proposed tuple is:

| Field | Exact value |
|---|---|
| Producer | `identity.authorization_administration` |
| Event | `user_employee_link_correction_completed` |
| Version | `1` |
| Stable attempt identity | Immutable correction-request UUID |
| Actor | Human, required |
| Failure class | `atomic_fail_closed` |
| Occurrence time | Finite server-captured correction decision time inside the transaction |

The source decisions are `ODP-ID-01`, `ODP-AUD-01`, and the Owner's B-IMP-1 tuple approval. This does **not** approve an Audit catalog row, projection/hash artifact, producer credential, runtime membership, correction implementation, producer activation, deployment or production use. Canonical Audit documents and catalog remain unchanged.

## 2. Architecture baseline reconciliation

### 2.1 Historical manifest baseline

At the original `815614660c27504b3f834b9572d4e79503228d8f` manifest baseline, the Organization-level Audit package was reviewed design rather than code. The approved placement was `Platform::AuditEvidence` under the existing dependency-free strict Platform package, but no `backend/app/contexts/platform/audit_evidence/` directory, Organization event catalog/store, append function, transaction capability or runtime producer existed.

### 2.2 Current-baseline reconciliation — 2026-11-30

At the current integrated baseline `ed7ae682e9d6ea42660db94bf45bd78085f35a7f`, PR #142 has implemented the empty-by-default Organization-level Audit foundation under `Platform::AuditEvidence`: the migration-managed catalog and event store, append function, Domain/Application values, deny-by-default registration port, PostgreSQL appender, wrapper-owned transaction capability and pending-receipt boundary now exist. Local disposable PostgreSQL privilege and Rails runtime-pool acceptance evidence also exists. The repository catalog remains empty by default, no concrete production registration registry is composed, and no Audit producer, reader, route, job or business integration is active. The [Foundation Decision Package](organization_level_audit_foundation_decision_package.md) and [Logical Contract](organization_level_audit_logical_contract_design.md) retain their stated authority; implementation does not silently approve a registration or producer.

Identity currently has a read-only [`UserEmployeeLink`](../../backend/app/contexts/identity/domain/entities/user_employee_link.rb) and reader port, but no link persistence, correction request, close-and-replace command, provenance store, or correction transaction. Existing legacy [`AuditEvent`](../../backend/app/models/audit_event.rb) is Branch-scoped and accepts raw actor IDs; it cannot satisfy this Organization-level event and must not be reused or given a fabricated Branch.

Consequently B still has two hard predecessors: separately authorized and accepted empty Audit Slice 1, and separately authorized and accepted Identity User–Employee correction persistence/command. PR #142 supplies implementation and local executable evidence for the first predecessor, but this reconciliation found no explicit authoritative record that proves B-IMP Gate 2's separate authorization-and-acceptance requirement has been granted. Gate 2 therefore remains `PENDING / AUTHORITY_UNDETERMINED`; a merge and passing tests are not Owner authorization. The same primary PostgreSQL database can support atomicity only through the implemented Audit wrapper-owned outer transaction. The exact B integration must be independently reviewed against that concrete API before authorization. Platform must not call an Identity service by name, import an Identity type, or gain an Identity dependency. Arbitrary ambient transactions and asynchronous/outbox substitutes remain unacceptable.

## 3. Producer contract

The Identity producer adapter exposes one compile-time operation, `USER_EMPLOYEE_LINK_CORRECTION_COMPLETED_V1`; callers cannot supply producer, event, version or failure class strings. A trusted human `AuthenticatedActor`/`TrustedAuthorizationContext`, Organization identity, immutable correction-request UUID and applied correction result are required. The event target is the correction request, not a mutable employee name or raw proof. The Platform-issued capability permits only the reviewed append operation within the wrapper-owned boundary; it exposes no raw connection, transaction object, commit, rollback, savepoint or generic SQL/write interface.

Proposed minimal flat metadata allowlist:

- `predecessor_link_id` — canonical UUID;
- `successor_link_id` — canonical UUID;
- `reason_code` — registered bounded code, not free text;
- `approval_reference` — opaque bounded reference;
- `step_up_reference` — opaque bounded action-bound assurance reference.

All five keys are required for an applied correction. Unknown, nested, null, oversized or duplicate keys fail closed. Names, email/phone, employee details, contact information, raw identity proof, free text, credentials, secrets, session tokens and before/after payloads are prohibited. `occurred_at` is captured by the authoritative server clock immediately after the close-and-replacement decision and before append; `recorded_at` remains database assigned. No Branch field exists.

The stable attempt key is the immutable correction-request UUID and is stable across retries. Replay must match every immutable event fact. Same key with different link, actor, time, outcome or metadata is an integrity conflict.

## 4. Transaction, retry and failure model

Identity/composition invokes the Platform Audit outer wrapper and supplies one reviewed, correction-specific operation/callback. Platform leases the primary connection, proves the adapter is idle with no ambient transaction, opens and owns the outer transaction, and yields its narrowly scoped participation capability to that opaque operation. The callback invokes the Identity correction use case; Identity owns the mutation, uses its own repository, and uses the capability only to append the approved event through the Platform Audit Application contract. Platform knows only the generic reviewed operation protocol and Audit-owned values: it does not call Identity, import Identity types, select the Identity repository, or acquire an Identity dependency.

The callback is not a public generic transaction escape hatch. The implemented `Infrastructure::OwnedTransaction` currently yields a transaction participation capability together with its bound connection; B must not treat that low-level shape as approval of a producer-specific public contract. A later correction-specific executor/adapter must constrain the callback to the exact use case, prevent transaction control or unrelated writes, and prove that the Identity repository and Audit appender use the same bound connection, transaction identity and capability. Platform commits only after both the Identity mutation and append return successfully; a `PendingAppendReceipt` is not committed success. Callback failure, append failure or commit ambiguity returns no success.

The correction closes the erroneous link and inserts a provenance-linked replacement; historical attribution is never rewritten. Append failure, unknown producer/event/version, missing actor/session evidence, invalid provenance, timeout, metadata violation, connection loss, serialization/deadlock failure, commit ambiguity or correction failure unwinds the whole mutation. No append occurs for a rejected or unapplied correction. A bounded whole-operation retry may run only under a separately accepted retry policy using the same correction-request UUID. An identical committed retry returns the original correction and Audit event; it does not create a second link or event. There is no best-effort fallback, second connection, background append or legacy Branch event.

## 5. Exact existing files to modify

These are the only existing files B would modify after both predecessors exist:

| Existing path | Exact change | Ownership |
|---|---|---|
| [`backend/app/contexts/identity/package.yml`](../../backend/app/contexts/identity/package.yml) | Add `app/contexts/platform` for the Identity Infrastructure adapter's use of the Audit Application contract. | Packwerk only; Identity Domain/Application do not depend on Platform Infrastructure. |
| [`backend/app/composition/identity_composition.rb`](../../backend/app/composition/identity_composition.rb) | Wire the correction command to the Platform wrapper and event adapter after catalog registration is separately authorized. | Composition; no controller/route. |
| [`backend/spec/architecture/pos_authorization_dependency_spec.rb`](../../backend/spec/architecture/pos_authorization_dependency_spec.rb) | Enforce allowed dependency and block legacy `AuditEvent`, raw actor and Branch fabrication. | Architecture test. |

`backend/db/structure.sql` is not changed by B's producer adapter. Any future catalog-row migration belongs to a distinct catalog-registration authorization and is excluded here.

## 6. Exact new files proposed

The Identity correction predecessor must first create a reviewed command at the exact proposed path `backend/app/contexts/identity/application/use_cases/correct_user_employee_link.rb` and its Identity-owned repository/schema. B does not create or redefine that command.

| Proposed B path | Owner/layer and reason | Reused seam |
|---|---|---|
| `backend/app/contexts/identity/application/contracts/user_employee_link_correction_audit_fact.rb` | Identity Application; minimized applied-result fact, constructed only from the correction result. | Future correction command output. |
| `backend/app/contexts/identity/application/ports/authorization_administration_audit_log.rb` | Identity Application; one event-specific method, no generic producer/event strings. | Platform Audit Application through Infrastructure. |
| `backend/app/contexts/identity/application/ports/authorization_administration_atomic_executor.rb` | Identity Application; invokes a wrapper-owned correction-only operation contract and receives only the scoped Audit participation capability. | Platform outer transaction without exposing Active Record/PG or transaction control to Application. |
| `backend/app/contexts/identity/infrastructure/adapters/platform_authorization_administration_audit_log.rb` | Identity Infrastructure; maps trusted correction fact to the approved producer operation. | Implemented `Platform::AuditEvidence::Application::Append` seam, after exact registration authorization. |
| `backend/app/contexts/identity/infrastructure/adapters/platform_authorization_administration_atomic_executor.rb` | Identity Infrastructure; invokes the Platform-owned outer wrapper through a correction-specific constraint, rejects ambient/alternate-connection entry and never gives Platform an Identity dependency. | Implemented `OwnedTransaction` seam, subject to independent API/scope review. |
| `backend/spec/domains/identity/application/user_employee_link_correction_audit_spec.rb` | Application contract/fake tests for event-on-applied-only, trusted actor and exact facts. | Future correction spec support. |
| `backend/spec/domains/identity/infrastructure/platform_authorization_administration_audit_log_spec.rb` | Adapter mapping, provenance, metadata and pending-receipt tests. | Future Platform Audit test helpers. |
| `backend/spec/integration/user_employee_link_correction_audit_atomicity_spec.rb` | Same-transaction commit/rollback, append failure, commit ambiguity and retry tests. | Primary PostgreSQL integration convention. |
| `backend/spec/integration/user_employee_link_correction_audit_concurrency_spec.rb` | Identical/conflicting duplicate correction-request races. | PostgreSQL concurrency convention. |

No Platform file is listed because the implemented empty Slice 1 remains a predecessor, not part of the first-producer change. No catalog fixture, migration, seed or registration hash is proposed under this authority.

## 7. Files preserved unchanged

The legacy Branch [`AuditEvent`](../../backend/app/models/audit_event.rb), its migration/adapters, Audit canonical design documents, Platform package configuration, Identity Domain entities, Organization/Workforce models, controllers/routes, Payments, Orders, Catalog, CE-02/CE-03 and all production configuration remain unchanged. Existing historical link rows are never updated or reassigned.

## 8. Dependency and ownership graph

```text
ODP-ID-01 exact correction manifest + Identity persistence (separate authorization)
  -> Identity/composition invokes Platform outer wrapper with reviewed correction callback
       -> Platform verifies idle primary connection and opens/owns transaction
       -> Platform yields narrow Audit participation capability
            -> callback invokes Identity::Application::UseCases::CorrectUserEmployeeLink
                 -> Identity repository (close + provenance-linked replacement)
                 -> Identity producer-specific Audit port uses scoped capability
                      -> Platform::AuditEvidence::Application append
       -> Platform commits and only then returns committed success

Platform --X--> Identity types, repositories or dependency
Identity --X--> ambient transaction, transaction control or alternate connection
Catalog registration remains a separate authorization prerequisite
```

Identity owns and invokes correction meaning, mutation, idempotency and minimized event facts. Platform owns producer registration, envelope validation, failure class, connection preconditions, outer transaction, scoped capability, append persistence and commit result. Composition supplies trusted Identity/Organization evidence and the exact correction callback. Organization and Workforce records are referenced through contracts, never manipulated by Identity Infrastructure. Platform gains no Identity dependency. Identity adds one permitted Infrastructure-to-Platform Application dependency, so no Packwerk cycle is introduced.

## 9. Acceptance and test matrix

| Case | Required result |
|---|---|
| Valid applied correction | One predecessor closure, one successor, one v1 event, same transaction, trusted human actor, no Branch. |
| Identical retry/duplicate delivery | Original committed correction/event returned; no second mutation/event. |
| Conflicting same attempt ID | Integrity conflict; no mutation/event. |
| Unknown producer/event/version or unregistered tuple | `event_not_approved`; whole mutation rolls back. |
| Missing/untrusted human, session or Organization provenance | Rejected before mutation/append; raw actor UUID is insufficient. |
| Invalid/unknown/nested/sensitive metadata | Rejected; no payload leakage and no mutation. |
| Append timeout/storage/SQLSTATE/commit ambiguity | Whole transaction fails; no success result or alternate append. |
| Correction persistence failure | No event and no partial link state. |
| Append failure after mutation statement | Predecessor/successor changes roll back. |
| Platform dependency direction | Platform source/package contains no Identity import, type, callback specialization or dependency; Identity Infrastructure depends only on Platform Audit Application. |
| Callback capability scope | Callback can invoke the exact correction use case and approved append only; no raw connection, commit, rollback, savepoint, generic SQL or unrelated repository is available. |
| Ambient or alternate connection | Entry with an existing transaction, connection switch or mismatched adapter/transaction identity fails before mutation/append. |
| Commit boundary | Pending append/mutation results remain internal; caller receives success only after Platform confirms the outer commit. |
| Event version compatibility | v1 exact registration accepted only; v0/v2 and schema drift rejected. |
| Cross-Organization/false Branch | Rejected; event contains exact Organization and no Branch field. |
| Concurrent identical/conflicting requests | One durable truth; loser resolves as exact replay or conflict after whole-transaction retry policy. |

## 10. Security invariants

Producer/type/version/failure class are code-and-catalog bound, never caller fields. Human authority comes from trusted issued context, never raw IDs. Correction request is immutable. Metadata is flat and allowlisted. No Branch is fabricated. No PII/raw proof is placed in metadata. Mutation and append are atomic on one primary database/connection. Pending receipts are never external success. Catalog denial is fail closed. The legacy Branch store is neither fallback nor duplicate sink.

Platform owns and opens the only supported outer transaction and remains independent of Identity. The supplied callback is correction-specific, receives no arbitrary transaction control and cannot authorize unrelated writes. Identity cannot enter through an ambient transaction, switch connections or commit independently; its repository and Audit append must demonstrate participation in the exact Platform-owned transaction. Success exists only after Platform confirms commit.

## 11. Migration and rollback

B has no schema migration. Catalog registration is a separate immutable governance artifact and migration/release package. Producer code may be removed while its durable events and registration remain immutable; rollback must disable runtime composition first and preserve evidence. Once any event exists, neither event rows nor the registration may be deleted by ordinary rollback. Forward-disable/retire is required.

## 12. Independent review

Required before implementation authorization: Identity correction-manifest review, DDD/Packwerk review, application-security review of trusted actor/provenance and metadata minimization, PostgreSQL transaction review, and Audit architecture review confirming the actual implemented wrapper API. Required before registration/activation: independent review of the exact registration projection/hash, SQL privileges, finite-time/retry policy, producer credential/provenance, same-connection atomicity evidence and adversarial tests. Production requires Control Acceptance, Operational Acceptance and separate Production Authorization.

## 13. Cross-manifest relationship

B is independent of A recovery; neither must precede the other's dormant Domain work. B cannot activate A because recovery requires different event registrations. C can build Domain/persistence independently, but Catalog publication activation depends on the same Audit foundation and three distinct Catalog event registrations; C's Order confirmation/snapshot Organization Audit responsibility remains separately unresolved. A and C share the future action-bound step-up capability; B's correction also requires its own approved step-up rule. There is no circular code dependency: Identity/Catalog/Orders producer-side adapters depend inward on Platform Audit Application, never the reverse.

## 14. Gates, blockers and stop conditions

1. Safely reconcile active worktree `c05b7ed...` plus concurrent changes to integrated `development` `8156146...`.
2. Separately authorize, implement and accept empty Audit Slice 1. PR #142 supplies implementation and local acceptance evidence, but no explicit authoritative record located by this reconciliation proves the separate authorization-and-acceptance gate; retain Gate 2 as `PENDING / AUTHORITY_UNDETERMINED` until such evidence is cited or the Owner decides it.
3. Separately authorize, implement and accept ODP-ID-01 correction persistence/command and its exact step-up rule.
4. Independently review the concrete wrapper API; stop if it cannot atomically include Identity mutation on the same primary connection.
5. Separately approve the exact immutable registration/projection for this tuple. This manifest does not do so.
6. Authorize this exact B file set, implement without runtime route, and pass §9.
7. Separately authorize composition/producer activation, then Control/Operational Acceptance and Production Authorization.

Stop rather than substitute an outbox, cross-database write, caller-owned ambient transaction, legacy Branch event, raw actor ID or best-effort append.

## 15. Validation plan and disposition

For an authorized implementation: exact RSpec files in §6; Audit foundation conformance suite; `bin/packwerk check`; isolated PostgreSQL atomicity/concurrency tests; static forbidden-path searches; `git diff --check`; Markdown link validation. No application, test, migration or database command was run for this manifest.

Disposition: `MANIFEST_REVIEW_READY_WITH_HARD_PREDECESSORS`. Canonical registration and producer activation remain unauthorized.
