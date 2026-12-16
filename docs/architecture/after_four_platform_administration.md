# AFTER FOUR — Platform Administration

**Document status:** ACTIVE

**Last reconciled:** 2026-12-16

**Architecture:** [ADR-0026](adr/0026-brand-rooted-repository-architecture.md)

Platform Administration is the isolated Platform Root workspace. It manages Brands, Owner identities,
one-Brand Owner assignments, platform security/audit views, notifications, and controlled support
access. It does not own or automatically expose Orders, Payments, Customers, Catalog commercial facts,
employee-sensitive data, or POS operations.

## Identity boundary

- Platform Root is one database-enforced identity with Root-specific PIN/TOTP/recovery/session controls.
- Root PIN Reset and TOTP Recovery remain separate; the TOTP Recovery Key cannot reset PIN.
- Root-only WebAuthn controls remain isolated under migration/security routes.
- Owner is a separate password identity assigned to at most one Brand.
- Workforce accounts are Brand-scoped password identities; Root and Owner sessions never satisfy their
  endpoints.

## Administration model

```text
Root creates Brand
Root creates unassigned Owner identity
Root issues an expiring, revocable assignment invitation for any eligible Brand
Owner accepts the Root-authorized invitation (at most one Brand per Owner)
Owner administers Branches, workforce, Permission Profiles, onboarding, Growth
Workforce executes POS operations through exact Branch membership grants
```

Platform Root is the sole authority for Owner account creation and Brand assignment. Existing Owners do
not vote on, approve, consent to, or veto admission. Multiple Root-authorized invitations may coexist
for a Brand, and every invitation remains bound to its initiating Root, target Owner identity, Brand,
expiry, revocation state, and single acceptance.

There is no Organization directory or business WebAuthn ceremony. Owner Governance Proposals remain
for departure, suspension, emergency suspension/review, removal, and restoration under
`qualified-majority-v2`; action `add` is not accepted for new proposals. Historical admission proposals
and decisions remain immutable evidence.

## Support access

Support access is explicit, time-bounded, Brand-scoped, audited, and endpoint-opt-in. A support grant is
not Brand ownership, a workforce membership, or general business-data access.

## Composition

Platform controllers call Application operations. Composition adapters coordinate Brand Management,
Identity, Access Control, Workforce, Notifications, and Platform audit contracts without reading their
Infrastructure records directly. Local atomic operations share a transaction boundary only where the
use case requires it.

## Production boundary

Source implementation does not authorize production bootstrap, credentials, migration, support access,
or deployment. Those remain governed by the deployment and Root recovery runbooks.

