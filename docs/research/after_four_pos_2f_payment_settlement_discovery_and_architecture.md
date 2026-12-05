# AFTER FOUR — POS 2F Payment & Settlement Discovery and Architecture Design

**Document status:** ACTIVE

**Authority:** Discovery record. Its proposals are superseded where ADR-0017 records the Owner-delegated POS 2F decisions and implementation authority.

**Baseline:** `development` at `3128464923cb850247a65047b941ecf3b80e048a`

**Date:** 2026-12-05

**Outcome:** `POS_2F_DISCOVERY_COMPLETE`

## 1. Executive summary, evidence labels, and scope

The verified baseline has a strong exact-balance, cash-only settlement kernel: Order-first locking, semantic idempotency, immutable attempt evidence, live database revalidation of human authority, same-transaction legacy Audit, and exactly one Preparation handoff or late-success case. It does **not** have an HTTP settlement command, ordinary-runtime bank authority, authoritative bank/provider evidence, provider callbacks, general reconciliation, partial/split tender, Refund execution, or Cash Session/Cash Transaction coordination. POS 2F should first expose the protected cash path safely, then add reconciliation foundations, and activate at most one noncash evidence model after Owner decisions. Refunds should remain a separate later increment.

This document inventories the Payment and Settlement capability present at the verified baseline and proposes a bounded POS 2F architecture. It does not approve a payment provider, change an Owner decision, authorize implementation, or claim that schema vocabulary is an operating capability.

Evidence labels used throughout:

- **VERIFIED:** directly present in source, database structure, migration, or executable test at the baseline.
- **OWNER_DECISION:** explicitly recorded as Owner-confirmed in canonical architecture documentation.
- **RECOMMENDATION:** engineering advice for the next decision or implementation increment.
- **PROPOSAL:** a candidate design requiring approval before implementation.
- **REQUIRES_OWNER_DECISION:** a product or authority choice that cannot be inferred safely.

Capability classifications are exactly `EXISTS_AND_VERIFIED`, `EXISTS_WITH_LIMITATIONS`, `PARTIALLY_IMPLEMENTED`, `NOT_IMPLEMENTED`, `NOT_REQUIRED`, and `REQUIRES_OWNER_DECISION`.

The required deliverables are covered as follows: (1) this executive summary; (2) section 2 baseline; (3) section 4 inventory; (4) sections 3 and 5 diagrams; (5) section 13 gaps; (6) section 5 domain model; (7) section 5 lifecycle and transition matrix; (8) section 5.3 method comparison; (9) section 6 settlement/reconciliation; (10) section 6.3 Refund/void/reversal; (11) section 7 authorization/Audit; (12) section 8 invariants/concurrency; (13) section 10 failure/recovery; (14) section 9 integration boundaries; (15) this section's scope/exclusions; (16) section 11 increments; (17) section 12 verification; (18) section 13 risks; (19) section 14 Owner decisions; and (20) section 15 final recommendation/readiness.

Explicit exclusions are Inventory, Recipes, station capacity/routing, cancellation/remake, frontend implementation, accounting or tax advice, provider selection, Production operations, and changes to POS 2B/2C/2D/2E behavior. Preparation is discussed only at its existing paid-order handoff boundary.

## 2. Baseline and sources

The baseline was independently verified on branch `development`, tracking `origin/development`, with `git rev-parse HEAD` equal to `3128464923cb850247a65047b941ecf3b80e048a`, ahead/behind `0/0`, and an initially empty `git status --short`. HEAD is merge commit `Merge pull request #196 from dtvip195/docs/pos-2e-engineering-closure`; its second parent is closure commit `4f7fc40075aeb4c06b8a9c3b92ef7fe6f5f574c1`, which is an ancestor of HEAD. Existing registered worktrees were inspected; the additional registrations are prunable historical worktrees and were left untouched. The only resulting worktree change is this untracked research report. No application, database, migration, dependency, or Git-history changes were made during this research.

Primary sources reviewed include:

- canonical business authority and terminology: [Owner Decision Baseline](../architecture/after_four_owner_decision_baseline.md), [Business Domain Model](../architecture/after_four_business_domain_model.md), [Payment Model](../architecture/after_four_payment_model.md), [Data Dictionary](../architecture/after_four_data_dictionary.md), and [API Contract](../architecture/after_four_api_contract.md);
- accepted architecture: [ADR-0010](../architecture/adr/0010-database-migrations-and-schema.md), [ADR-0011](../architecture/adr/0011-project-wide-layered-ddd.md), [ADR-0012](../architecture/adr/0012-ordering-payment-preparation-ddd-boundaries.md), [ADR-0014](../architecture/adr/0014-pos-2d-order-operations-and-payment-lifecycle.md), [ADR-0015](../architecture/adr/0015-pos-2e-preparation-execution.md), and [ADR-0016](../architecture/adr/0016-pos-2e-settlement-and-worker-authority.md);
- Payment Domain/Application/Infrastructure under `backend/app/contexts/payments/`;
- composition and HTTP adaptation under `backend/app/composition/`, `backend/app/controllers/api/v1/`, and `backend/config/routes.rb`;
- Identity authorization, Organization/Workforce evidence adapters, Orders, Preparation, Audit, migrations, and `backend/db/structure.sql`;
- Payment service, request, database-integrity, database-role, transaction-recovery, and concurrency specifications.

## 3. Canonical ownership and present architecture

**OWNER_DECISION:** Order, Payment, Refund, Preparation, and Print Job have independent identities and lifecycles. Full successful Payment must be persisted before Preparation dispatch. Late success remains financial truth but cannot automatically reactivate or dispatch an expired or held Order. Original financial history is not erased ([Business Domain Model, sections 2 and 8](../architecture/after_four_business_domain_model.md)).

**VERIFIED:** the implementation follows a layered Payments Bounded Context:

| Layer | Current responsibility | Representative source |
|---|---|---|
| Domain | Payment aggregate, Payment Attempt entity, Money, independent funding/activity state, settlement rules | `backend/app/contexts/payments/domain/` |
| Application | `ConfirmSettlement`, status query, ports/contracts, one transaction's orchestration | `backend/app/contexts/payments/application/` |
| Infrastructure | Active Record repository/reader, mapper, PostgreSQL protected transition, Orders/Preparation/Audit adapters | `backend/app/contexts/payments/infrastructure/` |
| Presentation/composition | read controller/presenter and process composition; no settlement command endpoint | `backend/app/controllers/api/v1/payments_controller.rb`, `backend/app/composition/payment_composition.rb` |

**VERIFIED:** Order confirmation creates the exact Payment target through a protected database function; it does not settle it. `ConfirmSettlement` locks Order before Payment, opens a transaction-bound settlement authority context, evaluates the attempt, persists Payment/Attempt, creates either a Preparation Dispatch or a late-success review case, writes Audit evidence, and completes the protected transition in the same transaction (`confirm_settlement.rb`).

```mermaid
flowchart LR
  UI[Future POS command adapter] --> ID[Identity authorization]
  ID --> APP[Payments Application use case]
  APP --> ORD[Orders eligibility port]
  APP --> PAY[Payment aggregate]
  APP --> DB[(Payment persistence + protected transition)]
  APP --> AUD[Audit port]
  APP -->|eligible success| PREP[Preparation dispatch port]
  APP -->|held/expired success| REV[Payment review case]
  DB -. deferred integrity .-> AUD
  DB -. exact handoff .-> PREP
```

The arrows to Orders, Preparation, Identity, and Audit are explicit contracts/adapters. Payments must not manipulate another context's records directly; this remains the required ADR-0011 direction.

## 4. Current capability inventory

| Capability | Classification | Evidence and limitation |
|---|---|---|
| Exact Payment target created with confirmed Order | `EXISTS_AND_VERIFIED` | Protected Order-confirmation database path and deferred Order/Payment contract; target/currency drift is rejected by database tests. |
| Payment funding and attempt-activity dimensions | `EXISTS_AND_VERIFIED` | Aggregate and database constraints represent `funding_status` separately from `attempt_activity`. |
| Exact-balance cash settlement | `EXISTS_AND_VERIFIED` | `confirm_cash`, `ConfirmSettlement`, protected cash authority, exact amount/currency checks, Audit and Dispatch/review handoff. |
| Idempotent semantic replay | `EXISTS_AND_VERIFIED` | Same key plus same method/amount/currency replays; conflicting semantics fail. |
| Concurrent settlement serialization | `EXISTS_AND_VERIFIED` | Order-first locking, Payment locking, unique attempt evidence, and concurrency specs permit one success/dispatch. |
| Atomic paid-to-Preparation handoff | `EXISTS_AND_VERIFIED` | Success, Audit, Dispatch plus Outbox or late-review evidence are required before protected completion. Transaction rollback tests cover Outbox failure. |
| Amount/currency mismatch evidence | `EXISTS_AND_VERIFIED` | Failed terminal attempt and Audit are persisted; no settlement or dispatch. Overpayment is currently treated as mismatch. |
| Held/expired late-success review | `EXISTS_AND_VERIFIED` | `late_success` review case records financial success but creates no dispatch or automatic reactivation. |
| Branch-scoped payment status read API | `EXISTS_AND_VERIFIED` | `GET /api/v1/branches/:branch_id/orders/:order_id/payment`; authenticated `pos.payments.read`; hides cross-branch resources. |
| Attempt/history read API | `NOT_IMPLEMENTED` | The current presenter returns aggregate amounts/status only; no Attempt collection, evidence, or review-history route exists. |
| Payment settlement command HTTP API | `NOT_IMPLEMENTED` | No mutation route/controller exists despite internal composition entry points. |
| Runtime bank-transfer settlement | `NOT_IMPLEMENTED` | Domain/table allow `bank_transfer` and internal privileged specs exercise it, but runtime protected boundary accepts only cash authority and no bank evidence contract exists. |
| Manual bank-transfer facade/prototype | `EXISTS_WITH_LIMITATIONS` | `PaymentComposition.confirm_bank_transfer` and privileged owner/test specs exist, but ordinary runtime is cash-only. No runtime capability, trusted bank evidence, or command endpoint exists. A privileged test path is not production authority. |
| QR payment/provider integration | `NOT_IMPLEMENTED` | No provider adapter, credential, signed callback, provider reference, inbox, query, or reconciliation worker. |
| Card/gateway authorization and capture | `NOT_IMPLEMENTED` | No authorization/capture identifiers or lifecycle exist. |
| Partial tender | `NOT_IMPLEMENTED` | `partially_paid` vocabulary exists, but current command requires one exact full target and aggregate confirmation has no partial operation. |
| Split/multiple tender allocation | `NOT_IMPLEMENTED` | No allocation entity/table/use case; data dictionary explicitly defers `payment_allocations`. |
| Tip/additional-charge settlement | `NOT_IMPLEMENTED` | Payment target is frozen to confirmed Order total; no approved charge owner or allocation. |
| Overpayment preservation and excess return | `PARTIALLY_IMPLEMENTED` | Overpayment is safely rejected and audited as mismatch, but no durable excess-received evidence or Refund execution model exists. |
| Attempt pending/unknown/cancelled transitions | `PARTIALLY_IMPLEMENTED` | Domain/schema vocabulary and terminal transition method exist; normal commands currently create only succeeded or amount-mismatch failed attempts. |
| General reconciliation | `PARTIALLY_IMPLEMENTED` | `reconciliation_required` and unknown statuses exist and fail closed; only late-success cases have a persisted review workflow. |
| Review-case persistence authority | `EXISTS_WITH_LIMITATIONS` | Protected settlement completion validates the exact late-success case, but the runtime role retains generic mutation authority on `payment_review_cases`; there is no protected resolution command or immutable resolution evidence. |
| Refund aggregate and execution | `NOT_IMPLEMENTED` | `refunded_amount` and refund funding statuses exist, but no Refund record, command, authority, immutable execution evidence, or lifecycle exists. |
| Void before financial success | `PARTIALLY_IMPLEMENTED` | Attempt `cancelled` is vocabulary only; no authorized use case. It must not mean Order cancellation. |
| Financial reversal/correction | `NOT_IMPLEMENTED` | No append-only reversal record or provider reversal evidence. |
| Cash drawer/session ledger integration | `NOT_IMPLEMENTED` | Payment confirmation does not create a Cash Transaction or require an open Cash Session. This is a separate Cash & Finance boundary. |
| Provider callback deduplication | `NOT_IMPLEMENTED` | No callback inbox or provider event identity. |
| Terminal Payment Attempt immutability | `EXISTS_AND_VERIFIED` | Rails protection plus PostgreSQL trigger prevent rewriting terminal evidence. |
| Database least-privilege settlement | `EXISTS_AND_VERIFIED` | Runtime generic DML is removed; protected functions validate live Identity/Workforce/Organization/Order/Payment evidence. |
| Canonical Organization Audit Evidence for Payment | `NOT_IMPLEMENTED` | Payment settlement still writes legacy Branch-scoped `audit_events` through `ActiveRecordAuditLog`; newer POS 2D/2E human mutations use registered `organization_audit_events`. Payment lacks canonical registration/application receipt and exact Organization provenance. |
| General ledger, statutory accounting, tax/e-invoice, statements | `NOT_REQUIRED` | Explicitly outside operational POS 2F; future accounting/integration workstream only. |

The key discovery conclusion is that the baseline is not a blank payment subsystem: its cash settlement core is unusually strong. POS 2F should extend that trusted boundary without generalizing an employee assertion into financial proof.

## 5. Domain vocabulary and lifecycle design

### 5.1 Recommended definitions

- **Payment:** the aggregate holding one confirmed Order's immutable settlement target and derived funding truth.
- **Payment Attempt:** one request to receive funds by one method with an idempotency identity and an authoritative outcome. It is historical evidence, not the aggregate's balance by itself.
- **Payment Evidence:** immutable method-specific proof used to decide an attempt. For cash, this is the authorized human receipt decision and context. For bank/provider methods it must be a separately approved bank/provider reference, observation source, amount, currency, event time, and verification provenance.
- **Settlement:** the Payments decision that authoritative successful evidence contributes funds to the Payment. It is not synonymous with a gateway's authorization, capture, bank posting, or accounting payout.
- **Reconciliation Case:** a durable case opened when available evidence cannot safely prove success or failure, conflicts, arrives late, or reports a reversal.
- **Refund:** a new append-only financial aggregate linked to the original Payment/Order; it never rewrites a successful attempt.
- **Void:** cancellation of an unsettled attempt. It does not cancel an Order and does not reverse received funds.
- **Reversal/correction:** append-only evidence that previously recognized funds were reversed or corrected; never deletion or mutation of the original fact.

### 5.2 State model

**VERIFIED current reachable path:** `Unpaid/Idle -> Fully Paid/Idle` on one exact successful cash attempt. Mismatch remains `Unpaid/Idle`; an unresolved prior outcome fails closed. Partially-paid and refund states are not reachable through production commands.

```mermaid
stateDiagram-v2
  [*] --> UnpaidIdle: confirmed Order creates target
  UnpaidIdle --> FullyPaidIdle: authoritative exact success
  UnpaidIdle --> UnpaidIdle: authoritative failure / mismatch
  UnpaidIdle --> UnpaidRecon: unknown or conflicting evidence [proposed]
  UnpaidRecon --> FullyPaidIdle: reconciled success [proposed]
  UnpaidRecon --> UnpaidIdle: reconciled failure [proposed]
  UnpaidIdle --> PartiallyPaidIdle: approved partial tender [deferred]
  PartiallyPaidIdle --> FullyPaidIdle: remaining authoritative success [deferred]
  FullyPaidIdle --> PartiallyRefundedIdle: executed Refund [deferred]
  PartiallyRefundedIdle --> FullyRefundedIdle: executed Refund [deferred]
```

**RECOMMENDATION:** keep funding truth and attempt activity orthogonal. Do not add a single overloaded status such as `paid`, `failed`, or `refunded`. Derive funding amounts from immutable successful attempts and executed Refunds, and constrain stored projections against those records.

| Transition | Application owner/decision | PostgreSQL invariant | Immutable evidence |
|---|---|---|---|
| Confirm Order -> create Payment target | Orders Application orchestrates; Payments supplies target contract | exact Order/Payment amount/currency; one Payment; same transaction | Order confirmation receipt and canonical Order Audit |
| Initiate Attempt | Payments Application | unique semantic idempotency; valid method/amount/currency and Payment reference | request fingerprint, actor/system provenance, time |
| Decide cash success/failure | Payments Domain rule, orchestrated by Application | live authority context; succeeded evidence completeness; aggregate sum | terminal Attempt and settlement Audit |
| Decide noncash outcome | Payments policy using approved external/manual evidence | evidence uniqueness/scope; aggregate sum | raw-safe immutable evidence reference and decision |
| Mark unknown | Payments Application on indeterminate result | no Dispatch; no duplicate unsafe retry | Attempt plus reconciliation case |
| Accept full settlement | Payments aggregate/Application | success sum equals exact target; Audit and Dispatch/review completion | Attempt, aggregate projection, Audit, handoff |
| Execute Refund | future Refund Application | approved request; executed total within successful amount | Refund/Refund Attempt, approval, execution Audit |

Order confirmation, Payment creation, Attempt initiation, receipt observation, accepted settlement, and Preparation eligibility are therefore distinct transitions. Only accepted exact settlement plus current Order eligibility makes a Dispatch eligible.

### 5.3 Method-specific assessments

| Method | Authoritative proof | Confirmation/finality | Duplicate/delay/reversal handling | Current status |
|---|---|---|---|---|
| Cash | authorized actor's physical-receipt decision in live scope | manual; local protected commit | semantic idempotency; no provider reversal; correction/Refund separate | `EXISTS_AND_VERIFIED` exact balance only |
| Manual bank transfer | bank-origin transaction evidence plus authorized comparison; exact form unresolved | manual verification; bank posting semantics must be approved | unique bank reference; delayed/conflicting evidence opens reconciliation; reversal requires case | `NOT_IMPLEMENTED` in ordinary runtime |
| Static bank QR | same bank-origin evidence as transfer; QR presentation is not proof | manual unless a provider/API is separately selected | same as bank transfer | `REQUIRES_OWNER_DECISION` |
| Card/payment gateway | verified provider authorization/capture/callback, provider-specific | external; capture is not necessarily payout settlement | provider idempotency, signed inbox, query reconciliation, disputes/reversals | `NOT_IMPLEMENTED` and no provider selected |
| Future noncash | method-specific approved evidence contract | method-specific | must implement dedupe, unknown, reconciliation, Refund/reversal semantics | `REQUIRES_OWNER_DECISION` |

#### Cash

**VERIFIED:** cash is the only method admitted by the repository's bounded ordinary-runtime settlement authority. This is not deployment or Production Authorization. Staff, Branch Manager, and Owner can be policy-eligible in their correct scope; Identity session, active role assignment, Workforce/Organization ancestry, capability, session secret, and correlation evidence are revalidated at the database boundary. Staff cash confirmation currently does not require MFA, while Branch Manager and Owner policy requires session MFA.

**RECOMMENDATION:** preserve the current exact-balance cash flow in the first POS 2F increment. If cash-drawer accountability is later authorized, Payments should publish/return an immutable successful attempt reference to a Cash & Finance application contract; it should not own drawer balance.

#### Manual bank transfer / QR

**OWNER_DECISION:** the intended First Branch methods are cash and bank transfer; the historical MVP direction uses the Owner bank QR and requires a cashier to compare the transfer with the pending Order. A notification speaker is only an alert, not proof. The later canonical control still excludes manual bank from the bounded build until separately governed capability and evidence prerequisites are resolved ([Business Domain Model, section 8.3](../architecture/after_four_business_domain_model.md)).

**RECOMMENDATION:** do not activate the existing `bank_transfer` method merely by adding a capability. First approve the evidence source and define what the human actually observes: bank-owned transaction reference or statement line, destination account identity, amount/currency, observed/posting time, uniqueness rules, and safe redaction. A spoken amount, screenshot alone, typed reference alone, or employee acknowledgement alone must not be authoritative.

#### Provider/card integration

**REQUIRES_OWNER_DECISION:** no provider is selected. If one is later selected, authorization, capture, callback, provider settlement/payout, refund, dispute, and reversal are distinct facts. Network work must happen outside the database transaction. Persist an initiated/pending attempt first, send a stable idempotency key, verify signed callbacks into an immutable inbox, deduplicate provider event IDs, and reconcile unknown outcomes by provider query before retry.

## 6. Settlement, reconciliation, Refund, and correction design

### 6.1 Settlement finality

**PROPOSAL:** define method policy as data/code owned by Payments, not conditionals in controllers:

| Method | Evidence that may make an attempt successful | Finality boundary |
|---|---|---|
| Cash | authorized actor confirms physical receipt under exact Branch/Order context | protected transaction commit |
| Manual bank | approved bank-origin evidence plus authorized verifier; exact definition unresolved | protected verification commit |
| Provider | provider-authoritative capture/success response or verified callback | protected processing of provider evidence |

Preparation receives only a method-neutral `SettlementAccepted` application result containing Payment, Order, amount/currency, attempt identity, and decision time. It must not understand provider states.

### 6.2 Reconciliation

**PROPOSAL:** expand the narrow `payment_review_cases` concept into a durable reconciliation model only when a noncash method is approved. Candidate kinds: `late_success`, `unknown_outcome`, `conflicting_evidence`, `amount_mismatch`, `duplicate_reference`, and `reported_reversal`. Each case must link Payment, Attempt, evidence references, Branch/Organization, opening reason/time, resolution decision, resolver authority, and Audit event. Resolution appends a decision; it never edits source evidence.

Unknown means “do not know,” not failure. While reconciliation is required, the system must not dispatch, blindly retry with a new key, or let a human override the amount without the separately approved exception authority.

### 6.3 Refunds, voids, and reversals

**OWNER_DECISION:** Refund is a new record linked to original Payment/Order; Owner approval is mandatory. When the Owner is unreachable, an eligible request remains pending and unexecuted—silence or elapsed time never implies approval. Eligibility, amount/method/allocation, execution actor, accounting treatment, and partial effects remain open.

**RECOMMENDATION:** exclude Refund execution from the first POS 2F implementation increment. First design `Refund` and `RefundAttempt` separately with request, approval, execution, unknown/reconciliation, success/failure, idempotency, and immutable evidence. Enforce total executed Refund amount `<= successful_amount` unless a later, explicit policy says otherwise. A late provider reversal is not a staff-created Refund and needs its own evidence and review path.

Void is valid only before authoritative success. Never turn an already successful attempt into `cancelled`; create a Refund or reversal/correction record instead.

## 7. Authorization and Audit matrix

Existing rows are verified; proposed rows are conservative defaults and require Owner approval.

| Operation | Capability/effective principal | Scope and assurance | Required Audit/evidence | Status |
|---|---|---|---|---|
| Read Payment status | `pos.payments.read` | authenticated organization/Branch scope | authorization audit as currently defined | **VERIFIED** |
| Confirm exact cash receipt | `pos.payments.cash.confirm` | Staff exact Branch; Branch Manager exact Branch + MFA; Owner organization + MFA | actor, live assignment/ancestry, session, correlation, amount/currency, attempt, result, Dispatch/review | **VERIFIED** |
| Confirm manual bank evidence | new `pos.payments.bank_transfer.confirm` | exact Branch; recommend Manager/Owner + action step-up until evidence/operations prove a Staff need | bank-origin evidence reference, verifier, method, account identity token, amount/currency/time, result | **PROPOSAL / REQUIRES_OWNER_DECISION** |
| Process provider callback | dedicated integration principal, not a human POS capability | provider credential/signature, endpoint/provider scope | payload digest, signature verification result, provider event/reference, receive/process times, result | **PROPOSAL** |
| Reconcile unknown/conflicting evidence | new `pos.payments.reconciliation.resolve` | recommend Manager/Owner + action step-up; maker-checker decision open | source evidence, previous state, decision/reason, actor/authority, exact resulting state | **PROPOSAL / REQUIRES_OWNER_DECISION** |
| Request Refund | new `pos.refunds.request` | exact Branch and eligible Order | request reason, requested amount/method, supporting evidence | **PROPOSAL** |
| Approve Refund | new `pos.refunds.approve` | Owner; independent of requester | explicit approval, amount/method/scope, assurance, no self-approval if adopted | **OWNER_DECISION for Owner approval; remaining mechanics open** |
| Execute Refund | new `pos.refunds.execute` or integration principal | approved request only; method-specific assurance | approval link, provider/cash evidence, idempotency, result | **PROPOSAL** |
| Resolve reported reversal | new reconciliation capability | recommend Owner + action step-up | provider/bank evidence and explicit disposition | **PROPOSAL / REQUIRES_OWNER_DECISION** |

**RECOMMENDATION:** do not reuse `pos.payments.cash.confirm` for another method. Capability names are security boundaries. Continue live database revalidation for any human mutation and use dedicated machine identity for callbacks rather than fabricating a user.

### 7.1 Legacy Audit gap

**VERIFIED:** Payment settlement's `ActiveRecordAuditLog` writes the root `AuditEvent` model and `audit_events` table. Migration `20261205109000_complete_payment_settlement_authority.rb` binds protected completion to that legacy row. The relation is Branch-scoped and append-protected, but its original shape does not supply the canonical Organization Audit registration, Session/authorization envelope, schema-versioned producer contract, or canonical read/integrity interface. By contrast, POS 2D human mutations use registered producer `orders.pos_operations`, and POS 2E uses canonical human/system Organization Audit Evidence; ADR-0015 explicitly says new POS 2E behavior never writes legacy `audit_events` directly.

**RECOMMENDATION:** POS 2F must migrate new financially significant Payment commands to the Platform Audit Evidence Application contract with a registered Payment producer. Preserve legacy Payment rows and behavior during compatibility. Do not reinterpret, rewrite, or delete `audit_events`; do not dual-write indefinitely. The new protected completion should validate the exact Organization Audit receipt, trusted actor/system provenance, Organization/Branch, Session/capability/assurance, correlation, Attempt/Payment target, before/after digests, method-safe evidence, and outcome. Historical legacy rows remain historical evidence and must not be backfilled with fabricated authority.

## 8. Persistence, migration, and database integrity

### 8.1 Verified integrity

The database currently enforces positive amounts, uppercase three-character currency, allowed method/status values, complete succeeded-attempt evidence, terminal immutability, one exact Order/Payment target, sum of succeeded attempts matching `successful_amount`, exact Fully Paid target, and consistent Order/Payment/Attempt/Dispatch/review relationships. The settlement transition context is transaction- and backend-bound and requires exact authority, Audit, and handoff completion. Runtime generic Payment DML is intentionally unavailable.

### 8.2 Recommended invariants for extensions

1. Every confirmed Order has exactly one immutable Payment target and currency.
2. Every Attempt belongs to exactly one Payment and has one method and immutable idempotency semantics.
3. Terminal attempt evidence is append-only; corrections reference, never rewrite, the source.
4. `successful_amount = SUM(authoritative succeeded attempts)` and `refunded_amount = SUM(executed successful Refunds)` at deferred constraint time.
5. Fully Paid is exact target equality. Partial/split paths remain impossible until approved.
6. Method-specific evidence belongs to the same Payment/Attempt/Organization/Branch and cannot be reused across attempts.
7. Provider event identity is unique per provider/account; callback payload digest is immutable.
8. A successful eligible settlement has exactly one Dispatch intent; held/expired success has exactly one attributed reconciliation/review case and no Dispatch.
9. Audit actor/system principal, correlation, authority, evidence, amount/currency, and result must exactly match the protected transition.
10. Refund totals cannot exceed successful funds, and Refund success cannot exist without explicit approval and execution evidence.

### 8.3 Concurrency and lock order

Preserve the existing synchronous lock order: **Order -> Payment -> Attempt/evidence -> cross-context handoff -> Audit/completion** as encoded by the application and protected database functions. For future extensions, use one documented order everywhere: **Order -> Payment -> existing Attempt/provider-evidence rows in stable identity order -> Refund/review rows -> Cash Session (only when authorized and required) -> Preparation Dispatch -> Outbox identity -> Audit receipt/completion**. Skip inapplicable rows but never acquire them in reverse order. Insert idempotency/provider-event receipts only after the required aggregate locks, use one canonical ordering when several rows are involved, and treat unique-index waits as contention that must replay or conflict safely. The Cash context must adopt the same relative Payment-before-Cash ordering before atomic cash posting is enabled. Any provider call must be outside that transaction:

```mermaid
sequenceDiagram
  participant C as Command/API
  participant P as Payments DB
  participant X as Provider
  participant W as Callback/Reconciliation worker
  participant R as Preparation
  C->>P: create pending Attempt (idempotent)
  P-->>C: attempt/provider idempotency identity
  C->>X: request outside DB transaction
  X-->>C: success/failure/unknown
  C->>P: apply authoritative evidence (short transaction)
  X-->>W: signed callback (possibly duplicate/out of order)
  W->>P: store/dedupe immutable event
  W->>P: reconcile under Payment lock
  P->>R: one dispatch only on first eligible full success
```

Do not hold Order/Payment locks across network calls. Two concurrent callbacks must serialize on Payment and deduplicate by provider event/reference. A crash after external success but before local commit becomes `unknown/reconciliation_required`, never a new charge.

### 8.4 ADR-0010/ADR-0016-compatible migration sequence

Do not rewrite existing migrations. Use additive, expand/contract migrations:

1. **Expand:** add nullable evidence/provider/reconciliation tables and indexes without changing reachable behavior; create constraints `NOT VALID` where PostgreSQL supports staged validation.
2. **Deploy compatible code:** dual-read or tolerate absence/defaults as needed; continue old cash path unchanged.
3. **Backfill:** only deterministic values; never synthesize provider references or approval evidence. Existing cash attempts retain their current provenance.
4. **Validate:** validate foreign keys/check constraints and uniqueness after duplicate audit.
5. **Canonical Audit cutover:** register the Payment producer and deploy its Application adapter/receipt validation while preserving legacy `audit_events`; activate new commands only when the exact Organization Audit completion contract is available.
6. **Activate one method:** grant only the new protected function/capability after application, Audit, and operational evidence path are deployed.
7. **Contract later:** remove obsolete compatibility paths only after all deployed versions and workers no longer use them.

Each protected function must fix `search_path`, revoke `PUBLIC`, grant only the required runtime role, validate session/authority and transaction identity, and receive actual-role security tests. Database role/grant changes deploy before code that requires them, but remain inert until capability activation. Preserve ADR-0016's cash-only ordinary-runtime settlement context, exact Audit/handoff completion, worker authority separation, and deployment barrier until a replacement is proven and intentionally activated. Do not widen the existing function in place to accept bank/provider authority; add a compatible versioned boundary, deploy/verify it, then retire the old path later. No shared or Production migration is part of this research.

## 9. API and cross-context contracts

### 9.1 API recommendation

Keep the existing status read. A future command endpoint should be method-specific or use a discriminated method payload with strict schemas, for example `POST /api/v1/branches/:branch_id/orders/:order_id/payment-attempts/cash-confirmations`. Required common fields are an `Idempotency-Key` and exact amount/currency, plus an expected Payment version only if the established API convention requires it. Correlation, actor, role, organization, Branch, capability, assurance, and success state must be server-derived rather than accepted as authority from request parameters.

Return a safe Payment/Attempt result and whether it was replayed. Do not return bank credentials, raw provider payloads, signatures, internal review notes, or database transition context.

### 9.2 Context boundaries

| Context | Owns | Payments may consume/publish |
|---|---|---|
| Orders/Sales | payable target, currency, confirmation/payment window, held/expired eligibility | typed Order snapshot/eligibility; no direct Order Infrastructure manipulation |
| Payments & Refunds | Payment, Attempt, settlement decision, reconciliation, Refund | method-neutral accepted/rejected/unknown results |
| Preparation | Dispatch, Outbox, Ticket/execution | one paid-order handoff; no Payment mutation |
| Identity | session, capability evaluation, assurance, trusted authorization | immutable authorization contract |
| Workforce/Organization | live employment, assignment and ancestry evidence | validated reference evidence; no ownership of Payment state |
| Audit | canonical append-only business/security evidence | exact event contract in the same protected transition |
| Cash & Finance | drawer/session/cash transactions and reconciliation | successful cash-attempt reference only after that context is authorized |

## 10. Failure design

| Failure | Required behavior |
|---|---|
| Invalid/mismatched amount or currency | persist safe failed evidence and Audit; no funding change; no Dispatch |
| Duplicate same semantic command | replay original outcome without duplicate Attempt/Dispatch/Audit |
| Same key, different semantics | reject `idempotency_conflict` |
| Concurrent exact settlements | one success; later contender receives already-settled/conflict result |
| External timeout/connection loss | mark/preserve unknown; query/reconcile; never assume failure or charge again blindly |
| Duplicate/out-of-order callback | immutable inbox dedupe; serialize; apply state transition at most once |
| Success after Order expiry/hold | preserve financial truth; open case; never dispatch/reactivate automatically |
| Audit or Dispatch/Outbox write failure | rollback local settlement transaction; safe replay uses same external evidence/key |
| Process crash after provider success | callback/query reconciles pending Attempt; no second attempt until resolved |
| Provider reports reversal | append evidence and open reconciliation; do not erase success or mutate Preparation history |
| Authorization revoked between HTTP check and write | protected boundary revalidation denies and writes no settlement |
| Cross-Branch/Organization reference | indistinguishable safe rejection/not-found; no evidence leakage |

## 11. Proposed implementation increments

| Increment | Scope and dependencies | Exit criteria | Explicit exclusions |
|---|---|---|---|
| 0. Owner decisions and ADR | Decide tender rules, bank proof, reconciliation/refund authority, provider posture; create an ADR after decisions | canonical decisions and accepted ADR remove ambiguity | source/schema changes |
| 1. Preserve and expose cash safely | Add authorized cash command HTTP adapter over existing use case; no domain expansion | request, service, actual-role, idempotency, concurrency and rollback suites pass; existing cash semantics unchanged | bank, QR, provider, partial/split, Refund |
| 2. General reconciliation foundation | Durable immutable evidence/reconciliation model and read workflow; migrate late-success compatibly | unknown/conflicting evidence fails closed; exact Audit/authority; no synthetic backfill | provider activation, Refund execution |
| 3. One approved noncash method | Either governed manual bank evidence **or** one provider, not both by default | authoritative evidence contract, callback/query if applicable, dedupe, replay, late/unknown handling, operations runbook | card unless selected; partial/split |
| 4. Refund domain | Separate request/approval/execution aggregates and protected paths | Owner approval enforced; append-only history; totals constrained; unknown execution reconciled | cancellation/remake/accounting policy beyond approved scope |
| 5. Optional tender expansion | Partial/split/overpayment only after explicit decisions and allocation model | deterministic allocations, invariants, UI/API contract and comprehensive concurrency tests | tips/additional charges unless separately owned |

**RECOMMENDATION:** Increment 1 is the safest next implementation step after Owner decisions because it turns the already-protected cash workflow into a supported API without pretending that bank transfer is ready. If operations require bank first, complete Increment 2 and approve bank evidence before activation.

Detailed implementation obligations:

| Increment | Likely files/contexts | Database/API | Authorization/Audit | Required evidence and exit |
|---|---|---|---|---|
| 0 | canonical docs plus a new proposed ADR | none | resolve authority matrix | Owner decisions recorded; ADR accepted; no source behavior change |
| 1 | Payment Presentation/composition, existing Application use case; Identity policy only if command activation needs it | cash command route/request/presenter; preserve current functions/constraints | existing `pos.payments.cash.confirm`; canonical Payment Audit producer/cutover required | request, service, actual-role, replay, rollback, concurrency, cross-scope tests; no bank path becomes callable |
| 2 | Payments Domain/Application ports and Infrastructure persistence; Platform Audit Evidence | additive reconciliation/evidence tables and read/resolve APIs | new read/resolve capabilities, exact step-up policy; canonical Audit | populated migration, constraint, unknown/duplicate/conflict, authorization, and immutable-evidence tests |
| 3 | one method adapter inside Payments Infrastructure; optional worker/inbox | additive provider/manual evidence and versioned protected boundary; method command/callback only as selected | method-specific human capability or machine principal; exact evidence Audit | signature/reference/dedupe/query/late/reversal tests as applicable; operations runbook; cash regressions green |
| 4 | new Refund Domain/Application/Infrastructure within Payments & Refunds | Refund/Attempt/approval schema and commands | request/approve/execute separation; Owner approval; canonical Audit | duplicate, total bound, failure/retry/unknown, approval, concurrency, immutable-history tests |
| 5 | Payment allocation domain plus API | additive allocation schema; changed command contract | method capabilities unchanged unless approved | exact allocation sums, multi-request concurrency, overpayment/Refund integration tests |

## 12. Regression and verification plan

### Domain tests

- exact cash success, mismatch, overpayment, currency mismatch, replay, semantic conflict, already settled, unknown fail-closed;
- terminal evidence immutability and funding/activity combination invariants;
- later: pending/unknown reconciliation transitions, duplicate evidence, Refund totals and immutable corrections.

### Application/service tests

- transaction contains Payment/Attempt, exact Audit, and exactly one Dispatch/Outbox or late case;
- rollback on every collaborator failure and safe same-key recovery;
- expired/held boundary at before/exactly/after deadline;
- method policy rejects unsupported evidence and capability combinations.

### Request/security tests

- authentication, CSRF/mutation proof, idempotency, safe validation errors, no request-supplied actor/role/capability trust;
- Owner/Manager/Staff scope matrix, MFA/action-step-up matrix, revoked/expired session, inactive employment/assignment, wrong Branch/Organization;
- cross-scope reads and writes reveal no existence; response excludes sensitive evidence.

### Database and actual-role tests

- generic runtime DML denied; only protected functions work;
- `PUBLIC` and provisioner permissions absent as intended; fixed `search_path` and transaction-bound context;
- deferred aggregate sums, target immutability, exact cross-table references, terminal immutability, exact Audit/handoff receipt;
- migrations from representative populated pre-change structure, staged constraint validation, rollback/forward compatibility.

### Concurrency/failure tests

- two cash confirmations; two different methods; expiry race; replay race; callback duplication/out-of-order; callback versus manual reconciliation; Refund versus reversal;
- provider success plus local timeout, process crash at each boundary, callback signature failure, provider query disagreement, Outbox/Audit failure;
- no network call while database row locks are held.

No application or database tests were run for this documentation-only discovery; the plan above identifies required future evidence rather than claiming it passed.

## 13. Risks and remaining limitations

1. The public composition method `confirm_bank_transfer` and method enum can be mistaken for production readiness; runtime authority correctly denies it.
2. Current Payment Attempt lacks device, provider reference, evidence source, provider event, and safe provider failure detail described by the canonical model.
3. General unknown-outcome reconciliation has vocabulary but no durable case/worker/resolution command.
4. Review cases support only `late_success`; there is no authorized resolution use case or immutable resolution evidence, and generic runtime mutation authority is broader than the future reconciliation workflow requires.
5. Refund columns/statuses may create false confidence although no Refund financial record exists.
6. Cash confirmation is not integrated with a Cash Session/Transaction ledger; adding that is a separate bounded-context decision.
7. There is no supported mutation API, so the otherwise strong cash path is not an end-to-end POS capability.
8. Shared runtime database connection identity cannot stand in for independent worker/provider identity. Machine authority must be explicit in trusted evidence and protected function inputs.
9. A future provider introduces secrets, signature rotation, replay windows, rate limits, outage behavior, dispute/reversal semantics, and operational monitoring not present today.
10. Refund/cancellation/Preparation consequences are intentionally unresolved and cannot be inferred from Payment state.
11. The reviewed implementation is merged source, not deployed or Production-authorized; credential custody, monitoring, provider operations, backup/restore, and operational acceptance remain unverified.

### 13.1 Concrete evidence index

This index anchors the material inventory claims to primary repository evidence:

- Payment lifecycle/rules: `backend/app/contexts/payments/domain/aggregates/payment.rb`, `domain/entities/payment_attempt.rb`, and `domain/value_objects/payment_status_snapshot.rb`.
- Atomic orchestration and lock order: `backend/app/contexts/payments/application/use_cases/confirm_settlement.rb`; concurrency in `backend/spec/services/payments/concurrent_confirmation_spec.rb` and `deadline_concurrency_spec.rb`.
- Composition facade versus supported runtime: `backend/app/composition/payment_composition.rb` exposes cash and bank methods; `backend/app/contexts/payments/infrastructure/persistence/postgresql_settlement_transition_boundary.rb` and migration `20261205109000_complete_payment_settlement_authority.rb` implement the ordinary cash-only protected function. `backend/spec/services/payments/confirm_bank_transfer_spec.rb` runs through the privileged owner/test path.
- Exact cash, mismatch, overpayment, currency and replay behavior: `backend/spec/services/payments/confirm_cash_spec.rb`.
- Payment/Order/Attempt/Dispatch/review database invariants: migrations `20261114200000_protect_terminal_payment_attempt_evidence.rb`, `20261114202000_enforce_payment_aggregate_integrity.rb`, and `20261205109000_complete_payment_settlement_authority.rb`; tests in `backend/spec/integration/payment_database_integrity_spec.rb`.
- Transaction recovery: `backend/spec/services/payments/transaction_recovery_spec.rb`.
- Deadline/late success: `backend/spec/services/payments/deadline_decision_spec.rb`, `deadline_concurrency_spec.rb`, and `late_success_spec.rb`.
- Status read and absent mutation API: `backend/config/routes.rb`, `backend/app/controllers/api/v1/payments_controller.rb`, and `backend/spec/requests/pos_order_reads_spec.rb`.
- Capability/role policy: `backend/app/contexts/identity/domain/value_objects/pos_capability.rb`, `domain/policies/pos_capability_policy.rb`, and `backend/app/composition/payment_command_authorization_adapter.rb`.
- Legacy Audit producer: `backend/app/contexts/payments/infrastructure/adapters/active_record_audit_log.rb`, `backend/app/models/audit_event.rb`, migrations `20261114192000_create_order_payment_foundation.rb` and `20261114203000_protect_audit_events_append_only.rb`.
- Canonical Audit comparison: migration `20261127100000_create_organization_audit_evidence_foundation.rb`, ADR-0013, ADR-0014, and ADR-0015 section “Audit Evidence.”
- Cash Session/Cash Transaction gap and deferred allocation/excess evidence: [Data Dictionary](../architecture/after_four_data_dictionary.md), especially the cash records and deferred-records sections; there is no Payment adapter/use case to those logical records.
- Preparation handoff/worker boundary: ADR-0015, ADR-0016, `backend/app/contexts/payments/infrastructure/adapters/preparation_payment_settlement_gateway.rb`, and the protected settlement migration.
- Structural schema vocabulary and indexes: `backend/db/structure.sql`, tables `payments`, `payment_attempts`, `payment_review_cases`, and `payment_settlement_transition_contexts`, including unique `(payment_id, idempotency_key)`.

## 14. Open Owner decisions

| Decision | Options | Recommendation | Status |
|---|---|---|---|
| Partial payments | retain deferral; reopen later | retain exact-balance initial POS 2F | `OWNER_DECIDED_DEFERRED`; activation requires a new Owner decision |
| Split/multiple tender | retain deferral; reopen with allocations later | retain deferral until allocation UX/rules are designed | `OWNER_DECIDED_DEFERRED`; activation requires a new Owner decision |
| Tips/additional charges | exclude; include in Order total; separate charge | exclude from POS 2F | `REQUIRES_OWNER_DECISION` |
| Overpayment handling | current reject-and-case; accept then Refund excess | preserve evidence and case; do not settle ambiguous excess until approved Refund design | `REQUIRES_OWNER_DECISION` |
| Refund in first increment | include; defer | defer execution; design separately with Owner approval | `REQUIRES_OWNER_DECISION` |
| Bank transfer proof | manual bank-origin evidence; provider/API; exclude | define exact bank-origin proof before enabling manual bank | `REQUIRES_OWNER_DECISION` |
| QR/provider selection | static Owner QR; bank API; payment provider | no selection in architecture research | `REQUIRES_OWNER_DECISION` |
| Card/gateway at launch | include; defer | defer unless business need and provider are approved | `REQUIRES_OWNER_DECISION` |
| Reconciliation resolution authority | Owner only; Manager with limits; maker-checker | Manager/Owner with step-up, exact cases/limits, immutable Audit; high-risk cases Owner | `REQUIRES_OWNER_DECISION` |
| Branch Manager/Staff noncash authority | Staff; Manager; Owner only | begin Manager/Owner plus step-up, expand only from evidence | `REQUIRES_OWNER_DECISION` |
| Refund execution separation | Owner approves and another actor executes; Owner may self-execute | prefer explicit approval/execution separation where staffing permits | `REQUIRES_OWNER_DECISION` |
| Payment provider finality | callback; synchronous response; query-confirmed | provider-specific decision after selection | `REQUIRES_OWNER_DECISION` |

These choices are architecturally significant and hard to reverse. **RECOMMENDATION:** create a dedicated ADR after the Owner resolves the tender, evidence/finality, reconciliation, and Refund authority decisions. This document must not be promoted to accepted decision status by implication.

Operational and architectural consequences of the prompt-listed decisions:

- **Partial payments:** allowing them requires a visible remaining balance, abandonment/expiry policy, multiple successful attempts, and revised dispatch eligibility; architecture needs allocation/sum invariants and more concurrency paths. Prohibiting them preserves today's exact target transition.
- **Multiple methods / split tender:** allowing it requires allocation ownership, per-method evidence and Refund allocation; operations must resolve one method succeeding while another is unknown. Recommend deferral.
- **Tips/additional charges:** including them requires an approved commercial owner and immutable composition of the Payment target; treating them as ad-hoc Payment excess would violate Order/Payment consistency. Recommend exclusion.
- **Overpayment:** accepting it creates customer-liability/excess evidence, cash return or Refund execution, and reconciliation duties. Existing Owner policy already says real excess is not revenue and must be evidenced/refunded; the unresolved choice is the safe intake/execution design, not whether excess becomes revenue.
- **Refunds in first increment:** inclusion greatly expands approval, execution, retry, provider, and Preparation/cancellation interactions. Recommend a later bounded increment while preserving the already-confirmed mandatory Owner approval.
- **Manual versus provider-integrated bank:** manual operation is simpler but still requires bank-origin proof, uniqueness, reviewer accountability, and reversal handling; provider integration adds secrets, callbacks, outages, queries, and vendor semantics. Recommend governed manual evidence only if the Owner confirms that bank proof is operationally available; otherwise keep excluded.
- **QR provider:** a static QR does not itself require a provider but also proves nothing. Automated confirmation requires a selected bank/provider integration and its evidence contract. No provider should be inferred.
- **Gateway at launch:** inclusion adds the largest security/operational surface and blocks readiness on provider selection. Recommend defer unless launch requirements make it essential.
- **Discrepancy resolution approval:** Owner-only minimizes authority risk but may delay operations; bounded Manager resolution improves availability but needs exact case/amount limits, step-up, and escalation. Recommend Manager for narrowly enumerated cases and Owner for excess, reversal, Refund, or policy exception, subject to Owner approval.
- **Additional Branch Manager step-up:** step-up reduces misuse risk for noncash/reconciliation/Refund but requires an operable assurance ceremony. Recommend it for those sensitive actions; do not alter current cash Staff policy without an Owner decision and usability evidence.

## 15. Final recommendation and readiness assessment

At the discovery date, POS 2F was **ready for Owner architecture review, not ready for implementation authorization**. The subsequent Owner campaign supplied that authorization and delegated the bounded choices. ADR-0017 now retains the partial/split deferral, selects controlled manual bank evidence and reconciliation authority, includes a bounded Refund lifecycle, and requires a compatibility-safe canonical Audit cutover. The discovery recommendation is retained here as historical reasoning rather than current authority.

`POS_2F_DISCOVERY_COMPLETE`

## 16. Subsequent authorization

On 2026-12-05 the Owner authorized autonomous end-to-end POS 2F implementation while
preserving the external and Production boundaries. [ADR-0017](../architecture/adr/0017-pos-2f-payment-settlement-and-financial-corrections.md)
records the resulting accepted decisions. This discovery report remains the evidence baseline;
its requests for a further implementation approval no longer control.
