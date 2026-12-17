# AFTER FOUR — Repository Architecture Audit

**Document status:** CANONICAL

**Audit date:** 2026-12-16

**Baseline:** `0bf10fab36d3665858555cb86ed700ea596c20ef`

**Scope:** Whole repository: backend, PostgreSQL, web, mobile, tests, scripts, deployment configuration,
and documentation.

## Outcome

The active repository now implements `Platform Root → Brand → Branch → POS & Operations`. Organization
is absent from the active schema, runtime namespaces, APIs, authorization, frontend, mobile contracts,
fixtures, and operational scripts. Owner identity is separate from POS workforce identity. Permission
Profile membership is the runtime POS authority for Manager and Staff. Active Brand ownership is the
separate runtime authority for an Owner across every active Branch of that Brand. Both paths require a
server-selected active Branch, exact capability, resource ancestry, and request-time revalidation;
Platform Root grants neither path.

## Audit method

The audit combined:

- Git/worktree and feature-baseline inspection;
- full source and schema searches for removed terminology and mechanisms;
- context/package, route, controller, adapter, model, migration, SQL-function, UI, mobile, script, test,
  and documentation inspection;
- executable architecture, isolation, request, database, frontend, mobile, and browser tests; and
- final diff, import, localization, lint, build, schema, and link checks.

Exact commands and observed results belong in the review handoff, not this durable architecture record.

## Findings and disposition

| Finding | Former risk | Disposition |
|---|---|---|
| Organization parent/runtime tenant | Duplicate ancestry and client-visible authority | Removed; direct Brand/Branch ancestry is enforced |
| Multiple current Owner relationship models | Conflicting ownership truth and approval paths | `owner_brand_assignments` is the sole current relation; legacy assignment/governance evidence is preserved immutably |
| Synthetic Owner role or workforce substitution in POS | Privilege inheritance across identity planes | Removed; Owner POS authority derives only from current active Brand ownership, while Manager/Staff require workforce membership and exact Permission Profile capability |
| Role Assignment/title-derived authority | Multiple authorization engines | Removed; exact Permission Profile grant is authoritative |
| Business WebAuthn and action MFA | Unapproved ordinary-account MFA and duplicate assurance state | Removed; Root-only WebAuthn remains isolated |
| Transitional operational-tenant bridges | Hidden compatibility architecture | Removed from schema, code, routes, and scripts |
| Cancellation `awaiting_owner` state | Encoded identity title rather than capability | Renamed to `awaiting_approval` with data/constraint migration |
| Cursor payload validation order | All second commercial-menu pages rejected | Corrected and regression-tested |
| Implicit workforce Brand defaults | Could mask missing tenancy input | Removed; Brand is explicit and required |
| Stale documentation authority | Contradictory hierarchy/security guidance | Canonical set rewritten; historical material classified below |

## Current boundaries

- Backend contexts are top-level Ruby namespaces under `backend/app/contexts/` and follow ADR-0011.
- PostgreSQL `structure.sql` and active migrations are executable schema authority.
- The web and mobile applications consume Brand/Branch resources and never manufacture authorization.
- Owner Dashboard, Growth, Branch onboarding, and permission administration remain distinct workflows;
  current ownership may also authorize Owner POS operations without manufacturing workforce identity.

## Documentation classification

The current architecture authorities are the Owner Decision Baseline, Business Domain Model, DDD
Foundation, ADR-0026, API Contract, Data Dictionary, Data Integrity Rules, and ERD. Plans, ballots,
completion reports, research, security-review evidence, and older ADR bodies are historical evidence.
When their wording mentions Organization, Role Assignment, ordinary-account MFA/WebAuthn, Owner POS,
or superseded admission governance, that wording describes the prior system and grants no present
admission authority. ADR-0021 remains current for its non-admission lifecycle actions as amended by
ADR-0027.

## Exceptions

- The exact Product Price publication policy remains intentionally fail-closed pending an Owner
  decision. This is business-policy incompleteness, not an architectural compatibility path.
- Root-only WebAuthn tables/routes remain for the isolated Root security/migration boundary.
- Git history and explicitly superseded ADR text retain old terminology as provenance.
- Production migration, operational acceptance, and deployment are outside this source refactor.

