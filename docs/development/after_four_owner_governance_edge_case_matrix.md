# AFTER FOUR Owner Governance Edge-Case Matrix

**Document status:** SUPERSEDED
**Result:** HISTORICAL — implementation removed 2026-12-16
**Document ID:** `AF-OWNER-GOVERNANCE-EDGE-001`  
**Date:** 2026-12-06  
**Policy:** [`qualified-majority-v2`](../architecture/adr/0021-qualified-majority-owner-governance.md)

> ADR-0026 superseded this policy. Governance proposals/votes and Brand Owner memberships no longer
> exist in active source or schema; `owner_brand_assignments` is authoritative.

## 1. Final active Owner resolution

There is no policy contradiction. Final-Owner continuity is an eligibility precondition on a voluntary departure command, not an Owner vote or Root veto.

When the only active Owner requests departure, the backend returns `final_owner_continuity_required` with HTTP 409 before creating a proposal, decision, notification or fabricated approval. It commits one explicit `owner.governance.proposal_denied` audit event with `reason_code=final_owner_continuity_required`. The UI does not offer the departure command and instructs the Owner to appoint and activate another equal Owner first. After replacement activation, the departing Owner may submit the signed self-request. It enters a 72-hour cancellable cooling-off period, has no eligible voters and no Root decision, and executes at the deadline only if revalidation still leaves another active Owner. Root identity suspension cannot veto a valid signed Owner departure. Closed Brands use the same rule. Other valid governance on a closed Brand is not blocked merely by closure.

## 2. Threshold table

`n` is the immutable eligible-voter snapshot after target exclusion.

| Eligible `n` | Add / remove `ceil(2n/3)` | Suspend / restore `floor(n/2)+1` |
|---:|---:|---:|
| 1 | 1 | 1 |
| 2 | 2 | 2 |
| 3 | 2 | 2 |
| 4 | 3 | 3 |

Root is never included in `n`. Duplicate and out-of-electorate identifiers cannot inflate approvals. Silence leaves a proposal pending while the threshold remains reachable. Owner rejection is terminal only once approvals plus undecided votes cannot reach the threshold; a required Root rejection is terminal immediately.

## 3. Action matrix

| Case | Expected and implemented behavior | Evidence |
|---|---|---|
| Initial appointment | Root step-up; only when no invited/active/suspended membership; exact single-use invitation; strict `expires_at > now` admission | lifecycle/request/schema tests |
| Unaccepted invitation expiry | At the exact deadline, pending invitation becomes `expired`; invited membership becomes `revoked` without fabricated `effective_from`/acceptance, with system audit evidence; same identity can be re-invited at the next generation with predecessor linkage | before/at-boundary, command-time and scheduled-job lifecycle tests |
| Sole Owner adds second | `n=1`, threshold 1; proposer vote reaches threshold; 48-hour notice | table-driven policy plus lifecycle tests |
| Subsequent addition | all active memberships snapshotted; two-thirds; 48-hour notice | lifecycle test with later fourth Owner proving snapshot immutability |
| Eligible voluntary departure | self only; zero votes/Root; cancellable; executes exactly at 72-hour boundary after revalidation | lifecycle boundary test |
| Final-Owner departure | denied before proposal/decision creation for active and closed Brands | lifecycle, API and UI evidence |
| Routine suspension | target excluded; non-target simple majority; 24-hour notice; target sessions revoked | lifecycle test |
| Emergency suspension | proposer approval plus target-bound Root countersign applies containment; majority review within 72 hours; otherwise auto-restore | lifecycle and Root step-up tests |
| Permanent removal | target excluded; non-target two-thirds plus Root; 72-hour notice; sessions revoked | lifecycle test |
| Restore | non-target simple majority; Root only if the suspension had a Root countersign; revalidation refuses restoration when the target Owner identity is revoked | lifecycle test |
| Closed Brand | final-Owner invariant retained; eligible non-final departure still executes | lifecycle test |
| Owner changes while pending | eligible membership/identity change causes preserved `superseded` result; snapshot never expands | lifecycle revalidation plus immutable snapshot test |
| Concurrent overlapping proposal | partial unique index permits only one active proposal for a Brand/target | actual-thread barrier test, replay/conflict lifecycle test and schema spec |
| Duplicate decision/replay | unique proposal/actor decision; first evidence retained; replay maps to conflict | replay lifecycle test and database index |
| Deadline boundary | before deadline remains unchanged; exact deadline is due; unresolved expiry is terminal | lifecycle boundary/reconciliation tests |
| Root countersign binding | fresh step-up is bound to `platform.owner.governance.countersign` and exact proposal ID | Platform Console Application test |
| Root replay/wrong state | decision accepted only for a Root-required `awaiting_root` proposal; one captured admission time; strictly before expiry succeeds while exact/after expiry reconciles and records no Root decision/countersign event | direct before/at/after lifecycle test and schema constraints |
| Compromised Owner | Root may suspend identity, revoke sessions and issue recovery without changing membership or voting as Owner | recovery/factor/lifecycle tests |
| Pending invitation after identity lock | invitation options and locked acceptance require the target identity to remain `invited` or `active`; global suspension/revocation cannot be bypassed by a still-valid token | suspension/revocation-after-issuance lifecycle tests |
| Notification delay/provider failure | authoritative proposal/audit/outbox persists; failure creates no vote; reconciliation uses database deadlines | notification delivery tests and policy design |
| `provisional-v1` | retained snapshot resolves only by unanimous v1 logic and its original Root requirement; terminal status remains v1-compatible | pre-activation migration fixture resolved after v2 activation, retained-v1 lifecycle test and policy test |

## 4. Concurrency and evidence rules

- Proposal, affected membership and emergency restoration paths use row locks.
- Decisions are unique by proposal, decider type and decider identity.
- Active proposal targets are unique per Brand and target identity.
- Proposal evidence fields and decisions are protected from ordinary update/delete/truncate paths by PostgreSQL triggers.
- The first valid terminal transition wins. Later revalidation sees a changed target and supersedes instead of applying a second transition.
- Actual-thread tests cover same-target proposal creation, duplicate decision submission and overlapping two-Owner departures; the overlapping departures leave exactly one executed transition and one preserved superseded proposal.
- Reconciliation isolates each due proposal and separates invitation from governance workloads. A poison record is surfaced as a job failure after later due work has been attempted, so it cannot starve emergency restoration.
- Session revocation is monotonic; emergency auto-restore does not resurrect revoked sessions.
- Notification delivery is not an authority source and missed delivery never becomes approval.

## 5. Policy-version compatibility

New proposals select only the approved v2 record. The v1 policy row remains retired and immutable. A real pre-activation v1 proposal/decision fixture was migrated through activation and both corrective migrations, then executed with its original unanimous electorate and Root countersign. It remained labelled `provisional-v1` and reached the legacy `approved` terminal state. No migration or test creates historical approval evidence for existing records.
