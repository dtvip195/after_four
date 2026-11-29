# AFTER FOUR Security & Trust Foundation Completion Report

**Document status:** SUPERSEDED

**Assessment date:** 2026-11-27

**Branch:** `feat/security-trust-foundation`

**Base:** `7efb60b028de02126e8fc01762203f385005019e`

**Checkpoint status:** `PARTIALLY_COMPLETE`

**Checkpoint classification:** `SUPERSEDED_HISTORICAL_CHECKPOINT`

> **Historical-scope notice:** This report preserves the Security & Trust workstream state at checkpoint `391b02ad35928f1b8d4653afbc19a39dff2cdc51`. Later PR #142 checkpoints supplied bounded [PostgreSQL privilege](AFTER_FOUR_POSTGRESQL_PRIVILEGE_BOUNDARY_ACCEPTANCE_REPORT.md), [Rails runtime-pool](AFTER_FOUR_RAILS_RUNTIME_CREDENTIAL_CONNECTION_POOL_ACCEPTANCE_REPORT.md), [Restore Control](AFTER_FOUR_RESTORE_RECOVERY_TRUST_CONTROL_PLANE_ACCEPTANCE_REPORT.md), and [Unified Restore Orchestrator](AFTER_FOUR_UNIFIED_RESTORE_ORCHESTRATOR_ACCEPTANCE_REPORT.md) evidence. Use those later reports for their exact accepted scopes. The original findings below remain historical and this notice grants no producer activation, deployment, recovery operation or Production authority.

## Executive summary

This workstream implemented and database-verified the empty Organization-level Audit Evidence slice and its transaction-participating Application boundary. It did not activate an event catalog, add a producer, grant an audit reader, or change existing Branch-level Audit behavior. PostgreSQL readiness now fails closed unless both server and client encodings are `UTF8` on the checked connection.

The full Security & Trust Foundation is not complete. Identity/Authorization changes are concurrently uncommitted in the original `development` worktree and were deliberately not copied or overwritten. Exact separated PostgreSQL runtime/function-owner privileges and the disposable restore control plane/exposure gate remain without executable evidence. No Production claim is made.

## Implemented and verified

- Empty migration-managed Organization event catalog and append-only Organization event relation.
- Composite registration binding, Organization foreign key, deterministic `C` collation, finite timestamps, metadata constraints, stable-attempt uniqueness, and database-assigned recorded time.
- `SECURITY DEFINER` append function with exact-session encoding guard, `AUE01` policy denial, idempotent replay, conflicting replay, and parameterized adapter invocation.
- Append-only database triggers for events and catalog.
- Framework-independent Audit Domain/Application values and deny-by-default registration lookup.
- Pending receipt semantics; no low-level receipt is represented as committed evidence.
- Wrapper-owned transaction capability bound to the exact pool, adapter, raw connection, Rails transaction UUID/object, Thread and Fiber; it is invalidated at boundary exit and rejects ambient transactions.
- Existing migration/concurrency tests were adjusted to preserve their disposable isolation after the new Organization foreign key was introduced.

## Verification evidence

- PostgreSQL image: `postgres:18.7`; isolated container/network/volume with no host-published ports.
- Focused Audit/architecture suite: 50 examples, 0 failures.
- Migration rollback and reapply: passed in the disposable database.
- Migration/isolation compatibility subset: 17 examples, 0 failures.
- Full backend RSpec: 407 examples, 0 failures; 95.23% line and 77.41% branch coverage.
- RuboCop: 288 files, no offenses.
- Brakeman 8.1.1 strict scan: 0 errors, 0 warnings.
- `git diff --check`: passed before each checkpoint.

## Remaining blockers and limitations

1. No approved event registration exists; the production catalog remains empty and all operations fail closed.
2. The migration revokes `PUBLIC` function execution, but the exact separated `af_schema_owner`, `af_audit_function_owner`, appender and runtime role graph is not installed or acceptance-tested. The disposable database currently runs migrations and tests as its isolated superuser.
3. No Audit producer or reader is wired. Branch-level legacy Audit remains separate.
4. Restore attempt ledger, separate control-plane storage, evidence custody, generation fencing, atomic promotion and Docker network exposure gate are not implemented or failure-tested.
5. Identity/Authorization integration was not attempted because the original `development` worktree contains concurrent uncommitted Identity/POS work. Safe reconciliation must occur after that work has a stable commit or reviewed diff.
6. No external independent review was performed. No Production environment, credential, data, restore, deployment or traffic was accessed.

## Checkpoints

- `056670d` — Organization Audit database store and encoding readiness.
- `80a631f` — Audit Domain/Application/Infrastructure transaction boundary.
- `bd299c8` — migration-test isolation compatibility.

## Next safe actions

1. Stabilize and review the concurrent Identity/Authorization changes, then reconcile them into this feature branch without overwriting either history.
2. Provision the exact test-only PostgreSQL role graph in a fresh disposable database and execute ACL/default-ACL/direct-table-bypass tests.
3. Implement the separate restore control ledger, evidence volume and deny-by-default Compose exposure gate, then execute stale-owner, interruption, replay and generation-mismatch scenarios.

This report records engineering evidence, not Gate, FOA, deployment or Production Authorization.
