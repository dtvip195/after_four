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
Root assigns Owner to Brand (at most one Brand per Owner)
Owner administers Branches, workforce, Permission Profiles, onboarding, Growth
Workforce executes POS operations through exact Branch membership grants
```

There is no Organization directory, Brand Owner membership vote/governance workflow, Owner invitation,
or business WebAuthn ceremony.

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

