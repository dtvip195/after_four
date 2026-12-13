# AFTER FOUR Stage B Completion Report

**Document status:** ACTIVE

**Final Stage B verdict:** `STAGE_B_COMPLETE`

**Operational readiness verdict:** `OPERATIONAL_ACCEPTANCE_PARTIAL`

**Technical implementation:** B-01 through B-05 implemented and technically accepted in isolated environments

**Date:** 2026-12-13 (Asia/Tokyo)

**Owner delegation date:** 2026-12-12 (Asia/Tokyo)

**Branch:** `feat/stage-b-financial-operations`

**Base:** `development` at `ce5fc52d09a170251c7df6d7724011aa01473773`

**Draft PR:** [#204](https://github.com/dtvip195/after_four/pull/204)

> Sections 1–15 preserve the earlier partial-completion baseline. The dated final closure in §16 supersedes those sections where status or evidence differs.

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
| 1 | Authorized Staff opens Cash Session | PASS | [Cash request acceptance](../../backend/spec/requests/cash_sessions_spec.rb) verifies capability and Branch scope. |
| 2 | Opening float persists | PASS | [Cash browser lifecycle](../../frontend/tests/e2e/pos-operations-real-api.spec.ts) verifies persistence across reload. |
| 3 | Cash Order attributed to Session | PASS | [Payment request acceptance](../../backend/spec/requests/pos_payment_operations_spec.rb) verifies settlement-to-cash attribution. |
| 4 | Cash totals update once | PASS | [Cash request acceptance](../../backend/spec/requests/cash_sessions_spec.rb) verifies stable source uniqueness. |
| 5 | Cash payout updates expected cash once | PASS | [Payment request acceptance](../../backend/spec/requests/pos_payment_operations_spec.rb) verifies Refund cash-ledger integration. |
| 6 | Duplicate cash movements prevented | PASS | [Cash request acceptance](../../backend/spec/requests/cash_sessions_spec.rb) verifies bound replay and conflict handling. |
| 7 | Concurrent Session openings resolve | PASS | [Cash concurrency acceptance](../../backend/spec/requests/cash_sessions_spec.rb) verifies one active Session. |
| 8 | Handover attributable | PASS | [Cash request acceptance](../../backend/spec/requests/cash_sessions_spec.rb) verifies distinct outgoing/incoming actors. |
| 9 | Physical count recorded | PASS | [Cash request acceptance](../../backend/spec/requests/cash_sessions_spec.rb) verifies immutable count facts; physical device use remains external. |
| 10 | Variance remains visible | PASS | [Cash Domain policy](../../backend/spec/domains/cash_management/domain/cash_session_spec.rb) and request acceptance preserve variance. |
| 11 | Closed Session rejects movement | PASS | [Cash Domain policy](../../backend/spec/domains/cash_management/domain/cash_session_spec.rb) rejects post-close movement. |
| 12 | Cross-Branch Cash isolation | PASS | [Cash request acceptance](../../backend/spec/requests/cash_sessions_spec.rb) conceals another Branch. |
| 13 | Approved beneficiary displayed | PASS | [Bank-instruction query acceptance](../../backend/spec/domains/payments/application/queries/get_bank_transfer_instructions_spec.rb) uses disposable exact-Branch facts; real configuration is absent. |
| 14 | Transfer reference targets beneficiary/Order | PASS | [Bank-instruction query acceptance](../../backend/spec/domains/payments/application/queries/get_bank_transfer_instructions_spec.rb) verifies amount/reference and configuration digest; the current UI does not render QR. |
| 15 | Customer claim does not settle | PASS | [Payment request acceptance](../../backend/spec/requests/pos_payment_operations_spec.rb) keeps claims non-settling. |
| 16 | Authorized operator verifies bank credit | PASS | [Payment request acceptance](../../backend/spec/requests/pos_payment_operations_spec.rb) verifies observation/review with test assurance; physical bank evidence is pending. |
| 17 | Payment attributed to correct Order | PASS | [Payment request acceptance](../../backend/spec/requests/pos_payment_operations_spec.rb) verifies exact allocation. |
| 18 | Duplicate bank reference flagged | PASS | [Payment request acceptance](../../backend/spec/requests/pos_payment_operations_spec.rb) verifies duplicate/conflict handling. |
| 19 | Wrong amount/reference safe | PASS | [Payment request acceptance](../../backend/spec/requests/pos_payment_operations_spec.rb) keeps mismatch reconciliation-required. |
| 20 | Delayed/unmatched recoverable | PASS | [Payment request acceptance](../../backend/spec/requests/pos_payment_operations_spec.rb) verifies recovery state. |
| 21 | Cross-Branch evidence inaccessible | PASS | [Payment request acceptance](../../backend/spec/requests/pos_payment_operations_spec.rb) verifies Branch isolation. |
| 22 | Refund request/approval authorized | PASS | [Refund request acceptance](../../backend/spec/requests/pos_payment_operations_spec.rb) verifies capability and Owner approval. |
| 23 | Execution intent persisted | PASS | [Refund request acceptance](../../backend/spec/requests/pos_payment_operations_spec.rb) verifies durable intent and browser reload. |
| 24 | Duplicate Refund execution prevented | PASS | [Refund concurrency acceptance](../../backend/spec/requests/pos_payment_operations_spec.rb) verifies one payout fact and one cash movement. |
| 25 | Timeout after acceptance recovers safely | PASS | [Real-API browser acceptance](../../frontend/tests/e2e/pos-operations-real-api.spec.ts) drops the accepted response and recovers without resubmission. |
| 26 | Failure accurately displayed | PASS | [Refund request acceptance](../../backend/spec/requests/pos_payment_operations_spec.rb) verifies failed-attempt recovery. |
| 27 | Unknown outcome recoverable | PASS | [Real-API browser acceptance](../../frontend/tests/e2e/pos-operations-real-api.spec.ts) verifies unknown state across reload. |
| 28 | Successful Refund has evidence | PASS | [Refund request acceptance](../../backend/spec/requests/pos_payment_operations_spec.rb) verifies immutable payout evidence. |
| 29 | Unauthorized user cannot approve/execute | PASS | [Real-API browser acceptance](../../frontend/tests/e2e/pos-operations-real-api.spec.ts) verifies Staff cannot elevate. |
| 30 | Unpaid Order cancellation | PASS | [Operational-recovery requests](../../backend/spec/requests/order_operational_recovery_spec.rb) and browser reload verify no Refund. |
| 31 | Order status cannot imply Refund | PASS | [Operational-recovery requests](../../backend/spec/requests/order_operational_recovery_spec.rb) keep cancellation and financial truth separate. |
| 32 | Paid cancellation coordinates finance | PASS | [Operational-recovery requests](../../backend/spec/requests/order_operational_recovery_spec.rb) verify the Refund obligation and closure guard. |
| 33 | Preparation owns cancellation consequence | PASS | [Operational-recovery requests](../../backend/spec/requests/order_operational_recovery_spec.rb) verify immutable fence/consequence records. |
| 34 | Started/completed item exception | PASS | [Operational-recovery requests](../../backend/spec/requests/order_operational_recovery_spec.rb) verify waste/customer-exception paths. |
| 35 | Remake avoids duplicate charge | PASS | [Operational-recovery requests](../../backend/spec/requests/order_operational_recovery_spec.rb) verify linked no-charge remake. |
| 36 | Concurrent cancellation/financial work safe | PASS | [Operational-recovery race](../../backend/spec/requests/order_operational_recovery_spec.rb) and [Payment concurrency](../../backend/spec/requests/pos_payment_operations_spec.rb) serialize outcomes. |
| 37 | Original histories preserved | PASS | [Operational-recovery requests](../../backend/spec/requests/order_operational_recovery_spec.rb) verify protected append-only sources. |
| 38 | Closure waits for resolution | PASS | [Operational-recovery requests](../../backend/spec/requests/order_operational_recovery_spec.rb) verify finance/remake blockers. |
| 39 | Daily report reflects completed Orders | PASS | [Daily Closing requests](../../backend/spec/requests/daily_closings_spec.rb) verify authoritative projection. |
| 40 | Cash totals reconcile | PASS | [Daily Closing requests](../../backend/spec/requests/daily_closings_spec.rb) fail closed on mismatch. |
| 41 | Only verified bank credits counted | PASS | [Daily Closing requests](../../backend/spec/requests/daily_closings_spec.rb) count successful authoritative settlements only. |
| 42 | Refund totals by status | PASS | [Daily Closing requests](../../backend/spec/requests/daily_closings_spec.rb) separate successful totals and unresolved blockers. |
| 43 | Cancel/remake not double-counted | PASS | [Daily Closing requests](../../backend/spec/requests/daily_closings_spec.rb) keep operational facts separate from sales. |
| 44 | Variance/outstanding cases visible | PASS | [Daily Closing requests](../../backend/spec/requests/daily_closings_spec.rb) persist blockers and source references. |
| 45 | Historical report reload | PASS | [Real-API browser acceptance](../../frontend/tests/e2e/pos-operations-real-api.spec.ts) reloads immutable revisions. |
| 46 | Cross-Branch report isolation | PASS | [Daily Closing requests](../../backend/spec/requests/daily_closings_spec.rb) verify exact Branch scope. |
| 47 | Totals trace to sources | PASS | [Daily Closing requests](../../backend/spec/requests/daily_closings_spec.rb) verify source IDs, counts, digest and fingerprint. |
| 48 | Timezone/business boundary correct | PASS | [Daily Closing requests](../../backend/spec/requests/daily_closings_spec.rb) verify persisted operating window. |
| 49 | Draft recovery intact | PASS | [Real-API browser acceptance](../../frontend/tests/e2e/pos-operations-real-api.spec.ts) reloads authoritative deep links. |
| 50 | Reconciliation recovery intact | PASS | [Payment request acceptance](../../backend/spec/requests/pos_payment_operations_spec.rb) verifies persisted recovery reads. |
| 51 | Refund recovery intact | PASS | [Real-API browser acceptance](../../frontend/tests/e2e/pos-operations-real-api.spec.ts) verifies reload and lost-response recovery. |
| 52 | Order/Payment invariants intact | PASS | [Order requests](../../backend/spec/requests/pos_order_operations_spec.rb) and [Payment requests](../../backend/spec/requests/pos_payment_operations_spec.rb) verify integrated invariants. |
| 53 | Preparation invariants intact | PASS | [Operational-recovery requests](../../backend/spec/requests/order_operational_recovery_spec.rb) and browser KDS acceptance preserve Preparation truth. |
| 54 | Identity/Branch authorization intact | PASS | [Authorization schema acceptance](../../backend/spec/integration/pos_authorization_schema_spec.rb) verifies capability and scope enforcement. |
| 55 | No Stage A regression | PASS | [Quality workflow](../../.github/workflows/quality.yml) and full backend/frontend/browser suites remain the regression gates. |
| 56 | No POS-2A B2/deferred runtime activated | PASS | [Architecture allowlist](../../backend/spec/architecture/pos_authorization_b2_dependency_spec.rb) verifies no deferred runtime activation. |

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

## 16. Final closure — 2026-12-13

### 16.1 Executive result

- Stage B software verdict: `STAGE_B_COMPLETE`.
- Operational readiness verdict: `OPERATIONAL_ACCEPTANCE_PARTIAL`.
- PR #204 is open and Ready for Review after all 10 applicable push/pull-request Quality checks passed on the technically accepted implementation head. Ready status does not authorize merge or deployment.
- The prior `STAGE_B_PARTIALLY_COMPLETE_AND_PR_UPDATED` result is retained above as historical evidence and is superseded for software capability by this closure.

The closure completes the missing workforce business WebAuthn flow, action-bound financial step-up, Owner business-user provisioning, encrypted/versioned beneficiary administration, deterministic concurrency fixes, peak/failure evidence, isolated backup/restore rehearsal, migration replay, and operator runbooks. It does not claim that a real bank destination, physical drawer, real staff shift, or Production environment was exercised.

### 16.2 Five workstreams

| Workstream | Final software result | Closure evidence | External limitation |
|---|---|---|---|
| B-01 Cash Session | COMPLETE | Shared drawer, single custody, 2,000,000 VND float, movements, count, handover, variance, disposition, forced close, exactly-once receipt/Refund attribution and closed-state guards pass request, concurrency and browser suites. | Physical drawer and named-operator rehearsal pending. |
| B-02 Cancellation/Remake | COMPLETE | Unpaid/paid cancellation, Preparation fencing/consequences, explicit no-charge remake, immutable source history and guarded closure pass backend/browser acceptance. | Physical service-recovery rehearsal pending. |
| B-03 Bank Transfer | COMPLETE AS A FAIL-CLOSED CAPABILITY | Branch/Order instructions, encrypted Owner-only versioned configuration, masking, digest/version binding, observer/reviewer separation, duplicate/mismatch/delayed recovery and stale/revoked configuration controls pass. | No real beneficiary/account/QR or bank-source observation exists, and the current UI deliberately does not render a scannable QR; collection remains disabled. |
| B-04 Refund | COMPLETE FOR CONTROLLED MANUAL PATH | Persisted intent, Owner approval, distinct executor, cash custody, evidence-backed completion, one-time attribution, timeout/unknown recovery and no-blind-retry behavior pass. | No external automated payout provider is configured or claimed. |
| B-05 Daily Closing | COMPLETE | `Asia/Ho_Chi_Minh` windows, provisional review, Owner finalization, immutable correction revision, exact source totals and blockers pass. | Physical end-of-shift reconciliation and Owner sign-off pending. |

### 16.3 Workforce security and action-bound step-up

- Owner business-access invitation now provisions the normal workforce identity plane without conflating Platform Root or Owner control-plane authentication with POS authentication.
- Business users can register a WebAuthn credential, establish canonical `identity.session.mfa`, sign in passwordlessly, and use `/security` for Session MFA renewal.
- Ordinary Staff at the effective Branch retains the approved non-blanket-MFA subset. Owner and Branch Manager Session MFA semantics remain in force.
- Sensitive Cash, Refund, cancellation/remake, bank observation/review, and Daily Closing commands request a fresh WebAuthn assertion bound to user, Session, action code, Branch, resource, decision, amount/attributes and canonical intent digest. Assurance is short-lived, consumed once, and rejected for expiry, replay, different user/resource/Branch/amount, revocation, or Session replacement.
- The action-assurance adapter serializes authorization time as ISO-8601 with six fractional digits before the PostgreSQL consume call. A regression proof covers verification and command execution within the same wall-clock second, preventing subsecond truncation from falsely treating fresh evidence as not yet verified.
- PostgreSQL migration `20261213013000` makes six database authority functions accept canonical Session MFA while the Application layer still separately requires and consumes the exact action assurance. This repairs an authority-layer mismatch without weakening action binding.
- Migration `20261213014000` makes an Owner step-up ceremony carry an immutable command-intent digest and one-time consumption reference. Migration `20261213015000` removes the old three-argument workforce-recovery revocation authority and requires the exact active Owner, Brand, Session, target user, action code, digest, consumption reference and freshness at the database boundary.
- Authenticated WebAuthn rate limits are Session-scoped; unauthenticated sign-in ceremonies remain IP-scoped. One user/session cannot exhaust another employee's budget behind the Branch NAT.
- User suspension, role/Branch-assignment termination, Session revocation, and credential revocation fail closed and retain audit history.

Residual security limits are operational, not hidden bypasses: real users must enroll their own passkeys on approved devices, recovery and device-loss procedures must be rehearsed, and no test credential is a Production credential.

### 16.4 Reliability, failure and recovery evidence

The reproducible peak profile models a 50-seat single Branch with five simultaneous operators and 30 checkout bursts. The final isolated run completed 60 operations (30 cash settlements and 30 authoritative reads) in 243.14 ms: 246.77 operations/second, latency min 1.16 ms, p50 18.27 ms, p95 96.35 ms and p99/max 100.19 ms. All 60 operations succeeded with 0 timeout, 0 application error, 0 rollback, 0 deadlock, 0 duplicate successful Payment group, 0 pool wait and 0 waiting database lock; the observed maxima were five database connections and five busy pool connections. This is a narrow local disposable cash-settlement/read burst, not an integrated all-workflow load test or a Production capacity promise. Exact race tests separately cover bank approval, Refund approval/execution, Cash movements/handover, cancellation/dispatch and Daily Closing/cash closure.

Failure acceptance covers network loss before acceptance, an explicit gateway timeout before acceptance, response loss after acceptance, browser reload, safe idempotent replay, application restart/state recovery, stale versions/read models, duplicate requests, transaction rollback, real PostgreSQL connection termination, database lock contention, unavailable beneficiary configuration, unknown Payment/Refund outcomes, and cancellation-versus-Preparation races. Two sequential fresh Rails boots read the same confirmed Order, fully paid 95,000 VND settlement, single successful attempt, single Preparation dispatch and single outbox event. The terminated-connection rehearsal rolled back the interrupted settlement, then completed one clean retry and one Preparation dispatch in 46.68 ms on the local disposable host. No test uses sleep as the production synchronization mechanism.

The isolated PostgreSQL 18.7 backup/restore rehearsal produced:

- backup identity `64009c1d-aede-4f2d-8dd4-6a752eae8536`, restore attempt `420d2327-dd5c-4e2c-ab61-eebf596250d6`, generation 1;
- redacted `pg_dump --format=custom --no-owner --no-acl` and `pg_restore --exit-on-error --no-owner --no-acl` commands, exit statuses 0/0;
- backup duration 145.66 ms, restore duration 503.69 ms, archive size 1,191,624 bytes and SHA-256 `0c7adfa02c0643b20ed4bbdba657519227611d0ef9635f7563acd1adf0b9d5ee`;
- identical counts and per-table hashes across 27 representative tables, including Cash, bank reconciliation, Refund, cancellation/remake, Daily Closing and audit evidence;
- control totals of 170,000 VND succeeded receipts, 50,000 VND successful Refunds, 50,000 VND signed cash movements and 120,000 VND final net sales;
- 0 orphan relationship, 0 unvalidated foreign key, 0 secondary-Branch Stage B row, four immutable-history probes and one idempotency replay probe.

The earlier intermittent Payment/refund authority failure had three deterministic causes: order-dependent cleanup was blocked by new immutable-history triggers; database authority functions accepted only capability-specific Session assurance while the approved WebAuthn flow emits canonical `identity.session.mfa`; and raw PG parameter encoding truncated an action-assurance evaluation `Time` to whole seconds. Cleanup now disables only the named disposable-test truncate guards during teardown, the forward-only authority migration repairs the production predicate, and the consume adapter preserves six fractional digits. The browser suite also waits for persisted refund/reconciliation state and reuses an existing virtual credential for Session MFA rather than attempting duplicate registration.

### 16.5 Migration readiness

All fourteen Stage B closure migrations replay on fresh PostgreSQL 18.7 and are present in `db/structure.sql`:

`20261212010000`, `20261212011000`, `20261212011100`, `20261212012000`, `20261212012100`, `20261212012200`, `20261212013000`, `20261212014000`, `20261213010000`, `20261213011000`, `20261213012000`, `20261213013000`, `20261213014000`, and `20261213015000`.

Fresh migration replay, structure load, semantic schema equivalence, ledger equality, database security provisioning, exact canonical authority predicates, ordering and protected-history checks pass. The migrations are additive/control-hardening and preserve historical evidence. Irreversible financial/security migrations use reviewed forward repair rather than destructive rollback; the Owner invitation-role migration is reversible only before any retained Owner invitation exists. The controlled procedure is in [the Stage B migration runbook](after_four_stage_b_migration_runbook.md).

No migration was applied to shared Development, staging or Production. No shared database, Docker volume, real credential, Root/Owner identity, bank record or business datum was changed.

### 16.6 Acceptance extension

The original 56-scenario matrix remains 56 PASS. Final closure adds the following evidence-backed scenarios:

| # | Scenario | Result | Evidence / qualification |
|---:|---|---|---|
| 57 | Owner provisions a normal business user | PASS | [Platform Administration real-API E2E](../../frontend/tests/e2e/platform-administration-real-api.spec.ts) exercises Owner business access without Platform Root conflation. |
| 58 | Session MFA and exact action step-up | PASS | [Business WebAuthn requests](../../backend/spec/requests/business_webauthn_authentication_spec.rb) and [assurance persistence](../../backend/spec/domains/identity/infrastructure/active_record_business_action_assurance_spec.rb) verify binding, expiry and replay resistance. |
| 59 | Real beneficiary configuration capability | PASS | [Beneficiary use-case acceptance](../../backend/spec/domains/payments/application/use_cases/administer_beneficiary_configuration_spec.rb), [encryption acceptance](../../backend/spec/domains/payments/infrastructure/adapters/bank_transfer_beneficiary_security_spec.rb) and [QR payload validation](../../backend/spec/domains/payments/domain/policies/bank_beneficiary_configuration_policy_spec.rb) pass; real bank facts and a reviewed QR renderer remain external blockers. |
| 60 | Peak-hour concurrency profile | PASS | [`stage_b_initial_branch_peak_v1`](../../backend/spec/integration/stage_b_peak_load_rehearsal_spec.rb) records 60 operations, latency, errors, pool and lock measurements; exact race suites separately cover Refund, bank, Cash, cancellation and close. |
| 61 | Outage, reload and safe retry | PASS | [Browser failure acceptance](../../frontend/tests/e2e/pos-operations-real-api.spec.ts) covers network/timeout before acceptance and response loss after acceptance; [database recovery](../../backend/spec/integration/stage_b_database_connection_recovery_spec.rb) terminates a real PostgreSQL connection; [application restart recovery](../../backend/spec/integration/stage_b_application_restart_recovery_spec.rb) boots two fresh Rails processes over the same durable settlement. |
| 62 | Backup/restore integrity | PASS | [`stage_b_backup_restore_v1`](../../backend/spec/integration/stage_b_backup_restore_rehearsal_spec.rb) verifies exact counts, hashes, control totals, relationships and immutable/idempotency probes. |
| 63 | Full-shift software simulation | PASS | [Real-API POS E2E](../../frontend/tests/e2e/pos-operations-real-api.spec.ts) plus the [operator rehearsal package](after_four_stage_b_operational_rehearsal_runbook.md) cover software scenarios; the physical shift is row 68 and remains `BLOCKED`. |
| 64 | Migration replay and schema equivalence | PASS | [Migration/structure equivalence](../../backend/spec/integration/catalog_schema_equivalence_spec.rb), [structure security load](../../backend/spec/integration/audit_evidence_structure_load_spec.rb) and provisioning tests use PostgreSQL 18.7 disposable databases. |
| 65 | Test reliability and randomized ordering | PASS | [Concurrent request support](../../backend/spec/support/concurrent_request_test_support.rb) and the full randomized backend/browser suites verify deterministic isolation. |
| 66 | Real beneficiary and bank-destination verification | BLOCKED | [Operational runbook §3](after_four_stage_b_operational_rehearsal_runbook.md) requires authoritative real bank facts and an approved display; neither was supplied or fabricated. |
| 67 | Physical hardware, network and power recovery | BLOCKED | [Operational preflight](after_four_stage_b_operational_rehearsal_runbook.md) requires installed drawer, terminal/tablet, printer and witnessed recovery evidence. |
| 68 | Named-staff physical full-shift rehearsal | BLOCKED | [18-scenario operator matrix](after_four_stage_b_operational_rehearsal_runbook.md) is prepared but has no physical execution record or signatures. |
| 69 | Owner Final Operational Acceptance | BLOCKED | [Operational sign-off section](after_four_stage_b_operational_rehearsal_runbook.md) is intentionally unsigned; Production authorization remains separate. |

**Extended acceptance matrix:** 65 `PASS`, 0 `FAIL`, 0 `NOT_RUN`, and 4 `BLOCKED`. The four blocked rows are external/physical Operational Acceptance gates; they do not masquerade as software test success.

### 16.7 Final verification evidence

| Gate | Final local result |
|---|---|
| Full backend | 1,310 examples, 0 failures, seed 14186; 89.28% line / 66.07% branch coverage. This run includes the application-restart proof and same-second action-assurance regression. |
| Separately gated B2 database proofs | 22 examples, 0 failures, seed 4357. Test compatibility was aligned to the already-canonical Platform Administration schema; no B2 capability was implemented. |
| Migration lifecycle/equivalence probes | 17 examples, 0 failures, seed 12401. |
| Full browser acceptance | 50 discovered; 49 passed, 1 conditional Platform Administration skip, 0 failures, 2.8 minutes. |
| Frontend | Node 24 typecheck PASS; oxlint PASS; Vite build PASS with 2,396 modules transformed. |
| Ruby quality | RuboCop 1,284 files / 0 offenses; Packwerk 1,266 files / 0 offenses or stale violations; Zeitwerk PASS. |
| Security | Brakeman 8.1.1: 0 errors / 0 warnings; Bundler Audit advisory DB `d11a2222ee4190dd621fae93ebf79dbf1cacd049`, 1,465 advisories, 0 vulnerabilities. |
| Documentation/CI validators | 321 Markdown documents / 43 canonical declarations PASS; milestone validator 4 runs / 5 assertions PASS; workflow security 10 pinned action uses PASS; all Commercial validation/audit/model jobs PASS. |
| Deployment proof | Full disposable topology PASS under project `after_four_security_f_stage_b_ci` on loopback port 55445; image `sha256:5d1bb226a07a1666614c71188c83b81c3ea501e5f4f7da8f48447745807774b7`. Migration/object-owner handoff, runtime/authentication identities, secret isolation, shared rate limiting and edge readiness passed; database and security Redis published no ports. The project containers, networks and volume were removed by the proof cleanup. |

### 16.8 CI baseline and repair status

Base `development` at `ce5fc52d09a170251c7df6d7724011aa01473773` failed Quality in three inherited areas: PostgreSQL 18 textual `pg_dump` normalization drift, invalid/missing canonical document status metadata, and a migration container that lacked `POSTGRES_HOST`. Frontend and frontend-browser passed on that base.

PR #204 at the pre-closure remote head `ebdfe2b39be718472526097ffce2ce33873d4058` reproduced those same inherited failures; its Stage B browser job passed. The closure replaces textual schema-dump comparison with semantic migration/structure equivalence, assigns valid statuses without rewriting document decisions, and supplies the deployment migration service with the same explicit database host contract verified by deployment specs.

The first remote run on closure head `bf464701627825694983f2db5c347198f7b4348d` made documentation and frontend green, then exposed an x86 nginx startup failure after the expanded WebAuthn route map exceeded the implicit 64-byte map hash bucket. A `linux/amd64` reproduction produced edge exit 1 and curl exit 7 with `could not build map_hash`; the minimized `nginx -t` regression failed twice. The fix declares `map_hash_bucket_size 128`, runs `nginx -t` before the expensive application proof, and adds a deployment contract assertion. The regression, 17 deployment specs and the complete disposable topology are green locally.

Repair head `c678379acd48699f92e5b3032492c785c7bdd2bf` passed all 10 remote checks with 0 failures, 0 skipped and 0 pending: backend twice (7m42s/10m41s), deployment proof twice (1m33s/1m34s), documentation twice (15s/17s), frontend twice (13s/15s), and frontend-browser twice (4m29s/5m06s). PR #204 was then promoted from Draft to Ready for Review. This report-only status update must pass the same applicable remote workflow before final handoff.

### 16.9 Git and PR evidence

- Base: `development` at `ce5fc52d09a170251c7df6d7724011aa01473773`.
- Branch/PR: `feat/stage-b-financial-operations`, existing PR [#204](https://github.com/dtvip195/after_four/pull/204), open and Ready for Review; merge was not performed.
- Preserved starting local/remote head: `ebdfe2b39be718472526097ffce2ce33873d4058`; divergence from base before closure was 0 behind / 9 ahead.
- Focused closure commits: `fb18f36` backend/security, `1370da8` frontend/operator flows, `f9500cd` CI schema gate, `bf46470` report/runbooks, and `c678379` x86 edge-map repair.
- Technically accepted implementation head `c678379acd48699f92e5b3032492c785c7bdd2bf` was synchronized locally, remotely and in PR #204 before this report-only status commit. The report commit cannot embed its own SHA; its exact synchronized final head is recorded in the PR description and final Owner handoff.
- No history was amended, rebased or force-pushed.
- Changed capability paths cover Identity WebAuthn and authorization, Owner provisioning, Payments beneficiary administration, PostgreSQL authority/security, POS/Owner frontend flows, CI compatibility, reliability evidence and the two Stage B runbooks.

### 16.10 Physical and external operational gates

The following do not block the Stage B software verdict, but they block `OPERATIONAL_ACCEPTANCE_READY`:

1. Authoritative real bank name, account holder, account identifier and optional approved QR payload are absent; no real transfer has been made.
2. Physical drawer, terminal/tablet, printer, network/power recovery and café environment have not been installed or witnessed by this repository work.
3. Real Owner/Manager/Staff passkey enrollment, device-loss recovery and named-custodian procedures have not completed a physical full shift.
4. The 18-scenario [first-Branch operational rehearsal](after_four_stage_b_operational_rehearsal_runbook.md) has not been signed by the Owner/operator.
5. Legal/tax readiness, Final Operational Acceptance, Production migration and Production deployment authorization remain separate.

There is no remaining known Stage B software blocker after local technical acceptance. The next action is review of PR #204 and remote CI, followed by the separately authorized physical rehearsal and Owner sign-off. Do not start Stage C/D/E, merge, migrate a shared database, activate real bank collection, or deploy Production under this report.
