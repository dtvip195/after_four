# AFTER FOUR Stage B Delegated Owner Decisions

**Document status:** ACTIVE

**Decision status:** `DELEGATED_OWNER_DECISION_APPROVED`

**Decision date:** 2026-12-12 (Asia/Tokyo)

**Authority:** Owner-delegated Codex decision under the explicit Stage B delegation of 2026-12-12

**Scope:** First-Branch Stage B only

## 1. Authority and precedence

The Owner explicitly delegated the unresolved Stage B product and operational policy decisions to Codex. This record exercises that authority for `LR-OD-02` through `LR-OD-05`, Cash Session and drawer custody, cancellation/remake, manual bank verification, manual Refund execution, and Daily Closing.

These are delegated decisions, not fabricated evidence that the Owner personally reviewed or signed every individual selection. Existing Owner decisions, accepted ADRs, equal-Owner governance, security boundaries, historical financial evidence, Refund approval authority, and legal/external-fact gates remain controlling. This record supersedes only the earlier Stage B deferrals identified below.

No real bank account, beneficiary, bank credential, payment/refund provider, tax treatment, statutory report, Production secret, Production deployment, or legal conclusion is selected by this record.

## 2. Common operating controls

All Stage B commands are Branch-scoped, attributable to an authenticated business actor, idempotent where replay is possible, auditable, and fail closed. Ordinary Staff work at their effective Branch does not require blanket Session MFA. Branch Manager and Owner Session MFA continues to follow the accepted Identity policy. Sensitive action assurance remains distinct; this record does not create a replacement Identity architecture.

Historical business facts are retained. Terminal Payment, Refund, Cash Movement, Preparation consequence, cancellation case, and finalized Daily Closing evidence is never rewritten or deleted to make balances agree. A correction is a new linked fact.

## 3. `LR-OD-02` — Cash Session and drawer custody

**Status:** `DELEGATED_OWNER_DECISION_APPROVED`

### Selected policy

1. The First Branch has one logical shared Cash Drawer. The schema may retain a stable Drawer identity, but multiple active physical drawers are not enabled for the initial operating model.
2. At most one Cash Session may be open or in a counting/handover state for the Drawer. A Cash Session is an accountable custody period, not an Employee Shift and not a new allocation of float.
3. A Staff member, Branch Manager, or Owner with the exact Branch-scoped Open capability may open the first or successor Session and becomes the named custodian. Opening requires a physical count and actor evidence.
4. The first Session of an Operating Day expects the approved 2,000,000 VND daily float. A successor Session expects the prior accepted handover count. A different opening count creates a visible variance; it never creates an automatic float or top-up.
5. Supported immutable Cash Movement classes are customer cash receipt, successful cash Refund payout, Owner-authorized top-up, and linked correction. Top-up and correction are never revenue. General Expense execution remains outside Stage B.
6. A successful cash Payment and a successful cash Refund are attributed exactly once to the current Session by stable source identity. Non-cash activity never creates a drawer movement.
7. Staff, Branch Manager, and Owner may record counts and participate in handover with exact capabilities. Handover requires different outgoing and incoming actors, a physical count, any variance reason, outgoing submission, and incoming acknowledgement. Acknowledgement means custody acceptance, not approval of a discrepancy.
8. The incoming actor opens a successor Session only after accepting the predecessor handover. The predecessor retains its complete custody evidence and closes through the handover transition; the daily float is carried, not reallocated.
9. Branch Manager or Owner may ordinarily close a counted zero-variance Session. A Staff custodian may begin count and handover but may not unilaterally finalize a discrepant or forced close.
10. Owner-only actions are top-up authorization, nonzero-variance disposition, forced close, and post-close correction approval. A separately capable Staff or Branch Manager may execute an approved top-up and records source classification and evidence; the approver and executor must differ.
11. Forced close is permitted only by Owner when custody cannot continue. It preserves the nonzero variance/open exception, records the reason, and blocks final Daily Closing until Owner disposition is complete.

### Alternatives rejected

- A single day-long Session was rejected because it obscures custody across handovers.
- Multiple concurrent drawers were rejected for the one-drawer first-Branch operating model.
- Owner-only routine open/count/handover was rejected as an unnecessary bottleneck.
- Automatic reset/top-up and treating every opening count as a new float were rejected because they conceal cash movement.

### Rationale, risks, and impact

The policy supports fast small-team operation while retaining named custody and one authoritative expected-balance calculation. The primary residual risk is a physical handover or payout occurring before the software command; the operational procedure must pause cash work until authoritative state is restored. Implementation requires a Cash Management context, exact capabilities, append-only movements/counts/handovers, concurrency fencing, and Payment/Refund integration contracts.

## 4. `LR-OD-03` — variance, correction, disagreement, and release

**Status:** `DELEGATED_OWNER_DECISION_APPROVED`

### Selected policy

1. Expected cash equals opening count plus successful inflows minus successful outflows plus Owner-authorized top-ups plus linked correction movements through the count cutoff. It is calculated from authoritative immutable records, never client totals.
2. Variance is `actual_count - expected_cash`. Every nonzero variance is material. No amount tolerance, silent acceptance, or automatic write-off exists.
3. The counting actor must supply a bounded reason for every nonzero variance. The system records an unresolved Cash Discrepancy and notifies/escalates it for Owner disposition.
4. Owner disposition classifications are `count_confirmed`, `custody_exception`, `source_evidence_missing`, and `linked_correction_required`. Classification explains the exception; it does not erase the variance.
5. A linked correction movement may be proposed by Staff or Branch Manager and is effective only after Owner approval. It corrects a newly proven cash fact and references the original Session/discrepancy/source; it never edits the earlier movement or count.
6. Handover disagreement keeps the outgoing Session in discrepancy review, leaves custody with the outgoing actor in system evidence, and pauses custody-changing cash commands. Owner may designate a named interim custodian through forced-close/recovery evidence when the outgoing actor is unavailable.
7. A Session may be closed with a nonzero variance only after Owner disposition is recorded. The variance remains permanently visible on the closed Session.
8. Final Daily Closing and official management-report release are Owner-only and require every Session and discrepancy for the Operating Day to satisfy the finalization guards. Branch Manager may prepare and review a provisional close.

### Alternatives rejected

- A fixed VND tolerance was rejected because none is supported by business evidence and it would normalize loss.
- Reopening closed Sessions or editing old movements was rejected because it destroys accountability.
- Branch Manager final disposition/release was rejected for the initial one-Branch model because the Owner already retains Refund and exceptional financial authority.

### Rationale, risks, and impact

Zero tolerance here means every difference remains visible; it does not assert criminality or require operational shutdown for a trivial amount. The risk of Owner unavailability is handled by a provisional close and retained exception, not by silent approval. Implementation requires durable discrepancy/disposition/correction evidence and final-close gates.

## 5. `LR-OD-04` — cancellation, Preparation consequence, remake, and closure

**Status:** `SUPERSEDED_FOR_ORDINARY_CANCELLATION`

> The consequence matrix below is retained as historical decision evidence. The current
> [Owner Decision Baseline](after_four_owner_decision_baseline.md) and
> [ADR-0028](adr/0028-brand-operational-roles-and-sessions.md) supersede its ordinary-cancellation
> eligibility: paid, financially unknown, or Preparation-linked Orders fail closed regardless of
> approval. Refund, remake, waste, recovery, and customer-exception facts remain separate workflows;
> they do not reopen ordinary cancellation.

### Selected consequence matrix

| Case | Initiation and approval | Order result | Payment/Refund result | Preparation result | Closure condition |
|---|---|---|---|---|---|
| Draft/unpaid, no work | Staff/Manager/Owner may cancel with reason | Cancelled | No Refund | No Preparation consequence | Cancellation evidence recorded |
| Confirmed/unpaid or held/expired | Staff/Manager/Owner may request and execute cancellation with reason | Cancelled | Preserve unsuccessful/unknown attempts; unknown outcome blocks closure | Cancel pending dispatch/ticket only before work starts | No unknown attempt or open review |
| Paid, Preparation not started | Staff/Manager/Owner may request; pre-start cancellation may execute without separate Owner cancellation approval | Cancelled operationally | Create exact Refund obligation; cancellation never claims Refund success | Atomically fence start and cancel queued work | Refund succeeded and no financial case open |
| Paid, Preparation started | Staff/Manager may request; Owner approval required | Cancelled with open operational exception | Separate Owner-approved Refund workflow | Preserve work; record cancellation consequence/waste | Refund and Preparation exception resolved |
| Completed or customer-handover exception | Staff/Manager may request; Owner approval required | Preserve completed history; link exception rather than reopen it | Separate Refund if approved | Preserve completion; remake or no-remake disposition | Customer, financial, and Preparation outcomes resolved |

Additional rules:

1. Cancellation, Payment reversal, Refund, Preparation cancellation, item consequence, remake, and exception closure remain distinct facts.
2. A cancellation request is durable and idempotent. Concurrent Preparation start and pre-start cancellation use one database fence; exactly one wins.
3. A paid cancellation creates a Refund obligation for the refundable amount but does not auto-approve, auto-execute, or mark the Payment refunded. Existing Owner-only Refund approval remains unchanged.
4. Queued Preparation work may be cancelled. In-progress/completed items are preserved and receive an append-only `waste` or `customer_exception` consequence selected by the Owner decision. They are never reset to queued or deleted.
5. Staff/Manager may request a remake. A remake before original work starts is unnecessary and rejected. A remake after start/completion requires Owner approval and creates an explicit `PreparationRemake` replacement-work record linked to the original Preparation Item and exception. It does not reopen or duplicate the original ticket/item, and it never creates a new Order or customer charge. This bounded replacement record is the safer first-Branch choice because a completed Preparation Ticket remains immutable while remake queue/completion evidence stays independently attributable.
6. An operational exception closes only when all required Preparation consequences and customer outcome are recorded and there is no unresolved Payment Attempt, Reconciliation Case, Refund, cash payout, or required remake. Closing does not rewrite source statuses.
7. Loyalty, Promotion, Inventory/waste valuation, statutory invoice correction, and customer compensation automation remain deferred. Stable source IDs are retained for those later consumers.

### Alternatives rejected

- Auto-Refund on cancellation was rejected because approval and execution are independent financial controls.
- Reopening completed Preparation or mutating its items was rejected because it falsifies work history.
- Creating a replacement Order for a courtesy remake was rejected because it risks a duplicate charge and distorts sales. Reopening a completed ticket or duplicating its source Order Item was also rejected because it would weaken immutable Preparation history; the linked `PreparationRemake` record is the selected replacement work unit.
- Requiring Owner approval for every unpaid/pre-start cancellation was rejected as unnecessary delay without proportional risk.

### Rationale, risks, and impact

This matrix permits ordinary service recovery while concentrating approval on post-start loss and financial exceptions. The main risk is a customer outcome occurring outside the system; Staff must retain the case open until it is recorded. Implementation requires an Orders-owned cancellation case, narrow Payments and Preparation Application contracts, an atomic preparation fence, append-only consequences/remake links, and closure guards.

## 6. `LR-OD-05` — manual bank-transfer verification

**Status:** `DELEGATED_OWNER_DECISION_APPROVED_WITH_EXTERNAL_CONFIGURATION_GATE`

### Selected policy

1. Beneficiary data is configured only by the Owner through the approved secret/configuration boundary. It is Branch-specific, is not committed to source, and remains unset until the real account and QR artifact are supplied through an authorized channel.
2. The initial workflow is manual authoritative bank observation. No provider or automatic bank feed is inferred.
3. Owner and Branch Manager may observe the authorized bank source. A specifically capable Staff member may submit customer evidence but may not classify a customer screenshot, speaker alert, or customer-entered reference as bank receipt.
4. Sufficient settlement evidence is an actual incoming-credit observation from the authorized bank source containing observed amount, currency, bank reference, observation time, observer identity, and an evidence digest. The beneficiary configuration version/digest is retained with the evidence without storing a secret.
5. The bank reference must be present, bounded, and unique for successful allocation. The Order reference is compared when present, but a bank-generated transaction reference remains the deduplication identity.
6. An exact unique observation creates a Reconciliation Case. Owner or Branch Manager with the existing review capability approves allocation. The observer and reviewer must be different actors for bank settlement.
7. Duplicate/conflicting reference, wrong amount, delayed success, and unmatched credit remain visible Reconciliation Cases. Under/excess is not automatically allocated; delayed success does not reactivate or dispatch an expired Order.
8. If the bank source is unavailable, the Payment remains unpaid or reconciliation-required, Preparation does not dispatch, and Staff communicates that verification is pending. Customer assertions never substitute for verification.
9. An automated provider should be considered only after an Owner-approved provider exists and measured manual latency, volume, error, reversal, or custody risk justifies it. No numeric threshold is invented now.

### Alternatives rejected

- Cashier/customer confirmation alone was rejected as unauthoritative.
- Immediate single-actor observation and approval was rejected for manual bank credits because separation is a proportionate control.
- Building a provider integration or generated QR without real approved facts was rejected as fabrication.

### Rationale, risks, and impact

The flow uses the repository's existing reconciliation ownership and avoids a false automation claim. The real beneficiary/QR remains an operational gate, not a technical Stage B blocker. Implementation must bind safe beneficiary-configuration identity to observation evidence, enforce observer/reviewer separation, and preserve duplicate/unmatched recovery.

## 7. Manual Refund execution policy

**Status:** `DELEGATED_OWNER_DECISION_APPROVED`

### Selected policy

1. Every Refund is requested, Owner-approved, executed, and evidenced as separate steps. Existing Owner-only approval is preserved.
2. Refund method follows the original successful settlement method for the first-Branch flow: cash to controlled manual cash payout; bank transfer to controlled manual bank payout. Method substitution is not enabled.
3. A Staff member may request a Refund. Owner approves. Owner or Branch Manager with the exact execute capability may execute; the approver and executor must be different actors. For cash, the executor must also be the current Cash Session custodian or the Owner performing a recorded recovery.
4. Execution intent is persisted before physical/external payout. Manual success requires the immutable intent plus evidence digest; bank success also requires an external bank reference. Cash success appends exactly one Cash outflow.
5. Same-key replay returns the prior attempt. A pending/unknown attempt blocks a new payout attempt until the same intent is reconciled. Operators must not create a new key merely because the response was lost.
6. Failure records a safe reason and permits a later new attempt only when the prior outcome is authoritative. Unknown remains pending and visible; timeout is never treated as failure or success.
7. Successful cumulative Refund amount cannot exceed the original refundable balance. Original Payment and attempts are never edited.
8. No provider path may claim execution while no approved provider is configured. The controlled manual path is the only active first-Branch execution path.

### Alternatives rejected

- Same actor approval and execution was rejected as avoidable fraud/error risk.
- Blind retry after timeout was rejected because it can duplicate payout.
- A fake provider-success adapter was rejected because no approved provider exists.

### Rationale, risks, and impact

The two-person rule is operationally practical for a small Owner-operated café and stronger than single-actor payout. Owner unavailability keeps the Refund pending under `WS-REFUND-01`. Implementation extends existing Payments/LR-A04 recovery; it does not create another Refund state machine.

## 8. Daily Closing and management reporting

**Status:** `DELEGATED_OWNER_DECISION_APPROVED`

### Selected policy

1. Operating Day uses the Branch timezone and configurable cutoff. The First Branch is `Asia/Ho_Chi_Minh` with cutoff `00:00` local time.
2. Branch Manager or Owner may prepare/recompute a provisional Daily Closing. Only Owner may finalize and release the official management report.
3. Provisional reports may be generated while exceptions remain and must list every blocker. They are clearly non-final and may be superseded by a later provisional run.
4. Finalization requires all Cash Sessions for the day closed; every Cash discrepancy Owner-disposed; no open handover; no unknown Payment Attempt; no open Reconciliation Case; no pending/unknown/approved-but-unexecuted Refund; no paid cancellation with an unresolved Refund; and no open cancellation/remake operational exception.
5. Final totals are derived from authoritative source records: gross settled sales, successful Refunds, net settled sales, successful cash receipts, successful verified-bank receipts, cash Refund payouts, top-ups, final drawer expected/actual/variance, Order cancellation counts by financial state, remake counts, and outstanding-case counts. Revenue and cash movement remain distinct. Top-ups are not revenue.
6. An unmatched or delayed bank observation never contributes to settled-bank revenue until the Payment becomes authoritatively successful. A pending or unknown Refund is reported as outstanding and does not reduce successful Refund totals.
7. Cancelled paid Orders remain in gross settlement and Refund facts; cancellation status never removes revenue by itself. Remakes are operational counts/cost evidence only and never new sales.
8. Finalization stores an immutable source cutoff, source counts, totals, blocker-free assertion, source fingerprint, actor, and time. Reload returns the same report.
9. A finalized day is never reopened or edited. A later proven fact creates a linked correction Closing revision that supersedes the prior report for management presentation while retaining both reports and all source facts. Final correction/release remains Owner-only.
10. Reports and their source references are retained as financial/audit history. No legal retention period or statutory-report status is asserted; qualified external policy remains required.

### Alternatives rejected

- Finalizing with unresolved financial outcomes was rejected because totals would claim false certainty.
- Editing/reopening a finalized day was rejected because it weakens history.
- Building a general ledger or statutory tax report was rejected as outside Stage B and unsupported by qualified facts.

### Rationale, risks, and impact

The provisional/final split lets operations inspect the day without concealing blockers. The risk of delayed bank or payout evidence crossing the cutoff is handled through retained outstanding cases and an immutable correction revision. Implementation requires a Reporting context that reads explicit Application projections/contracts from source contexts and never becomes transaction authority.

## 9. Implementation and acceptance evidence

The selected policies have been implemented for B-01 through B-05 in the Stage B source branch. The [Stage B Completion Report](../development/after_four_stage_b_completion_report.md) is the evidence register for migrations, domain/application/request/browser coverage, concurrency controls, Branch isolation, restart/reload recovery, migration safety, residual Identity activation work and PR status.

Source completion does not grant operational or Production acceptance. An absent real beneficiary/QR artifact, external Refund provider, normal workforce MFA activation path, qualified tax determination, Production configuration, physical operating rehearsal or Final Operational Acceptance remains an external, cross-program or operational gate and must not be represented as implemented evidence.
