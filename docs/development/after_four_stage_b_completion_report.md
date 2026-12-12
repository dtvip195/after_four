# AFTER FOUR Stage B Completion Report

**Document status:** ACTIVE

**Implementation state:** `STAGE_B_PARTIALLY_COMPLETE_AND_DRAFT_PR_CREATED`

**Date:** 2026-12-12 (Asia/Tokyo)

**Branch:** `feat/stage-b-financial-operations`

**Base:** `development` at `ce5fc52d09a170251c7df6d7724011aa01473773`

**Draft PR:** [#204](https://github.com/dtvip195/after_four/pull/204)

## 1. Executive verdict

Stage B is partially complete. B-03 now has a fail-closed, Branch/Order-scoped beneficiary-instruction contract and staff-facing UI, while B-04 has a durable two-step manual Refund flow that persists execution intent before evidence-backed completion. No real bank details, QR artifact, external payment/refund provider or Production capability was activated.

B-01, B-02 and B-05 remain inactive because the canonical Launch Readiness Plan explicitly requires unresolved Owner decisions before their source implementation or terminal runtime. This program authorization permits implementation but does not define those missing policies. Creating capabilities, consequence matrices or report-release rules in code would invent Owner decisions.

## 2. Preflight and Git baseline

- Original repository: `/Users/tad/project/after_four`
- Original and remote branch: `development`
- Verified local and `origin/development` HEAD: `ce5fc52d09a170251c7df6d7724011aa01473773`
- Verified PR #202 and #203 merge history at the base.
- Dedicated worktree: `/Users/tad/project/after_four-stage-b`
- Dedicated branch: `feat/stage-b-financial-operations`
- Draft PR: `#204`, targeting `development` without merge or deployment.
- Worktree started clean. No user changes were copied from another worktree.
- No merge, deploy, Production access or shared Development database mutation occurred.

## 3. Workstream results

### B-01 — Cash Session and drawer custody: BLOCKED

No Cash Session aggregate, migration, API, capability or UI was created. The canonical owner is Cash & Finance, not Payments. `LR-OD-02` remains `PROPOSED_NOT_APPROVED` for exact Open/Count/Handover/Close capabilities and delegation/emergency behavior. `LR-OD-03` remains `BLOCKED` for discrepancy classes, correction authority, handover disagreement and report release. The Launch Readiness Plan states these decisions are required before Cash Session implementation/runtime.

Existing confirmed facts—one shared drawer, 2,000,000 VND Operating-Day float, carry across shifts, no automatic top-up, immutable counts and zero inferred discrepancy tolerance—were preserved but not converted into an incomplete state machine.

### B-02 — cancellation, void, remake and closure: BLOCKED

No cancellation/remake route or state mutation was added. `LR-OD-04` remains `BLOCKED` for the H1 consequence matrix covering unpaid, paid/pre-start, post-start and completed cases. Payment/Refund and Preparation histories remain independent and immutable; no Order status can claim that a paid Order was refunded.

### B-03 — Owner-bank instructions and manual verification: PARTIAL

Implemented:

- Payments Application query `GetBankTransferInstructions`.
- Explicit Orders Application adapter; no foreign Infrastructure access.
- Exact Branch/Order scope and existing `pos.payments.read` authorization.
- Environment-backed configuration keyed by Branch UUID through `AFTER_FOUR_BANK_TRANSFER_BENEFICIARIES_JSON`.
- Strict JSON size, field, whitespace and control-character validation.
- `configuration_required`, `ready`, `payment_already_settled` and `order_not_eligible` states.
- No beneficiary exposure after Payment settlement.
- Transfer amount and reference sourced from authoritative Order/Payment facts.
- Staff-facing Vietnamese UI that states display/customer claims do not prove receipt.
- QR is explicitly `null`; no QR library, fake artifact or destination was added.
- Existing exact bank-observation, duplicate/reference mismatch, reconciliation, recovery and audit contracts remain authoritative.

Still blocked:

- Real Owner-approved bank name, account holder and account number.
- Approved QR artifact/generation contract.
- `LR-OD-05` observer/reviewer, secure-display and late/unknown escalation decisions.
- Beneficiary-context persistence on bank evidence and an operating rehearsal with the real destination.

The configuration is absent by default. Test values exist only inside isolated automated tests and are not runtime defaults.

### B-04 — durable Refund execution: IMPLEMENTED FOR MANUAL PATH

Implemented:

- Manual cash/bank Refund execution without evidence now records `pending` with `manual_execution_pending`.
- Migration `20261212010000_enable_manual_refund_execution_intents` extends the database CHECK and protected `payment_record_refund_execution` function.
- Pending intent does not change `payments.refunded_amount` or claim payout success.
- UI separates **Bắt đầu thực thi** from **Xác nhận đã hoàn tiền**.
- `execution_pending` is marked as requiring intervention and survives reload/restart recovery.
- Successful manual completion still requires a SHA-256 evidence digest; bank completion also requires an external reference.
- Operators enter an evidence reference, not an internal digest. Web Crypto hashes it in the browser; raw evidence text is not sent to the API.
- Evidence/reference fields are cleared when switching Refunds, creating a new Refund or completing confirmation, preventing stale proof from carrying into another payout; unknown-outcome retries retain their inputs.
- Provider-pending UI does not expose a fake success action or blindly resend an external payout.
- Existing authorization, idempotency, append-only attempts, protected SQL transition, audit events and Payment balance enforcement remain in force.

Limitations:

- No external Refund provider is approved/configured, so provider acceptance/rejection and real external-payout deduplication cannot be accepted.
- A manual operator remains responsible for verifying that the external cash/bank payout actually occurred before confirmation.
- The migration is intentionally irreversible because a rollback could invalidate immutable manual-intent history.

### B-05 — daily closing and management reporting: BLOCKED

No daily-close aggregate, report finalization, report release, Telegram delivery or reporting UI was added. B-05 depends on B-01 Cash facts and B-02 cancellation/remake facts, and `LR-OD-03` still blocks authoritative report release and discrepancy disposition. Existing Commercial read-only validators were not misrepresented as a daily close.

The approved `00:00 Asia/Ho_Chi_Minh` first-Branch cutoff remains unchanged. No shift timing, allocation, accounting journal, tax or profit availability was inferred.

## 4. Architecture and dependency decision

- Payments owns beneficiary instructions, reconciliation and Refund execution.
- Orders is consumed only through an explicit Application contract adapter.
- Presentation calls composition roots only; it does not access persistence or use cases directly.
- Existing Refund and Payment state machines were extended, not duplicated.
- Cash & Finance remains the future owner of Cash Session/Transaction.
- Reporting remains a consumer and was not turned into a transaction authority.

Gem-first review: JSON parsing and SHA-256 use locked Ruby/Rails standard capabilities; browser hashing uses Web Crypto. No new gem or frontend package was justified. A QR dependency was not added because no approved QR payload/artifact exists and adding a UI/runtime library without that contract would be speculative.

## 5. Database and migration safety

- New migration: `20261212010000_enable_manual_refund_execution_intents`.
- `db/structure.sql` contains only the new function branch, CHECK clause and migration ledger entry; PostgreSQL 18 dump-format churn was removed.
- Empty migration chain, `structure.sql` load and migration/structure semantic equivalence pass.
- Stateful RSpec and browser tests used invocation-owned PostgreSQL 18.7 disposable databases only.
- Full backend invocation evidence: `b1ef58190318360c8c3889631929afe30641aeb12b049e9477cebe9d70b4edf4`.
- Full browser invocation evidence: `abbd5c18c095d2c88d94909f5426f76e6da4457e6bc4219b91b26cfaa0545830`.
- `after_four_development`, its volumes and historical Prices were not written.
- Production was not accessed.
- Migration was not applied to Development or Production.

## 6. Authorization and audit behavior

- Bank instructions require authenticated exact-Branch `pos.payments.read` authorization.
- Invalid configuration returns safe `bank_transfer_configuration_invalid`; missing Branch configuration returns `configuration_required` without invented data.
- Bank evidence/approval continues to use `pos.payments.bank.observe` and `pos.payments.reconciliation.approve` with existing audit evidence.
- Refund request, Owner approval and execution continue to use their exact capabilities and action-bound assurance rules.
- Manual intent and success/failure are separate immutable execution attempts and audit events.
- Branch Staff cannot elevate into Owner Refund approval.

## 7. Acceptance scenarios

| # | Scenario | Result | Evidence / blocker |
|---:|---|---|---|
| 1 | Authorized Staff opens Cash Session | BLOCKED | `LR-OD-02` capability assignment. |
| 2 | Opening float persists | BLOCKED | B-01 source implementation prohibited pending `LR-OD-02/03`. |
| 3 | Cash Order attributed to session | BLOCKED | No approved Cash Session runtime. |
| 4 | Cash totals update once | BLOCKED | No Cash ledger/session. |
| 5 | Cash payout updates expected cash once | BLOCKED | No Cash ledger/session. |
| 6 | Duplicate cash movements prevented | BLOCKED | No Cash movement contract. Existing Payment/Refund idempotency still passes. |
| 7 | Concurrent session openings resolve | BLOCKED | No approved Open authority/state machine. |
| 8 | Handover attributable | BLOCKED | `LR-OD-02/03`. |
| 9 | Physical count recorded | BLOCKED | `LR-OD-02`. |
| 10 | Variance remains visible | BLOCKED | `LR-OD-03`. |
| 11 | Closed session rejects movement | BLOCKED | Close authority/recovery unresolved. |
| 12 | Cross-Branch Cash isolation | BLOCKED | No Cash runtime to exercise. |
| 13 | Approved beneficiary displayed | BLOCKED | Mechanism passes with test fixture; real Owner values absent. |
| 14 | QR/reference targets approved beneficiary/Order | BLOCKED | Order reference is authoritative; real beneficiary and QR artifact absent. |
| 15 | Customer claim does not settle | PASS | Request/domain specs and full POS E2E. |
| 16 | Authorized operator verifies bank credit | BLOCKED | Owner path passes; exact Staff observer assignment awaits `LR-OD-05`. |
| 17 | Payment attributed to correct Order | PASS | Bank reconciliation request/E2E coverage. |
| 18 | Duplicate bank reference flagged | PASS | `pos_payment_operations_spec` duplicate/conflict cases. |
| 19 | Wrong amount/reference safe | PASS | Under/over/duplicate/conflict classifications fail closed. |
| 20 | Delayed/unmatched recoverable | PASS | Payment recovery specs and UI. |
| 21 | Cross-Branch evidence inaccessible | PASS | Branch isolation request coverage. |
| 22 | Refund request/approval authorized | PASS | Existing policy plus request/E2E coverage. |
| 23 | Execution intent persisted | PASS | New pending attempt migration, request and E2E coverage. |
| 24 | Duplicate execution prevents external payout duplication | BLOCKED | Database intent/result idempotency passes; no external provider/manual payout fence can prove external deduplication. |
| 25 | Timeout after external acceptance recovers safely | BLOCKED | API-acceptance recovery passes; no external provider acceptance contract exists. |
| 26 | Failure accurately displayed | PASS | Failed attempt/recovery/UI coverage. |
| 27 | Unknown outcome recoverable | PASS | `execution_pending`, reload/restart and timeout E2E coverage. |
| 28 | Successful Refund has evidence | PASS | DB constraint, gateway and request coverage for supported manual path. |
| 29 | Unauthorized user cannot approve/execute | PASS | capability and Branch Staff elevation coverage. |
| 30 | Unpaid Order cancellation | BLOCKED | `LR-OD-04`. |
| 31 | Paid status change cannot imply Refund | PASS | No cancel route; Payment/Refund truth remains independent and protected. |
| 32 | Paid cancellation coordinates finance | BLOCKED | `LR-OD-04`. |
| 33 | Preparation owns cancellation | BLOCKED | consequence matrix absent; no cross-context mutation added. |
| 34 | Started/completed item exception | BLOCKED | `LR-OD-04`. |
| 35 | Remake avoids duplicate charge | BLOCKED | remake contract not approved. |
| 36 | Concurrent cancellation/Refund safe | BLOCKED | Refund concurrency passes; cancellation half absent. |
| 37 | Original histories preserved | BLOCKED | Existing histories are immutable, but cancellation workflow cannot be exercised. |
| 38 | Closure waits for resolution | BLOCKED | closure matrix absent. |
| 39 | Daily report reflects completed Orders | BLOCKED | B-05 not authorized to finalize without dependencies. |
| 40 | Cash totals reconcile | BLOCKED | B-01 absent. |
| 41 | Only verified bank credits counted | BLOCKED | Payment truth exists; no daily report exists. |
| 42 | Refund totals by status | BLOCKED | Refund facts exist; no daily report exists. |
| 43 | Cancel/remake not double-counted | BLOCKED | B-02 absent. |
| 44 | Variance/outstanding cases visible | BLOCKED | Cash variance/report release absent. |
| 45 | Historical report reload | BLOCKED | no report persistence. |
| 46 | Cross-Branch report isolation | BLOCKED | no report endpoint. |
| 47 | Totals trace to sources | BLOCKED | no complete source set/report. |
| 48 | Timezone/business boundary correct | BLOCKED | cutoff is approved; daily report runtime absent. |
| 49 | Draft recovery intact | PASS | full RSpec and Playwright. |
| 50 | Reconciliation recovery intact | PASS | focused/full RSpec and Playwright. |
| 51 | Refund recovery intact | PASS | focused/full RSpec and Playwright. |
| 52 | Order/Payment invariants intact | PASS | full backend suite. |
| 53 | Preparation invariants intact | PASS | full backend and browser suites. |
| 54 | Identity/Branch authorization intact | PASS | full backend and browser suites. |
| 55 | No Stage A regression | PASS | full backend and browser suites. |
| 56 | No POS-2A B2/deferred runtime activated | PASS | architecture route/dependency allowlists and diff review. |

Summary: 21 PASS, 35 BLOCKED, 0 FAIL, 0 NOT_RUN.

## 8. Validation evidence

| Check | Result |
|---|---|
| Focused Payments/reads RSpec | 46 examples, 0 failures; seed 1202. |
| Full backend RSpec | 1,249 examples, 0 failures; seed 1208; 89.21% line / 66.29% branch coverage. |
| Migration/architecture failure rerun | 35 examples, 0 failures; seed 1203. |
| Full Playwright | 45 discovered; 44 passed, 1 intentional skip; real Rails API and disposable DB. |
| TypeScript | `npm run typecheck` passed. |
| oxlint | `npm run lint` passed without warnings. |
| Vite production build | 2,386 modules transformed; passed. |
| RuboCop | 1,153 files; 0 offenses. |
| Packwerk validate/check | 1,135 files; valid, 0 offenses, 0 stale violations. |
| Zeitwerk | `All is good!` |
| Brakeman 8.1.1 | 0 warnings, 0 errors. |
| Bundler Audit | 1,464 advisories loaded; no vulnerabilities. |
| Migration/structure safety | Empty chain, structure load and semantic equivalence passed. |
| `git diff --check` | Passed on the final implementation and report diff before commit. |

One first full-suite run found six expected characterization failures because the new route, adapter and migration were not yet in exact allowlists. The allowlists were updated and the final full run passed. A later stress run that executed the full backend and browser suites concurrently produced one transient refund-authority failure in the PostgreSQL provisioning example. That example passed immediately in isolation, and the full backend suite then passed alone with a different seed; no code was changed to suppress it. The host's unversioned Node 25 binary was broken by a missing Homebrew `simdjson` dylib; all frontend verification used the repository-required Node 24.22.1 without modifying the host installation.

## 9. Changed capability paths

- Payments Application contracts/ports/query for bank-transfer instructions.
- Payments Orders adapter and environment configuration adapter.
- Payments controller, presenter, composition and Branch-scoped route.
- Refund execution adapter, Domain recovery policy, migration and `structure.sql`.
- POS payment API/hook/workspace, bank-instruction card and two-step Refund card.
- Disposable full-stack browser runner.
- Focused unit, request, architecture, migration and browser coverage.
- Backend/frontend runbooks and this report.

## 10. Explicit exclusions

- No Cash Session/Cash Transaction implementation.
- No cancellation/remake/closure implementation.
- No daily-close/final report implementation.
- No real bank details or QR.
- No external bank/refund provider integration.
- No split/partial tender, general ledger, tax, Inventory, Stage C/D/E or POS-2A B2.
- No Production configuration, deployment, migration or data operation.

## 11. Required Owner/external decisions

1. Approve `LR-OD-02`: exact Branch-scoped Cash Open/Count/Handover/Close capabilities, delegation/revocation and emergency behavior.
2. Approve `LR-OD-03`: discrepancy classes, correction initiator/approver, handover disagreement and authoritative report release.
3. Approve `LR-OD-04`: unpaid/paid/preparation/remake/closure consequence matrix.
4. Approve `LR-OD-05`: exact beneficiary and QR artifact, secure display, observer/reviewer, late/unknown escalation and provider threshold.
5. Supply real beneficiary data through an authorized secret/configuration channel; do not commit it.
6. Name and authorize an external Refund provider if automatic bank Refund execution is required.

## 12. Recommendation

Review this Draft PR as a safe Stage B partial. The next action is an Owner decision packet for `LR-OD-02` through `LR-OD-05`, starting with Cash authority/discrepancy and the cancellation consequence matrix. Do not start Stage C/D/E. After those decisions, resume B-01/B-02, then build B-05 from their authoritative facts.
