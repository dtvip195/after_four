# AFTER FOUR Platform Administration Database Readiness

**Document status:** ACTIVE  
**Readiness state:** Phase 1 complete; local/isolated readiness  
**Document ID:** `AF-PLATFORM-DB-READY-001`  
**Assessment date:** 2026-12-06  
**Production execution:** NOT AUTHORIZED OR PERFORMED

## 1. Result

The Platform Administration database foundation is internally consistent, structure-load reproducible and safe for a reviewed, maintenance-window migration after all earlier migrations are independently cleared. It is not safe to advance the current normal databases today because the unrelated historical Price-provenance migration intentionally stops on retained Prices whose creator cannot be proven. That gate was neither modified nor bypassed.

The database result is `COMPLETE_LOCAL_WITH_UPSTREAM_PRICE_GATE`. No normal development, test or Production database was migrated by this program.

## 2. Integrity audit

| Area | Database enforcement |
|---|---|
| Root identity | `singleton_key = 1` plus a unique index prevents a second Root; identity state, activation and security-version checks reject invalid shapes |
| Root credentials/sessions | unique WebAuthn credential IDs, nonnegative counters, exact Root/session/credential foreign keys, positive session windows and recovery-request binding |
| Root recovery | digest uniqueness, exact Root/material/request relationships, distinct approval references, positive expiry/delay windows and one active request per Root |
| Owner identity | normalized unique email, unique WebAuthn handle and credential, lifecycle checks and historical recovery/factor references |
| Owner membership | exact Brand/Owner/invitation/generation references; immutable identity/history fields; terminal-state guards; a locking trigger prevents final-active-Owner loss |
| Governance | versioned policy foreign key, snapshotted eligible membership IDs, action/status/expiry checks, unique decisions and a trigger rejecting target self-approval or cross-Brand decisions |
| Workforce | composite Brand/Organization/Branch foreign keys prevent scope drift; delegated invitation records bind an active Manager to one exact Branch; invitation actor-pair checks reject partial delegation evidence |
| Directory | composite canonical ancestry keys and deferred compatibility-anchor triggers keep `Brand → Organization → Branch` consistent while the legacy anchor remains |
| Support access | exact Brand/Root/Owner evidence, bounded positive windows, allowlisted status and JSON object scope |
| Audit | administration events and Owner decisions reject update, delete and truncate through database triggers; actor/target/outcome/action/metadata checks reject malformed evidence |

Application checks remain necessary for WebAuthn, current lifecycle state, authorization, policy thresholds, session invalidation and allowlisted support consumers. Database integrity complements rather than replaces those checks.

## 3. Migration review

### `20261206150000_create_platform_administration_foundation`

This migration establishes canonical ancestry, Root/Owner/workforce/governance/support/audit structures and immutable-history functions. It validates that each existing Organization maps to exactly one legacy Brand before changing anything. It backfills Brand slugs deterministically, adds canonical Organization and Branch ancestry and installs deferred compatibility-anchor validation.

The migration is not a zero-lock rolling change. Parent-column backfills, nullability changes, foreign keys, indexes, checks, functions and triggers require a drained maintenance window with bounded lock/statement timeouts. A populated rollback is deliberately guarded. Once Platform identity/history exists or canonical directory metadata diverges from the legacy shape, recovery is roll-forward or whole-checkpoint restore—not destructive `db:rollback`.

### `20261206151000_link_root_recovery_credentials`

This additive migration binds ceremonies to exact step-up targets and verification attempts, and binds replacement credentials to their recovery request through a composite Root/request foreign key. Its empty-table down path is reversible; retained recovery evidence should be preserved through roll-forward in an operational database.

### `20261206152000_complete_owner_and_workforce_lifecycles`

This additive migration adds Owner recovery grants, recovery-bound Owner credentials, departure/recovery governance actions, exact-Branch Manager delegation and delegated invitation evidence. Its down path refuses to discard workforce-actor audit events, delegated invitations or departure/recovery proposals. That refusal is the correct populated-database behavior.

## 4. Exact baseline and upstream dependency

- Normal development head: `20261204104000`.
- Normal test head: `20261205107000`.
- Platform versions absent from both: `20261206150000`, `20261206151000`, `20261206152000`.
- Normal development retains 57 Price versions.
- Migration `20261204105000_bind_catalog_price_creation_to_actor` requires contemporaneous creator evidence and intentionally stops instead of assigning an invented actor.
- The retained Price evidence remains two creator-verified rows and 55 rows whose historical creator is unverified. No Platform migration may alter that classification.

Because Rails must traverse earlier migrations in order, Platform Administration cannot be applied to the normal databases independently of the Price gate. The safe integration strategy remains an isolated PostgreSQL 18 database built from the reviewed migration/structure chain until the Owner separately authorizes a truthful Price reconciliation or a release plan that does not violate the gate.

## 5. Executed evidence

The disposable database was `after_four_platform_readiness_phase1_20261206`.

| Check | Result |
|---|---|
| Platform policy, Root recovery, Owner/workforce lifecycle, console, schema and request boundary | 35 examples, 0 failures; seed 39030 |
| Schema equivalence and PostgreSQL privilege provisioning | 9 examples, 0 failures; seed 17669 |
| Platform migrations `152000 → 151000 → 150000` down | Passed on an explicitly verified empty Platform data set |
| Platform migrations `150000 → 151000 → 152000` up | Passed |
| `structure.sql` restore | Passed using PostgreSQL 18 client tools |

Previous full-suite evidence remains 1,072 examples with 0 failures. This phase changed documentation only; no backend source changed after that full-suite run.

## 6. Release and failure procedure

Before any shared staging or Production attempt:

1. Resolve the upstream migration path without weakening Price provenance.
2. Name release, migration, database, backup/restore and go/no-go owners.
3. Identify the exact release SHA and migration range.
4. Drain all writers and workers; verify no active application transaction remains.
5. Take a consistent provider-supported database checkpoint plus role/membership/settings evidence.
6. Restore that checkpoint into an isolated target and run schema, privilege, authentication and Platform lifecycle verification.
7. Measure the actual backfill/index/constraint duration and set lock/statement timeouts above the demonstrated bound with an approved margin.
8. Apply migrations with the migration principal, regenerate/compare `structure.sql`, then run the PostgreSQL security provisioner/verifier.
9. Start web/authentication processes, verify readiness and security smoke tests, then start workers and finally admit traffic.
10. On a pre-commit migration failure, retain the rollback evidence and correct forward. After protected Platform history exists, do not use destructive rollback; fence traffic and choose reviewed roll-forward or whole-checkpoint restore.

This procedure is activation guidance, not authorization to operate on Production.
