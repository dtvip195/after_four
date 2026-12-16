---
status: accepted
date: 2026-12-06
applied: true
---

# ADR-0021: Qualified-majority equal Owner governance

**Document status:** CANONICAL

**Decision status:** Accepted

**Amendment status:** Accepted for non-admission lifecycle actions; Owner admission superseded by
[ADR-0027](0027-platform-root-owner-admission-authority.md)

> **2026-12-16 amendment:** The Initial appointment and Add Owner rows below are retained as historical
> policy evidence only. Platform Root now has sole Owner creation and assignment authority under
> ADR-0027. The departure, suspension, emergency suspension/review, permanent removal, restoration,
> final-Owner, evidence, and execution rules remain current.

## Context

AFTER FOUR requires a permanent policy for changing Brand Owner Memberships without creating a Primary Owner, granting Platform Root Brand authority, manufacturing approval from silence, or allowing one unavailable person to freeze every action. `provisional-v1` required unanimity and was intentionally temporary. The Owner explicitly approved `qualified-majority-v2` on 2026-12-06 and authorized its end-to-end implementation for new proposals while requiring all v1 evidence and data to remain intact.

Identity owns the membership-governance rules. Platform Administration coordinates the Root countersign boundary and notifications but does not acquire Brand ownership or default business-data access.

## Decision

`qualified-majority-v2` is the approved policy selected for new non-admission Owner Governance
Proposals. All active Owners of a Brand have equal authority and one vote per snapshotted eligible
assignment. There is no creator, senior, primary, weighted, or tie-breaking Owner. New proposals may
use `depart`, `suspend`, `emergency_suspend`, `remove`, or `restore`; `add` is historical-only.

Let `n` be the size of the immutable eligible-voter snapshot. `ceil(2n/3)` is the qualified-majority threshold; `floor(n/2)+1` is the simple-majority threshold.

| Action | Proposer and voters | Approval and Root boundary | Time rule |
|---|---|---|---|
| Initial appointment *(historical admission rule)* | Root only; Brand had to have no invited, active, or suspended membership | Superseded by ADR-0027 | Historical records retain their original 72-hour rule |
| Add Owner *(historical admission rule)* | Active Owners voted under the recorded snapshot | Superseded by ADR-0027 | Historical records retain their original notice and expiry |
| Voluntary departure | Target Owner only; no other voter | Signed self-request; no Root vote or veto; final active Owner is denied | 72-hour cooling-off; proposer may cancel before execution; proposal expires after 7 days |
| Routine suspension | Any active non-target Owner; active non-target memberships vote | `floor(n/2)+1`; no Root vote | 24-hour notice; proposal expires after 7 days |
| Emergency suspension | Any active non-target Owner; active non-target memberships review | One proposing Owner plus mandatory Root security countersign applies temporary containment; `floor(n/2)+1` ratifies | Immediate after countersign; auto-restores after at most 72 hours without majority ratification |
| Permanent removal | Any active non-target Owner; active non-target memberships vote | `ceil(2n/3)` plus mandatory Root permanence/security countersign | 72-hour notice; proposal expires after 7 days |
| Restore suspension | Any active non-target Owner; active non-target memberships vote | `floor(n/2)+1`; Root countersigns only when Root countersigned the suspension being restored | No artificial delay; proposal expires after 7 days |

The target never votes on its own membership change. A proposer records an affirmative vote when eligible. Non-response is an abstention and never becomes consent. Explicit rejection makes a proposal terminal only when the remaining undecided eligible memberships can no longer reach the threshold, or when Root rejects a required countersign.

The eligible set, threshold, policy version, reason, timing, proposer, target, and correlation ID are immutable proposal evidence. Each decision records the exact identity, membership where applicable, authentication session, assurance class, reason, and time. Owner thresholds never count Root. Root countersign is permitted only in the recorded `awaiting_root` state and is not a business tie-break.

Execution locks the proposal and affected membership, revalidates Brand state, the complete eligible snapshot, target lifecycle, Owner identity eligibility, policy identity, conflicting transitions, and final-Owner continuity, and fails closed to a preserved terminal state when revalidation fails. The first valid terminal transition wins. Scheduled reconciliation expires unresolved proposals, executes elapsed notices, and auto-restores unratified emergency suspensions.

The final active Owner cannot depart, be suspended, or be removed. Root may independently lock a
compromised Owner Identity, revoke authentication artifacts, and issue recovery without altering the
assignment. Root cannot appoint itself or use Support Access as a governance substitute. Root may
authorize an additional equal Owner under ADR-0027; that admission is not a vote or lifecycle override.

For voluntary departure, final-Owner continuity is an eligibility precondition rather than a vote or
veto. When the requesting assignment is the Brand's only active Owner, the command is denied before a
proposal or decision is created. Platform Root must first authorize and the invited Owner must accept
another equal assignment under ADR-0027, then the departing Owner submits the signed self-request.
Once eligible, the request is scheduled for its 72-hour cooling-off period, can be cancelled only by
its proposer before execution, and receives no Owner vote or Root decision. This rule applies
identically to active, suspended and closed Brands: closure does not erase administrative continuity.
Execution revalidates continuity, so concurrent assignment changes cannot leave the Brand without an
active Owner.

Existing `provisional-v1` proposals remain linked to the retired v1 policy record and resolve only
under their original unanimous snapshot. They are never reinterpreted as v2. Historical `add`
proposals under either policy are not accepted as new work after ADR-0027, but their proposals,
decisions, policies, assignments, invitations, and audit evidence cannot be deleted, rewritten, or
reclassified as Root admissions through ordinary application/database paths.

## Rationale

Two-thirds protects additions and permanent removal from ordinary bare-majority capture while removing the universal veto created by unanimity. Simple majority is proportionate for reversible suspension and restoration. Delays, target exclusion, immutable snapshots, independent notification, Root countersign for security/permanence, and final-Owner protection limit coalition and compromised-account risk. Treating silence as abstention avoids fabricated consent.

## Consequences

- New proposals require action-specific policy planning rather than controller-owned thresholds.
- Proposal lifecycle states include Owner voting, Root wait, notice scheduling, emergency review, execution, rejection, expiry, cancellation, and supersession.
- A recurring reconciliation job is operationally required; delayed actions remain fail-closed if it is unavailable.
- Root and Owner consoles must show the policy version, threshold, timing, current state, and only
  lifecycle actions authorized in that state. Root admission uses its separate ADR-0027 workflow.
- Root still has no default Order, Payment, Customer, commercial, or employee-sensitive business-data access.
- Notification failure does not create consent. In-app proposal, decision, audit, and outbox evidence remains authoritative.

## Alternatives considered

- Universal unanimity was rejected as the permanent policy because one unavailable or compromised non-target Owner can deadlock every action.
- Simple majority for additions/removals was rejected as too capture-prone.
- Timeout approval was rejected because delivery failure or incapacity would manufacture consent.
- Unilateral Root intervention in suspension/removal was rejected because it would make Root a
  business tie-break. ADR-0027 separately authorizes Root admission and does not grant Root Brand
  business authority.

## References

- [Owner Decision Baseline](../after_four_owner_decision_baseline.md)
- [Owner Governance Policy Research](../../research/after_four_owner_governance_policy_research.md)
- [Platform Administration](../after_four_platform_administration.md)
- [ADR-0020](0020-platform-administration-identity-and-governance.md)
- [ADR-0027](0027-platform-root-owner-admission-authority.md)

