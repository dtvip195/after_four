# AFTER FOUR Stage B Completion Report

**Document status:** ACTIVE

**Final program status:** `STAGE_B_PARTIALLY_COMPLETE_AND_PR_UPDATED`

**Technical implementation:** B-01 through B-05 implemented and locally verified

**Operational acceptance:** NOT GRANTED

**Date:** 2026-12-13 (Asia/Tokyo)

**Owner delegation date:** 2026-12-12 (Asia/Tokyo)

**Branch:** `feat/stage-b-financial-operations`

**Base:** `development` at `ce5fc52d09a170251c7df6d7724011aa01473773`

**Draft PR:** [#204](https://github.com/dtvip195/after_four/pull/204)

## 1. Executive verdict

The complete internal Stage B policy package has been decided under the Owner's explicit delegation and implemented as one financial and operational control system. B-01 Cash Session, B-02 cancellation/remake, B-03 manual bank verification, B-04 controlled manual Refund execution, and B-05 Daily Closing now have source, PostgreSQL constraints, Branch-scoped APIs, frontend workflows, audit evidence and disposable-database acceptance coverage.

The final program status remains `STAGE_B_PARTIALLY_COMPLETE_AND_PR_UPDATED`, and PR #204 remains Draft, because implementation completion is not the same as launch acceptance:

- normal Owner and Branch Manager business-session MFA enrollment/assurance activation remains an existing `LR-A03` Identity gate; the automated full-stack suite must grant action-bound assurances through a non-Production test helper;
- real beneficiary/account/QR facts have not been supplied and remain fail closed;
- no external Refund provider is approved or configured; only the selected evidence-backed manual path is implemented;
- physical cash/bank operating rehearsal, representative load/failure/restore evidence, Final Operational Acceptance and Production Authorization do not exist.

No new Identity architecture was introduced to conceal the first gate. No real bank destination, provider result, legal conclusion or operational rehearsal was fabricated.

## 2. Delegated Owner decisions

The active [Stage B Delegated Owner Decisions](../architecture/after_four_stage_b_delegated_owner_decisions.md) records the exact choices, alternatives and rationale. The decisions were made by Codex under the Owner's delegation granted on 2026-12-12; the record does not claim a separate human review or signature for each choice.

| Decision | Final status | Selected first-Branch policy |
|---|---|---|
| `LR-OD-02` | `DELEGATED_OWNER_DECISION_APPROVED` | One shared drawer; one active custody Session; Staff routine open/count/handover; Manager/Owner ordinary close; Owner exceptional authority. |
| `LR-OD-03` | `DELEGATED_OWNER_DECISION_APPROVED` | Every nonzero variance remains visible; no tolerance/write-off; Owner disposition and linked corrections; immutable history. |
| `LR-OD-04` | `DELEGATED_OWNER_DECISION_APPROVED` | Stage-aware cancellation, separate Refund truth, Preparation fence/consequence, explicit no-charge remake and guarded closure. |
| `LR-OD-05` | `DELEGATED_OWNER_DECISION_APPROVED_WITH_EXTERNAL_CONFIGURATION_GATE` | Manual authoritative bank observation, observer/reviewer separation, unique reference, fail-closed mismatch/unavailable behavior. |
| Manual Refund | `DELEGATED_OWNER_DECISION_APPROVED` | Persist intent before payout; approver/executor separation; evidence-backed completion; no blind retry after unknown outcome. |
| Daily Closing | `DELEGATED_OWNER_DECISION_APPROVED` | `Asia/Ho_Chi_Minh`, configurable cutoff, provisional review, Owner-only finalization, immutable correction revisions. |

Existing equal-Owner governance, Owner-only Refund approval, Staff/Manager MFA semantics, immutable financial history, accepted ADRs and external/legal boundaries remain unchanged.

## 3. B-01 — Cash Session and drawer custody

**Implementation result:** COMPLETE IN SOURCE

Implemented:

- Cash Management Domain, Application ports/use cases, Infrastructure persistence and Presentation adapters under the accepted Layered DDD direction.
- One stable `SHARED` drawer per Branch and a partial unique constraint that permits only one active Session.
- Approved 2,000,000 VND first-Session float and prior accepted closing count for successor Sessions.
- Immutable opening/closing/handover/forced-close counts, movements, discrepancies, dispositions and actor evidence.
- Customer cash receipt and successful cash Refund integration exactly once by stable source identity.
- Owner-approved top-up/correction plus separate execution by the current custodian; top-up/correction never becomes revenue.
- Count, zero-tolerance variance, Owner disposition, ordinary close, Owner forced close and post-force-close disposition.
- Named outgoing/incoming handover with different actors and a successor Session.
- Branch isolation, serializable transactions, database uniqueness, replay binding and conflict-safe idempotency.
- Canonical decimal-string money transport, including values above JavaScript's safe-integer range.
- `/cash` workflow with loading, unavailable, active-custody, count, discrepancy, handover and recovery states.

The system never rewrites an earlier movement or count to make the drawer balance.

## 4. B-02 — cancellation, Preparation consequence, remake and closure

**Implementation result:** COMPLETE IN SOURCE

Implemented:

- Orders-owned durable cancellation cases and append-only operational case events.
- Unpaid/pre-start cancellation without an unnecessary Refund.
- Paid and post-start cancellation that preserves Payment truth and creates a separate Refund obligation rather than claiming payout success.
- Serializable Order/case orchestration and a Preparation cancellation fence so cancellation and Preparation start cannot both win silently.
- Queued cancellation, in-progress waste and completed customer-exception consequences without deleting or reopening Preparation history.
- Explicit `PreparationRemake` replacement-work records linked to the original item/case; no replacement Order and no customer charge.
- Owner approval for post-start/completed exceptions; bounded request/approval/queue/complete idempotency.
- Closure guards for unknown Payment outcomes, open reconciliation, incomplete Refunds, and outstanding remakes.
- KDS read projection excludes fenced queued/in-progress work while preserving completed history and raw immutable records.
- Operational recovery UI integrated into the Orders workspace.

Cancellation, Payment reversal, Refund, Preparation consequence, remake and case closure remain distinct facts.

## 5. B-03 — manual bank-transfer verification

**Implementation result:** COMPLETE IN SOURCE; REAL CONFIGURATION BLOCKED

Implemented:

- Branch-specific beneficiary configuration boundary with strict field/size/control-character validation and no committed default.
- Server-authoritative amount and Order reference; QR remains `null` until an approved real artifact exists.
- Beneficiary configuration version and digest persisted with reconciliation evidence without persisting the configuration secret.
- Actual incoming-credit observation requirements: amount, currency, bank reference, observed time, observer and evidence digest.
- Database-enforced observer/reviewer separation.
- Unique transaction-reference handling plus mismatch, duplicate, delayed and unmatched reconciliation states.
- Customer screenshot, customer-entered reference or UI display never proves settlement.
- Bank-source unavailable behavior leaves the Payment unresolved and Preparation undispatched.

Automated tests inject an obviously disposable beneficiary only into the invocation-owned test runtime. Real customer collection remains fail closed until the Owner supplies valid beneficiary/account/QR facts through an authorized configuration channel and completes an operating rehearsal.

## 6. B-04 — controlled manual Refund execution

**Implementation result:** COMPLETE FOR THE APPROVED MANUAL PATH

Implemented:

- Existing Payments/LR-A04 Refund state machine extended rather than duplicated.
- Durable manual intent before cash or bank payout.
- Existing Owner approval retained; approver and executor must be different actors in Ruby and PostgreSQL.
- Cash execution additionally requires the current custodian or an Owner recovery actor.
- Manual success requires immutable evidence; bank success also requires an external reference.
- A successful cash Refund appends one cash outflow; retry/replay cannot append another.
- Pending/unknown execution blocks a new payout attempt until the same intent is reconciled.
- Failed, pending, unknown and successful attempts remain visible across reload and restart.
- Browser timeout after server acceptance recovers authoritative status without blindly repeating payout.

No automated bank payout is claimed. Physical/manual payout accuracy still depends on the approved two-person procedure and rehearsal.

## 7. B-05 — Daily Closing and management reporting

**Implementation result:** COMPLETE IN SOURCE

Implemented:

- Reporting Domain/Application/Infrastructure/Presentation boundaries and Branch-scoped `/daily-closing` UI.
- First-Branch `Asia/Ho_Chi_Minh` midnight boundary with strict Branch-specific cutoff configuration.
- Provisional preparation by Manager/Owner and Owner-only finalization.
- Finalization blockers for open Cash Sessions/discrepancies/handovers, unknown Payment attempts, open reconciliation, incomplete Refunds and open cancellation/remake cases.
- Totals projected from authoritative source records: settled sales, successful Refunds, cash/bank settlement, cash payout, top-up, expected/actual/variance, cancellation/remake and outstanding cases.
- Exact source references, counts, cutoff, source revision digest and source fingerprint persisted with each report.
- Every monetary total crosses the API as a canonical decimal-string `Money` value, avoiding JavaScript safe-integer loss.
- Immutable final reports and linked correction revisions; no reopening or editing of a finalized report.
- Cross-source cash reconciliation fails closed when Payment settlement and the immutable cash ledger disagree.

This is a management close, not a general ledger, tax filing, statutory invoice or profit report.

## 8. Architecture, authorization and dependency review

- Cash Management owns drawer/session/custody history; Payments supplies settlement/Refund facts through explicit integration contracts.
- Orders owns cancellation cases; Preparation owns cancellation consequences and remakes; Payments remains the sole financial outcome owner.
- Reporting consumes explicit source projections and cannot mutate transaction contexts.
- Cross-context Infrastructure assembly is confined to composition-root adapters; the contexts themselves do not reach into foreign Infrastructure.
- Audit writes are behind Application ports with Infrastructure adapters for Cash Management, Preparation and Reporting.
- Presentation routes all commands through Application use cases and trusted authorization contracts.
- Exact Branch scope, registered capability values and explicit actor authority are required; unknown/forged inputs fail closed.
- No new gem or frontend dependency was justified. Ruby/Rails JSON, SHA-256, PostgreSQL constraints and browser Web Crypto satisfy the demonstrated seams.
- Packwerk dependency manifests validate with strict root dependencies and no stale violations.

The existing business-authorization activation boundary remains explicit: ordinary Staff at the effective Branch can use the approved Staff subset without blanket Session MFA, while Owner and Branch Manager operations require their accepted Session assurance. Public enrollment/activation for those business assurances remains `LR-A03`, outside this Stage B decision delegation.

## 9. Database and migration status

Source head is `20261212014000`. The full migration chain and `structure.sql` were validated only in invocation-owned PostgreSQL 18.7 environments.

| Migration | Purpose | Source/disposable status |
|---|---|---|
| `20261212010000` | Durable manual Refund execution intents | UP in disposable chain |
| `20261212011000` | Cash Management foundation | UP in disposable chain |
| `20261212011100` | Cash recovery, forced close and authorized movement controls | UP in disposable chain |
| `20261212012000` | Cancellation/Preparation recovery foundation and database guards | UP in disposable chain |
| `20261212012100` | Remake completion evidence | UP in disposable chain |
| `20261212012200` | Cancelled Order/item invariant correction | UP in disposable chain |
| `20261212013000` | Beneficiary binding, actor separation and cash-refund custody | UP in disposable chain |
| `20261212014000` | Immutable Daily Closing revisions and source projection | UP in disposable chain |

The generated structure ledger contains all eight versions. Empty-chain migration, `structure.sql` load, migration/structure semantic equivalence, PostgreSQL security provisioning and protected-history checks pass. These irreversible migrations preserve financial evidence.

No migration was applied to `after_four_development`, another shared database or Production. No existing Docker volume or historical Development Price was changed.

## 10. Acceptance scenarios

The results below are technical acceptance in isolated test environments. A `PASS` that uses a disposable beneficiary or test-only assurance does not establish real bank configuration or Operational Acceptance.

| # | Scenario | Result | Evidence / qualification |
|---:|---|---|---|
| 1 | Authorized Staff opens Cash Session | PASS | Staff capability matrix plus Branch-scoped Cash API/use case. |
| 2 | Opening float persists | PASS | Repository/request/browser lifecycle and reload. |
| 3 | Cash Order attributed to Session | PASS | Settlement-to-cash adapter and integrated browser flow. |
| 4 | Cash totals update once | PASS | Stable source uniqueness and reconciliation projection. |
| 5 | Cash payout updates expected cash once | PASS | Refund cash-ledger integration. |
| 6 | Duplicate cash movements prevented | PASS | Unique source identity and bound replay/conflict tests. |
| 7 | Concurrent Session openings resolve | PASS | Partial unique active-Session constraint plus serializable repository and second-open coverage. |
| 8 | Handover attributable | PASS | Different outgoing/incoming actors and successor evidence. |
| 9 | Physical count recorded | PASS | Immutable opening/closing/handover/forced-close counts. |
| 10 | Variance remains visible | PASS | Domain/request tests; Owner disposition does not erase variance. |
| 11 | Closed Session rejects movement | PASS | state guard and protected source append. |
| 12 | Cross-Branch Cash isolation | PASS | concealed other-Branch request coverage. |
| 13 | Approved beneficiary displayed | PASS | disposable exact-Branch fixture; real configuration remains absent. |
| 14 | Transfer reference targets beneficiary/Order | PASS | server amount/reference and bound configuration digest; real QR remains gated. |
| 15 | Customer claim does not settle | PASS | reconciliation request/domain/browser coverage. |
| 16 | Authorized operator verifies bank credit | PASS | manual observation/review flow with test-only assurance; physical bank rehearsal pending. |
| 17 | Payment attributed to correct Order | PASS | reconciliation allocation coverage. |
| 18 | Duplicate bank reference flagged | PASS | duplicate/conflict request coverage and unique database identity. |
| 19 | Wrong amount/reference safe | PASS | under/over/reference mismatch remain reconciliation-required. |
| 20 | Delayed/unmatched recoverable | PASS | recovery read model and UI. |
| 21 | Cross-Branch evidence inaccessible | PASS | authorization/request isolation. |
| 22 | Refund request/approval authorized | PASS | exact capability and Owner approval coverage. |
| 23 | Execution intent persisted | PASS | database function, request and browser coverage. |
| 24 | Duplicate Refund execution prevented | PASS | stable attempt idempotency and one cash source movement; no provider claim. |
| 25 | Timeout after acceptance recovers safely | PASS | full browser timeout-after-acceptance scenario. |
| 26 | Failure accurately displayed | PASS | failed-attempt recovery/UI coverage. |
| 27 | Unknown outcome recoverable | PASS | pending/unknown state survives reload/restart and blocks blind retry. |
| 28 | Successful Refund has evidence | PASS | Ruby/PostgreSQL constraints and request coverage. |
| 29 | Unauthorized user cannot approve/execute | PASS | role/capability and Staff elevation tests. |
| 30 | Unpaid Order cancellation | PASS | request and full browser reload flow; no Refund created. |
| 31 | Order status cannot imply Refund | PASS | cancellation case and Payment/Refund truth stay separate. |
| 32 | Paid cancellation coordinates finance | PASS | Refund obligation and unresolved-finance closure guard. |
| 33 | Preparation owns cancellation consequence | PASS | fence/consequence adapter and immutable Preparation records. |
| 34 | Started/completed item exception | PASS | waste/customer-exception request coverage. |
| 35 | Remake avoids duplicate charge | PASS | explicit linked remake; no Order/Payment creation. |
| 36 | Concurrent cancellation/financial work safe | PASS | serializable case unit, locks, fence/unique constraints and existing Payment concurrency suite. |
| 37 | Original histories preserved | PASS | protected append-only source records and full migration checks. |
| 38 | Closure waits for resolution | PASS | financial and remake blocker coverage. |
| 39 | Daily report reflects completed Orders | PASS | exact source projection/request coverage. |
| 40 | Cash totals reconcile | PASS | mismatch explicitly fails closed. |
| 41 | Only verified bank credits counted | PASS | authoritative successful settlements only. |
| 42 | Refund totals by status | PASS | successful totals plus pending/unknown blockers. |
| 43 | Cancel/remake not double-counted | PASS | operational counts separate from sales/Refund facts. |
| 44 | Variance/outstanding cases visible | PASS | report blockers, totals and source references. |
| 45 | Historical report reload | PASS | immutable final report browser reload. |
| 46 | Cross-Branch report isolation | PASS | exact Branch authorization/projection. |
| 47 | Totals trace to sources | PASS | persisted source IDs/counts/digests/fingerprint. |
| 48 | Timezone/business boundary correct | PASS | configuration unit tests and report window persistence. |
| 49 | Draft recovery intact | PASS | full backend and browser suites. |
| 50 | Reconciliation recovery intact | PASS | full backend and browser suites. |
| 51 | Refund recovery intact | PASS | full backend and browser suites. |
| 52 | Order/Payment invariants intact | PASS | full backend plus migration/security suites. |
| 53 | Preparation invariants intact | PASS | full backend/browser and KDS read-model coverage. |
| 54 | Identity/Branch authorization intact | PASS | capability/adapter/request/browser suites; runtime assurance activation still a launch gate. |
| 55 | No Stage A regression | PASS | full backend/browser/frontend checks. |
| 56 | No POS-2A B2/deferred runtime activated | PASS | route/dependency allowlists and diff review. |

**Technical matrix:** 56 PASS, 0 FAIL, 0 NOT_RUN. This matrix does not grant the operational gates listed in §14.

## 11. Final validation evidence

| Check | Final result |
|---|---|
| Focused Stage B backend | 58 examples, 0 failures. |
| Full backend RSpec | 1,269 examples, 0 failures; seed 19605; 89.09% line / 65.88% branch coverage. |
| Architecture/migration/security | 90 examples, 0 failures; seed 39880. |
| Full Playwright | 49 discovered; 48 passed, 1 intentional Platform Administration skip; 2.6 minutes; real Rails API and disposable PostgreSQL. |
| TypeScript | `npm run typecheck` passed. |
| oxlint | `npm run lint` passed. |
| Vite production build | 2,392 modules transformed; passed. |
| RuboCop | 1,237 files; 0 offenses. |
| Packwerk | Validation successful; 1,219 files inspected; 0 offenses and 0 stale violations. |
| Zeitwerk | `All is good!` |
| Brakeman 8.1.1 | 80 checks; 0 warnings and 0 errors. |
| Bundler Audit | 1,464 advisories loaded; no vulnerabilities. |
| Migration/structure | Empty chain, structure load, semantic equivalence and security provisioning passed. |
| Browser viewport | Stage B workspaces fit phone, tablet and desktop fixtures. |

Every stateful backend and browser run used an invocation-owned PostgreSQL 18.7 cluster. The initial direct Packwerk invocation was refused by the repository test-database safety guard before analysis; rerunning both Packwerk commands through the disposable runner passed. This refusal is expected safety behavior and caused no shared database access.

## 12. Changed capability paths

- Cash Management context, composition, controllers, presenters, routes, migrations, request/domain tests and POS Cash UI.
- Orders cancellation Application contracts/use case and persistence; Preparation fence/consequence/remake contracts and persistence; operational recovery UI.
- Payments beneficiary configuration identity, reconciliation binding, observer/reviewer constraints, Refund separation/custody integration and recovery presentation.
- Reporting context, authoritative source projection composition, immutable Daily Closing persistence, API and UI.
- Identity POS capability registry/policy for the exact delegated Stage B actions.
- Disposable full-stack fixture/assurance/browser runner and architecture/security/migration acceptance coverage.
- Owner decision baseline, Stage B delegated decision record, Launch Readiness Plan, this completion report and Draft PR description.

## 13. Explicit exclusions

- No real beneficiary/account/QR data and no real bank observation.
- No automated bank feed or external Refund provider.
- No Expense workflow, general ledger, statutory accounting/tax report, COGS or profit statement.
- No Loyalty, Promotion, Inventory valuation, customer compensation automation or replacement sale for a remake.
- No split/partial tender, multi-drawer/till fleet, Stage C/D/E or POS-2A B2 activation.
- No Development/Production migration, Production configuration, deployment or data operation.
- No merge of PR #204.

## 14. Residual gates and next actions

1. Complete `LR-A03`: approve and implement the existing Identity/Workforce business-authenticator enrollment and Session assurance activation path for real Owner/Manager users and target devices. Stage B tests deliberately do not invent this architecture.
2. Supply the actual Branch beneficiary/account/approved QR artifact through an authorized secret/configuration channel, then rehearse exact, mismatch, duplicate, delayed and bank-unavailable scenarios.
3. Rehearse one full operating day with the physical shared drawer, named custodians, handover, variance, payout and Daily Closing evidence.
4. If automated Refund execution is desired, separately approve a provider and credentials; otherwise formally accept the controlled manual SOP.
5. Complete representative peak/failure/monitoring/backup/restore evidence and resolve the remaining Stage A/Launch Readiness gates.
6. Grant Final Operational Acceptance and Production Authorization separately. Neither is implied by this report or PR.

## 15. Final recommendation

Review PR #204 as the complete Stage B source implementation and keep it Draft while the Identity assurance, real bank configuration, physical rehearsal and broader launch gates remain open. Do not start normal sales, merge, migrate a shared database or deploy Production on the strength of isolated technical acceptance alone.
