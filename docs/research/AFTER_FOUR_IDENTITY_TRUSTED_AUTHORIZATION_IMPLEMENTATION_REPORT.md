# AFTER FOUR Identity and Trusted Authorization Implementation Report

**Document status:** ACTIVE

**Assessment date:** 2026-12-01

**Branch:** `security/identity-trusted-authorization`

**Base:** `01ebe83affaad171b1b1949d03687ede39a9b46e`

**Implementation state:** `BOUNDED_FOUNDATION_IMPLEMENTED — PROGRAM WORKSTREAM INCOMPLETE`

## Implemented boundary

This slice implements the durable evidence inputs required by the existing fail-closed `AuthorizeBusinessOperation` module without activating a business route:

- effective Role Assignment persistence and an Identity-owned reader;
- effective User–Employee Link persistence and an Identity-owned reader;
- exact Session/action/scope/time-bound MFA assurance evidence and reader;
- mandatory MFA assurance for both Owner and Branch Manager POS authorization;
- database constraints for Organization/Brand/Branch ancestry, User/Employee Organization consistency, scope/role compatibility, non-overlap, non-self-approval, effective intervals, and immutable lifecycle history;
- UPDATE/DELETE/TRUNCATE protection for authorization history, with one-way termination/invalidation transitions;
- database-enforced revocation of all active Sessions and MFA assurances after password change, suspension, or deactivation;
- self-service Application support for revoke-all Sessions; and
- real default composition of Role Assignment, User–Employee Link, Workforce eligibility, Organization ancestry, and MFA-assurance readers.

The suspension/reactivation defect is closed: a Session present before suspension is durably revoked in the same transaction as the status change and cannot become valid after reactivation.

## Layer and ownership map

- Identity Domain retains the pure Role Assignment/User–Employee Link effective-time rules and code-owned role/capability policy.
- Identity Application retains trusted-context authorization orchestration and Session revocation use cases.
- Identity Infrastructure owns Active Record records, projections/readers, PostgreSQL constraints/triggers, and opaque Session storage.
- Workforce remains authoritative for Employee and Employee Branch Assignment. Identity consumes only the Workforce Application read contract.
- Organization remains authoritative for Organization/Brand/Branch ancestry.

No cross-context Active Record association was added.

## Security behavior

Authorization still fails closed for missing, multiple, expired, mismatched, malformed, or unavailable evidence. Owner authority remains Organization-scoped; non-Owner authority still requires an exact resource Branch, effective User–Employee Link, and effective Workforce assignment. MFA evidence is bound to the exact Session, code-owned action string, Organization or exact Branch scope, and finite validity interval. Stored evidence contains no factor secret.

Role Assignment and User–Employee Link rows cannot be deleted or truncated through ordinary DML. Their identity, scope, approval, and effective-time facts cannot be rewritten; only a complete one-way termination transition is accepted. MFA assurance facts are append-only and may only be invalidated with an attributable reference.

## Verification

- Focused Identity Domain/Application/Infrastructure/schema suite: 81 examples, 0 failures.
- Full backend RSpec: 568 examples, 0 failures; 95.42% line and 73.46% branch coverage.
- RuboCop: 454 files, no offenses.
- Packwerk validation and dependency check: passed, no offenses or stale violations.
- Zeitwerk eager load: passed.
- Brakeman 8.1.1 strict scan: 0 warnings and 0 errors.

All database verification used the repository PostgreSQL 18.7 Docker environment. The checked-in `structure.sql` was regenerated with the matching PostgreSQL client.

## Explicit limitations and blockers

This slice does not implement or claim:

- an MFA factor enrollment, challenge verification, recovery, or Production factor provider;
- a numeric assurance lifetime policy; tests use explicit test-only intervals;
- invitation issuance/acceptance or Owner dual-control recovery;
- distributed authentication rate limiting or deployed proxy-path evidence;
- authorization-administration writers or an initial Owner bootstrap procedure;
- audit-backed Role Assignment/User–Employee Link/account-lifecycle mutation activation;
- PIN/POS-device enrollment or quick-authentication controls;
- a business controller, route, policy, or owning-context authorization consumer;
- independent security/legal/privacy review, Control Acceptance, Final Operational Acceptance, or Production Authorization.

Those omissions keep business capabilities inactive. External factor/provider selection, qualified legal/privacy review, live secret custody, and deployed proxy/network evidence cannot be proven from this local repository slice.
