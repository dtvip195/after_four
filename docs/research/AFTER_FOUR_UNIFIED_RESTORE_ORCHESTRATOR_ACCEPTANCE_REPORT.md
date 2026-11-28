# AFTER FOUR Unified Restore Orchestrator Acceptance Report

**Date:** 2026-11-28

**Branch:** `feat/security-trust-foundation`

**Baseline HEAD:** `0ea96a2ca9dfaae9fb156aeee5bb998030385c24`

**Final HEAD:** the checkpoint commit containing this report; its non-self-referential SHA is recorded in the final delivery.

**Verdict:** `COMPLETE`

This verdict applies only to the local disposable acceptance milestone. It is not Production recovery readiness, deployment authority, Gate approval, FOA, Production Authorization, or permission to operate a restore against shared, developer, or Production data.

## Architecture and authority

`Platform::RestoreControl::Application::UnifiedOrchestrator` is the single public orchestration seam. It coordinates a restore tool with the existing `ControlPlane`; it does not reproduce ledger transitions, evidence verification, generation fencing, or promotion rules.

One call performs the following sequence:

1. serializes the stable attempt through a PostgreSQL session advisory lock;
2. creates or replays the exact target generation and obtains its database-issued fencing token;
3. creates or replays the immutable attempt identity;
4. moves the attempt to `restoring` through `ControlPlane`;
5. invokes the restore-class adapter with the exact attempt, invocation, target, generation, fence, class, producer, source digest, and manifest context;
6. captures the actual process identity, exit status, output, command digest, preflight, postflight, and inventory result;
7. checks each captured content digest, signs the canonical evidence envelope, and submits it through `ControlPlane`;
8. asks the existing ledger to validate completeness and transition to `completed`; and
9. asks the existing `SERIALIZABLE` promotion protocol to accept the exact current generation atomically.

The advisory lock serializes the same attempt while a process is active and is released by PostgreSQL if the orchestrator connection dies. It is coordination, not acceptance authority. A theoretical hash collision can serialize unrelated attempts but cannot authorize one, alter its identity, or weaken ledger checks.

## Invocation and evidence binding

`RestoreInvocationResult` is immutable. It refuses an evidence entry when the supplied SHA-256 digest does not match its captured content. `LocalProcessRestoreTool` uses argument-array process execution, records an OS process identity, records ordinary exit or terminating signal, and preserves stdout/stderr as Base64 within the content being digested. The ledger continues to retain the digest and signed metadata rather than the potentially sensitive raw content.

Every required evidence row is bound to:

- restore attempt UUID;
- invocation UUID;
- logical target identity;
- target generation UUID;
- database-issued fencing token through the owning attempt;
- restore class;
- stable producer identity;
- evidence manifest UUID;
- process identity and exit status;
- tool and command digest; and
- signed validation outcome.

The four required evidence types remain `target_preflight`, `restore_execution`, `target_postflight`, and `inventory_reconciliation`. Process success alone supplies only one fact and cannot satisfy completion or promotion.

## Real restore-class acceptance

All runs used synthetic data and PostgreSQL `18.7` on isolated local resources.

| Restore class | Actual orchestrated invocation | Post-restore evidence | Result |
|---|---|---|---|
| `structure_sql` | `psql` loaded repository `db/structure.sql` into a new disposable database. | PostgreSQL 18.7, UTF8, expected Organization Audit relation, bound process/command evidence. | `ACCEPTED` |
| Logical without `--create` | `pg_restore --exit-on-error` loaded a real custom archive into a separately created empty database. | Exact synthetic Organization UUID read from the restored target and reconciled to execution evidence. | `ACCEPTED` |
| Logical with `--create` | `pg_restore --create` ran against the maintenance database after the isolated source was removed. | The archive-created database was distinguished from maintenance and returned the exact synthetic Organization UUID. | `ACCEPTED` |
| Isolated physical | The orchestrator called a loopback-only acceptance bridge with the exact request binding; the bridge executed the existing Docker physical-restore harness. | PostgreSQL 18.7, UTF8, exact synthetic marker digest, successful fresh-volume start, and rejection of a separate copy missing `global/pg_control`. | `ACCEPTED` |

The physical bridge exists only to let the Rails test process initiate the host Docker acceptance harness without adding Docker control to production application code. It listens on `127.0.0.1`, requires a one-run random authorization token supplied only through process environments, excludes that token from evidence, carries no database or Rails port, echoes and verifies the full attempt/invocation/target/generation/fence/class/producer/source/manifest binding, and returns the actual child process identity, status, stdout, and stderr. It does not grant provider, deployment, restore, or Production authority.

## Failure, concurrency, and recovery evidence

| Scenario | Verified behavior |
|---|---|
| Actual malformed `psql` restore | Nonzero execution evidence was retained with `validation_outcome=failed`; attempt was rejected and target remained unaccepted. |
| Process terminated by signal | Signal-derived nonzero status and failed execution evidence were retained; no postflight or promotion occurred. |
| Postflight evidence collector failure | Available process evidence was retained; attempt was rejected and retry remained rejected. |
| Crash after restore, before evidence | Persisted state remained `restoring`; retry did not inspect leftover files or reuse exit status and deterministically rejected the attempt. |
| Crash after all evidence, before completion | Retry used the persisted verified evidence, completed, and promoted without rerunning the tool. |
| Failure inside promotion | The promotion transaction rolled back; retry resumed from persisted `completed` state and promoted once without rerunning the tool. |
| Evidence digest mismatch | Rejected before signing or ledger submission. |
| Different attempt/generation evidence | Existing ControlPlane binding checks rejected it. |
| Stale generation/fence | Existing target lock and exact fence checks rejected promotion. |
| Concurrent exact request | PostgreSQL session lock admitted one tool invocation; the waiter returned the retained accepted result. |
| Concurrent competing attempt | Existing one-attempt-per-generation constraint and current-generation checks rejected the contender. |
| Exact retry | Returned the retained terminal result and did not rerun the tool. |
| Conflicting replay | Immutable identity comparison raised `ConflictingReplay`. |
| Direct incomplete promotion | Existing completion/evidence checks rejected it. |

Recovery trusts only the ledger's persisted state. `restoring` without a complete persisted evidence set is not success. `validating` may continue only when the existing ledger confirms every required verified/passed entry. `completed` may retry the same atomic promotion. Terminal outcomes are replayed and never rewritten.

## Organization Audit producer and attribution decision package

**Status:** `OWNER_DECISION_REQUIRED — NOT_AUTHORIZED — NOT_ACTIVATED`

Current evidence establishes that `Platform::AuditEvidence::Application::Append` resolves an Audit-owned registration from `producer_operation`; `AppendRequest` requires `OrganizationReference` and `HumanActorEvidence`; the catalog is empty; Slice 1 forbids Branch; and system-producer input is disabled. The restore orchestrator therefore continues to write only its separate restore-control ledger.

### Proposed decisions for Owner review

| Decision | Proposed bounded option | Alternatives and consequence |
|---|---|---|
| System-producer identity | Stable logical producer key `security_trust.restore_orchestrator`; never use host PID, container ID, deployment revision, User, or invented Employee as producer identity. | A new identity per deployment breaks stable retry identity; a human identity falsely attributes automation. |
| Provenance mechanism | Audit-owned system-producer contract carrying invocation UUID, target generation, evidence-manifest digest, environment identity, and a separately issued/rotatable/revocable producer credential or signature. Custody and accountable operator must be approved before activation. | Trust only in-process typed values is simpler but retains compromise/forgery risk; remote/HSM-backed attestation is stronger but adds availability and custody complexity. |
| Organization attribution | Do not infer Organization from database name, target identity, restored rows, or Branch. Append an Organization event only when an independently trusted recovery plan supplies one exact approved Organization UUID and the restored scope is proven to match it. | Keep control-ledger-only evidence; or design a separately approved platform-level Audit scope for database-wide/multi-Organization recovery. These are safer than fabricated attribution. |
| Event catalog | Candidate v1 events: `restore.attempt.started`, `restore.attempt.rejected`, and `restore.generation.accepted`. Register each tuple and failure class independently. | One terminal-only event reduces volume but loses durable start evidence; broad generic events weaken schema and policy review. No candidate is currently approved. |
| Payload boundary | Attempt/invocation/generation/manifest identifiers, restore class, fencing token, source/evidence digests, outcome, failure category, and tool identity/version. Exclude raw stdout/stderr, credentials, connection strings, filesystem paths containing secrets, restored business data, User/Employee identity, and Branch. | Wider payload improves diagnosis but increases secret, privacy, and retention exposure. |
| Required append failure semantics | Before a Production restore, select either same-authority atomic fail-closed append where technically provable, or a durable pending-audit state that blocks promotion until Audit confirms committed append. Unknown outcome must reconcile under the same stable attempt identity. | Fail-open permits accepted restore without required evidence. Best-effort post-promotion append creates an evidence gap. Current separate ledgers do not prove cross-database atomicity. |
| Branch boundary | No Branch field, target, or inferred reference. Organization-only attribution or a future platform-level scope must be selected. | Adding a synthetic Branch would contradict the canonical Slice 1 boundary. |

Required before activation: Owner selection; exact immutable registrations; event-specific failure classes and metadata limits; system credential custody/rotation/revocation; Organization-scope authority; retry/unknown-outcome protocol; retention/privacy/security review; implementation authorization; and executable negative/atomicity evidence. This internal package is not external review and grants none of those items.

## Verification results

- Unified orchestrator concurrency/failure/recovery plus three PostgreSQL restore classes: 11 examples, 0 failures.
- Unified physical restore through the loopback bridge: 1 example, 0 failures.
- Combined Restore Control, PostgreSQL privilege, Rails runtime-pool, Organization Audit, and legacy Branch Audit regression: 40 examples, 0 failures.
- Full backend RSpec: 430 examples, 0 failures; 95.64% line and 76.63% branch coverage.
- Full RuboCop: 317 files, no offenses.
- Strict Brakeman 8.1.1: 0 errors and 0 warnings.
- Packwerk validation/check: successful; no offenses or stale violations.
- `bundle check`: dependencies satisfied.
- `git diff --check`: passed.
- Application migration and `structure.sql` diff: none.

## Cleanup and remaining limitations

No container or volume carrying `after_four.workstream=security-trust-restore-acceptance` remained after validation. The physical harness also removed its synthetic source database and temporary copies. The pre-existing isolated security-trust PostgreSQL container remains without host-published ports.

Remaining boundaries:

1. Organization Audit system-producer integration is not authorized or activated.
2. The Docker Compose Network Exposure Gate remains unimplemented and inactive.
3. Local HMAC and loopback bridge evidence do not establish Production key custody, provider IAM, independent immutable storage, or remote attestation.
4. No Production topology, credential, backup, data, restore, traffic switch, or recovery runbook was accessed or verified.
5. This acceptance does not select a Production orchestrator/provider or authorize deployment.
