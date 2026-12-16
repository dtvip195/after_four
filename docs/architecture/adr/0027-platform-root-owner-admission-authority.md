---
status: accepted
date: 2026-12-16
---

# ADR-0027: Platform Root Owner admission authority

**Document status:** CANONICAL

**Decision status:** Accepted

**Implementation status:** Implemented in source; not Production acceptance

## Context

ADR-0021 originally placed additional Owner admission inside `qualified-majority-v2`. The Owner has
replaced that admission rule. Existing Brand Owners must not be able to approve, block, or veto the
creation of an Owner identity or the assignment of an eligible Owner identity to a Brand.

This amendment is deliberately narrow. It does not replace the independently approved rules for
voluntary departure, routine or emergency suspension, permanent removal, restoration, final-active-
Owner continuity, Root authentication/recovery, workforce authority, or Brand closure.

## Decision

Platform Root is the sole authority for creating Owner accounts and assigning eligible accounts as
Owners of a Brand. These operations do not require voting, approval, or consent from existing Brand
Owners.

- Root may create an unassigned eligible Owner identity and may authorize its assignment to any
  eligible Brand.
- Root may authorize multiple concurrent assignment invitations for a Brand, including a Brand that
  already has one or more Owners.
- Assignment is completed only through the authorized invitation's acceptance flow. Candidate
  acceptance activates the Root-authorized assignment; it is not an existing-Owner vote.
- The invitation is single-use, expiring, revocable, and bound to its Root actor, Owner identity, and
  Brand. Acceptance after expiry or revocation, replay, and conflicting concurrent acceptance fail
  closed.
- New Root-authorized assignment evidence uses policy version
  `platform-root-owner-admission-v1`. Historical governance-driven assignments retain their recorded
  policy version and provenance.
- A Brand may have multiple equal Owners. There is no primary, senior, creator, weighted, or
  tie-breaking Owner. Platform Root remains a separate platform authority and does not become a Brand
  Owner by authorizing admission.

The active `qualified-majority-v2` action set is now limited to voluntary departure, routine
suspension, emergency suspension/review, permanent removal, and restoration. A new Owner Governance
Proposal cannot use action `add`. Historical `add` proposals, decisions, invitations, assignments, and
policy snapshots remain immutable evidence and are never reinterpreted as Root authorization.

## Security and integrity consequences

- Root admission commands require the isolated Root session and exact step-up action. Owner,
  workforce, and public sessions cannot invoke them.
- Creation, invitation issuance, revocation, acceptance, resulting assignment, and relevant failures
  retain attributable audit evidence.
- Invitation issuance and its audit append are atomic; acceptance, assignment, history evidence, and
  acceptance audit are atomic.
- PostgreSQL uniqueness and row locking enforce one current Brand assignment per Owner and prevent
  duplicate acceptance under concurrency.
- Brand scope is resolved through explicit Application contracts. Request data does not manufacture
  Root authority or cross-Brand access.

## Historical policy boundary

`qualified-majority-v2` remains the governing policy for its non-admission actions and remains the
historical policy identifier for admissions executed while the earlier rule was in force.
`provisional-v1` and every proposal-time policy snapshot remain historical evidence. No migration may
delete or rewrite those records merely because the current admission authority changed.

## Consequences

- Root availability is required for new Owner admission; existing Owners cannot admit a replacement
  by vote.
- Root admission is not Root access to Brand business data and grants Root no Owner or POS authority.
- Final-active-Owner protection still governs departure, suspension, and removal. Root can admit an
  additional equal Owner when continuity requires one.
- Root remains reachable only through the same-internal-LAN boundary in ADR-0023.

## References

- [Owner Decision Baseline](../after_four_owner_decision_baseline.md)
- [ADR-0021](0021-qualified-majority-owner-governance.md)
- [ADR-0023](0023-public-private-ingress-and-cafe-server-runtime.md)
- [ADR-0026](0026-brand-rooted-repository-architecture.md)
- [Identity and Authorization](../after_four_identity_authorization.md)
