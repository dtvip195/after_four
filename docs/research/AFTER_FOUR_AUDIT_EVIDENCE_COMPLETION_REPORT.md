# AFTER FOUR Audit Evidence completion report

**Document status:** ACTIVE

**Implementation state:** `BOUNDED_IMPLEMENTATION_COMPLETE — EXTERNAL POLICY AND PRODUCTION GATES OPEN`

**Evidence date:** 2026-12-01

## Outcome

Workstream A completes the first real Organization Audit producer and the bounded
reader, export, and integrity-verification interfaces on the PR #142 foundation.
Employee creation and its required `workforce.employee.created` v1 event execute
inside the Audit-owned outer PostgreSQL transaction. A catalog, provenance, append,
or persistence failure rolls back the Employee mutation; an identical retry returns
the same durable truth and a conflicting retry fails closed.

This is a composition-only implementation. It exposes no HTTP route, job, CLI, UI,
or Production capability.

## Architecture and ownership

- Workforce owns Employee creation and returns its business result.
- Identity owns the effective Owner Role Assignment, Session, action-bound MFA
  assurance, and sealed Organization authorization.
- Top-level composition translates the sealed Identity result into the sealed
  Workforce contract, then maps its exact provenance into Audit-owned values.
- Platform Audit Evidence owns the immutable event registration, outer transaction,
  append validation, event persistence, reads, exports, and integrity manifest.
- No Platform Audit source imports Workforce or Identity. No business context reads
  another context's Infrastructure record.

The producer is fixed in code and catalog as
`workforce.employee_administration` / `workforce.employee.created` v1. Required
provenance includes the human User, exact Session, Organization, Owner approval
correlation, MFA assurance reference, Role Assignment reference, target Employee,
and server-derived authorization time. The event has no fabricated Branch.

## Implemented controls

- Immutable migration-managed producer registration restored by `structure.sql`.
- Same-connection, same-transaction Employee mutation and Organization event append.
- Stable attempt identity `workforce.employee.create/<employee UUID>`.
- Exact idempotent replay and conflicting-replay rejection.
- Flat allowlisted metadata with required assurance and Role Assignment references.
- Organization-scoped keyset reads ordered by `(recorded_at, event_id)`.
- Separate code-owned Identity capabilities and sealed contracts for read, export,
  and integrity-manifest operations.
- Maximum read page of 200 events and export/integrity range of 1,000 events.
- Deterministic canonical JSONL export with SHA-256 digest.
- Reproducible integrity manifest with count, first/last event IDs, and digest.
- UPDATE, DELETE, and TRUNCATE rejection for Organization events; legacy Branch audit
  gains TRUNCATE rejection and a hardened mutation-trigger `search_path`/EXECUTE ACL.
- Structure-load and migration-path tests preserve the registration and function ACL.
- Cross-Organization, wrong-capability, fabricated-contract, unregistered-event,
  oversized-range, rollback, replay, and mutation negative coverage.

## Branch-level compatibility

The legacy Branch `audit_events` store remains available for existing producers. Its
UPDATE/DELETE protection is extended to TRUNCATE and its trigger function is hardened.
It remains a compatibility store accepting legacy raw actor references; it is not
silently reclassified as trusted Organization evidence, is not a fallback for the new
producer, and provides no cross-store global ordering guarantee.

## Failure and custody semantics

Employee creation is registered as `security_critical`: failure to validate or append
the event fails the complete operation. The event catalog and rows are append-only for
ordinary application roles. Database owners and superusers retain PostgreSQL powers;
Workstream B documents and tests the ordinary-role boundary without claiming that a
privileged administrator is technically incapable of alteration.

The export and integrity digest permit repeatable comparison of bounded local evidence.
They are not a digital signature, timestamp authority, immutable external anchor, or
independent custody proof. Physical backup custody and restore reconciliation remain
Workstream C and provider/operations concerns.

## Verification

In the repository's PostgreSQL 18.7 container, the focused Audit suite passes with
12 examples and no failures; the corrected architecture regression passes with 33
examples and no failures; the full ordinary backend suite passes with 591 examples
and no failures; and the authorized disposable B2/Workforce proof passes with 23
examples and no failures. RuboCop reports no offenses across 499 files. Packwerk
validation/check, Zeitwerk eager loading, and Brakeman pass with no package violations,
autoload errors, or security warnings. The final integrated Security Program report
records the fresh dependency-audit, restore, privilege, deployment-topology, and
cross-workstream results after all six workstreams are assembled.

## Limits and external gates

- Only Employee creation is registered. Assignment create, terminate, and supersede
  have no producer and remain unactivated.
- No Audit reader/export/integrity HTTP route, CLI, UI, scheduled export, or delivery
  destination exists.
- No global ordering is claimed across Organization, legacy Branch, or other evidence
  stores.
- No signature, independent immutable custody, provider backup manifest, KMS key, live
  secret, Production role, or Production infrastructure is provisioned.
- Numeric retention, deletion eligibility, legal hold/release, export recipient policy,
  anonymization, and accounting/legal sufficiency require qualified Vietnamese
  legal/privacy/accounting input and Owner review.
- The implementation makes no compliance, certification, Final Operational Acceptance,
  Production readiness, or Production Authorization claim.
