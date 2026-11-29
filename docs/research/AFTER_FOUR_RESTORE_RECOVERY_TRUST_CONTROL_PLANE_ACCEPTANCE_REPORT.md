# AFTER FOUR Restore & Recovery Trust Control Plane Acceptance Report

**Document status:** ACTIVE

**Date:** 2026-11-28

**Branch:** `feat/security-trust-foundation`

**Starting HEAD:** `8977c64e5cdef2625ffaaaac46562ce9b1196cbe`

**Acceptance status:** `PARTIALLY_COMPLETE`

## Scope and authority

This milestone implements and locally exercises a deny-by-default restore control ledger under the approved `LOCAL_DOCKER_COMPOSE_POSTGRESQL_18_7_DISPOSABLE_RESTORE_TARGET` direction. It does not implement or activate the `DOCKER_COMPOSE_NETWORK_EXPOSURE_GATE`, and it creates no Production recovery, deployment, Gate, FOA, or Production Authorization.

The ledger is installed only in a separately created disposable control database by the acceptance harness. No Rails application migration or `structure.sql` change was made. Restore targets and the control database are distinct; existence, process exit, and health status are not promotion inputs.

## Ledger and state machine

`Platform::RestoreControl::Application::ControlPlane` is the caller-facing interface. `PostgresqlLedger` owns atomic persistence in the `restore_control` schema:

- `targets` identifies the current generation and monotonically increasing fencing token for one logical target;
- `generations` preserves quarantined, accepted, and superseded generations;
- `attempts` binds one non-reusable attempt and invocation to one target, generation, fencing token, restore class, producer, source digest, and manifest;
- `evidence` is append-only and binds evidence identity, type, producer, invocation, generation, SHA-256 content digest, HMAC-SHA-256 provenance proof, validation outcome, requirement, tool metadata, and collection time; and
- `transitions` is the append-only explanatory state history.

The legal attempt path is `started -> restoring -> validating -> completed -> accepted`. `started`, `restoring`, and `validating` may instead move to `rejected`; `completed` may be rejected before promotion. PostgreSQL triggers preserve identity fields and enforce the legal transitions. Accepted and rejected states are terminal. Exact command replay returns the retained result; conflicting replay fails.

## Evidence custody and integrity

Evidence content is not stored. SHA-256 records content integrity, while HMAC-SHA-256 binds the digest and canonical metadata to the allowlisted local producer. The secret remains process-local and is not stored in the ledger, report, source, or command output. Altered content produces `failed_provenance`; that failure is retained append-only and blocks completion. A separate signed `validation_outcome` distinguishes `passed` from `failed`; a valid signature therefore cannot turn failed validation into success.

Required evidence types are:

1. `target_preflight`;
2. `restore_execution`;
3. `target_postflight`; and
4. `inventory_reconciliation`.

Missing evidence, failed validation, failed provenance, mixed invocation/generation/producer, and conflicting evidence identifiers block completion. Ordinary runtime roles have no schema access. Database triggers reject update/delete/truncate of evidence and transition history. This protects against ordinary application operations, not the PostgreSQL owner, superuser, Docker host administrator, filesystem administrator, or a compromised local control process.

## Generation fencing and atomic promotion

Generation identity is UUID-based and authority is a database-issued integer fencing token; wall-clock time is descriptive only. Creating a replacement generation locks the target row, increments the token, and supersedes the prior quarantined generation. One immutable attempt may ever claim a generation. `SERIALIZABLE` promotion locks the attempt and target, rechecks exact generation/token/current ownership, rechecks all required evidence, changes generation and attempt to accepted, changes the current target to accepted, and appends the acceptance transition in one transaction.

Injected failure after generation/attempt updates rolled the whole promotion back. Concurrent attempt creation admitted one owner and rejected the contender. Concurrent promotion produced one winner; exact retry returned the same accepted result and the ledger contained one accepted transition. Superseded generations and invalid tokens could not promote.

## Disposable restore evidence

PostgreSQL server: `18.7 (Debian 18.7-1.pgdg13+2)`.

Docker Engine: `29.8.0`.

| Restore class | Positive executable evidence | Negative executable evidence | Result |
|---|---|---|---|
| `structure.sql` load | Loaded repository `structure.sql` into a new disposable database; verified PostgreSQL 18.7, UTF8, and Organization Audit relation presence. | Malformed DDL under `ON_ERROR_STOP` returned nonzero and created no target relation. | `VERIFIED` |
| Logical restore without create | Created a custom archive containing a synthetic Organization row, restored it into a separately created empty target, and read the exact UUID. | A deliberately truncated archive returned nonzero and left the expected schema absent. | `VERIFIED` |
| Logical restore with create | Dumped with `--create`, removed the isolated source database, restored through the maintenance database, then verified the actual created database and synthetic UUID. | A truncated `--create` archive returned nonzero and did not create the target database. | `VERIFIED` |
| Isolated physical restore | `pg_basebackup` ran through the source container's Unix socket; the copy started from a fresh labeled volume with no published port and returned PostgreSQL 18.7, UTF8, and the exact synthetic marker digest. | A separate fresh copy with `global/pg_control` removed failed to start and was never exposed or accepted. | `VERIFIED` |

Physical run `8977c64-acceptance-3` observed marker digest `beb0b6d41432c85b7e50f0839d43c5901c18dbaed3b6a0fc91fc6b6d79369c70`. The first two non-reused attempts failed safely because the source rejected non-SSL replication and did not support SSL; the successful harness retained that network policy and used a local Unix socket instead of weakening `pg_hba.conf`.

## Adversarial and failure-injection results

Executable tests cover missing required evidence, altered content, unverifiable producer, conflicting evidence replay, wrong generation, incomplete attempt, failed required validation, stale/superseded generation, invalid fence, concurrent ownership, concurrent promotion, exact command replay, conflicting replay, ordinary-runtime bypass, append-only mutation, failure between evidence collection and completion, and injected failure inside promotion. Every failure left acceptance absent or preserved the prior atomic accepted result.

Health or process status has no public path to promotion. Tool status may be content of signed `restore_execution` evidence, but promotion independently requires every signed required evidence type, a passed validation outcome, exact binding, current ownership, and a valid fence.

## Audit Evidence integration

The existing Organization Audit Evidence slice has an empty catalog and accepts only a registered human producer. Restore control is a system producer and has no approved Organization or event registration. The implementation therefore does not fabricate an Organization/Branch identifier or bypass `Application::Append`. Required control transitions are recorded atomically in the append-only control ledger. Organization Audit append integration remains `NOT_VERIFIED` until a system-producer registration and Organization attribution policy are separately approved.

No global order is claimed between the control ledger, Organization Audit Evidence, or Branch Audit.

## Validation

- Restore control Domain/PostgreSQL/restore-class suite: 10 examples, 0 failures.
- Existing PostgreSQL privilege, Rails runtime pool, Organization Audit, and Branch Audit regression: 29 examples, 0 failures.
- Actual physical restore success/failure: passed; created containers, volumes, source database, and host/container temporary copies were removed.
- Full backend RSpec: 419 examples, 0 failures, 0 pending; 95.62% line and 75.81% branch coverage.
- Focused RuboCop: 16 files, no offenses.
- Full RuboCop: 306 files, no offenses.
- Strict Brakeman 8.1.1: 0 errors and 0 warnings.
- Packwerk validation/check: successful; no offenses or stale violations.
- Final `git diff --check`: passed.

The Rails runtime-pool acceptance spec now removes its temporary connection specification and restores the original test connection. This prevents a dropped disposable LOGIN credential from leaking into later examples; it changes test isolation only.

## Later bounded follow-up

The later [Unified Restore Orchestrator acceptance](AFTER_FOUR_UNIFIED_RESTORE_ORCHESTRATOR_ACCEPTANCE_REPORT.md) at checkpoint `5b0779cf3765ec6aa2cadf18c7cfadd648e5c1b9` persisted actual restore-command output and its bound evidence through the ledger in the same local disposable acceptance runs. That later milestone addresses limitation 1 below for its stated local scope; limitations 2–5 and all Production, deployment and network-exposure boundaries remain unchanged. This report's original `8977c64` snapshot and `PARTIALLY_COMPLETE` verdict are preserved as historical evidence.

## Remaining limitations and NOT_VERIFIED items

1. The four restore tools and the ledger protocol have executable evidence, but one unified orchestrator has not yet persisted each real restore command's tool output directly into the ledger within the same acceptance run. That end-to-end binding is `NOT_VERIFIED`; this is why the milestone is `PARTIALLY_COMPLETE`.
2. Organization Audit system-producer integration is `NOT_VERIFIED` for the authority reason above.
3. The Compose Network Exposure Gate is intentionally not implemented or activated.
4. HMAC custody is local process-memory custody. Hardware-backed keys, provider IAM, remote attestations, and independent immutable evidence storage are outside this local threat model.
5. No Production provider, topology, credential, data, restore, traffic, or recovery runbook was accessed or verified.

## Disposable resource cleanup

The successful physical run used only resources prefixed `af-st-restore-8977c64-acceptance-3-*`, labeled `after_four.workstream=security-trust-restore-acceptance`. Post-run inspection found no matching container, volume, or synthetic source database. The pre-existing workstream database remains on the isolated `af-st-7efb60b-net` network with `{}` port bindings and ownership label `security-trust`.

This report distinguishes executable local evidence from design and explicitly does not claim Production recovery readiness.
