---
status: accepted
date: 2026-12-16
---

# ADR-0026: Brand-rooted repository architecture

**Document status:** CANONICAL

**Decision status:** Accepted

**Implementation status:** Implemented in source; not Production acceptance

**Partial supersession notice (2026-12-17):** [ADR-0028](0028-brand-operational-roles-and-sessions.md)
supersedes this ADR's statements that Permission Profile membership is the sole POS authority, that
Owner credentials never authorize POS operations, and that authorization must not branch on Owner
identity. The Brand-rooted hierarchy, separate identity planes, Root-only Owner admission, and exact
request revalidation remain current. Active Brand ownership and workforce Permission Profile authority
are now the two Brand/POS authority sources.

## Context

Earlier repository generations treated Organization as a business parent, runtime tenant, audit scope,
and authorization scope. They also contained competing Owner-membership/governance systems,
title-derived roles, business WebAuthn/MFA evidence, and Owner credentials accepted by POS workflows.
The Owner has replaced that architecture with one direct hierarchy and authorized destructive cleanup of
local development/test compatibility structures.

## Decision

The only active business hierarchy is:

```text
Platform Root → Brand → Branch → POS & Operations
```

- `BrandManagement` owns Brand and direct Branch lifecycle/directory facts.
- `Identity` owns separate Root, Owner, and workforce credentials and opaque sessions.
- `owner_brand_assignments` is the sole Owner-to-Brand relationship. It allows multiple equal Owners per
  Brand and at most one Brand per Owner.
- Platform Root alone creates Owner identities and authorizes Brand assignment under ADR-0027.
  Existing Owners do not vote on admission. Identity retains immutable invitation, assignment-history,
  governance-policy, proposal, and decision evidence.
- `AccessControl` owns published Permission Profile revisions and workforce Branch memberships.
  An exact capability on the membership's pinned revision is the workforce runtime POS authority.
  Current same-Brand ownership is the separate Owner authority under ADR-0028.
- Workforce accounts belong to one Brand and may hold memberships in multiple Branches of that Brand.
- Owner credentials never imply a workforce membership. A current Owner session, active same-Brand
  ownership, selected active same-Brand Branch, and exact request checks authorize Owner POS operations.
- Request Brand and Branch identifiers locate resources only. Server-side session, assignment,
  membership, profile, and ancestry checks establish authority.

Organization tables, columns, APIs, packages, policies, events, permission keys, and compatibility
bridges are removed from active source and schema. Historical Git/ADR text may retain the word
Organization only as classified provenance; it is not a supported model or interface.

## Authentication boundary

- Platform Root is a singleton with isolated PIN, TOTP, recovery, step-up, and Root-only WebAuthn
  migration/security controls. The reusable TOTP Recovery Key can recover only TOTP. PIN reset is a
  separate ceremony.
- Owner authenticates with Owner ID, Brand assignment, and password. Owner step-up is password
  reauthentication for protected Brand-administration commands.
- Manager and Staff authenticate with Brand, account ID, and password. Neither classification grants a
  capability. Ordinary accounts have no mandatory MFA.

## Database consequences

Direct `brand_id` and `branch_id` constraints replace operational-tenant derivation. Composite foreign
keys and PostgreSQL checks reject cross-Brand relationships. Append-only audit and transaction evidence
is Brand-scoped. Contract migrations delete obsolete local Organization/MFA compatibility structures,
but preserve Owner assignment and governance history with its original actors, timestamps, policy
versions, invitations, proposals, and decisions.

## Supersession

This ADR supersedes the hierarchy, former Owner membership representation, and business authentication
decisions in ADR-0020 and ADR-0025. ADR-0021 remains current for non-admission lifecycle governance as
amended by ADR-0027. It completes and contracts the transitional bridge described by ADR-0025.
Unaffected security isolation and Layered DDD decisions remain in force.

## Consequences

- Consumers must use Brand/Application contracts; an Organization adapter is an architecture failure.
- Authorization code must not branch on Manager/Staff titles. Owner authority must be proven through
  current ownership, never through a title, synthetic role, or workforce membership.
- A new capability requires a Permission Profile catalogue entry, exact operation mapping, and tests.
- Production migration and deployment remain separately gated. This source refactor did not connect to
  or mutate a Production database.

## References

- [Owner Decision Baseline](../after_four_owner_decision_baseline.md)
- [ADR-0027](0027-platform-root-owner-admission-authority.md)
- [Business Domain Model](../after_four_business_domain_model.md)
- [Repository Architecture Audit](../after_four_repository_architecture_audit.md)
- [Legacy Cleanup Register](../after_four_legacy_cleanup_register.md)

