# AFTER FOUR Preparation Order Visibility Migration Runbook

**Document status:** ACTIVE

**Procedure state:** Required deployment procedure for migration `20261217137200`

**Scope:** Preparation-owned immutable `order_created_at` snapshots
**Production authorization:** This document does not authorize deployment or Production access.

## Safety contract

This change uses an expand/backfill/contract sequence. Migration `20261217137200` performs only the expand phase: it adds a nullable column without a default, extends the existing source-evidence guard for old/new application compatibility, adds a `NOT VALID` presence constraint, and creates the visibility index concurrently. It does not scan or rewrite the populated table while holding an `ACCESS EXCLUSIVE` lock.

The column, constraint, function, and trigger metadata changes still request brief `ACCESS EXCLUSIVE` locks. The migration limits each lock wait to two seconds; if a lock is not immediately available, the statement fails instead of waiting behind live traffic. Once granted, these metadata operations are expected to complete in substantially less than one second, but the Production rehearsal must record observed durations. `CREATE INDEX CONCURRENTLY` does not block ordinary reads or writes, can outlive that estimate, and is bounded by the five-minute statement timeout.

The source-evidence guard derives `order_created_at` from the exact immutable Order identified by `order_id` and `branch_id`. It rejects a caller-supplied mismatch. Existing rows remain the backfill checkpoint: a row is complete exactly when `order_created_at` is non-null.

Do not deploy application processes that depend on Staff current-business-day Preparation visibility until the verification phase reports zero mismatches. Do not run the future contract phase while any old application process can still write.

## Phase 0 — preflight and sizing

Record the release SHA, migration image identity, PostgreSQL version, active application versions, and the following read-only counts through the approved migration environment:

```sql
SELECT count(*) AS total_tickets,
       count(*) FILTER (WHERE order_created_at IS NULL) AS remaining
FROM public.preparation_tickets;
```

Confirm that the deploy procedure can stop after the expand migration and before application rollout. Choose an initial batch size from a disposable populated rehearsal; start conservatively (for example `500`) and increase only from observed lock and statement duration. The implementation rejects batch sizes above `10000`.

Record the rehearsal p50 and p95 duration of one batch, then calculate the deployment estimate before approval:

```text
estimated_batches = ceil(remaining / batch_size)
estimated_backfill_duration = estimated_batches * observed_p95_batch_duration
```

Add at least a two-times safety margin plus the measured expand and verification durations when reserving the deployment window. There is no honest fixed estimate without the Production row count and rehearsal timing; absence of those measurements blocks scheduling. Each backfill batch has a 30-second default statement timeout, so the theoretical timeout ceiling is not an acceptable duration estimate.

## Phase 1 — expand

Run the normal migration command through the approved migration identity. Migration `20261217137200` is restartable after a lock timeout or interrupted concurrent-index build: completed objects are detected, and an invalid partial index is recreated concurrently.

Immediately verify:

```sql
SELECT is_nullable
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = 'preparation_tickets'
  AND column_name = 'order_created_at';

SELECT convalidated
FROM pg_constraint
WHERE conname = 'preparation_tickets_order_created_at_present';

SELECT indisvalid
FROM pg_index
WHERE indexrelid =
  'public.index_preparation_tickets_on_visibility_window'::regclass;
```

Expected expand state: `is_nullable = YES`, `convalidated = false`, and `indisvalid = true`. A failed or timed-out expand is not a signal to disable timeouts or take a manual table lock; correct the blocker and rerun the same migration.

## Phase 2 — bounded backfill

Run bounded batches through the approved migration environment, never an application web process:

```bash
BATCH_SIZE=500 MAX_BATCHES=20 \
  LOCK_TIMEOUT_MS=1000 STATEMENT_TIMEOUT_MS=30000 \
  bin/rails preparation:order_visibility:backfill
```

Each committed batch emits JSON containing `processed`, `remaining`, `batches`, and `complete`. The query locks only its bounded candidate set and uses `FOR UPDATE SKIP LOCKED`; a busy row remains null and is retried by a later run. The exact remaining-row count runs in its own read transaction with the same lock and statement timeouts, so a progress scan cannot run without the configured bound. Stopping the process between batches is safe. Re-run the same command until `remaining` is zero. A source mismatch or progress-count timeout preserves already committed batches and requires investigation; do not manufacture or overwrite Order evidence.

Run the exact-evidence verifier:

```bash
bin/rails preparation:order_visibility:verify
```

Acceptance requires `{"mismatch_count":0}`. Retain the command, release SHA, timestamps, every progress line, and the verifier output as deployment evidence.

## Phase 3 — application rollout and observation

Only after Phase 2 acceptance may the new application version roll out. During a rolling deploy, the source-evidence guard supports both old writers that omit the snapshot and new writers that supply the exact snapshot. Observe database errors for these constraint identifiers without logging row contents:

- `preparation_ticket_order_created_at_source`
- `preparation_ticket_source_evidence_immutable`
- `preparation_tickets_order_created_at_present`

If application rollback is required, leave the expanded schema, expanded evidence guard, constraint, index, and completed snapshots in place. Roll back application processes only. The migration is deliberately irreversible; recovery is forward-only.

## Phase 4 — later contract migration

The contract phase is intentionally not part of this remediation release. A separate reviewed migration may validate `preparation_tickets_order_created_at_present`, set the column `NOT NULL`, and restore the strict no-transition evidence guard only after all of the following evidence exists:

1. backfill and exact-evidence verification both report zero;
2. all application processes are confirmed on the snapshot-writing version;
3. the old write path has remained unused for the agreed observation window; and
4. a populated disposable rehearsal of that exact contract migration passes.

Merge of this repository change is not approval to execute any phase in Production.
