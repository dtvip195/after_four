# AFTER FOUR — POS 2E Preparation Recovery Runbook

**Document status:** ACTIVE

**Procedure state:** Source-readiness procedure; no Production execution or deployment authorization

**Scope:** Preparation Dispatch intake, attempt evidence, stuck-work observation and safe recovery
**Owner decision source:** POS 2E Autonomous Sequential Implementation Campaign, 2026-12-05

## 1. Recovery boundary

The persisted `PreparationDispatch` and its `preparation.dispatch_requested` Outbox Event remain the business and delivery identities. `preparation_dispatch_attempts` is outcome evidence only. It never replaces either identity and never authorizes another Payment, settlement, Order transition or fabricated Preparation Item.

The first successful intake transaction atomically creates the Ticket and Items, marks the Dispatch `dispatched`, acknowledges the Outbox Event, marks the current attempt `succeeded`, and appends `preparation.ticket.created` through the registered system producer. A lost response is replayed against the same Dispatch/Ticket uniqueness boundary.

## 2. Observable classifications

`PreparationComposition.dispatch_readiness_query.call(limit: 100)` is the bounded, read-only source-readiness query. It returns these classifications:

| Classification | Meaning | Automatic action |
|---|---|---|
| `pending_outbox` | Pending Dispatch and Outbox Event; immutable Order snapshot is supported | Initial worker scheduling is allowed |
| `processing` | A system intake attempt is currently started | Do not enqueue a duplicate |
| `stuck_processing` | A started attempt is older than 15 minutes | Investigate worker/job state; do not edit evidence |
| `accepted_ticket` | The unique Ticket exists | None; this is successful terminal intake |
| `retryable_failure` | A safe `transient` failure was retained | Active Job owns bounded retry; reconcile after exhaustion |
| `unsupported_source` | Legacy/incomplete source cannot produce the authorized immutable Item snapshot | Hold; evidence-backed remediation or separate correction authority is required |
| `evidence_integrity_failure` | Scope, payload, source or retained evidence conflicts | Stop automatic retry and investigate |
| `permanent_failure` | Required source identity is missing or terminally invalid | Stop automatic retry and investigate |

`overdue: true` marks pending/processing work whose relevant timestamp is at least 15 minutes old. Accepted Tickets are never reported overdue.

For a controlled non-Production observation, use the application runtime and a read-only command equivalent to:

```ruby
result = PreparationComposition.dispatch_readiness_query.call(limit: 100)
result.items.each { |item| puts item.to_h }
```

Do not run this campaign's commands against Production. Do not infer Production row counts from local results.

## 3. Automatic retry and duplicate suppression

- `ConsumePreparationDispatchOutboxJob` retries only `transient` intake failures.
- Active Job uses repository-standard polynomial backoff and at most eight executions.
- Each execution has a stable attempt key derived from the system invocation and execution number.
- `unsupported`, `evidence_integrity` and `permanent` failures are not automatically retried.
- The scheduler enqueues an untouched Outbox identity once. It does not enqueue while retained attempt evidence is active or terminal.
- An explicit requeue is recognized only when the same Outbox Event's `available_at` is later than the latest attempt timestamp.
- No retry creates another Dispatch, charges Payment, re-runs settlement, closes an Order, or guesses missing Order Items.

## 4. Manual recovery controls

There is no POS 2E public manual-retry route. The historical `pos.preparation.dispatch.retry` and `recover` capabilities remain non-activated, and the logical API proposal remains unimplemented because its final human authorization/Audit activation was not among the four delegated POS 2E decisions.

Therefore:

1. Never update Dispatch, Outbox, Ticket, Item, attempt, receipt or Audit rows manually.
2. Reconcile the Dispatch ID, Outbox Event ID, latest attempt, failure reference, Order snapshot result and any existing Ticket first.
3. For a transient failure, allow the existing bounded job retry to finish before intervention.
4. For unsupported/integrity/permanent evidence, keep the work held. Do not fabricate Items or rewrite historical Order evidence.
5. Any future operator-triggered requeue must use the existing Dispatch/Outbox identity, server-derived Branch Manager/Owner authorization, exact recovery capability, idempotency and attributable Audit evidence. That activation requires its separately approved API/security decision.
6. After an approved requeue, verify that `available_at` is newer than the latest attempt, then observe exactly one new scheduled attempt and either the same accepted Ticket or a new safe terminal classification.

This fail-closed boundary is the safe manual recovery behavior until the recovery capability is separately activated.

## 5. Database security

Production topology has a dedicated `preparation_worker` database mode using only `PREPARATION_WORKER_DATABASE_URL`. The worker role receives:

- Solid Queue lifecycle access;
- read-only Organization ancestry and immutable Order/Order Item evidence;
- read/update access to the existing Dispatch and Outbox delivery records;
- insert/read access to Tickets and Items;
- insert/read/terminal-update access to Dispatch attempts; and
- execute on the single registered system Audit append function.

It has no Payment mutation, Order mutation, existing Ticket/Item execution update, Dispatch delete, Audit-table read/write, role membership or object ownership. The runtime verifier checks the exact ACL set. Deployment must run the intake scheduler/consumer only in the `preparation_worker` process and must not expose runtime, migration, Identity or provisioning credentials to it.

## 6. Migration, backup and restore

Migration `20261205104000` is additive but changes and validates the retained attempt table, adds a foreign key/index, and installs its evidence-protection trigger. Rehearse it on a populated disposable copy. Use a drained maintenance window with bounded lock and statement timeouts because `ALTER TABLE` validation can take an `ACCESS EXCLUSIVE` lock. The migration does not backfill Tickets, Items, attempts or Audit events.

Before any future rollout:

1. capture and verify a restorable checkpoint;
2. run the bounded readiness query against the authorized environment;
3. preserve unsupported/integrity classifications without repair-by-guessing;
4. apply migrations with the migration principal only;
5. provision and verify exact runtime and worker ACLs;
6. load-check `structure.sql`, including all four Preparation Audit registrations;
7. verify Solid Queue retry/scheduler health and alert ownership; and
8. prove restore, then re-run readiness and uniqueness checks.

Recovery is roll-forward or checkpoint restore. Destructive rollback of retained attempt, receipt or Audit evidence is not supported.

## 7. Remaining Production prerequisites

Source completion does not establish Production readiness. Production Authorization still requires credential custody, worker deployment isolation, monitoring/alert ownership, capacity validation, backup/restore rehearsal, incident ownership, approved manual recovery activation if desired, and Operational Acceptance. No Production migration, broad consumption, or first-Branch launch is authorized by this runbook.
