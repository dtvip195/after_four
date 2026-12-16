# Owner Governance Reconciliation Deployment

**Document status:** ACTIVE
**Migration:** `20261216179000_reconcile_owner_governance_proposal_guard_and_threshold.rb`

## Purpose and boundary

This forward-only migration reconciles two definitions that were edited after publication: the
scheduled-proposal terminal transition guard and the proposal approval-threshold constraint. It does
not change Platform Root Owner-admission authority, rewrite policy rows, or modify proposal evidence.

The canonical structure restore preserves the exact policy timestamps recorded in base commit
`544eb32b913ada6d9710279a91b767d636f36eab`: provisional v1 became effective at
`2026-12-16 03:20:27.763938 UTC` and qualified majority v2 activated at
`2026-12-16 03:20:27.958903 UTC`. The v1 retirement is exactly the v2 activation. These committed
historical instants are not replaced by a disposable replay's wall clock and are not rewritten in an
existing database.

The migration is intentionally irreversible. The prior threshold constraint cannot represent every
proposal valid under the reconciled constraint, including a proposal whose threshold is supported by
retained legacy eligible-assignment evidence. `down` raises `ActiveRecord::IrreversibleMigration`
before changing schema or data. Recovery must use a reviewed forward corrective migration or restore
the complete pre-deployment database; operators must not delete proposals or rewrite evidence to make
the old constraint fit.

## Locking and transaction behavior

The migration runs in one PostgreSQL transaction and affects
`public.owner_assignment_proposals` plus
`public.platform_protect_owner_governance_proposal()`.

1. Adding the replacement CHECK as `NOT VALID` takes a brief `ACCESS EXCLUSIVE` table lock but does
   not scan existing rows.
2. `VALIDATE CONSTRAINT` scans existing rows under `SHARE UPDATE EXCLUSIVE`, allowing ordinary reads
   and writes while preventing conflicting schema maintenance.
3. Dropping the old CHECK and renaming the validated replacement require brief strong table locks.
4. Replacing the trigger function changes no rows and becomes visible when the transaction commits.

The migration sets transaction-local `lock_timeout = '5s'` and `statement_timeout = '5min'`. A busy
database therefore fails the deployment transaction instead of waiting indefinitely. These bounds are
not evidence of production duration or table size.

## Deployment sequence

1. Confirm there is a tested database backup/restore path and no earlier migration failure.
2. Measure proposal-table size and inspect long-running transactions in the authorized target
   environment.
3. Drain or schedule a maintenance window if the five-second lock-acquisition bound is not reliably
   available.
4. Apply migrations normally. Do not invoke the `down` path as a rollback strategy.
5. Verify the canonical constraint includes both current and legacy eligible-assignment evidence and
   that a scheduled proposal can transition to rejected.
6. If deployment fails or must be reversed, retain the database and evidence, diagnose the failed
   transaction, and deploy a reviewed forward correction or restore the complete pre-deployment
   database.

This runbook does not establish Production readiness. Firewall, router/NAT, LAN/off-LAN/VPN denial,
public-ingress absence, TLS/DNS, and managed-device allowlist controls require separate physical
evidence.
