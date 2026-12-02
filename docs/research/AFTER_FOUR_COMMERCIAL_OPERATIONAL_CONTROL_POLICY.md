# AFTER FOUR — First-branch operational control policy

**Document status:** ACTIVE

**Decision date:** 2026-12-03

**Authority:** Autonomous Acting Product & Commercial Owner delegation

**Implementation state:** `INTERNAL_CONTROL_FOUNDATION_COMPLETE__APPLICATION_RUNTIME_NOT_AUTHORIZED_OR_CHANGED`

**Actual controlled Operating Days assessed:** 0

**Commercial Milestone A:** `NOT_COMPLETE`

## 1. Boundary

This policy defines the minimum viable control model for one small Owner-operated café Branch. It is a review and implementation specification, not an activated workflow. It creates no Cash Session, Payment confirmation, Refund, cancellation, Discount, correction, report, user capability or external message. The canonical Owner Decision Baseline and context-owned state machines remain authoritative where they already decide an outcome.

The model preserves explicit actor, Branch, event time, reason, source evidence, prior-state identity and policy version. Confirmed history is corrected by linked events, never edited in place. Missing authority or evidence holds the action; silence, elapsed time, acknowledgement and operational pressure grant nothing.

## 2. Delegated control decisions

### `AF-COM-DEC-OPS-01` — Cash opening, custody and close

Use one shared physical drawer and the Owner-confirmed 2,000,000 VND Operating Day float. Each Cash Session requires a named Branch-scoped accountable actor, expected carried balance, observed opening count and evidence before opening. Any opening shortage or other nonzero variance is recorded and the Owner is notified; it is never normalized by an automatic reset or top-up. Shift change does not transfer custody automatically. Handover evidence contains outgoing actor, incoming actor, count, variance, reason and acknowledgement; refusal or disagreement escalates to the Owner, while detailed post-escalation disposition remains unresolved. Acknowledgement is not approval or Session close. Close records immutable expected cash, observed count and variance. A nonzero variance always enters discrepancy review; no tolerance is inferred.

### `AF-COM-DEC-OPS-02` — reconciliation, discrepancy and post-close correction

Reconcile each Cash Session and Operating Day before Cash-dependent facts become authoritative reporting inputs. Every discrepancy records reason, investigator activity and Owner notification; only the Owner dispositions it. Closed totals never reopen or change. A later correction is a linked immutable Cash Transaction and requires the still-unresolved exact capability/authority before runtime implementation. Until disposition and evidence sufficiency are accepted, the period remains `HELD_FROM_AUTHORITATIVE_REPORTING`.

### `AF-COM-DEC-OPS-03` — bank-transfer verification and payment correction

The initial bank-transfer direction remains manual: an authorized Branch operator compares the expected Order identity/amount against attributable bank evidence and explicitly confirms or rejects it. A speaker alert, screenshot, customer statement or acknowledgement is not settlement authority. Mismatch is rejected by default; unknown outcome is reconciled under the same attempt identity without a replacement charge. Payment corrections are linked events and never rewrite the original receipt or Payment Attempt.

### `AF-COM-DEC-OPS-04` — Refund, cancellation and Order correction

Refund approval is Owner-only and distinct from execution. If the Owner is unavailable, an otherwise eligible request stays pending and unexecuted under `WS-REFUND-01`. Cancellation retains the confirmed Staff-before-Preparation / Owner-after-start authority boundary, reason and audit; it neither authorizes nor executes a Refund. Completed Orders use the separate exception path. Any revenue effect requires an explicit attributable Refund or full cancellation-reversal event. Order correction preserves the confirmed sold snapshot and uses a linked correction/exception record.

### `AF-COM-DEC-OPS-05` — Discount and exception authority

No manual Price override, ad-hoc Discount or unapproved Promotion rule is enabled by this policy. A Discount may enter authoritative reporting only when the confirmed Order snapshot carries the exact approved rule/version, amount, actor/system origin and evidence. Missing rule or authority fails closed. Operational exceptions require a stable case ID, owning context, accountable actor, reason, evidence, current disposition and next action; an exception cannot silently mutate another context's truth.

### `AF-COM-DEC-OPS-06` — report access, release and small-team fallback

Only the Owner issues an official report. Issuance does not grant read, export, delivery, recipient, retention or legal-hold authority; those remain unresolved and application runtime stays blocked. Draft internal calculations remain explicitly draft, Branch/period scoped and evidence-classified. In a small team the Owner may perform multiple operational steps only where existing policy permits it, but every actor/action remains explicit. The fallback never permits Expense self-approval, delegated Refund approval, silent Cash custody transfer or bypass of a missing capability.

## 3. Minimum control register

| Control | Required evidence | Fail-closed condition | Release condition |
|---|---|---|---|
| Operating Day | Branch, `Asia/Ho_Chi_Minh`, 00:00 cutoff, policy version | timezone/cutoff missing or conflicting | exact Branch-local period identity accepted |
| Cash open | drawer, Session, actor, expected carried balance, observed opening count, variance, float source, time | no capability/count/custody evidence; any nonzero opening variance; missing Owner notice | open only when expected and observed reconcile; otherwise `HELD` pending Owner disposition and separately approved exception-release preconditions |
| Cash movement | immutable ID, type, amount, actor, source link | Session not open or movement unsupported | context-owned command accepts exact evidence |
| Cash handover | outgoing actor, incoming actor, count, variance, reason, acknowledgement, Owner notice where discrepant | missing party/count; automatic custody transfer; refusal/disagreement not escalated | evidence retained; acknowledgement does not approve or close; unresolved case stays held |
| Cash close | expected, observed, variance, counter, time | incomplete count or unlinked movement | immutable close evidence; zero variance or discrepancy route |
| Discrepancy | case, amount, reason, evidence, Owner notification | any nonzero variance or missing notice | Owner disposition plus accepted correction/reconciliation evidence |
| Bank transfer | Order, expected amount, bank evidence, verifier, outcome | alert/screenshot/customer claim only; mismatch/unknown | authorized explicit match and immutable confirmation |
| Payment correction | original receipt/attempt, correction event, reason, actor | in-place edit, negative running balance or blind retry | linked correction and authoritative reconciliation |
| Refund | source Payment, request, amount, reason, Owner decision | no Owner approval; cumulative excess; unknown outcome | approved intent then separately authorized execution/result |
| Cancellation | Order/Preparation state, authorized actor, reason | wrong authority, automatic cancel or missing state | context-owned cancellation; Refund remains separate |
| Discount | approved rule/version, calculated amount, confirmed snapshot | manual override or missing rule/evidence | exact approved rule captured on Order |
| Order correction | source Order, exception/correction ID, reason, actor | rewrite of confirmed history | linked context-owned correction outcome |
| Report draft | Branch/period, source evidence, classifications, limitations | missing input, unresolved Cash facts or unsupported assurance | complete draft remains internal and labelled |
| Official report | exact draft digest, issuer, release decision, audience authority | non-Owner issuer or unresolved read/delivery authority | Owner issuance within separately authorized channel/scope |
| Evidence retention | stable IDs, append-only events, links, policy version | deletion, overwrite, orphan correction or missing provenance | retained according to later approved retention policy |
| Period close | complete reconciliations and exception inventory | open discrepancy/unknown Payment/required missing input | immutable close; no reopening, only linked later adjustment |

## 4. Accountability and separation

Cash, Payment, Ordering, Refund, Reporting and Audit keep their own truths. Integration uses explicit application contracts; one context never edits another context's persistence. Each sensitive command requires a trusted actor, Organization and Branch scope, effective role/capability, reason where required, idempotency identity and append-only audit evidence.

Practical first-branch separation is:

- the operator may prepare evidence and request an action;
- the Owner performs every Owner-reserved decision;
- execution remains a separate recorded step with its own authority;
- evidence acceptance and official report issuance remain separate conclusions; and
- where staffing cannot satisfy an approved separation, the action waits unless an existing Owner policy explicitly permits the same person to perform both named steps.

## 5. Period close, reopening and exception handling

Period close is a reporting/control conclusion, not a rewrite lock on external truth. It requires complete source lineage, Cash reconciliation, known Payment/Refund outcomes, discrepancy inventory and input classifications. An Unknown or missing required input remains visible and blocks the affected authoritative result.

A closed period is never reopened in place. Later verified facts create linked adjustments in their actual event period and retain the affected historical period reference. A corrected report, if later authorized, is a new version with predecessor digest, reason, actor, evidence and unchanged original artifact.

## 6. Explicit non-guarantees

- No Cash, bank, Refund, cancellation, Discount, reporting or correction runtime exists because of this document.
- No Cash capability assignment, post-close correction authority, report-read scope, retention schedule or external-delivery scope is decided here where the Owner baseline keeps it deferred.
- No bank account, QR provider, transaction, reconciliation, operating result or actual control performance is evidenced.
- No legal, tax, accounting, privacy, employment, food-safety or regulatory compliance conclusion is made.
- No external contact, procurement, spending, physical trial or professional engagement is authorized.

Costing remains 0/52 verified and 0/52 calculable. Commercial Milestone A remains `NOT_COMPLETE`.
