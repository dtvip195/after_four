# AFTER FOUR Brand, Authentication, and Permissions Implementation Plan

**Document status:** SUPERSEDED
**Implementation status:** COMPLETED AND CONTRACTED BY ADR-0026
**Authorization:** Direct Owner authorization supplied 2026-12-14
**Branch:** `feature/platform-root-brand-auth-permissions`
**Worktree:** `/private/tmp/after_four-platform-root-brand-auth-permissions`
**Starting SHA:** `28cb7f57b480fbed7df99dc15b94a497059151a2`

> Historical implementation plan. The 2026-12-16 repository modernization completed the Brand-rooted
> contract and removed its transitional Organization/authentication compatibility mechanisms.

## Baseline findings

- The starting `development` checkout was clean.
- Root is a database-enforced singleton but currently authenticates with WebAuthn and two custodian recovery codes.
- Owners currently authenticate with WebAuthn, may hold memberships in multiple Brands, and are provisioned through Brand-bound invitations.
- Workforce Users authenticate with `Organization ID + username + password`; Branch authorization combines Role Assignment, Employee Branch Assignment, fixed title-based capabilities, and mandatory MFA for Owners/Branch Managers.
- The canonical directory and persistence model is `Brand → Organization → Branch`, with compatibility cycles between `brands.organization_id` and `organizations.brand_id`.
- Branch already has a direct `brand_id`, giving a deterministic mapping for the approved `Brand → Branch` hierarchy.
- Organization scope appears in Identity, Workforce, Customer, audit, reporting, mobile command recovery, and operational records. Historical/legal evidence cannot be dropped safely in one step.

## Target seams

Tests exercise behavior at these approved public seams:

1. Root bootstrap/login/PIN reset/TOTP recovery Application interface and HTTP endpoints.
2. Root singleton, recovery-purpose, replay, session, and Brand/Branch integrity database constraints.
3. Platform administration Owner creation, Brand creation, and existing-Owner assignment HTTP/Application interfaces.
4. Owner and workforce password-login HTTP interfaces with Brand namespace.
5. Permission Profile revision/publication and Branch membership assignment Application/HTTP interfaces.
6. Business authorization through the existing `AuthorizeBusinessOperation` interface, now supplied by explicit membership grants rather than title templates.
7. Web and mobile user journeys against their API modules and supported browser/device tests.

## Staged implementation

### 1. Root authentication transition

- Add PIN/TOTP/recovery persistence using expand-only migration changes.
- Add the PIN+TOTP adapter behind the existing Platform Root Application interface.
- Implement bootstrap, normal login, PIN reset, TOTP recovery, compromise rotation, sessions, audit, notification, and a local-only Windows recovery task.
- Keep legacy WebAuthn tables read-only during the source transition, then remove routes/composition references after the new tests pass.

### 2. Brand directory and Owner accounts

- Amend the canonical baseline and add a superseding ADR.
- Replace Organization directory responsibilities with Brand Directory responsibilities.
- Make Brand creation independent and Branch creation Owner-only with direct `brand_id`.
- Add Owner account ID/password and independent Root provisioning.
- Replace many-to-many active membership with at-most-one active Brand membership and direct existing-Owner assignment.
- Preserve ended membership/governance evidence as history; remove obsolete active governance workflows from the runtime interface.

### 3. Workforce accounts and permissions

- Evolve Identity User into a Brand-scoped workforce account with a Manager/Staff classification that grants no capability.
- Introduce immutable Permission Profile revisions, explicit grants, and Branch Access Memberships.
- Owner provisioning creates accounts independently from Branch assignment.
- Branch assignment selects a published profile revision from the same Brand.
- Publishing a new profile revision does not silently mutate existing assignments; applying it is a separate audited command.
- Replace fixed title authorization in `AuthorizeBusinessOperation` with explicit effective membership grants and fail-closed Brand/Branch checks.
- Report authorization resolves the intersection of action, category, period, and Branch scope.

### 4. Client integration

- Replace WebAuthn Root/Owner screens with PIN/TOTP and password journeys.
- Add separate Owner and Brand creation/assignment flows.
- Remove Organization navigation and inputs; add direct Branch management and dedicated `Settings → Permissions`.
- Change mobile sign-in and command recovery from Organization to Brand scope; continue deriving Branches/capabilities from the server.

### 5. Contract and historical cleanup

- Maintain the [Organization Transitional Bridge Inventory](after_four_organization_transitional_bridge_inventory.md) as the reviewed source for retained columns, code, migration-only routes, and contraction proof.
- Backfill every new Brand key from existing Branch/Organization ancestry with validation queries and hard failures for ambiguity/orphans.
- Retain immutable historical Organization identifiers only where an audit/legal record requires their original evidence.
- Remove Organization runtime routes, context code, package dependencies, and active-client contracts after callers migrate.
- Do not drop historical columns/tables until completeness constraints and rollback/recovery evidence pass.

The target Root and Owner Organization directory/mutation routes are removed from their ordinary namespaces. Compatibility directory operations are available only below explicit `migration/organization` routes. Other Organization-keyed operational contracts remain transitional and are listed in the inventory rather than being represented as target authority.

## Decision register

| Decision | Classification | Rationale / consequence |
|---|---|---|
| `Platform Root → Brand → Branch` is the active hierarchy; Organization is not runtime authority. | Owner-approved | Supersedes 2026-12-06 hierarchy. Historical Organization evidence may remain only as explicitly classified retention. |
| Root daily authentication is Account + PIN + TOTP; WebAuthn is not required. | Owner-approved | New flow must be active and tested before legacy routes are removed. |
| Root PIN uses existing bcrypt plus a separately managed pepper. | Engineering decision | Avoids an unproven native Argon2 Windows dependency; compensating controls are documented in the security research. |
| TOTP uses `rotp`; QR output uses `rqrcode`; Rails encrypts the seed. | Engineering decision | Mature focused libraries/framework capability; no custom cryptography. |
| Recovery credentials use independent HMAC verifier keys and remain reusable. | Owner-approved behavior / engineering mechanism | Persistent reuse intentionally diverges from normal one-time recovery-code guidance; purpose separation, throttling, audit, notification, and compromise rotation compensate. |
| Owner identity may have at most one live Brand membership; history is retained. | Owner-approved | A partial unique database constraint prevents simultaneous live memberships. |
| Owner/Brand creation are independent and assignment uses an existing Owner. | Owner-approved | Replaces initial Brand-bound invitation as the normal Root flow. |
| Manager/Staff remain a workforce-account classification, not an authority source. | Engineering decision within approved behavior | Avoids high-risk identity-table consolidation while removing duplicated provisioning and title-derived privileges. |
| Permission Profile assignments reference immutable published revisions. | Engineering decision | Editing creates a draft; publication and assignment/application are explicit, preventing silent privilege expansion. |
| Branch Access Membership is the Identity-owned authorization relationship; Workforce employment assignment remains separate history. | Engineering decision | Keeps authentication/authorization in Identity and employment facts in Workforce while matching branch-specific profiles. |
| Existing Rails rate limiting and security store are retained. | Engineering decision | Avoids duplicate middleware/state. |
| Physical recovery reuses the PIN Reset Key through a local-only task and normal Application interface. | Owner-approved direction / engineering decision | Windows Administrator status alone is insufficient; production ACL/service proof remains operational. |
| Production activation, credential enrollment, migrations, deployment, and secret rotation remain prohibited. | Owner-approved boundary | Source implementation and local tests do not equal production readiness. |

## Verification gates

- Focused red/green specs for each vertical slice.
- Migration up/down and schema-equivalence checks against disposable local test databases.
- Full RSpec, architecture, Packwerk, RuboCop, Brakeman, and bundler-audit.
- Frontend typecheck/lint/build and affected Playwright flows.
- Mobile typecheck/lint/Jest/Expo exports after mobile contract changes.
- Documentation link/status validation and final secret/diff review.
