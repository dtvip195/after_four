# Owner Authority Policy and Traceability

**Document status:** ACTIVE

## Current authoritative admission rule

Accepted ADR-0027 establishes `platform-root-owner-admission-v1`:

- Platform Root alone creates Owner identities and authorizes Brand assignment invitations.
- Existing Owners have no vote, approval, consent, or veto over admission.
- Root may admit an eligible Owner to any eligible Brand, including one that already has Owners.
- Multiple Owners remain equal; there is no Primary Owner, creator privilege, senior vote, or weighted
  vote. Platform Root remains a separate identity and is never a Brand Owner.
- Acceptance proves control of the target Owner credentials and consumes the exact Root-authorized,
  unexpired, unrevoked invitation. It does not create Owner admission authority.

The Domain policy is
`Identity::Domain::Policies::PlatformRootOwnerAdmissionPolicy`; the stored policy record is introduced
by migration `20261216178000_record_platform_root_owner_admission_policy.rb`. Invitation and resulting
assignment snapshots retain `assigned_by_type`/`assigned_by_id`, policy version, Root actor, target
Owner, Brand, timestamps, audit correlation, expiry, revocation, and acceptance evidence.

## Superseded admission policy

The “initial Owner only, then qualified-majority Add Owner” interpretation in ADR-0021 and its proposal
is superseded for new admissions. New governance proposals reject action `add`; Platform Root does not
manufacture a proposal or vote. Historical `add` proposals and their decisions remain stored under the
policy active when they occurred and are never relabeled as Root admissions.

PM-C1 is therefore not “fixed” by restoring the prior first-Owner invariant. It is reclassified because
the Owner deliberately authorizes multiple Root admissions. The security boundary moved from Brand
ownerlessness/Owner voting to authenticated, step-up-protected Root authorization with attributable
invitation acceptance.

## Preserved non-admission governance

ADR-0021 remains accepted for voluntary departure, routine suspension, emergency suspension and
review, permanent removal, and restoration. Target exclusion, electorate snapshots, thresholds,
notice/cooling periods, Root countersign where already required, final-active-Owner protection,
immutable decisions, and non-response-as-abstention remain unchanged. Suspension, removal, departure,
and restoration were not broadened as an incidental consequence of admission authority.

## Historical and implementation traceability

- Migration `20261216120000` preserves membership history as `owner_assignment_history`, preserves
  proposal/decision identity and UTC timestamps, and maps only current relationships to current
  assignment foreign keys.
- Active proposals must be fully mappable; otherwise the migration fails and rolls back. Historical
  ended targets/deciders remain attributable through legacy evidence IDs.
- The new admission-policy migration records the replacement authority without rewriting older policy
  rows or evidence.
- Canonical baseline, Platform Administration, business/domain model, Identity authorization, API/data
  contracts, notification catalogue, architecture index, workstream register, and accepted ADRs now
  agree. Superseded implementation reports and research have explicit historical notices.

## Behavioral evidence

Request/application/concurrency specs prove Root-only issue/revoke, expired and revoked invitation
denial, single consumption, concurrent acceptance safety, assignment provenance, atomic audit, and
new-proposal `add` rejection. The real browser journey admits two Owners to one Brand without any
Owner vote and then proves an ordinary Owner session cannot call the Root creation endpoint.
