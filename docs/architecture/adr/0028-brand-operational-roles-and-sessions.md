---
status: accepted
date: 2026-12-17
---

# ADR-0028: Brand operational roles and session category

**Document status:** CANONICAL

**Decision status:** Accepted

**Implementation status:** Implemented for browser Brand operations and POS; mobile behavior unchanged

## Context

ADR-0025 introduced Brand-scoped workforce accounts, Permission Profiles, and separate Owner and
workforce browser sessions. It also made Manager/Staff classifications descriptive and prohibited
Owner POS access. The Owner's 2026-12-17 authorization replaces those parts of ADR-0025. Platform Root
is still isolated, Owner identity remains separate from workforce identity, and Platform Root retains
exclusive Owner admission authority under ADR-0027.

## Decision

AFTER FOUR has three primary Brand positions:

- Owner: authority is the current `OwnerBrandAssignment`; it covers the Brand and every Branch in that
  Brand and is never an editable role grant.
- Manager: a Brand-scoped default role whose effective capabilities are its direct grants plus the
  pinned Staff role revision.
- Staff: a Brand-scoped default sales/frontline role.

Every Brand transactionally provisions exactly two Vietnamese default role definitions with stable
keys `manager` and `staff`. There is no `owner` role row. PostgreSQL prevents duplicate keys and
cross-Brand parent revisions. Published revision 1 is attributed to the Platform Root that creates the
Brand. Existing custom and migration-owned profiles remain compatible and do not become default roles
by name.

The non-mobile session categories are:

1. Platform Root Session, using the isolated Root credential, cookie, context, and controls.
2. Brand Operational Session, used by Owner, Manager, and Staff across their permitted Brand
   administration and POS operations.

The Brand Operational Session remains opaque and server-side. Owner and workforce identity/session
records may remain separate persistence adapters during compatibility migration, but browser transport
uses one category and one cookie. Issuing a new Brand Operational Session revokes a prior ordinary
session presented by that browser. Legacy Owner/workforce cookie names are accepted only as transition
inputs and are not newly issued. This decision does not authorize JWT.

One session never implies one authorization level. Every request revalidates current session,
identity, Brand authority, Branch/resource ancestry, lifecycle, exact capability, and applicable
report dimensions. Manager inheritance never expands Brand or Branch scope. Membership/profile
changes are observed on the next authorization decision; suspension, termination, identity security
changes, and logout revoke or deny immediately under their existing lifecycle controls.

## Capability model

The 78 exact identifiers remain compatibility-stable security seams. They are grouped into coherent
business capabilities for role design and Vietnamese presentation; materially different operations
such as read, cancellation approval, refund execution, audit export, and Price publication remain
separate checks.

- Staff receives the established frontline POS subset.
- Manager receives every Staff capability by pinned inheritance, the established elevated POS subset,
  and Catalog draft/assortment/menu management. Manager does not receive Owner admission, workforce
  governance, Brand audit export/integrity, exact Price publication, or Platform Root authority.
- Owner receives every registered Brand/POS capability through current ownership. Exact Price
  publication remains independently fail-closed under the unresolved Price policy despite catalogue
  membership.

## Confirmed operational policies

- Manager and Staff may retain multiple same-Brand Branch memberships. The browser exposes only their
  active assigned Branches and every request is evaluated against the server-selected membership.
- Owner must select an active same-Brand Branch in the server-side session before using Brand
  operational or POS paths. Owner may switch among every active Branch in the owned Brand.
- Staff may read every Order in the selected Branch only for the current calendar day in that Branch's
  configured business timezone. Current ownership and workforce authority with effective
  `pos.orders.history.read` may read selected-Branch history without that day bound; a Manager title
  alone never grants history.
  The same scope is applied to list, detail, search/export consumers and internal Order lookups.
- Orders are never hard-deleted. PostgreSQL rejects deletion regardless of caller.
- Cancellation is the only ordinary removal-like operation. It requires a trimmed nonempty reason and
  retains immutable actor, time, Order, Branch and previous-state evidence. Draft, confirmed, held and
  expired Orders are eligible only when unpaid and without Preparation evidence; an empty Draft,
  paid/unknown financial state, queued/in-progress/completed Preparation, or any other Order state
  fails closed. New eligible requests execute directly; the approval capability remains only for safe
  handling of retained historical cases.

## Consequences

- Brand creation and default-role creation share one transaction and audit provenance.
- Default role retries and concurrent provisioning serialize on the Brand row and converge on the two
  unique system keys.
- Existing memberships remain pinned to their historical revisions; the migration never silently
  elevates them or rewrites audit history.
- Owner operational audit actor references retain the `OwnerBrandAssignment` identifier; no synthetic
  workforce account or role is created.
- Catalog and guarded operational database boundaries accept either a current Permission Profile or
  current Brand ownership and revalidate the selected Branch, exact capability and actor provenance.
- Mobile session behavior is unchanged. Mobile still consumes workforce permission-profile authority;
  future support for Owner mobile access requires a separate decision and implementation.
- ADR-0025 remains current for opaque sessions, Brand isolation, immutable revision pinning, report
  dimensions, and compatibility history. Its separate Owner/workforce browser-session rule,
  Owner-POS prohibition, and purely descriptive Manager/Staff model are superseded.

## References

- [Owner Decision Baseline](../after_four_owner_decision_baseline.md)
- [Authorization architecture and migration](../after_four_brand_role_authorization_architecture.md)
- [Permission capability mapping](../after_four_brand_role_permission_mapping.md)
- [ADR-0025](0025-brand-authentication-and-permission-profiles.md)
- [ADR-0027](0027-platform-root-owner-admission-authority.md)
