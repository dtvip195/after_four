# AFTER FOUR Owner Governance Policy Research

**Document status:** SUPERSEDED
**Research state:** Original matrix accepted on 2026-12-06; admission portion later superseded
**Document ID:** `AF-OWNER-GOV-RESEARCH-001`  
**Date:** 2026-12-06  
**Current executable policies:** `platform-root-owner-admission-v1` for admission;
`qualified-majority-v2` for non-admission lifecycle proposals
**Historical policy:** `provisional-v1` (retired for new proposals; preserved for existing proposals)

## 1. Decision to be made

AFTER FOUR needed an action-by-action policy for changing Brand Owner assignments while preserving
equal Owners, preventing self-dealing, protecting the final Owner and avoiding the availability
failures of universal unanimity. The Owner approved `qualified-majority-v2` on 2026-12-06, then
superseded its admission rows with Root-exclusive authority in
[ADR-0027](../architecture/adr/0027-platform-root-owner-admission-authority.md). This document preserves
the original supporting comparison; it is not current admission authority.

All active Owners continue to hold identical Brand-level authority. The policy creates no Primary Owner, creator privilege, seniority, weighted vote or hidden tie-break.

## 2. Scenario findings

| Scenario | `provisional-v1` result | Material risk | Recommended treatment |
|---|---|---|---|
| Initial Owner | Root invites only when no active Owner exists | Root could accidentally create duplicate authority | Preserve Root-only, exact empty-Brand precondition and one-time invitation |
| Add Owner | Every active Owner must approve | One unavailable Owner permanently blocks growth | Two-thirds of eligible active Owners; sole Owner may appoint the second; 48-hour notice |
| Voluntary departure | Every other Owner must approve | A person can be forced to remain a legal/business administrator | Unilateral request with 72-hour cooling-off/cancellation; final-Owner guard; no Root vote |
| Routine suspension | Unanimous non-target approval | Target is excluded, but one uninvolved Owner can block response | Majority of eligible non-target Owners for a non-emergency suspension |
| Suspected compromise | Same unanimous path | Slow response leaves an attacker active | One non-target Owner plus Root security countersign may impose a 72-hour emergency suspension; review required |
| Removal | Unanimous non-target plus Root | One unavailable or colluding non-target Owner can veto indefinitely | Two-thirds of eligible non-target Owners plus Root countersign and 72-hour notice |
| Owner loses access | Root recovery exists | Membership voting is the wrong mechanism | Use Root-issued recovery with session revocation and notification; membership remains unchanged |
| Unresponsive Owner | Non-response is a veto | Governance freezes | Non-response is an abstention; threshold is computed from the immutable eligible snapshot and proposal expires |
| Conflicting Owners | Any rejection/non-response prevents action | Routine conflicts become permanent deadlock | Threshold decides; rejected/expired proposals remain historical and may be refiled |
| Only one active Owner | Final-owner transition is rejected | Compromise may freeze the Brand | Preserve membership; Root may security-lock sessions/identity and initiate recovery, but cannot become Owner or silently appoint a replacement |
| Collusion | A coalition may capture authority | Majority rules can accelerate capture | Two-thirds removal, target exclusion, Root countersign, delay and independent notifications |
| Erroneous suspension | Unanimity may block restoration | A safe Owner remains locked out | Majority of active non-target Owners; Root countersign if Root countersigned the suspension |
| Root unavailable | Removal/emergency suspension cannot complete | Security response may stall | Root has no substitute identity; retain pending evidence and use recovery, never create a second Root |

## 3. Compared models

### Universal unanimity

Strongest single-dissenter protection, simplest to explain and safest while evidence is scarce. It makes every Owner a permanent veto point, cannot distinguish ordinary departure from involuntary removal and creates predictable deadlock under absence, conflict or compromise.

### Simple majority

High availability and easy calculation. With three Owners, two can remove the third; with two Owners, one plus any external countersign controls the other. It is too weak for permanent removal and additions that change the future coalition.

### Qualified majority

Two-thirds balances liveness with capture resistance. Immutable voter snapshots, target exclusion, delays and Root countersign for permanent/security actions contain its main risks. It still permits a sufficiently large coalition to act and therefore requires notification and audit evidence.

### Unanimity with timeout approval

Improves liveness by treating silence as consent. It is rejected because message-delivery failure or incapacitation would manufacture an approval. Under the recommendation, silence is only an abstention and never creates a recorded affirmative vote.

### Unilateral Root intervention

Fastest response but violates the separation between Platform security authority and Brand ownership. Root may countersign defined security/permanent actions and lock compromised authentication, but cannot vote as an Owner, decide ordinary business disputes or gain business-data access.

## 4. Recommended authorization matrix

Let `eligible` be the immutable proposal-time set of active, non-target memberships. `ceil(2 × eligible / 3)` is the qualified-majority threshold. Every decision is one membership/one vote, and all memberships carry equal weight.

| Action | Proposer | Eligible voters | Threshold | Root role | Delay/expiry |
|---|---|---|---|---|---|
| Initial appointment | Root | none | empty-Brand precondition | Creates invitation with step-up | invitation expires in 72h |
| Add Owner | any active Owner | all current active Owners | two-thirds; one of one permits a second Owner | notification only | 48h notice; proposal expires in 7d |
| Voluntary departure | target Owner only | none | target's signed request | no vote/countersign | 72h cooling-off; target may cancel; final Owner rejected |
| Routine suspension | any non-target active Owner | active non-target Owners | simple majority | no vote | 24h notice; proposal expires in 7d |
| Emergency suspension | any non-target active Owner | later review by active non-target Owners | one proposing Owner starts; majority review within 72h | mandatory security countersign for immediate effect | immediate, maximum 72h without ratification |
| Permanent removal | any non-target active Owner | active non-target Owners | two-thirds | mandatory countersign after Owner threshold | 72h notice; proposal expires in 7d |
| Restore suspension | any active non-target Owner | active non-target Owners | simple majority | countersigns only if Root countersigned suspension | no artificial delay; expires in 7d |
| Cancel pending proposal | proposer, or threshold rejection | snapshotted eligible voters | proposer before first other decision; otherwise normal rejection | no unilateral cancellation after countersign | terminal audit event |

Every operation revalidates at execution that the Brand is not closed where relevant, identities/memberships are still eligible, the final active Owner remains, the policy version is active for the proposal and no conflicting terminal transition has won the row lock.

## 5. Conflict, quorum and non-response rules

- A target membership never votes on its own addition, suspension, restoration, departure or removal.
- A proposer may vote unless they are the target. Proposal creation records the proposer's affirmative decision where eligible.
- A rejection is an explicit negative decision; absence is no decision and never becomes an approval.
- Thresholds use the immutable eligible snapshot. A later suspension/departure makes the voter ineligible at execution and forces controlled re-evaluation rather than silently shrinking the denominator.
- A proposal that cannot reach threshold expires. Expiry changes no membership and preserves all decisions.
- Conflicting proposals lock the target membership. The first valid terminal transition commits; later proposals become superseded/failed with evidence.
- Root is not a quorum member and has no business tie-break. Root countersign confirms the Platform security/permanence boundary only after the Owner threshold.

## 6. Emergency and final-Owner rules

Emergency suspension is temporary containment, not removal. It revokes the target's sessions and assurances immediately after one non-target Owner request and Root step-up/countersign, notifies every Owner independently and expires after 72 hours unless the normal non-target majority ratifies it. Root cannot view business data merely because it countersigns.

If the target is the final active Owner, membership suspension, departure and removal are rejected. Root may lock the Owner identity, revoke authentication artifacts, initiate Owner recovery and freeze privileged Brand administration while the identity is recovered. Root may not become an Owner, manufacture a replacement Owner or use support access as a governance substitute.

## 7. Evidence requirements

Every proposal stores policy version, action, target, proposer, reason, eligible membership snapshot, threshold, notice time, expiry and correlation ID. Every decision stores the exact membership/identity, decision, reason, time and authentication/session assurance. Execution stores the revalidation result, Root countersign where required, membership generation transition, session revocation and notification intent IDs. Records are append-only except the guarded proposal status transition.

Notifications are required for proposal creation, each decision, threshold reached, Root countersign, impending delayed execution, execution, expiry, emergency suspension and restoration. A missing email delivery does not fabricate consent; in-app history and audit remain authoritative.

## 8. Versioning and technical implications

- Existing `provisional-v1` proposals retain their policy snapshot and resolve only under v1.
- Approval created an immutable `qualified-majority-v2` policy record. After ADR-0027 it remains active
  only for new non-admission lifecycle proposals; historical admission proposals retain the record.
- The policy interface must calculate eligible set, threshold, Root requirement, delay and expiry from action plus snapshot; controllers must not implement thresholds.
- Voluntary departure becomes a delayed self-request, not a vote.
- Emergency suspension/restoration need new action/state and automatic expiry/review handling.
- Notification integration is policy-independent and may proceed now.
- The Owner's separate approval and implementation authorization, not this research document alone, authorized the migration and runtime switch recorded in ADR-0021.

## 9. Recorded Owner decision

The Owner approved the complete `qualified-majority-v2` matrix in §4 by name on 2026-12-06. On
2026-12-16, ADR-0027 superseded only its admission rules; the non-admission target/proposer exclusions,
non-response rule, delays, emergency review, Root countersign boundaries, cancellation, expiry,
revalidation, and final-Owner handling remain current. Neither amendment rewrites v1 or v2 evidence.
