# AFTER FOUR — POS 2E Preparation Recovery Runbook

**Document status:** ACTIVE

**Procedure state:** Source-readiness procedure; no Production execution or deployment authorization

**Scope:** Preparation Dispatch intake, attempt evidence, stuck-work observation and safe recovery
**Owner decision source:** POS 2E Autonomous Sequential Implementation Campaign, 2026-12-05

## 1. Recovery boundary

The persisted `PreparationDispatch` and its `preparation.dispatch_requested` Outbox Event remain the business and delivery identities. `preparation_dispatch_attempts` is outcome evidence only. It never replaces either identity and never authorizes another Payment, settlement, Order transition or fabricated Preparation Item.

The first successful intake transaction atomically creates the Ticket and Items, marks the Dispatch `dispatched`, acknowledges the Outbox Event, marks the current attempt `succeeded`, and appends `preparation.ticket.created` through the registered system producer. The Outbox Event UUID is the trusted system invocation ID for every attempt. A lost response is replayed only after the same fingerprint and complete persisted Item evidence are verified against the locked Orders Application snapshot.

## 2. Observable classifications

`PreparationComposition.dispatch_readiness_query.call(limit: 100)` is one bounded page of the read-only source-readiness scan. Its `observed_at` freezes the scan horizon; pass `next_cursor` back as `after:` until `complete` is true. The cursor also preserves the last `(sort_at, source_kind, source_id)` key, so new later work does not shift an in-progress scan.

| Classification | Meaning | Automatic action |
|---|---|---|
| `pending_outbox` | Pending Dispatch and Outbox Event; immutable Order snapshot is supported | Initial worker scheduling is allowed |
| `actively_leased` | A started attempt has an unexpired fenced lease | Do not enqueue or reclaim |
| `stale_lease` | A started attempt's lease has expired | The claim function may retain it as `worker_lease_expired` and issue a new fenced attempt |
| `accepted_ticket` | The unique Ticket exists | None; this is successful terminal intake |
| `retryable_failure` | A safe `transient` failure was retained | Application policy permits retry while budget remains and `available_at` is due |
| `quarantined` | Retry budget was exhausted or poison/non-retryable work was retained | Never enqueue automatically; retain immutable diagnostic evidence |
| `terminal_unsupported` | Legacy/incomplete source cannot produce the authorized immutable Item snapshot | Hold; evidence-backed remediation or separate correction authority is required |
| `terminal_evidence_integrity` | Scope, payload, source or retained evidence conflicts | Stop automatic retry and investigate |
| `terminal_permanent` | Required source identity is missing or terminally invalid | Stop automatic retry and investigate |
| `inspection_failure` | This record could not be classified because its source inspection raised unexpectedly | Investigate this record; continue paging because unrelated work remains visible |

`overdue: true` marks pending/processing work whose relevant timestamp is at least 15 minutes old. Accepted Tickets are never reported overdue.

`inspected_count` and `inspected_category_counts` describe only the returned page; they are not fleet totals. A scan is complete only after every page has been consumed. For a controlled non-Production observation, use the application runtime and a read-only command equivalent to:

```ruby
query = PreparationComposition.dispatch_readiness_query
page = query.call(limit: 100)
loop do
  page.items.each { |item| puts item.to_h }
  break if page.complete
  page = query.call(limit: 100, after: page.next_cursor)
end
```

Do not run this campaign's commands against Production. Do not infer Production row counts from local results.

## 3. Automatic retry and duplicate suppression

- `ScheduleDispatchIntake` and `DispatchRecoveryPolicy` in the Preparation Application layer own ordinary eligibility, reclaim, retry and quarantine decisions. Active Job only schedules returned work and executes one claimed attempt. PostgreSQL independently enforces the same security limits against direct worker SQL; it does not replace the Application policy.
- At most eight attempts are claimed. Backoff is bounded to `5, 15, 45, 120, 300, 600, 1200, 1800` seconds by attempt number.
- Every system attempt has an unguessable lease token, worker identity, heartbeat, and an exact two-minute fixed expiry derived from database time. Heartbeat records liveness but never extends that expiry. The database claim path serializes on the Outbox row and never reclaims an unexpired lease. Claim, heartbeat, success, and failure compare expiry with database time sampled only after their protected row locks are acquired.
- Each attempt has a stable attempt key derived from the Outbox invocation and attempt number. The Outbox UUID remains the invocation across retries.
- `unsupported`, `evidence_integrity` and `permanent` failures are not automatically retried.
- Exhausted or non-retryable work is inserted once into `preparation_dispatch_quarantines`; the database derives the reason from retained attempt/event state and rejects healthy or premature quarantine. Failure recording accepts only the explicit Application error-code/classification pairs, and claim refuses another attempt after a retained non-transient failure. Subsequent schedulers skip quarantined or terminal work.
- Duplicate schedulers may inspect the same due row, but the claim function locks and fences it so only one live attempt is returned.
- No retry creates another Dispatch, charges Payment, re-runs settlement, closes an Order, or guesses missing Order Items.

## 4. Manual recovery controls

There is no POS 2E public manual-retry route. The historical `pos.preparation.dispatch.retry` and `recover` capabilities remain non-activated, and the logical API proposal remains unimplemented because its final human authorization/Audit activation was not among the four delegated POS 2E decisions.

Therefore:

1. Never update Dispatch, Outbox, Ticket, Item, attempt, receipt or Audit rows manually.
2. Reconcile the Dispatch ID, Outbox Event ID, latest attempt, failure reference, Order snapshot result and any existing Ticket first.
3. For a transient failure, allow the existing eight-attempt Application policy to finish before intervention.
4. For quarantined/unsupported/integrity/permanent evidence, keep the work held. Do not fabricate Items, clear quarantine, or rewrite historical Order evidence.
5. Any future operator-triggered requeue must use the existing Dispatch/Outbox identity, server-derived Branch Manager/Owner authorization, exact recovery capability, idempotency and attributable Audit evidence. That activation requires its separately approved API/security decision.
6. After an approved requeue, verify that `available_at` is newer than the latest attempt, then observe exactly one new scheduled attempt and either the same accepted Ticket or a new safe terminal classification.

This fail-closed boundary is the safe manual recovery behavior until the recovery capability is separately activated.

## 5. Database security

Production topology has a dedicated `preparation_worker` database mode using only `PREPARATION_WORKER_DATABASE_URL`. The worker role receives:

- Solid Queue lifecycle access;
- read-only Organization ancestry and immutable Order/Order Item evidence;
- read/update access to existing Dispatch and Outbox rows, with triggers rejecting mutations outside a live intake or retry-scheduling context;
- insert/read access to Tickets and Items, with inserts rejected outside the exact intake context;
- read access to attempts and quarantine while claim/heartbeat/success/failure/quarantine occur only through restricted functions;
- execute on the restricted Orders snapshot-lock and Preparation transition functions; and
- execute on `preparation_append_intake_audit`, not the generic system Audit append function.

The worker recovery functions accept no caller-selected expiry, clock, retry limit, retry timestamp or quarantine reason. The database derives the two-minute lease, eight-attempt ceiling, approved backoff, and terminal eligibility. The system append wrapper requires the current backend/transaction's private intake context and exact producer, invocation, correlation, causation, target and snapshot metadata; transition completion requires that newly inserted Audit event. The worker has no Payment mutation, Order mutation, Dispatch/Outbox creation, existing Ticket/Item execution update, Dispatch delete, Audit-table read/write, private-context table grant, settlement-handoff execution, generic system append grant, role membership or object ownership.

The normal runtime likewise has no direct Dispatch/Outbox insert privilege. Successful eligible Payment settlement opens a private same-backend/same-transaction context from persisted locked facts, then invokes the single settlement handoff function. Runtime and worker cannot read, insert, update or reuse that context; calling the function without the live settlement transition is rejected. The runtime verifier checks these exact ACLs and fixed `SECURITY DEFINER` search paths. Deployment must run the intake scheduler/consumer only in the `preparation_worker` process and must not expose runtime, migration, Identity or provisioning credentials to it.

## 6. Migration, backup and restore

### 6.1 Authority-completion cutover

Migrations `20261205108000` and `20261205109000` are forward-only and require a controlled barrier. Before applying them, stop new Payment settlement commands and Preparation intake scheduling, drain active transactions, and wait at least the two-minute lease interval. Migration `1080` fails before DDL if it finds a non-expiry failed Attempt without quarantine/evidence that can be preserved honestly. Preserve those rows and use a separately authorized reconciliation; never manufacture a classification, actor, source fingerprint, Attempt, or quarantine.

After migrating, deploy the matching application code and run security provisioning before resuming traffic. Provisioning removes runtime Payment/Attempt DML and worker Attempt-table reads, then grants only the exact Payment transition, Payment-target, worker candidate, claim, active, heartbeat, success, failure, quarantine, and intake functions. Old binaries are unsupported after this privilege switch. Verify the actual roles, one successful cash settlement/Dispatch/Outbox pair, one amount mismatch without handoff, claim/fencing/expiry, one transient retry, one evidence-backed terminal quarantine, and provisioner convergence.

If migration, deployment, or verification fails, keep settlement and intake stopped. Correct forward when evidence is intact; otherwise restore the verified checkpoint and the matching old application/ACL snapshot. Never recover by granting generic Payment DML or worker Attempt reads to the new code.

Migrations `20261205104000`, `20261205105000`, `20261205106000`, and `20261205107000` harden retained attempts, add delivery leases/quarantine, install transaction-bound transition enforcement, and enforce settlement/worker authority. Each uses `lock_timeout = 5s`, `statement_timeout = 5min`, and deterministic table-lock order. Rehearse them on a populated disposable copy and use a drained maintenance window: relation validation and trigger installation may require strong locks. The migrations do not backfill Tickets/Items or fabricate attempts, actors, classifications, references, leases, settlement provenance, or Audit events.

The preflight rejects failed legacy attempt rows whose terminal classification/reference evidence cannot support the new constraints, historical system attempts still in `started`, and historical Dispatches without one exact matching Outbox event plus complete settled Payment/Attempt evidence. Legitimate terminal legacy system attempts may remain unleased; new system attempts must carry complete lease evidence. A preflight or lock timeout aborts the migration transaction and leaves no partial schema. Preserve the exact failing rows and correct them only through a separately authorized evidence process before retrying. Migration `1070` is irreversible because removing its private provenance and worker-policy boundaries would re-authorize unproven creation/recovery; recovery is roll-forward correction or checkpoint restore.

Before any future rollout:

1. capture and verify a restorable checkpoint;
2. page the readiness query to `complete: true` against the authorized environment and preserve the observation timestamp and classifications;
3. preserve unsupported/integrity classifications without repair-by-guessing;
4. apply migrations with the migration principal only;
5. provision and verify exact runtime and worker ACLs;
6. load-check `structure.sql`, including all four Preparation Audit registrations, lease/quarantine constraints, private contexts, guarded functions/triggers, and revoked `PUBLIC` privileges;
7. verify Solid Queue scheduler health, lease-expiry/backlog/quarantine alerts and ownership; and
8. prove restore, re-run exact role verification, then re-run complete readiness and uniqueness checks.

Recovery is roll-forward or checkpoint restore. Destructive rollback of retained attempt, receipt or Audit evidence is not supported.

## 7. Remaining Production prerequisites

Source completion does not establish Production readiness. Production Authorization still requires credential custody, worker deployment isolation, monitoring/alert ownership, capacity validation, backup/restore rehearsal, incident ownership, approved manual recovery activation if desired, and Operational Acceptance. No Production migration, broad consumption, or first-Branch launch is authorized by this runbook.
