---
status: accepted
date: 2026-12-01
---

# ADR-0013: Integrated security program architecture

**Document status:** CANONICAL

**Decision status:** Accepted

**Owner classification:** `OWNER_DELEGATED_SECURITY_PROGRAM_EXECUTION`

## Context

The Owner's 2026-12-01 Full Delegated Owner Execution Authorization authorizes implementation and ordinary architecture decisions for six coordinated workstreams: Audit Evidence, PostgreSQL Security, Restore and Recovery, Identity and Trusted Authorization, Workforce and POS Authorization, and Deployment Security. This authorization supersedes the earlier implementation boundary that left Identity Milestone 2B unauthorized and deployment direction proposal-only, but it does not grant Production deployment, Production database mutation, live secret provisioning, external commitments, compliance claims, Final Operational Acceptance, or Production Authorization.

PR #142 (`ed7ae682e9d6ea42660db94bf45bd78085f35a7f`) already supplies the Organization Audit Evidence and Restore Control foundations. They remain the implementation base and are extended rather than replaced.

## Decision

The six workstreams form one security architecture with these owning modules and interfaces:

1. Identity owns authenticated User state, opaque Sessions, Role Assignment, User–Employee Link, MFA/step-up assurance, and the trusted authorization context.
2. Workforce owns Employee and effective Employee Branch Assignment facts. Identity consumes only the Workforce Application read interface and fails closed when that evidence is absent, stale, inconsistent, or unavailable.
3. Audit Evidence owns event registration, provenance validation, append semantics, evidence reading, integrity verification, and export/hold control interfaces. Producers retain their business meaning and use Audit Evidence only through its Application interface.
4. PostgreSQL Security owns repeatable role/ownership/default-privilege provisioning and drift verification. Runtime, migration, audit append/read, and restore-control principals remain distinct.
5. Restore Control owns attempt identity, source and target attestation, generation fencing, validation evidence, promotion, withdrawal evidence, and its exposure-gate interface. Deployment supplies the exposure adapter; health alone never authorizes promotion.
6. Deployment owns immutable build inputs, container/runtime identity, network exposure, credential injection, release/migration topology, health contracts, and executable topology verification.

Cross-context business authorization requires a server-issued trusted context, a code-owned capability, effective Role Assignment, persisted resource scope, and—except for the approved Organization-scoped Owner rule—an effective User–Employee Link plus effective Employee Branch Assignment. Required MFA or action-bound step-up evidence is evaluated for the exact Session and action. Caller-supplied actor, role, Organization, Brand, Branch, device, or resource identifiers never create authority.

Organization-scoped administration uses a separate code-owned capability catalog and authorization request rather than a dummy Branch. Identity may issue this authority only from an effective Organization-scoped Owner Role Assignment and exact Session/action MFA evidence. A composition adapter translates the sealed Identity result into an operation-specific Workforce Application authorization; Workforce does not import Identity Infrastructure or infer authority from its own assignment records.

Employee Branch Assignment history uses half-open effective intervals. A temporary assignment is bounded to 90 consecutive 24-hour periods. Creation, termination, and supersession require distinct Owner-approval references; termination and supersession are one-way transitions; supersession records a single-successor generation chain atomically. These facts prove work eligibility only. They do not activate any POS capability.

Organization-only events never fabricate a Branch. Whole-database restore evidence remains Platform-scoped unless a separately verified single-Organization recovery plan supplies exact attribution. No global ordering is claimed across evidence stores.

The first approved Organization producer is `workforce.employee_administration` /
`workforce.employee.created` v1. Composition derives its human actor, Session,
Organization, Owner approval correlation, MFA assurance, and Role Assignment
provenance exclusively from the sealed Identity-to-Workforce authorization chain.
It executes Employee creation and append through the Audit-owned outer PostgreSQL
transaction; an append rejection rolls back the Employee mutation. Its immutable
registration is migration-managed and restored by `structure.sql`. This decision
does not approve assignment producers or turn an unexposed command into a route.

Organization Audit read, deterministic JSONL export, and integrity-manifest
operations each require a distinct code-owned Organization capability and sealed
Identity authorization for the exact Organization. Reads use `(recorded_at,
event_id)` keyset order. Pages are bounded to 200 events and export/integrity
ranges to 1,000 events. The SHA-256 manifest is a reproducible local integrity
comparison, not a signature, independent custody record, or global-order proof.

## Considered options

- Keep the six workstreams as independent collections of controls: rejected because trust gaps occur at their interfaces, especially authentication-to-authorization, producer-to-audit, runtime-to-database-role, and restore-to-exposure transitions.
- Replace PR #142 with a new audit or restore implementation: rejected because its existing deep modules, replay semantics, fencing, transaction participation, and executable evidence are sound foundations.
- Put authorization or Workforce records in a shared persistence module: rejected because it would violate the accepted bounded-context ownership and allow cross-context Infrastructure access.
- Reuse the Branch-scoped POS authorization request for Organization administration: rejected because it would require a fabricated Branch and would blur Organization Owner authority with Branch work eligibility.
- Treat successful local container tests as Production assurance: rejected because provider networking, live secret custody, monitoring ownership, restore custody, and qualified legal/privacy obligations require external evidence.

## Consequences

Work may be delivered as dependency-aware Pull Requests targeting `development`. Identity precedes Workforce/POS activation; Audit producer activation follows trusted Identity/Workforce commands; PostgreSQL, Restore, and Deployment hardening may proceed independently until their explicit interfaces are integrated. No workstream may silently change another workstream's public interface.

Qualified Vietnamese legal/privacy/accounting input remains required before numeric retention, legal-hold release, export/anonymization policy, or compliance acceptance can be finalized. Provider-specific Production networking, live secret custody, real operational ownership, and Production recovery evidence remain external blockers. These limits do not block local implementation and negative testing of fail-closed control interfaces.

Employee creation now has an audit-bound composition entry point, but it remains
deliberately unexposed. Assignment create, terminate, and supersede commands have
no registered producer and remain unavailable for activation. The presence of
commands, authorization contracts, persisted assignments, or a composition object
is not a runtime capability grant.
