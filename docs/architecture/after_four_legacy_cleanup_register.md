# AFTER FOUR — Legacy Cleanup Register

**Document status:** CANONICAL

**Last reconciled:** 2026-12-16

This register identifies architectural removals. Git history is the recovery source; no runtime
compatibility layer is retained.

| Legacy family | Removed artifacts | Replacement |
|---|---|---|
| Organization hierarchy | `organizations`, Organization context/contracts/adapters, ancestry APIs, `organization_id` columns/FKs/indexes/checks | Direct Brand and Branch contracts with `brand_id`/`branch_id` |
| Operational tenant bridge | hidden bridge records, migration-only Organization routing, mapping fallbacks | Direct Brand-rooted persistence |
| Owner membership model | Mutable Brand Owner Membership as current authority | `owner_brand_assignments` as the sole current relation; legacy membership rows retained immutably as `owner_assignment_history` |
| Owner admission voting | New `add` proposals and existing-Owner admission votes | Root-only `platform-root-owner-admission-v1` invitations; historical proposals/decisions/policies remain evidence |
| Business WebAuthn/MFA | business/Owner WebAuthn ceremonies and credentials, Session MFA assurances, action assurance adapters/routes/UI/test helpers | Password credentials for ordinary accounts; isolated Root security only |
| Role authorization | roles, Role Assignments, role-code policies/readers/mappers, title capability policy | Permission Profiles and exact grants pinned by workforce Branch membership |
| Owner POS substitution | Synthetic workforce membership/role, Owner-specific POS assurance, Owner-labelled operational approval states/copy | Active Brand ownership plus server-selected active same-Brand Branch and the exact operation capability; Manager/Staff continue through workforce membership and Permission Profile grants |
| Organization audit | Organization event contracts/records/readers/export | Brand audit evidence and Brand-scoped event contracts |
| Payment duplicate audit evidence | settlement completion references to both `audit_events` and Brand audit evidence | One canonical `brand_audit_event_id` settlement reference |
| Stale tests/scripts | bridge/governance/MFA schema, migration, concurrency, browser, and seed helpers | Brand/permission-profile request, architecture, database, and browser coverage |
| Stale UI/API vocabulary | Organization fields/routes/types and Owner-labelled POS controls | Brand/Branch fields and capability-neutral operations |

## Renamed concepts

| Former name | Current name |
|---|---|
| Organization platform directory | Brand platform directory |
| Organization scope/authorization | Brand scope/authorization |
| Organization audit event | Brand audit event |
| Branch Organization resolver | Branch Brand resolver |
| `awaiting_owner` cancellation | `awaiting_approval` cancellation |
| Owner approval button in POS | Capability-neutral approval action |

## Historical retention rule

Accepted ADRs preserve their historical decisions and record later amendments. ADR-0020 is
superseded. ADR-0021 remains current only for non-admission Owner lifecycle actions and is amended by
ADR-0027. ADR-0025 records the expand/migrate phase and ADR-0026 records the completed hierarchy
contract. Other historical plans and evidence may contain old terminology, but only the canonical
index can assign current authority.

## Retained Branch operational evidence

The `audit_events` store remains current only for Branch operational events that do not yet have an
approved Brand audit registration, including Order hold and payment-window expiry. It is not a
compatibility mirror: Payment settlement completion no longer dual-writes or retains a legacy audit
foreign key. Any future contraction of the retained Branch events requires an approved canonical
registration and an explicit migration of their integrity contracts.

