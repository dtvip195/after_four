---
status: superseded
date: 2026-12-06
---

# ADR-0020: Platform Administration identity, ownership, and coordination

**Document status:** SUPERSEDED

**Decision status:** Superseded by [ADR-0026](0026-brand-rooted-repository-architecture.md)

> Historical record only. The Organization hierarchy, many-to-many current Owner membership model,
> and Owner/business WebAuthn policy described below were removed on 2026-12-16. Governance evidence
> and non-admission lifecycle rules were retained using the assignment model. Current authority is
> ADR-0026, ADR-0027, the amended non-admission rules in ADR-0021, and the Owner Decision Baseline.

AFTER FOUR will implement Platform Administration as a deep Platform module whose small operation-based interface coordinates explicit Organization, Identity, Workforce, and Audit contracts. Platform Root is a dedicated singleton Identity principal with its own WebAuthn credentials, opaque sessions, CSRF binding, step-up assurances, recovery state, and trusted Platform context; it is never an Organization `User`, Brand Owner, role flag, or input to business-data authorization. Brand Owners use separate platform-level Owner Identities linked to Brands through historical many-to-many Brand Owner Memberships, while Manager and Staff identities remain Organization-scoped Users linked to Workforce facts. This separation preserves existing Organization tenancy and permits one Owner Identity to participate independently in multiple Brands.

The canonical hierarchy becomes `Brand → Organization → Branch`. New Organization and Branch parent references are authoritative for Platform Administration. The previous `brands.organization_id` relationship remains temporarily as an explicitly named compatibility anchor for existing POS, Catalog, Identity, and Workforce functions; creating a Brand therefore atomically creates its first Organization and assigns that Organization as the compatibility anchor. Platform Administration must not infer access from this anchor, and new cross-Organization operational access remains fail-closed until the affected operational context is migrated to the canonical hierarchy.

Root and Owner authentication use `webauthn ~> 3.5.2` behind an Infrastructure adapter, with exact-origin/RP verification, user verification, single-use ceremonies, multiple credentials, and action/session-bound step-up. Sessions remain server-side and opaque; Rails' native rate limiter and the existing Redis capability provide abuse protection. JWT, a generic administrator bypass, TOTP as a Root fallback, and Organization User impersonation are rejected because they weaken the established trust and tenancy model.

Owner governance is versioned. The Owner approved `qualified-majority-v2` on 2026-12-06; [ADR-0021](0021-qualified-majority-owner-governance.md) defines its action-specific thresholds, delays, emergency review, Root countersign boundary, cancellation, expiry, revalidation, and final-Owner rules. New proposals use v2. Existing `provisional-v1` proposals retain their immutable v1 snapshot and resolve only under v1. Initial appointment remains a distinct Root-only empty-Brand workflow. No Owner receives a primary, senior, creator, or tie-breaking rank.

Controlled Support Access is a separate time-bounded grant, read-only by default, requiring a business justification, exact Brand scope, Root step-up, and active Brand Owner approval. A grant does not itself authorize a business-data endpoint: every consumer must opt in through an explicit support-access contract and audit the access.

## Implemented context boundary

Platform Administration coordination may depend on context-owned Application contracts and immutable snapshots, but it must not query or mutate another context's Active Record classes. The implemented boundary is:

- Organization owns directory validation, lifecycle policy and persistence through `AdministerPlatformDirectory` and `PlatformDirectoryRepository`;
- Identity owns Owner/Root/workforce identity administration and Owner governance through `PrivilegedIdentityAdministration`, `WorkforceIdentityAdministration`, `OwnerGovernanceRepository` and the framework-independent `OwnerGovernanceLifecycle`;
- Workforce owns invitations, delegation and assignment transitions through `AccessAdministration`;
- Platform Administration owns its audit trail, controlled-support grant store and transaction-boundary port; and
- Platform Notifications owns publication, recipient delivery state and publication inspection.

The root `app/composition` objects are wiring/coordinator adapters. They may establish one ambient database transaction for the local modular monolith, but business validation and persistence operations remain behind the owning context's Application contract. Architecture tests reject context Infrastructure constants and persistence-record names in the Platform/Owner coordinators, require Infrastructure adapters to implement their inward-owned ports, and keep the Identity governance lifecycle free of Rails and Active Record.

## Consequences

- Platform Root and Owner sessions cannot be consumed by existing Organization/POS authorization code.
- Membership history and privileged Platform events are append-only through ordinary application paths.
- Root bootstrap has no default password or standing registration endpoint and cannot activate until the required WebAuthn factor policy is satisfied.
- Emergency recovery requires offline recovery material and two independent custodian approvals, revokes all prior security artifacts, and remains blocked for production until named custodians, notification channels, delay, and drills are configured.
- The compatibility anchor is technical debt, not domain language. Removing it requires a separately authorized migration of every operational SQL and authorization dependency that still derives Organization from Brand.
- A local database transaction currently spans the context adapters. Moving contexts into separate services would require an explicit distributed consistency design; these Application contracts do not imply a remote-transaction protocol.

