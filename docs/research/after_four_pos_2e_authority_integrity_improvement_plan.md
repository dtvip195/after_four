# AFTER FOUR POS 2E authority and data-integrity completion record

**Document status:** ACTIVE

- **Status:** Implemented and integrated by PR #195; not deployed or Production authorized
- **Date:** 2026-12-05
- **Implementation baseline:** `e4264e0f71f42425c1896845931d5f1bc20d3c83`
- **Feature head:** `fc33f5bee70454009751b06954c5bf5d3501bd8e` on `fix/pos-2e-authority-integrity-completion`
- **Verified integration baseline:** PR #195 merge `99e4f76b8127f6374f13bf5a3040373f13cf06ce` on `development`
- **Controlling decision:** [ADR-0016](../architecture/adr/0016-pos-2e-settlement-and-worker-authority.md)

## Scope and disposition

The earlier read-only review identified three remaining gaps after PR #194: generic runtime Payment writes could construct settlement-shaped rows, terminal Preparation classifications were not always tied to durable facts, and the shared worker login could read every stored lease token. This campaign implements the selected repository-side remediation. It does not claim deployment, Production migration, independent worker identity, Operational Acceptance, First Branch readiness, or Production Authorization.

## Implemented architecture

### Payment settlement and Preparation handoff

`Payments::Application::UseCases::ConfirmSettlement` remains the workflow owner. It now opens a `SettlementTransitionBoundary` inside its existing local transaction. The boundary requires the marker-issued cash-settlement authorization, the live Session secret as bind-only input, exact Organization/Branch/actor/role/workforce/MFA references, Order and Payment identity, proposed Attempt identity, amount, currency, and idempotency key.

`payment_open_settlement_transition` revalidates that evidence against locked database rows and database time. It row-locks the effective Workforce assignment where applicable, so revocation cannot pass the authority check and commit concurrently. It derives success versus amount mismatch from the locked Payment target; it does not trust a caller-supplied success flag or decision timestamp. `payment_apply_settlement_transition` accepts only the exact resulting Attempt and Payment state. `payment_complete_settlement_transition` validates the correlation-bound Audit event and exact Dispatch or late-review reference, while its deferred trigger requires atomic completion. The Preparation settlement trigger accepts an ordinary runtime transition only when it references this applied current-transaction evidence. Dispatch and Outbox creation remain Preparation-owned and atomic.

The runtime role retains `SELECT` on `payments` and `payment_attempts` but loses generic `INSERT`/`UPDATE`. Order confirmation creates an unused Payment target only through `payment_create_order_target`, which requires the current protected Order-confirmation context. Cash settlement uses the four exact Payment functions. Migration/application owners retain direct access for migrations, fixtures, and compatibility tooling; that privileged path is not a runtime authority claim.

Bank-transfer confirmation remains available to owner/test tooling but has no ordinary-runtime capability in the current Identity catalog. No bank credential or new external settlement authority was invented. Production activation of such a path requires a separately approved capability and entry point.

### Recovery and quarantine

Migration `20261205108000` adds immutable `preparation_dispatch_failure_evidence`. The protected failure function locks the exact Attempt, Outbox event, Dispatch, and Order facts, revalidates the Application-selected classification/code, stores the event/dispatch/attempt/invocation/failure reference, carries an available source fingerprint across the rolled-back intake transaction, and records database-derived event/payload, Dispatch, Order schema/item-count, Ticket, Attempt, decision-time and producer facts before changing the Attempt.

Terminal codes fail closed when their persisted predicate is false. `transaction_integrity_failure` is transient rather than terminal without stronger evidence. Quarantine derives malformed-event and missing-Dispatch outcomes from persisted rows; other terminal outcomes require matching failure evidence. Retry exhaustion counts only the eight retained admitted failures, including database-derived lease-expiry evidence. The Application layer continues to own retry versus terminal policy, the eight-attempt budget, two-minute lease, and backoff sequence.

### Worker lease confidentiality

The worker no longer receives base-table `SELECT` on `preparation_dispatch_attempts`. Candidate discovery uses `preparation_list_dispatch_candidates`, which excludes `lease_token` and `lease_owner`. Active-attempt reads require the caller's token and return a token-free snapshot. Only the successful claim call returns the newly generated opaque token to the immediate job work item. Readiness contracts and projections contain neither token nor lease owner.

This establishes capability confidentiality against normal SQL enumeration and preserves expiry/fencing. It does not authenticate worker processes independently: all instances still use one shared database login, and a process that obtains another process's live job argument can use that token until expiry.

## Forward migration and deployment sequence

The implementation follows [ADR-0010](../architecture/adr/0010-database-migrations-and-schema.md) with new, irreversible forward migrations only:

1. Rehearse migrations `1080` and `1090` on an authorized populated disposable copy and retain the preflight output.
2. Stop new settlement commands and Preparation intake scheduling; drain in-flight requests and wait at least the two-minute lease interval for active work to finish or expire.
3. Capture and verify a restorable checkpoint.
4. Apply migrations with the migration principal. `1080` acquires deterministic Attempt/quarantine write-conflicting locks before it rejects unsupported unquarantined historical failure rows and retains those locks through the authority switch. `1090` locks its affected relations, installs the settlement authority context/functions and changes no historical Payment, Attempt, Dispatch, Outbox, actor, or Audit facts.
5. Deploy the compatible application code before reconciling privileges.
6. Run the security provisioner and verifier. This is the fail-closed authority switch: broad Payment/Attempt DML and worker Attempt reads are removed and exact function execution is granted.
7. Prove authorized cash settlement, amount mismatch, replay, late settlement, worker claim/fencing/failure/quarantine, Dispatch/Outbox pair consistency, and provisioner convergence under the actual roles.
8. Resume intake and settlement only after those checks pass. Recover by correcting forward or restoring the checkpoint; do not restore the bypass grants.

Mixed old/new runtime operation after the privilege switch is unsupported. The drain and deployment barrier are required because old code expects direct Payment writes and worker base-table reads.

## Verification plan and evidence

The implementation includes:

- Payment Domain/Application/persistence settlement, replay, mismatch, late-success, concurrency, rollback, and Dispatch/Outbox tests;
- Preparation Application/infrastructure intake, retry, lease, readiness, recovery, and quarantine tests;
- actual provisioned runtime/worker role positive and hostile tests;
- migration tests for empty, compatible populated, incompatible historical, schema-equivalence, and atomic failure cases;
- Packwerk, Zeitwerk, RuboCop, Brakeman, Bundler Audit, full randomized RSpec, documentation validation, and exact-head CI before merge consideration.

The reported seed `9230` exposed a separate invalid global-data emptiness assertion in the reference schema-shape spec. Schema shape is now asserted independently of rows created by nontransactional/reconnecting examples; genuinely empty migration databases remain verified by the migration lifecycle suite.

## Remaining limitations

- Shared worker credentials do not provide per-process identity or protect a token already present in another process's memory/job arguments.
- No repository change provisions Production credentials, worker topology, monitoring, backup custody, incident ownership, or the deployment barrier.
- The ordinary runtime authority currently covers cash settlement only. A runtime bank-transfer workflow requires a separately approved capability and trusted entry point.
- Historical provenance is not fabricated. The `1080` preflight deliberately blocks unsupported existing failed rows for authorized reconciliation.
- Local disposable PostgreSQL evidence is not Production readiness, Operational Acceptance, First Branch readiness, or Production Authorization.

**Implementation outcome:** `POS_2E_AUTHORITY_COMPLETION_MERGED_NOT_DEPLOYED`

**Post-merge engineering outcome:** `POS_2E_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS` under the [independent closure report](after_four_pos_2e_post_merge_independent_review.md); this does not authorize deployment or Production operation.
