# AFTER FOUR Preparation Visibility H4 Runbook

**Document status:** ACTIVE

**State label:** FORWARD-RECOVERY DESIGN — NOT A PRODUCTION AUTHORIZATION

## Release gate

The original migration `20261217137200_snapshot_order_visibility_in_preparation` is already
reachable from the published `development` history. It takes an `ACCESS EXCLUSIVE` lock,
joins Preparation directly to `public.orders`, performs an unbounded update, and raises after
the whole-table attempt if any row is missing. Persistent-environment application status is
not established by this repository. This runbook therefore describes a **forward-recovery path
only**; it does not make a fresh prior-schema upgrade safe and does not authorize Production
execution.

Before any database action, the Owner must provide an approved, read-only deployment ledger or
schema-migration evidence for the target database. If the target is still before
`20261217137200`, stop: the original migration must be replaced through an Owner-approved
migration-history decision before that target can be upgraded. Do not add a later migration and
describe the fresh prior-schema path as repaired.

## Expand, backfill, verify, contract

For a database where `20261217137200` has already completed, the recovery migrations are
forward-only:

1. Apply `20261218110000_create_orders_preparation_visibility_sources` and
   `20261218110100_enable_preparation_visibility_recovery` during a bounded maintenance window.
   Both set a two-second lock timeout and a 30-second statement timeout; a timeout is a stop,
   not permission to raise the timeout or bypass the checkpoint.
2. Run the Orders-owned source backfill in bounded batches. The checkpoint row records the
   cursor, processed count, status, timestamps and the last error. A locked row leaves the
   checkpoint unchanged and reports `blocked`; release the unrelated transaction, inspect the
   error, and rerun the same command. Reruns are idempotent.

   ```bash
   BATCH_SIZE=500 MAX_BATCHES=20 \
     bin/rails preparation:order_visibility:source_backfill
   ```

   Repeat until the JSON result reports `status: "complete"`. Do not treat a migration process
   exit as proof that all rows were processed. New Orders are published to the source by the
   Orders-owned trigger after the trigger installation.
3. Run the bounded Preparation diagnostic. It reads the Orders-owned projection rather than
   joining Preparation Infrastructure directly to Orders. A mismatch is fail-closed evidence;
   the reconciliation task does not rewrite an immutable Preparation snapshot.

   ```bash
   DIAGNOSTIC_LIMIT=100 \
     bin/rails preparation:order_visibility:reconcile
   bin/rails preparation:order_visibility:verify
   ```

   Investigate every `missing_order`, `brand_branch_mismatch`, `branch_mismatch`,
   `invalid_source_timestamp`, `missing_snapshot`, or `snapshot_mismatch` result. Do not update
   the ticket or projection by hand. Preserve the JSON report and Owner-approved correction
   evidence before retrying.
4. After the source checkpoint is complete and the diagnostic is empty, run the bounded contract
   step during a drained Preparation write window. It validates the NOT VALID presence constraint
   and makes `order_created_at` NOT NULL. A lock or statement timeout leaves the database in the
   expand state and the command can be retried.

   ```bash
   bin/rails preparation:order_visibility:contract
   ```

The source writer and snapshot writer are `SECURITY DEFINER` functions with a fixed
`pg_catalog, public` search path and no PUBLIC execute privilege. Verify function ownership,
ACLs, trigger presence and runtime-role grants immediately after every migration or raw structure
load. Do not grant application roles direct write access to the checkpoint or source tables.

Interruption recovery is forward-only: keep the migration version and checkpoint evidence,
restart the source backfill, and rerun diagnostics. There is no safe rollback that restores the
old cross-context update. A failed fresh prior-schema upgrade remains a release blocker until
the Owner resolves whether the published migration can be superseded or the target must be
rehearsed from a corrected baseline.
