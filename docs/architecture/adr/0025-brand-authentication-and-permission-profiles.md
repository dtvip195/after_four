---
status: accepted
date: 2026-12-15
---

# ADR-0025: Brand authentication and Permission Profiles

**Document status:** CANONICAL
**Decision status:** Accepted
**Owner classification:** `OWNER_CONFIRMED`
**Implementation status:** Source implementation; not Production acceptance

> **2026-12-16 contraction:** [ADR-0026](0026-brand-rooted-repository-architecture.md) completed the
> expand–migrate–contract work. Organization bridges, columns, routes, packages, and authority are now
> absent from active source and schema. The transitional sections below are retained as migration
> history and do not describe the current runtime.

> **2026-12-17 authorization amendment:** [ADR-0028](0028-brand-operational-roles-and-sessions.md)
> supersedes this ADR's separate Owner/workforce browser-session categories, Owner POS prohibition,
> and purely descriptive Manager/Staff model. Opaque sessions, immutable revision pinning, report
> dimensions, Brand isolation, and retained migration history remain current.

## Context

The Owner's 2026-12-15 authorization replaces the application hierarchy and authentication policy approved on 2026-12-06. The former runtime model used `Brand → Organization → Branch`, WebAuthn for Root/Owner and elevated business roles, title-derived capabilities, and Organization-scoped workforce credentials. It could not express the approved direct Brand hierarchy or Branch-specific Permission Profiles.

Existing operational tables, append-only audit evidence, and PostgreSQL security functions carry Organization identifiers. Destructively rewriting those records without complete mapping and rollback evidence would violate the Owner's data-safety boundary.

## Decision

### Business hierarchy

The target hierarchy is:

```text
Platform Root
  └── Brand
       ├── Owner Brand Assignment (zero or one Brand per Owner)
       └── Branch
            └── Workforce Branch Membership → published Permission Profile revision
```

Organization is not an Owner-facing entity, login namespace, or authorization grant. New Brand and
Owner creation are independent. Platform Root alone creates Owner identities and authorizes assignment
of an eligible Owner to a Brand; existing Owners do not vote on admission. Root does not create
Branches or workforce accounts. Active Owners within one Brand have equal standing.

`BrandManagement` owns direct Branch lifecycle and `AccessControl` owns Permission Profiles, immutable revisions, explicit grants, report dimensions, and workforce Branch memberships. Identity owns credentials, opaque sessions, and trusted Brand/Branch session context.

### Authentication

- Platform Root: Account + 8–32 digit PIN + six-digit/30-second TOTP on every normal login.
- Root bootstrap generates exactly one persistent PIN Reset Key and one independently generated persistent TOTP Recovery Key.
- Owner: Brand ID + Owner ID + password, requiring one active Owner Brand Assignment.
- Manager/Staff: Brand ID + account ID + password. No MFA is required. Classification is an audit/business label only.
- WebAuthn endpoints, tasks, and UI retained for transition are explicitly namespaced `migration/webauthn`; target sessions cannot use them as a bypass.

Sessions remain opaque server-side credentials. Root PIN/TOTP recovery and ordinary password authentication revoke or validate server sessions through their owning Identity application interfaces.

### Authorization

Permission Profile editing creates an immutable draft revision. Publication supersedes the earlier published revision but does not silently repoint existing memberships. Assignment explicitly pins one published revision to one account/Branch pair.

Every request is default-deny and verifies the active session, account, same-Brand Branch membership, active Branch/profile, pinned published or superseded revision, and exact capability. Manager/Staff titles grant nothing. Report access additionally intersects:

- capability/action;
- report category (`sales`, `cashier_shift`, `preparation`, `staff`, `inventory_cost`, or `all`);
- period (`daily`, `monthly`, or `custom`); and
- Branch scope (`current_branch`, `assigned_branches`, or `all_brand_branches`).

Category `all` does not expand period or Branch scope.

### Expand–migrate–contract boundary

Branches have authoritative direct `brand_id`. The old nullable `organization_id` is temporarily retained as an operational-tenant key because existing immutable transaction/audit records and PostgreSQL functions still require it. Target clients never supply or display this key.

For a Brand with no retained operational tenant, Infrastructure creates one hidden `brand_runtime_bridge` record and uses it for target Branches and workforce accounts. A Brand with exactly one retained operational tenant reuses it. Ambiguous multi-Organization Brands fail closed; no mapping is guessed. Cross-tenant account/Branch assignment is rejected.

This bridge is an engineering migration mechanism, not a reinstated Organization business layer. Removing it requires a separately verified contract migration of operational tables, SQL functions, audit evidence, exports, jobs, and historical data. Until that work is complete, the Organization package and columns are `TRANSITIONAL_RETENTION`, not target authority.

The current retained artifacts, allowed migration-only routes, and proof required for each contraction stage are recorded in the [Organization Transitional Bridge Inventory](../../development/after_four_organization_transitional_bridge_inventory.md). Ordinary Root and Owner Organization directory/mutation routes are absent; the remaining directory bridge is explicitly namespaced `migration/organization`.

## Data integrity

- PostgreSQL enforces the singleton Root identity.
- Owner assignment has a unique Owner key, so one Owner cannot be assigned to a second Brand.
- Workforce account IDs are unique within Brand.
- Composite foreign keys prevent cross-Brand account, Branch, and Permission Profile revision membership.
- Membership is unique per account/Branch while active or suspended.
- Permission grants and report dimensions are unique within a revision.
- Session Branch selection is performed by a `SECURITY DEFINER` function that revalidates account, Branch, Brand, membership, and profile lifecycle.
- Migration preflight raises before the first schema mutation on ambiguous active historical Owner memberships; later bridge migrations repeat the guard and reject cross-Brand retained operational keys.

## Security and operations

Root TOTP seeds use Rails Active Record Encryption. Root PIN uses bcrypt with a purpose-bound pepper and online lockout. Recovery keys use separate HMAC verifier keys and are never stored in plaintext. TOTP consumption and recovery ceremonies are row-locked, replay-aware, audited, and session-revoking.

Bootstrap and authentication-migration enrollment expose an explicit restart operation for an incomplete ceremony whose one-time response was lost. Restart requires the still-valid bootstrap token or an authenticated Root context, revokes staged recovery material, clears only unactivated PIN/TOTP state, and forces newly generated material. Successful security mutations and their required audit records share one database transaction.

The Windows physical recovery task is attached-console only and reuses the PIN Reset Key through the same application flow; Administrator status is not Root proof and no unauthenticated network endpoint exists. Production ACLs, secrets, clock synchronization, notification delivery, and a witnessed recovery drill remain operational acceptance requirements.

## Supersession and retained history

This ADR supersedes ADR-0020 for the active hierarchy and supersedes ADR-0021 only for the former
membership representation and authentication model. ADR-0021 remains current for non-admission Owner
lifecycle governance as amended by ADR-0027. Historical governance evidence remains retained.
ADR-0011 remains authoritative for Layered DDD.

## Consequences

The target Root, Owner, workforce, Branch-selection, Permission Settings, and operational authorization paths are implemented without Production activation. The retained operational-tenant bridge limits lossless migration risk but means physical Organization columns/functions have not yet been contracted. Migration-only compatibility code remains DDD debt and must not be extended as target authority. Production deployment and data migration require separate authorization and acceptance evidence.
