# Business Governance Restoration

**Document status:** ACTIVE

**Remediation state:** IMPLEMENTED AND REPOSITORY-VERIFIED

## Canonical policy

`Identity::Domain::Policies::EqualOwnerGovernancePolicy` is the explicit policy authority for `qualified-majority-v2`. It canonicalizes the eligible assignment set, freezes a proposal-time policy snapshot and calculates:

| Action | Eligible population | Approval | Timing / Root control |
|---|---|---|---|
| Initial Owner | Brand has no Owner | Platform Root appointment | 72-hour invitation; assignment exists only after acceptance |
| Add Owner | All active Owners | `ceil(2n/3)` | 48-hour notice; 7-day expiry; sole Owner may add the second |
| Depart | Signed target Owner | No vote | 72-hour Root veto/cooling period |
| Routine suspend | Active Owners excluding target | `floor(n/2)+1` | Target cannot vote |
| Emergency suspend | Active Owners excluding target | Owner review | Root containment; mandatory 72-hour review; rejection/lapse restores when safe |
| Remove | Active Owners excluding target | `ceil(2n/3)` | 72-hour notice plus Root step-up countersign |
| Restore | Eligible active Owners | `floor(n/2)+1` | Root countersign retained where the suspension required it |

Unknown policy versions and invalid thresholds fail closed. Legacy `provisional-v1` evidence remains readable and resolvable without pretending it was created under v2.

## Lifecycle and authorization

The Identity Application layer owns proposal creation, voting, Root countersign/veto, notice scheduling, expiry, revalidation and execution. The repository locks proposals and affected assignments in a single transaction. Unique database constraints prevent duplicate Owner decisions, and triggers validate Brand scope, active eligibility, target exclusion, Root step-up evidence and valid proposal state.

Execution revalidates the immutable policy snapshot, Brand, eligible assignments, eligible Owner identities, target identity and action-specific invariants. Changed evidence supersedes rather than executes a proposal. Scheduled and under-review proposals are reconciled by `ReconcileOwnerGovernanceJob`; reconciliation failures are surfaced rather than silently discarded.

Platform Root can create only an initial Owner invitation for a Brand with no Owner. Subsequent additions go through Owner governance. Root cannot silently remove an Owner; removal requires the policy threshold and the Root permanence/security countersign.

## Evidence and retention

The contraction migration no longer drops governance state. It retains policies, proposals, decisions and invitations, adds immutable `owner_assignment_history` for legacy appointment evidence and uses restrictive foreign keys. Runtime mutation is limited to live proposal/invitation workflow; decisions and historical evidence are append-only or read-only under the database security manifest. The history-recording function is `SECURITY DEFINER`, preventing runtime-role forgery by direct table writes.

Audit and decision evidence includes actor/decider, target, action, decision, assurance level, timestamps, policy version, eligible population, threshold, timing, Root decision and execution revalidation result.

## Principal implementation paths

- `backend/app/contexts/identity/domain/policies/equal_owner_governance_policy.rb`
- `backend/app/contexts/identity/application/use_cases/owner_governance_administration.rb`
- `backend/app/contexts/identity/application/use_cases/root_owner_governance_administration.rb`
- `backend/app/contexts/identity/application/use_cases/owner_governance_lifecycle.rb`
- `backend/app/contexts/identity/infrastructure/persistence/active_record_owner_governance_repository.rb`
- `backend/db/migrate/20261216120000_contract_brand_rooted_architecture.rb`
- `frontend/src/features/platform-administration/`
- `frontend/src/features/owner-administration/`

## Verification

The final Rails suite passed 1,226 examples. Focused policy/application/request coverage exercises threshold rounding, sole-Owner addition, target exclusion, ineligible voters, duplicate/concurrent decisions, notice and expiry, departure veto, emergency review/restore, removal countersign, execution revalidation, immutable history and public authorization denial. The real Playwright journey passed as part of 75/75 tests and covers initial appointment acceptance plus subsequent governance-driven Owner addition.

**Finding closure:** REV-C1 and the governance portion of REV-C3 are CLOSED.
