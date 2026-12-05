# AFTER FOUR — POS 2E Preparation Execution Design

**Document status:** CANONICAL

**Decision status:** `OWNER_AUTHORIZED_IMPLEMENTATION_BASELINE`

**Date:** 2026-12-05

**Controlling decisions:** [ADR-0015](adr/0015-pos-2e-preparation-execution.md) and [ADR-0016](adr/0016-pos-2e-settlement-and-worker-authority.md)

**Implementation status:** `PR_194_INTEGRATED — AUTHORITY_COMPLETION_PR_CANDIDATE_NOT_MERGED_OR_DEPLOYED`

**Scope:** Phase 0 architecture closure and the implemented Phase 1–4 source manifest. This document grants no deployment, Production migration, Production data mutation, Operational Acceptance, or First Branch launch authority.

## 1. Milestone boundary

POS 2E means **Preparation & Kitchen Execution**. It accepts an already eligible Preparation Dispatch, creates one immutable Preparation Ticket containing one Preparation Item per supported source Order Item, exposes a Branch-scoped queue/detail view, and lets authorized Branch workers start and complete Items and explicitly complete a ready Ticket.

POS 2D is complete and integrated. Payment/Settlement mutation, Inventory/Recipe consumption, Catalog lifecycle/applicability, station routing, worker assignment, exception/remake/cancellation, handover, Order closure, printing, frontend, deployment, and Production operations remain outside POS 2E.

## 2. Domain model and lifecycle

`PreparationTicket` is the aggregate root. `PreparationItem` is an entity within that aggregate, not an independent aggregate root.

| Concept | Identity and immutable evidence | Lifecycle evidence |
|---|---|---|
| Preparation Ticket | Ticket, Dispatch, Order, Organization, Branch, order display reference, accepted time | status, version, first-start time, completion actor/time |
| Preparation Item | Item and source Order Item identities, Product/Variant display snapshots, modifier snapshot, quantity, optional note | status, start actor/time, completion actor/time |

Ticket transitions:

```text
queued --first Item start--> in_progress --explicit complete when every Item is completed--> completed
```

Item transitions:

```text
queued --explicit start--> in_progress --explicit complete--> completed
```

Rules:

1. Every supported immutable source Order Item creates exactly one Preparation Item, including ready-to-serve products.
2. Quantity remains one immutable Item attribute; no quantity-level progress exists.
3. A Ticket contains at least one Item.
4. The first Item start moves a queued Ticket to `in_progress`; later Item starts preserve that state.
5. Item completion never completes a Ticket automatically.
6. Ticket completion is a separate human command and requires every Item to be completed.
7. Completed execution evidence is immutable; no first-release command reopens or mutates it.
8. Ticket completion is neither customer handover nor Order closure.

## 3. Cross-context interfaces

### 3.1 Immutable Orders snapshot

Orders Application exposes one read interface for Preparation acceptance. Its result is one of `found`, `not_found`, `unsupported`, `inconsistent`, or `unavailable` and carries a safe failure reference when unavailable.

The found contract contains:

- Order ID, Branch ID, order number, lifecycle status, commercial schema version, confirmation time, and current Order version;
- one immutable entry for each source Order Item: source ID, Product/Variant names and identities, modifier snapshot, quantity, optional note, confirmation time, accepted Price Version/publication references and commercial fingerprint needed for traceability; and
- a deterministic snapshot fingerprint over the accepted fields.

Preparation composition resolves the Branch through the existing Organization Application ancestry query and adds the authoritative Organization ID. Organization/Branch mismatch, a non-Confirmed lifecycle, schema version without supported immutable Items, no Items, a mutable/unconfirmed Item, or a fingerprint mismatch fails closed. Acceptance asks the Orders Application seam for a locked snapshot; Orders Infrastructure invokes the restricted `preparation_lock_order_snapshot` database function and then reads the complete confirmed Item set. Preparation does not access Orders or Organization Active Record classes and never reads current Catalog data.

### 3.2 Dispatch/Outbox acceptance

The external seam is one `AcceptDispatch` Application command invoked with a claimed Outbox event ID, attempt ID, and lease token. Dispatch identity is derived from the persisted event/attempt rather than trusted caller input. The implementation owns claim verification, snapshot acquisition, aggregate creation, canonical Audit append, Dispatch transition, attempt evidence, and Outbox acknowledgement.

The existing Outbox event key `preparation.dispatch_requested:{dispatch_id}` and event type `preparation.dispatch_requested` remain stable. The Outbox event UUID is also the system invocation UUID. A successful replay locates the existing Ticket and verifies Dispatch, Order, Organization, Branch, order number, snapshot fingerprint, the complete source Item identity set, and every retained Item fact. Any missing/additional/changed Item or incompatible duplicate is an integrity failure, not a new Ticket and never a repair.

Failure classes are:

| Class | Examples | Disposition |
|---|---|---|
| transient | connection timeout, dependency unavailable, lock timeout | retain pending delivery; bounded retry/backoff |
| unsupported | legacy Order without immutable source Items | retain evidence; no Ticket; manual evidence-backed reconciliation |
| integrity | scope/payload/fingerprint mismatch, incompatible duplicate | retain evidence; stop automatic retry until reviewed |
| permanent | missing Dispatch/Order or invalid terminal state | retain evidence; stop automatic retry until reviewed |

No failed attempt partially creates Ticket/Items or acknowledges the Outbox event. After a committed response loss, replay returns the same Ticket.

## 4. Audit contracts

### 4.1 System producer

| Field | Value |
|---|---|
| producer | `preparation.dispatch_consumer` |
| producer version | `1` |
| event | `preparation.ticket.created` |
| event schema version | `1` |
| actor type | `system` |
| invocation | Outbox event UUID; identical across delivery attempts |
| target | `preparation.ticket` / Ticket UUID |
| stable attempt | `preparation/ticket_created/{dispatch_id}` |
| required scope | Organization and Branch from authoritative ancestry/snapshot |
| correlation | Dispatch UUID |
| causation | Outbox event UUID |

The Audit catalog registration allows this event only. The worker cannot execute the generic system append function. Its Preparation-specific wrapper requires the active private intake context, validates exact producer/version/invocation/correlation/causation/target/metadata, requires a newly inserted current-transaction event, and binds that event to transition completion. It forbids human actor/Session fields and does not weaken human registrations or expose a generic runtime writer.

### 4.2 Human producer

Producer `preparation.work_execution`, event schema version `1`, registers only:

- `preparation.item.started`;
- `preparation.item.completed`; and
- `preparation.ticket.completed`.

Each append uses the sealed Identity authorization to preserve actor User, Session, capability, authority kind, Role Assignment, Employee reference where present, assurance reference where present, Organization, Branch, request correlation, resource, before/after state digests, idempotency identity, outcome, and authoritative timestamp. Business state, command receipt, and Audit Evidence commit atomically.

## 5. Authorization and HTTP contract

Capabilities:

- `pos.preparation.work.read` for Owner, assigned Branch Manager, and assigned Staff;
- `pos.preparation.work.execute` for Owner, assigned Branch Manager, and assigned Staff.

The existing Identity business-authorization calculation remains authoritative. The HTTP Branch is an untrusted target. Non-Owner access requires current Role Assignment, User–Employee Link, and Employee Branch Assignment. Concealed scope/resource failures return `resource_not_found`.

Planned v1 routes:

| Method and path | Capability | Contract |
|---|---|---|
| `GET /api/v1/branches/{branch_id}/preparation-tickets` | read | bounded queue; optional lifecycle status filter; `(created_at, id)` keyset cursor bound to Branch/filter |
| `GET /api/v1/branches/{branch_id}/preparation-tickets/{id}` | read | Ticket and immutable Item details, timestamps, version/ETag |
| `POST /api/v1/branches/{branch_id}/preparation-tickets/{ticket_id}/items/{id}/starts` | execute | empty data; `Idempotency-Key`; `If-Match` |
| `POST /api/v1/branches/{branch_id}/preparation-tickets/{ticket_id}/items/{id}/completions` | execute | empty data; `Idempotency-Key`; `If-Match` |
| `POST /api/v1/branches/{branch_id}/preparation-tickets/{id}/completions` | execute | empty data; `Idempotency-Key`; `If-Match` |

Queue default limit is 25 and maximum is 100. Ordering is `created_at ASC, id ASC`, keeping oldest work first. The cursor is encrypted/authenticated and binds Branch plus normalized status filter. Detail exposes no Payment credential, Audit payload, commercial margin/cost, or persistence model.

The existing `GET /api/v1/branches/{branch_id}/orders/{order_id}/preparation` remains compatible and may add the resulting Ticket reference/status without changing its authorization or exposing execution internals.

Commands and aggregate reads return the quoted strong ETag `"v{version}"`, where `version` is the persisted Ticket lock version. Mutation requests accept only that exact quoted form in `If-Match`; malformed or stale values fail as `409 concurrent_modification`. Successful non-replayed commands advance the version once, while replay returns the retained result/version and appends no Audit event. Responses also expose `Idempotent-Replayed`. Stable errors include `resource_not_found`, `forbidden`, `invalid_request`, `invalid_state_transition`, `preparation_items_incomplete`, `concurrent_modification`, `idempotency_conflict`, and retryable `service_unavailable`. Raw exceptions are never returned.

## 6. Persistence and transaction invariants

Additive relations:

1. `preparation_tickets`: unique Dispatch, scope/source identities, immutable accepted snapshot fingerprint/reference, status, version, lifecycle actors/times.
2. `preparation_items`: Ticket/source Item identities, immutable display/instruction snapshot, quantity, status, lifecycle actors/times.
3. `preparation_execution_receipts`: append-only human command replay/concurrency/Audit binding;
4. `preparation_dispatch_quarantines`: immutable terminal poison/exhaustion evidence; and
5. private `preparation_transition_contexts` and `preparation_delivery_contexts`: transaction-bound enforcement state with no runtime table grant.

The existing `preparation_dispatch_attempts` relation records consumer/retry attempt number, Outbox invocation, unguessable lease token, worker identity, expiry/heartbeat, timestamps, status and safe failure classification; no second attempt table is introduced. Attempt number is bounded to eight by Application policy and the claim function. Outbox processing state remains on `outbox_events`; no second queue or business source of truth is introduced.

PostgreSQL enforces unique Dispatch/Ticket, unique Ticket/source Item, Organization/Branch/source consistency, allowed state/timestamp combinations, positive quantity, immutable snapshots and terminal evidence, valid receipt/Audit binding, and append-only attempt/receipt evidence. Application validations mirror but do not replace these constraints.

Acceptance locks the Outbox event, Dispatch, source Order, and source Order Items in that order before creating or replay-validating the aggregate. The source function uses `FOR SHARE` and stable Item identity order, preventing a mixed snapshot without granting the worker direct Order mutation. Human commands lock the Ticket first and then the addressed Items in stable UUID order. The Ticket row is the aggregate serialization boundary: different Item commands may wait, but they cannot produce a stale Ticket version or complete a Ticket against an incomplete Item set.

## 7. Migration and runtime security

Authority-completion migrations `20261205108000` and `20261205109000` supersede the remaining broad-access description below. The worker has no base-table read on `preparation_dispatch_attempts`; candidate and active-attempt functions return token-free projections, while claim alone returns the newly generated lease capability. Durable failure evidence binds a terminal classification to the exact event, Dispatch where present, Attempt, invocation, failure reference, source fingerprint where available, facts, producer, and database decision time. Quarantine accepts structural facts or matching admitted evidence, and retry exhaustion counts only retained admitted failures.

The ordinary runtime has `SELECT`, not generic DML, on Payment and Payment Attempt. Payment target creation requires the active Order-confirmation context. Cash settlement requires a live Identity Session, exact capability, locked role/Workforce/MFA scope, locked Order and Payment, database-derived time, and one transaction-bound Payment settlement context. Only the protected apply function can persist the exact derived Attempt/Payment result; completion additionally requires the exact correlation-bound Payment Audit event and matching Dispatch or late-review evidence. The Preparation trigger requires that applied context before it may open the handoff context. Deferred completion keeps Payment, Attempt, Audit, Dispatch, Outbox and related evidence atomic. See the [completion record](../research/after_four_pos_2e_authority_integrity_improvement_plan.md) for deployment ordering and limitations.

Migrations `20261205104000` through `20261205107000` harden retained attempts, add leases/quarantine, add transition enforcement, and close settlement/worker authority bypasses. They use a five-second lock timeout, five-minute statement timeout, deterministic lock order, and populated-data preflights. They never backfill Tickets/Items or invent actors, classifications, references, leases, settlement provenance, or Audit history. Unsupported failed attempt history is rejected before DDL; legitimate terminal legacy system attempts remain unleased compatibility evidence, while legacy started system attempts must be reconciled before lease constraints can be installed. Migration `1070` additionally rejects every historical Dispatch that lacks one exact matching Outbox event and persisted fully settled Payment/Attempt evidence.

Timeout or preflight failure rolls back the migration transaction without a partial schema. The migration takes reviewed locks to create relations, constraints, indexes, functions/triggers, and grants. It does not rewrite Orders, Order Items, Payments, Dispatches, Outbox events, or Audit events. Roll-forward or checkpoint restore is the supported recovery; destructive rollback of retained evidence is not supported.

The runtime principal receives only the exact table/function privileges used by HTTP composition; guarded triggers require a live Identity/Workforce-backed private execution context and exact receipt/Audit completion. It has no direct `INSERT` on `preparation_dispatches` or `outbox_events`. An eligible unpaid-to-fully-paid Payment transition opens a private, backend-and-transaction-bound settlement context from the locked Order, Payment, exact succeeded Attempt and Organization/Branch ancestry. The runtime may execute only `preparation_create_settlement_handoff(uuid)`, whose sole input is a fresh Dispatch identity; it derives the Order/Payment/Branch tuple, timestamps, idempotency key, Outbox identity and payload from that context and creates the pair atomically. Deferred completion rejects a missing half, rollback removes Payment/context/Dispatch/Outbox together, and runtime/worker roles cannot read or forge the context. A late or otherwise ineligible settlement opens no context and continues through the existing review-case path.

The worker principal receives table access required by intake but all protected mutations must pass the claim, snapshot-lock, transition, delivery, and Preparation-specific Audit functions. It cannot execute the settlement handoff or generic system append function. `ScheduleDispatchIntake` and `DispatchRecoveryPolicy` remain the Application owners of ordinary recovery decisions. PostgreSQL supplies the hostile-caller floor: worker function signatures accept no lease expiry, clock, retry maximum, retry timestamp, or quarantine reason; claim derives an exact two-minute fixed lease and hard eight-attempt cap; failure accepts only the Application's explicit error-code/classification pairs and derives the exact `5, 15, 45, 120, 300, 600, 1200, 1800`-second backoff; a terminal retained failure cannot be reclaimed as retryable; heartbeat cannot extend the original lease; and quarantine derives eligibility/reason from retained event/attempt state and is unique per event. Lease expiry is compared with database time sampled after the protected row lock is acquired, so a lock wait cannot preserve stale authority. Private contexts are owned by the application owner, have no runtime/worker table privileges, are backend/transaction-bound, and have deferred completion triggers. Provisioner, verifier, `structure.sql`, schema equivalence, and actual-role positive/negative tests change together.

## 8. Phase implementation manifest

### Phase 1 — intake

- Orders Application: preparation snapshot contracts/query/port and Orders Infrastructure reader.
- Preparation Domain: Ticket aggregate, Item entity, identifiers/errors.
- Preparation Application: acceptance command, snapshot/ancestry/outbox/audit/repository/unit-of-work ports and result contracts.
- Preparation Infrastructure: Ticket/Item/attempt/outbox persistence, mappers, repository, consumer job and adapters.
- Platform Audit Evidence: system actor value/request/appender and Preparation registrations without weakening human append behavior.
- Composition: Orders/Organization snapshot adapter and Preparation intake composition.
- Database/security: one additive POS 2E migration, `structure.sql`, exact grants/provisioner/verifier/supplement.
- Tests: Domain/Application tracer slices; PostgreSQL duplicate consumers, rollback, replay, Audit atomicity, migration empty/populated, privilege positive/negative and existing Dispatch recovery regression.

### Phase 2 — reads

- Preparation Application query contracts/ports for queue and detail.
- Preparation Infrastructure Branch-scoped keyset read model.
- Identity capability catalog/policy addition for read.
- Presentation routes/controller/presenter/cursor codec.
- Request/authorization/Branch isolation/cursor/DTO/dependency tests.

### Phase 3 — execution

- Preparation Domain lifecycle methods.
- Preparation Application start Item, complete Item and complete Ticket commands plus receipt/audit ports.
- Preparation Infrastructure receipt repository, transaction/audit adapters and locking persistence.
- Identity execute capability and Presentation named command routes.
- PostgreSQL multi-connection concurrency, replay/conflict, stale ETag, rollback and Audit-failure tests.

### Phase 4 — recovery/readiness

- Application-owned eight-attempt retry budget, bounded backoff, two-minute fenced leases, stale reclamation, heartbeat and immutable quarantine using existing Outbox/Dispatch identities;
- complete keyset-paginated source readiness with stable observation time and explicit ready, active, stale, retryable, quarantined, unsupported, permanent, integrity, inspection-failure and accepted classifications;
- privilege and tamper hardening, regression review, operational recovery documentation and full scoped verification.

No new runtime dependency is required: Rails Active Job, existing Solid Queue, Active Record, PostgreSQL, existing cursor cryptography, and current Audit/Identity modules satisfy the technical requirements. This is the completed gem-first decision for POS 2E.

## 9. Verification matrix

Each phase requires focused Domain/Application/Infrastructure/request specs plus Packwerk and Zeitwerk for affected packages. Database behavior is proven on disposable PostgreSQL, including two independent connections for duplicate intake and command races. Phase 4 adds full RSpec, RuboCop, Brakeman, Bundler Audit, migration structure dump/load equivalence, runtime-role security verification, documentation links/anchors, and applicable CI on the exact feature HEAD.

No test may use the Owner's persistent development database. No SQLite or mock substitutes for constraints, locks, triggers, transaction atomicity, or concurrency.

The corrective source implements migrations `1000` through `1070`, the five Preparation HTTP routes, settlement-owned Dispatch/Outbox creation, system and human Audit producers, Branch-scoped reads, Item/Ticket execution, fenced attempt evidence, complete paginated readiness, Application-owned scheduler/recovery policy with database-enforced limits, quarantine, transaction-bound database enforcement, and the dedicated `preparation_worker` database mode. Recovery classifications and operator procedures are recorded in the [Preparation recovery runbook](../development/after_four_pos_2e_preparation_recovery_runbook.md). Source completion is not deployment, Operational Acceptance, or Production Authorization.

## 10. Recovery and rollout boundary

Operators page until `complete: true` while preserving the first page's `observed_at`. They distinguish pending, actively leased, stale, accepted, retryable, quarantined, unsupported, integrity, permanent, inspection-failure, and overdue work using existing identities. Page category counts are inspected-page counts, not fleet totals. Retry never recharges a Payment or re-runs settlement. Evidence-backed remediation may restore supported source evidence only through a separately authorized correction path; POS 2E never guesses it.

Future deployment requires a verified backup/restore checkpoint, migration lock/timeout plan, source-readiness report, worker supervision and backlog alerts, privilege verification, and a separate deployment/Production authorization. This campaign performs none of those Production actions.
