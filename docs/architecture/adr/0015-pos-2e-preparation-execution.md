---
status: accepted
date: 2026-12-05
---

# ADR-0015: POS 2E Preparation and Kitchen Execution

**Document status:** CANONICAL

**Decision status:** Accepted

**Implementation status:** Architecture closed; corrective source and authority completion integrated through PR #195 at `99e4f76b8127f6374f13bf5a3040373f13cf06ce`; not deployed

**Owner classification:** `OWNER_DELEGATED_POS_2E_TECHNICAL_DECISION`

**Decision date:** 2026-12-05

**Provenance:** The Owner's POS 2E Autonomous Sequential Implementation Campaign approved the four decisions below and authorized their sequential implementation from Phase 0 through Phase 4.

## Context

ADR-0012 assigned Preparation Dispatch to the Preparation Bounded Context but left `OPP-ARCH-16`, the Ticket and Item aggregate boundary, unresolved. ADR-0014 subsequently supplied immutable confirmed Order Item evidence. The repository has a durable, payment-gated Preparation Dispatch and transactional Outbox intent, but no consumer, Preparation Ticket, kitchen work queue, or execution workflow.

The historical roadmap called Payment Operations POS 2E and Preparation Operations POS 2F. The Owner has rebaselined the current milestone: POS 2E now means **Preparation & Kitchen Execution**. Payment and Settlement changes are outside this milestone; POS 2E consumes only the existing eligible Preparation Dispatch.

## Decision

### Aggregate and applicability

`OPP-ARCH-16` is resolved: `PreparationTicket` is the aggregate root and contains `PreparationItem` entities. Exactly one Ticket is created for each accepted Preparation Dispatch, and exactly one Item is created for every immutable source Order Item in a supported eligible Order. Quantity remains one attribute of an Item; quantity-level preparation work is not introduced. Missing, legacy, stale, or inconsistent source evidence fails closed and is never fabricated.

The Ticket lifecycle is `queued` → `in_progress` → `completed`. The Item lifecycle is `queued` → `in_progress` → `completed`. Starting the first Item starts the Ticket. Completing an Item never completes the Ticket automatically. Ticket completion is an explicit human command allowed only when every Item is complete. A completed Ticket is immutable. Completion is not handover or Order closure.

### Integration and transaction boundary

Preparation consumes a narrow Orders Application snapshot interface and an Organization Application ancestry interface; it does not query Orders or Organization Infrastructure. The accepted snapshot contains only immutable operational evidence required for the Ticket and Items. Preparation never rereads mutable Catalog data for an accepted Ticket.

The existing `preparation.dispatch_requested` Outbox UUID is both the delivery identity and the trusted system invocation identity. The Application recovery policy claims the event through a fenced two-minute database lease, while Active Job remains a thin scheduler/executor. In one local PostgreSQL transaction the consumer locks Outbox, Dispatch, and the source Order snapshot in that order; verifies the complete immutable snapshot; creates or validates the unique Ticket and Items; appends canonical system Audit Evidence; transitions the Dispatch to `dispatched`; records the attempt outcome; and acknowledges the Outbox event. An Outbox event is not acknowledged before that transaction succeeds. Database uniqueness, a transaction-bound private context, guarded DML, exact receipt/Audit validation, and replay verification are the final duplicate and partial-transition defenses.

Abandoned leases may be reclaimed only after expiry and are fenced by an unguessable lease token. Retryable failures use an eight-attempt bounded Application policy and bounded backoff. Exhausted or non-retryable poison work is retained once in an immutable quarantine relation and remains visible to readiness; it is never endlessly enqueued or silently discarded. No public or human manual-retry authority is introduced.

### Authorization

The only new POS capabilities are `pos.preparation.work.read` and `pos.preparation.work.execute`. Owner, assigned Branch Manager, and ordinary Staff may receive them through the existing Identity policy. Non-Owner access still requires an effective Role Assignment, User–Employee Link, effective Employee Branch Assignment, exact Organization/Branch scope, and existing assurance rules. HTTP paths and bodies never supply trusted actor, role, capability, employee, Branch, Organization, Session, or audit provenance.

### Audit Evidence

Human execution events use the canonical Audit Evidence Application interface and the sealed Identity authorization context. The approved events are `preparation.item.started`, `preparation.item.completed`, and `preparation.ticket.completed`.

Automatic Ticket acceptance uses a narrowly scoped canonical system producer: producer `preparation.dispatch_consumer`, producer version `1`, event `preparation.ticket.created`, schema version `1`. Its stable invocation is the Outbox event UUID; correlation remains the Dispatch UUID and causation remains the same Outbox event UUID. It has no human actor or Session and cannot emit another event family. The worker can execute only a Preparation-specific append function that requires the active private intake context, validates exact producer/invocation/target/metadata, and binds a newly inserted Audit event to that transaction. The same PostgreSQL transaction binds Ticket, Items, Dispatch, Outbox acknowledgement, attempt success, and Audit Evidence. New POS 2E behavior never writes the legacy `audit_events` relation directly.

## Database invariants

- one Ticket per Dispatch;
- one Item per `(Ticket, source Order Item)`;
- Ticket, Item, Dispatch, Order, Organization, and Branch identities remain consistent;
- a Ticket has at least one Item and cannot complete until every Item is complete;
- lifecycle timestamps and actor evidence match their states;
- accepted display/instruction snapshots, source identities, and completed execution evidence are immutable;
- human command receipts bind aggregate, operation, idempotency key, request fingerprint, resulting version, actor authorization, and Audit event;
- replay requires the same Dispatch, Order, Branch, fingerprint, complete source Item identity set, and every retained source fact;
- private intake/execution contexts are backend- and transaction-bound, hidden from runtime roles, and must complete before commit;
- active attempt leases are fenced, expired leases are retained as failed evidence, and quarantine records are immutable;
- runtime roles receive only the exact table/function privileges required by their process; and
- concurrent workers serialize only at the Dispatch/Ticket aggregate rows required by the operation.

## Scope exclusions

This decision does not authorize Payment or Settlement changes, Inventory or Recipe consumption, Catalog lifecycle/applicability fields, station routing, worker assignment, pause/reject/failure/remake/deviation workflows, cancellation, handover, Order closure, printing, frontend work, deployment, or Production activity.

## Consequences

Preparation gains a complete first-release kitchen-execution aggregate behind narrow Orders, Organization, Identity, Workforce, and Audit seams. The system-producer extension is intentionally limited to a registered, verifiable Dispatch invocation; it is not a generic machine-actor grant. Unsupported historical Dispatches remain observable and recoverable but cannot create placeholder Items.

The exact implementation, migration, API, test, and recovery manifest is recorded in [POS 2E Preparation Execution Design](../after_four_pos_2e_preparation_execution_design.md). `OPP-ARCH-13` does not block this milestone: the existing Outbox event type remains unchanged and the canonical Audit event schema version is explicitly `1`; no general integration-event versioning convention is selected.
