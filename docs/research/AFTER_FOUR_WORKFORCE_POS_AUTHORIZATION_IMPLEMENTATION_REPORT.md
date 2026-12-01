# AFTER FOUR Workforce and POS Authorization implementation report

**Document status:** ACTIVE

**Implementation state:** `EMPLOYEE_CREATE_AUDIT_BOUND — ASSIGNMENT ACTIVATION DEPENDENCY OPEN`

**Evidence date:** 2026-12-01

## Outcome

Workstream E now has a bounded, testable Workforce administration foundation without activating a business route. Identity issues Organization-scoped authority only for an effective Owner Role Assignment with MFA evidence bound to the exact Session and action. A composition adapter translates that sealed result into an operation-specific Workforce Application contract. Raw actor, role, Organization, Brand, Branch, assignment, or approval identifiers cannot create that contract.

Workforce remains the sole owner of Employee and Employee Branch Assignment. Identity retains ownership of User, Session, Role Assignment, MFA assurance, and authorization resolution. Organization retains Organization, Brand, and Branch. No context reaches into another context's Infrastructure records from its Domain or Application layer.

## Implemented controls

- Separate code-owned Organization capability catalog for Employee creation and assignment create, terminate, and supersede operations.
- Organization authorization path that uses no Branch placeholder and requires an Organization-scoped Owner plus action-bound Session MFA.
- Sealed cross-context Workforce administration authorization containing the trusted Organization, actor, Session, approval correlation, MFA assurance, operation, and evaluation time.
- Idempotent Employee identity creation within Organization scope.
- Primary and temporary Employee Branch Assignment creation with half-open intervals and a 90-day temporary maximum.
- One-way, lock-versioned termination with immutable Owner approval and actor evidence.
- Atomic supersession that closes one predecessor and inserts exactly one next-generation successor in the same transaction.
- Database-enforced Organization/Brand/Branch/Employee consistency, non-overlap, successor lineage, unique creation/termination approval use, and UPDATE/DELETE/TRUNCATE history protection.
- Persistence adapters that translate scope, uniqueness, concurrency, and schedule conflicts into explicit Application port failures.
- Negative tests for untrusted authority, wrong capability, Branch-role escalation, missing MFA, duplicate approval use, repeated lifecycle closure, and TRUNCATE.
- Security dependency refresh from `websocket-driver` 0.8.2 / `websocket-extensions` 0.1.5 to 0.9.1 / 0.3.0 after the current advisory database identified critical `GHSA-pf93-24xc-xgxc` in the prior lockfile.

## Dependency and activation boundary

The commands are intentionally not exposed through HTTP. Workstream A now supplies a composition-only Employee creation entry point that wraps the mutation and its approved Organization Audit Evidence append in one Audit-owned PostgreSQL transaction. Assignment creation, termination, and supersession remain unactivated because they do not yet have approved registrations and transaction-bound producers. Merely having an Employee Branch Assignment never grants a POS capability; Identity still requires the code-owned capability, effective Role Assignment, exact resource scope, and, for non-Owner Branch access, an effective User–Employee Link and effective Employee Branch Assignment.

## Database impact

Migration `20261201100000_harden_workforce_administration.rb` adds unique indexes for assignment creation and termination approval references and statement-level TRUNCATE rejection for Employees and Employee Branch Assignments. It provisions no Production role and performs no Production database operation.

## Verification

Focused Identity/Workforce regression and new authorization/lifecycle tests pass in the repository's PostgreSQL 18.7 container. The full backend suite passes with 580 examples and no failures; the authorized disposable B2/Workforce migration and concurrency proof passes with 23 examples and no failures. RuboCop reports no offenses across 473 files; Packwerk validation/check, Zeitwerk eager loading, and Brakeman pass without violations or warnings. `bundle-audit` against ruby-advisory-db commit `c31890ba65ef0ee6d07c6606fba3ffe83a676cf3` reports no vulnerabilities after the WebSocket patch. The final integrated report records the fresh cross-workstream results after all workstream branches are assembled.

## Limits and unresolved evidence

- No administration route, UI, factor-enrollment ceremony, MFA verifier, invitation flow, or general Role Assignment/User–Employee Link writer is activated.
- Employee creation has a transaction-bound producer but remains unexposed; assignment mutations remain blocked on their own approved registrations and producers.
- Numeric MFA assurance lifetime, Production factor technology, recovery custody, live secrets, and operational ownership are not established here.
- The approval reference is a trusted action correlation bound to the sealed authorization and audit event; it is not a claim of external signature, nonrepudiation, or remote attestation.
- Employee personal data, employment lifecycle, rehire policy, payroll, retention, legal hold, and export/anonymization require their own business and qualified legal/privacy decisions.
- No Production deployment, Production database change, live credential provisioning, Final Operational Acceptance, or Production Authorization was performed or claimed.
