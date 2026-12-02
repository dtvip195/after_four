# AFTER FOUR Restore Security Hardening Report

**Document status:** ACTIVE

**Date:** 2026-12-01

**Branch:** `security/restore-hardening`

**Baseline:** `01ebe83affaad171b1b1949d03687ede39a9b46e`

**Verdict:** `PARTIALLY_COMPLETE`

This report covers a bounded hardening increment to the Restore Control implementation merged by PR #142. It does not authorize or claim Production restore, deployment, traffic promotion, provider custody, Final Operational Acceptance, or production readiness.

## Implemented architecture

`Platform::RestoreControl::Application::UnifiedOrchestrator` remains the single orchestration interface. No second restore lifecycle, ledger, or promotion mechanism was introduced.

The restore adapter now owns creation of an immutable `RestorePlan` before a fresh attempt can be created. The plan binds:

- a versioned source-artifact kind, safe logical identity, adapter-computed SHA-256 digest, and byte size; and
- a versioned target-generation attestation containing the exact logical target/generation, environment, database-system, storage, PostgreSQL-version, and observer identities.

The plan is stored in the Restore Control ledger and participates in exact replay comparison. The local process adapter recomputes it immediately before and after process execution and fails closed if the source or target description changes. A terminal or recoverable existing attempt resumes from its retained plan without rereading or rerunning a removed source artifact.

`LocalProcessRestoreTool` no longer retains raw stdout or stderr in its evidence content. It drains both streams concurrently with constant-memory SHA-256 and byte-count observations, marks each limit result, terminates a process whose output exceeds the configured bound, and records only safe executable/command/output summaries. The default command descriptor excludes argument values so credentials accidentally placed in an argument are not copied into evidence.

The PostgreSQL ledger now:

- stores source and target descriptors as immutable JSONB identity fields;
- rejects a replay whose target attestation differs;
- validates target-table state changes against the corresponding quarantined or accepted generation;
- rejects DELETE on targets, generations, attempts, evidence, and transition history;
- installs explicit TRUNCATE rejection on all five ledger relations; and
- supports a separately supplied read-only connection factory for accepted-generation and evidence/attempt reads.

The new `ExposureGate` port belongs at the Restore/Application-to-Deployment seam. Restore acceptance remains an immutable ledger fact, while `OrchestrationResult` separately reports `exposed`, `withheld`, or `withdrawn`. With no Deployment adapter, an accepted generation reports `withheld`; it is never represented as traffic-ready. Exact accepted-generation facts are supplied to a configured gate for idempotent reconciliation. This branch does not implement the Deployment adapter or network topology.

Whole-database Restore Control remains platform-scoped. No Organization or Branch Audit identity is inferred or fabricated.

## Adversarial evidence added

Focused tests now cover:

- canonical source and target descriptors;
- source mutation after planning and before execution;
- bounded streaming output with no raw output retention;
- output-limit termination and failed validation;
- conflicting target-generation attestation replay;
- immutable ledger DELETE protection and installed TRUNCATE guards;
- exact accepted-generation delivery to an exposure-gate adapter;
- accepted-but-not-exposed default behavior;
- stable attempt replay without rerunning the restore tool; and
- the existing stale generation, evidence conflict, process failure, interruption, concurrency, and promotion rollback cases.

Executed validation:

- Restore Domain/Infrastructure plus Restore Control and orchestrator: 20 examples, 0 failures.
- Real PostgreSQL 18.7 `structure.sql` and logical restore-class acceptance: 4 examples, 0 failures.
- Isolated Docker-backed PostgreSQL 18.7 physical restore through the loopback bridge: 1 example, 0 failures; no labeled restore container or volume remained afterward.
- Full backend RSpec: 568 examples, 0 failures; 95.32% line and 73.42% branch coverage.
- Full RuboCop: 450 files, no offenses.
- Brakeman 8.1.1: 0 errors and 0 warnings.
- Bundler Audit: no vulnerabilities found.
- `bundle check`: dependencies satisfied.
- Packwerk validate/check: successful, no offenses or stale violations.
- `git diff --check`: passed.

The logical restore acceptance initially failed because the shell selected PostgreSQL 14.9 client tools against PostgreSQL 18.7. It passed after explicitly selecting `/opt/homebrew/opt/postgresql@18/bin`; the failed run is not counted as passing evidence.

## Remaining limitations and external dependencies

1. The physical acceptance adapter binds the repository physical-restore harness as its source descriptor. The generated physical backup itself is created during the invocation and is not yet represented by a pre-existing immutable backup-manifest descriptor. Physical source-artifact provenance therefore remains incomplete.
2. Source and target observations are adapter-owned local evidence. Independent remote attestation, provider backup identity, hardware-backed signing, and external immutable custody are not implemented.
3. The HMAC producer key remains local process-memory custody. Rotation, revocation, provider IAM, HSM/KMS custody, and compromise-resistant independent signing are not verified.
4. At this report's original `security/restore-hardening` branch baseline, the controller/read connection split was implemented while PostgreSQL roles, grants, default privileges, credentials, and deployment provisioning still belonged to Workstream B. The integrated closure update below supersedes that repository-level dependency statement; real credentials and Production deployment remain external.
5. The `ExposureGate` interface and distinct exposure states are implemented, but the network gate, topology, durable exposure/withdrawal event store, restart reconciliation, and traffic tests belong to Workstream F and are not implemented here.
6. Ledger acceptance is immutable. Withdrawal means traffic is withheld by the Deployment gate; it does not rewrite an accepted generation. A durable cross-component exposure-evidence protocol remains an F/C integration task.
7. Restore Control remains installed in disposable control databases by the acceptance harness. No Production control database, operator credential, provider integration, or deployment composition exists.
8. No offline operator CLI was added. A safe CLI requires the selected Workstream B credential/custody mechanism and Workstream F environment/target admission rules; adding one before those contracts would create a second, under-specified authority path.
9. No Production backup, data, credential, network, provider, traffic switch, or recovery runbook was accessed or verified.

## Integrated closure update

The Security Program integration branch now supplies a reviewed, fail-closed
`restore_control_schema_install` release step. It accepts only the isolated migration
credential, verifies the exact database and migration session user, assumes the
NOLOGIN Restore owner, and installs a fresh schema or upgrades an exact owner-controlled
legacy schema inside one transaction before Workstream B applies final ACLs. Upgrade
preserves retained ledger rows and restores versioned operation functions. It fails
closed on wrong ownership, relation/type/trigger/constraint/function drift, or an
unsupported/newer schema version; current-version function drift is refused before
replacement. The production-like topology proof exercised that sequence and
verified the final manifest. Workstream C's role/installation dependency is therefore
closed at the local repository level.

The Exposure Gate remains deliberately withheld: no provider traffic-switch adapter,
durable exposure controller, or Production network exists. An accepted restore remains
`withheld` unless a separately verified Deployment adapter reports exposure. This is a
fail-closed external integration gate, not an inferred successful promotion.

The remaining items must stay explicit. This branch strengthens local executable guarantees but does not convert them into Production recovery assurance.
