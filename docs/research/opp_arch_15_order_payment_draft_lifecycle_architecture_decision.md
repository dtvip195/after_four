# OPP-ARCH-15 Order–Payment Draft Lifecycle Architecture Decision Package

**Document status:** SUPERSEDED

**Date:** 2026-12-04

**Investigation state:** Complete; Owner decision and separate implementation authorization was required at this historical stage

**Scope:** POS 2D Draft Order/Cart lifecycle and the Order–Payment exact-total boundary

**Outcome:** `OPP_ARCH_15_RESOLUTION_RECOMMENDED`

> **Subsequent resolution (2026-12-04):** The delegated POS 2D delivery accepted and implemented the recommended B+C direction in [ADR-0014](../architecture/adr/0014-pos-2d-order-operations-and-payment-lifecycle.md). This report remains investigation provenance; its pre-decision authorization/status statements are historical.

This document is a decision package, not an ADR or implementation authorization. Statements marked **Verified** describe the inspected repository at the baseline below. Statements marked **Recommended** are proposed architecture. Statements marked **Owner decision** are not approved by this investigation.

## 1. Executive summary

**Recommended:** adopt **Alternative B implemented with Alternative C's lifecycle-dependent database contract**:

- a new POS 2D Draft Order may exist with no Payment;
- its server-derived total may be zero only while the Draft is empty;
- Draft item mutation and repricing remain Orders-owned and never create or retarget a Payment;
- confirmation locks the Order first, verifies the expected version and semantic idempotency identity, obtains one authoritative Catalog validation snapshot, requires a reviewed unchanged quote and a nonempty positive total, freezes Orders-owned sold snapshots, and creates the exact Payment target in the same PostgreSQL transaction as the Draft-to-Confirmed transition and Audit evidence;
- at commit, PostgreSQL requires exactly one Payment for Confirmed, Held, and Expired Orders and requires any Payment that exists—including a legacy Draft's Payment—to match its Order's amount and currency exactly; and
- the established Order-then-Payment lock order remains unchanged for Hold, Expire, settlement, and every path that locks an existing Payment.

This is not a weakening of the exact-total invariant. It changes the invariant from “an application-created Payment happens to exist from Draft creation and must match if present” to an explicit lifecycle contract: **Payment is optional only during Draft; when present it is exact; and it is mandatory before confirmation can commit.** Deferred constraint checks must cover Order `INSERT`/`UPDATE` and Payment `INSERT`/`UPDATE`/`DELETE`, not only the current trigger surfaces.

The combined option is supported because the current PostgreSQL function already tolerates an Order with no Payment, while the current application—not the database—creates the Payment at Draft time. The current function also proves that deferred commit-time cross-table validation is an established mechanism. However, the current schema does **not** require a Payment for a Confirmed Order, the current Confirm use case does not create one, and current Order/domain checks reject zero. Those are implementation gaps, not evidence against the lifecycle.

Alternative A can be made internally consistent only by creating the Order with its first item and atomically retargeting an unpaid Payment on every Draft price change. It cannot support the rebaselined empty Draft contract without a dummy amount, and it makes Payment track mutable cart composition before anything is payable. Alternative B alone leaves database presence unenforced. Alternative C alone states the invariant but does not define confirmation orchestration. A separate Cart/PreOrder aggregate (Alternative D) is not supported by current roadmap or domain evidence.

Owner approval is required for the lifecycle, database semantics, legacy treatment, proposed Audit producers/event versions, and the precise quote-acceptance contract. Real-price happy paths remain fail-closed until `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY` and actual Published Price evidence exist.

## 2. Repository baseline

Read-only Git inspection established:

| Item | Baseline |
|---|---|
| Branch | `development` |
| Exact HEAD | `522a145be1c357bea2ff683b6e509c4f8a59520d` |
| Local `development` | `522a145be1c357bea2ff683b6e509c4f8a59520d` |
| Available tracking ref | `origin/development` at `522a145be1c357bea2ff683b6e509c4f8a59520d` |
| Ahead/behind against available tracking ref | `0/0` |
| Remote freshness | Not asserted; fetching was prohibited |
| Staged paths before this report | None |

Pre-existing parallel work was preserved:

- modified: `docs/architecture/after_four_api_contract.md`;
- modified: `docs/architecture/after_four_pos_business_features_status.md`;
- modified: `docs/architecture/after_four_pos_master_execution_readiness_report.md`;
- modified: `docs/architecture/after_four_project_status_and_milestone_register.md`; and
- untracked: `docs/research/after_four_pos_2d_scope_discovery_and_implementation_planning_2026_12_04.md`.

The current worktree roadmap defines POS 2D as Order Operations and makes `OPP-ARCH-15` a hard prerequisite, without authorizing implementation or weakening the database contract ([POS master report §4.2](../architecture/after_four_pos_master_execution_readiness_report.md#42-authoritative-pos-2d-definition), lines 120–136; [project status register](../architecture/after_four_project_status_and_milestone_register.md), line 26; [API contract §6.1](../architecture/after_four_api_contract.md#61-order-commands), lines 253–272). `ODB-CAT-39_PRODUCT_LIFECYCLE_POLICY` is a confirmed scope exclusion, not an unresolved POS 2D dependency ([POS master report](../architecture/after_four_pos_master_execution_readiness_report.md), line 136).

## 3. Current architecture evidence

### 3.1 Context ownership and accepted boundaries

**Verified:** Ordering owns commercial intent, the authoritative Order total as currently represented, lifecycle, hold/expiration eligibility, and any future authorized item/sold-snapshot behavior. Payment owns the Payment aggregate, attempts, settlement/funding rules, replay, and late-success financial truth. Cross-context foreign keys may remain physical integrity mechanisms, but interactions must use narrow contracts rather than another context's Active Record model ([ADR-0012, “Context ownership” and “Compatibility and persistence boundary”](../architecture/adr/0012-ordering-payment-preparation-ddd-boundaries.md#context-ownership), lines 35–64).

ADR-0012 preserves one local settlement transaction, Order-then-Payment locking, post-lock decision time, atomic Dispatch/Audit/Outbox behavior, and rollback on required evidence failure ([ADR-0012, “Transaction and Infrastructure composition”](../architecture/adr/0012-ordering-payment-preparation-ddd-boundaries.md#transaction-and-infrastructure-composition), lines 43–58). It explicitly records Payment-target timing as unresolved `OPP-ARCH-15` ([ADR-0012, “Unresolved decisions”](../architecture/adr/0012-ordering-payment-preparation-ddd-boundaries.md#unresolved-decisions), lines 75–83).

### 3.2 Draft creation and current total authority

**Verified:** `Orders::Application::UseCases::CreateDraft#call` accepts `total_amount` and `currency_code` from its internal caller. It normalizes them, builds a positive `Orders::Domain::ValueObjects::Money`, and in one `UnitOfWork` inserts the Order, invokes the Payment-owned `create_target` port with the exact Order total/currency, and appends `order.created` ([`create_draft.rb`, lines 27–55 and 72–97](../../backend/app/contexts/orders/application/use_cases/create_draft.rb)). `Orders::Domain::ValueObjects::Money` rejects non-positive amounts ([`money.rb`, lines 9–15](../../backend/app/contexts/orders/domain/value_objects/money.rb)). The `orders` table likewise has `total_amount NOT NULL` and `orders_total_positive (total_amount > 0)` ([`structure.sql`, lines 3236–3260](../../backend/db/structure.sql)).

**Verified:** the Payment adapter inserts one unpaid/idle `PaymentRecord` with `target_amount` and currency; replay lookup and lock lookup both require that row to exist ([`ordering_payment_gateway.rb`, lines 9–25](../../backend/app/contexts/payments/infrastructure/adapters/ordering_payment_gateway.rb)). `payments.target_amount` is positive, amounts are internally bounded, and `index_payments_on_order_id` permits at most one Payment per Order ([`structure.sql`, lines 3426–3444 and 4851–4855](../../backend/db/structure.sql)).

**Verified:** POS 2D may not expose this caller-total signature. The rebaselined contract requires server-derived totals and explicitly rejects client, dummy, or invented totals ([API contract §6.1](../architecture/after_four_api_contract.md#61-order-commands), line 255; [POS 2D discovery, lines 94–96](after_four_pos_2d_scope_discovery_and_implementation_planning_2026_12_04.md)).

### 3.3 Exact PostgreSQL contract

**Verified:** `public.enforce_order_payment_contract()` currently enforces four facts at deferred trigger time:

1. Order amount/currency may change only when both old and new status are `draft`;
2. `payments.order_id` is immutable;
3. the referenced Order must exist; and
4. **if** a Payment row is found, its target/currency must equal the Order total/currency.

The exact function is in [`structure.sql`, lines 2001–2047](../../backend/db/structure.sql) and its migration source is [`20261202121000_enforce_order_payment_contract.rb`, lines 15–77](../../backend/db/migrate/20261202121000_enforce_order_payment_contract.rb). The two constraint triggers are `DEFERRABLE INITIALLY DEFERRED`, but they fire only after Payment `INSERT OR UPDATE` and Order `UPDATE` ([`structure.sql`, lines 5782–5786 and 5838–5842](../../backend/db/structure.sql)).

Consequences that matter to this decision:

- the database currently allows an Order with no Payment because absence makes the equality branch vacuous;
- there is no Order-`INSERT` presence check;
- there is no Payment-`DELETE` contract check;
- there is no status-dependent rule requiring a Payment before Confirmed/Held/Expired commit; and
- atomic Draft repricing of both rows is permitted, while post-Draft amount/currency changes are frozen.

The last two behaviors are exercised by [`payment_database_integrity_spec.rb`, lines 3–57](../../backend/spec/integration/payment_database_integrity_spec.rb). The Payment-to-Order foreign key and unique Payment-per-Order index provide reference/cardinality in the opposite direction ([`structure.sql`, lines 4851–4855 and 6254–6260](../../backend/db/structure.sql)); they do not guarantee Order-to-Payment presence.

### 3.4 Confirmation, Hold, Expire, and settlement

**Verified:** current `Confirm#call` starts a unit of work, locks only the Order, samples time after that lock, applies `Order#confirm`, saves, and writes `order.confirmed`. It neither reads nor creates a Payment ([`confirm.rb`, lines 17–36](../../backend/app/contexts/orders/application/use_cases/confirm.rb)). The aggregate transitions only Draft to Confirmed, records the confirmation key/time/deadline, and checks semantic replay by key before checking expected version ([`order.rb`, lines 91–112](../../backend/app/contexts/orders/domain/aggregates/order.rb)). Current confirmation stores a key but no request fingerprint.

**Verified:** Hold locks Order then Payment, requires Confirmed plus unpaid, and writes Order plus `order.held` in the same transaction ([`hold.rb`, lines 16–36](../../backend/app/contexts/orders/application/use_cases/hold.rb); [`order.rb`, lines 114–137](../../backend/app/contexts/orders/domain/aggregates/order.rb)). Its adapter lookup raises if no Payment. Therefore a future Draft-without-Payment architecture must make Hold reject a non-Confirmed Order after the Order lock and before Payment lookup; it must not let “missing Payment” replace the lifecycle error.

**Verified:** Expire selects deadline candidates and, per candidate, locks Order then Payment, rechecks Confirmed/deadline/unpaid, and saves plus audits atomically ([`expire_pending.rb`, lines 14–36](../../backend/app/contexts/orders/application/use_cases/expire_pending.rb); [`order.rb`, lines 139–150](../../backend/app/contexts/orders/domain/aggregates/order.rb)). Its candidate set is Confirmed-only in the repository, so a committed lifecycle presence invariant preserves its assumption.

**Verified:** settlement locks Order, rejects a non-payable status, then locks Payment, samples decision time, and applies Payment behavior ([`confirm_settlement.rb`, lines 35–55](../../backend/app/contexts/payments/application/use_cases/confirm_settlement.rb)). This is the established lock order that the recommendation preserves. Payment settlement and Preparation behavior are outside the implementation scope of this package.

### 3.5 Transactions, concurrency, idempotency, and recovery

**Verified:** Draft creation fingerprints normalized actor/channel/total/currency under `after_four.order.create.v1`; `(branch_id, creation_idempotency_key)` is unique. Same-key replay compares the fingerprint and returns the existing Order/Payment, while a different fingerprint conflicts ([`create_draft.rb`, lines 116–140](../../backend/app/contexts/orders/application/use_cases/create_draft.rb); [`structure.sql`, lines 4732–4736](../../backend/db/structure.sql)). Concurrent same-key/same-payload creation produces one complete Order/Payment/Audit result; different payloads produce one winner plus one conflict ([`create_draft_concurrency_spec.rb`, lines 3–61](../../backend/spec/domains/orders/infrastructure/transactions/create_draft_concurrency_spec.rb)).

**Verified:** Order rows use Active Record optimistic locking through `lock_version`; command paths also acquire pessimistic row locks. Confirmation tests prove decision time is sampled after the Order lock, stale versions fail, same-key replay precedes the stale-version error, and a new key cannot reconfirm ([`confirm_spec.rb`, lines 33–129](../../backend/spec/domains/orders/application/use_cases/confirm_spec.rb)).

**Verified:** the Payment adapter joins the ambient transaction. Injected adapter or Audit failures roll back the Order, Payment, and Audit together; retries can then complete ([`persistence_spec.rb`, lines 226–273](../../backend/spec/domains/orders/infrastructure/persistence_spec.rb); [`ordering_transaction_failure_evidence_spec.rb`, lines 3–27](../../backend/spec/integration/ordering_transaction_failure_evidence_spec.rb)). The same recovery suite covers settlement/dispatch/outbox, expiration, and Hold rollback without silent partial success ([`ordering_transaction_failure_evidence_spec.rb`, lines 29–129](../../backend/spec/integration/ordering_transaction_failure_evidence_spec.rb)).

### 3.6 Audit evidence and POS 2B/2C compatibility

**Verified:** Orders historically wrote Branch `AuditEvent` rows for `order.created`, `order.confirmed`, `order.held`, and `order.payment_window_expired`; the retained adapter now contains only Hold and Expire ([current Branch adapter](../../backend/app/contexts/orders/infrastructure/adapters/active_record_branch_audit_log.rb)). The Organization Audit design explicitly left the earlier Branch writers unchanged and did not infer equivalence or migration ([Organization Audit logical contract, lines 39–78](organization_level_audit_logical_contract_design.md)). Its inventory classified those event registrations as `PROPOSED_NOT_OWNER_APPROVED`, and required per-event approval before any move to the new store ([same document, lines 283–295 and 511–526](organization_level_audit_logical_contract_design.md)). Historical runtime presence therefore did not authorize new item/reprice producers or a changed confirmation event meaning.

**Verified:** POS 2B Payment status first resolves Order scope and then returns `not_found` when there is no Payment ([`get_payment_status.rb`, lines 13–63](../../backend/app/contexts/payments/application/queries/get_payment_status.rb); [`active_record_payment_status_reader.rb`, lines 25–47](../../backend/app/contexts/payments/infrastructure/persistence/active_record_payment_status_reader.rb)). The controller maps that to concealed `404 resource_not_found`, and the request suite explicitly covers an existing Order with no Payment ([`payments_controller.rb`, lines 8–29](../../backend/app/controllers/api/v1/payments_controller.rb); [`pos_order_reads_spec.rb`, lines 544–564](../../backend/spec/requests/pos_order_reads_spec.rb)). A Draft without a Payment therefore already has a safe read result; no fabricated zero Payment DTO is needed.

**Verified:** POS 2C has Catalog administration, Branch menu, and quote reads, but no Order Items, accepted/sold snapshots, or Order mutation ([API contract §2.10](../architecture/after_four_api_contract.md#210-pos-milestone-2c-authoritative-catalog-candidate), lines 157–193). The proposed lifecycle does not reopen 2B or 2C.

## 4. Required POS 2D behavior

The rebaselined scope requires the following target without broadening into settlement, Preparation, inventory, reporting, cancellation/closure, or frontend work ([POS master report §4.2](../architecture/after_four_pos_master_execution_readiness_report.md#42-authoritative-pos-2d-definition)):

- Draft Order is the persisted Cart; no distinct Cart aggregate is justified by current evidence.
- Empty Draft creation is server-authorized, Branch-scoped, idempotent, and audited.
- Add/update/remove operations are Draft-only, require the current Order version, and serialize through the Order row.
- Catalog Commercial Quote facts—not browser amounts—supply Variant, sellability, accepted selections, price-version, amount, currency, names, and menu evidence.
- Orders owns accepted Draft quote evidence, recalculated totals, repricing/review state, and immutable sold snapshots.
- If authoritative terms change while Draft, the operator must review the revised quote before confirmation; confirmation must not silently accept it (`ODB-CAT-09`, [Owner Decision Baseline, line 358](../architecture/after_four_owner_decision_baseline.md)).
- Confirmation requires at least one valid item and a positive exact final total, creates the Payment target atomically, and freezes sold evidence.
- Hold and Expire retain their Confirmed/unpaid semantics and Order-then-Payment locks.
- Every authorized mutation is Branch-isolated, concurrency-controlled, semantically idempotent, and coupled atomically to its required Audit evidence.
- Real-price operation fails closed until exact publication authority and actual Published Price evidence exist.

Current Product lifecycle absence remains the confirmed `ODB-CAT-39` exclusion. Orders consume only already eligible Catalog facts; this package adds no Product command.

## 5. Alternatives considered

### Alternative A — create and retarget Payment during Draft

**Feasible only in a narrower form; not recommended.** Preserve current timing by atomically creating the Order, first accepted item, server total, Payment, and Audit as the first-item transaction. Every later Draft mutation would lock Order then Payment and atomically retarget the unpaid/idle Payment with the recalculated total.

Strengths:

- closest to the current create path;
- current deferred equality trigger already permits atomic Draft updates; and
- current POS code/tests expecting one Payment per created Draft change less.

Material weaknesses:

- it cannot represent an empty Draft because Order and Payment amounts are positive; zero/dummy Payment targets would make the invariant meaningless and violate current Payment semantics;
- Payment is forced to mirror mutable cart composition even though settlement is forbidden until Confirmed;
- every item edit becomes a cross-context Order/Payment transaction and lock, increasing contention and deadlock surface;
- retargeting must be prohibited as soon as any attempt/activity exists, adding a Payment-owned Draft-retarget contract solely to support an Order concern; and
- first-item failure loses the required standalone Draft lifecycle and complicates creation idempotency versus item idempotency.

This remains a defensible fallback only if the Owner rejects empty Drafts and explicitly chooses first-item creation.

### Alternative B — create Payment at confirmation

**Recommended orchestration, insufficient alone.** Draft operations touch Orders and Catalog evidence only. Confirmation locks Order and creates Payment in the same transaction as frozen snapshots, status transition, and Audit.

Strengths:

- Payment begins exactly when the Order becomes payable;
- empty Draft and mutable server totals are natural;
- Draft edits avoid Payment coupling/locks; and
- rollback can preserve the existing all-or-nothing semantics.

Risk if adopted alone: current database enforcement would allow a Confirmed Order without a Payment because it checks equality only if a row exists. Alternative B therefore requires Alternative C's lifecycle presence rule.

### Alternative C — lifecycle-dependent Payment presence

**Recommended database contract, insufficient alone.** Draft may have zero or one Payment (one preserves legacy rows), but every Payment must be exact. Confirmed/Held/Expired require exactly one Payment at commit. This is expressible with the existing deferred constraint-trigger approach plus existing FK/unique indexes.

Strengths:

- explicitly closes the current presence gap;
- supports atomic insert-plus-transition without transient failure inside the transaction;
- retains exact total/currency enforcement and post-Draft freeze; and
- makes downstream Payment lookup assumptions database-backed.

It does not by itself define when the application creates the Payment, quote validation, idempotency, or recovery. It must be paired with B.

### Alternative D — separate Cart/PreOrder aggregate

**Rejected for this milestone.** A distinct aggregate could avoid changing Order/Payment timing by converting Cart to Order+Payment at checkout. No independently verified sharing, abandonment, pre-Order identity, or other lifecycle justifies it. It contradicts the rebaselined “Draft Order as Cart” direction, duplicates item/pricing/idempotency behavior, and creates a conversion boundary with more migration and audit work. Reconsider only if later evidence establishes an independent pre-Order lifecycle.

## 6. Comparative trade-off matrix

| Criterion | A: Payment at Draft | B alone: Payment at confirm | C alone: lifecycle invariant | Recommended B + C | D: separate Cart |
|---|---|---|---|---|---|
| Empty Draft | No, unless invalid dummy/zero target | Yes | Permits it | Yes | Yes |
| Server-only Draft totals | Requires Payment retarget every change | Natural | Does not define derivation | Natural | Natural but duplicated |
| Database exactness | Exact if every retarget is atomic | Equality only if Payment exists; presence gap | Strong lifecycle rule | Strong lifecycle rule | Exact only after conversion |
| Cross-context Draft coupling | High | None | None by itself | None | Conversion-time only |
| Confirmation atomicity | Payment already exists | Application can be atomic | Not specified | Order/snapshots/Payment/Audit one transaction | Conversion transaction |
| Legacy compatibility | Highest surface compatibility | Needs legacy handling | Designed to permit legacy Draft Payment | Explicit compatibility path | Largest behavioral change |
| Lock/deadlock surface | Order + Payment on every mutation | Order + new Payment at confirm | Policy only | Order first; existing Payment only for legacy/replay | New aggregate/conversion locks |
| POS 2B Payment read | Always found | Draft returns existing safe 404 | Policy only | Draft returns existing safe 404 | No Order to read until conversion |
| Architectural fit | Payment tracks non-payable cart | Payment starts at payable boundary | Supports ownership but is incomplete | Best fit with ADR ownership | Unsupported new boundary |
| Verdict | Safe fallback only if no empty Draft | Necessary, not sufficient | Necessary, not sufficient | **Recommend for Owner approval** | Reject absent new evidence |

## 7. Detailed invariant and transaction analysis

### 7.1 Target lifecycle and exact invariant

**Recommended invariant:**

1. Order total is Orders-owned and server-derived. Draft total is nonnegative; Confirmed/Held/Expired total is positive.
2. A new empty Draft has total `0`, no Payment, and the server-established currency for the bounded POS 2D contract. The current Catalog commercial contract is VND-only ([API contract, line 183](../architecture/after_four_api_contract.md); [`catalog_price_versions_currency_vnd`, `structure.sql`, lines 3058–3077](../../backend/db/structure.sql)); the browser does not choose currency.
3. A Draft may have no Payment. A legacy Draft may retain one Payment; if present, it must match exactly.
4. A Confirmed, Held, or Expired Order must have exactly one Payment.
5. Every Payment's `order_id`, target amount, and currency are bound to one existing Order and remain exact. `order_id` is immutable.
6. Order amount/currency are frozen across and after confirmation. Payment target/currency are frozen once the Order is non-Draft and whenever financial activity exists.
7. A Payment may not be deleted while its Order requires it. Runtime deletion remains denied for retained business ledgers.
8. Confirmation cannot commit unless the Payment row, exact total/currency, sold snapshots, confirmation evidence, and Audit evidence are all present.

Do **not** weaken `Orders::Domain::ValueObjects::Money` globally to make Payment or settled money zero-capable. Introduce an Orders-owned lifecycle-aware representation (for example, a nonnegative Draft total with a positive payable-total conversion) and enforce the same state rule in PostgreSQL. The exact item/subtotal/discount/tax formula remains a separate bounded contract; no unresolved tax, promotion, modifier-price, or rounding behavior may be invented.

### 7.2 Database enforcement strategy

**Recommended:** replace the current partial trigger surface, after populated-database proof, with deferred commit-time checks on:

- Order `INSERT` and relevant `UPDATE`;
- Payment `INSERT`, relevant `UPDATE`, and `DELETE`.

At final transaction state, the function must check Payment cardinality/presence by lifecycle and exact amount/currency in both directions. Preserve the Payment-to-Order FK and unique `payments.order_id`. Preserve the existing post-Draft freeze and immutable Payment commercial identity. Add a lifecycle-aware Order check equivalent to “Draft total ≥ 0; required-payment statuses total > 0.”

Constraint triggers are preferred over application-only checks because the condition spans two tables and must allow Order transition plus Payment insertion in either statement order within one transaction. A simple non-deferrable check cannot safely express that atomic final-state rule. A new `orders.payment_id` backlink is not required by current evidence: the existing unique Payment `order_id`, FK, and deferred cross-table function can express exact cardinality without adding a second relationship identity. If implementation investigation disproves that mechanism under PostgreSQL concurrency, it must return to Owner review rather than silently falling back to application checks.

The implementation migration must test direct SQL, Payment deletion, concurrent insert/delete/update, trigger coverage, constraint timing, deadlocks, and rollback. It must refuse—not silently repair—historical rows that violate the new rule.

### 7.3 Confirmation transaction

**Recommended applied path:** one local PostgreSQL transaction:

1. resolve trusted authorization and immutable Branch scope before domain mutation; client actor/Branch claims are not authority;
2. lock the Order row first;
3. check confirmation idempotency replay before stale-version rejection; an exact replay returns the committed Order/Payment result without revalidating or reinserting;
4. for a new attempt, validate `expected_version`, Draft status, nonempty items, and accepted-revision state;
5. sample one authoritative confirmation decision time after the Order lock;
6. call a narrow Catalog Application batch-validation port for every line at that time under a defined consistent-read contract;
7. fail closed if any line is unavailable, ineligible, inconsistent, or differs from the accepted Draft evidence; a difference requires a separate explicit reprice-and-review command, never silent acceptance;
8. freeze Orders-owned sold name/option/price-version/amount/currency/menu evidence and derive the exact positive total from persisted server facts;
9. find an existing Payment only for replay/legacy compatibility; an applied legacy-Draft confirmation may reuse it only when it is exact, unpaid, idle, and has no Payment Attempt or other financial activity, while any other legacy shape fails closed; otherwise create one through a Payment-owned adapter with that exact total/currency;
10. transition and persist the Order, exact Payment, snapshots, confirmation fingerprint/receipt, and approved Audit evidence; and
11. commit, allowing deferred database constraints to validate the final graph.

Any failure rolls the entire transaction back. No external provider call belongs in this transaction. Because a new Payment row is inserted rather than locked, the applied new-Draft path locks Order only before insertion. A legacy/replay path that encounters an existing Payment locks Order then Payment. The unique Payment-per-Order index and idempotency record resolve concurrent duplicate insertion; a unique loser re-reads only after the winning transaction is visible and then performs semantic replay/conflict validation.

### 7.4 Lock order and isolation assumptions

- Draft mutation: lock Order first; mutate subordinate Order Item/snapshot rows in deterministic item identity order if more than one; no Payment lock.
- Confirmation: lock Order first; Catalog consistent validation; then create Payment, or lock the existing legacy Payment after Order.
- Hold/Expire/settlement: lock Order then Payment, unchanged.
- Never lock Payment and then Order.
- Two confirmation attempts serialize on the Order. Hold cannot overtake an uncommitted confirmation because it also locks Order first. Expire candidate selection is advisory; its locked recheck remains authoritative.

Current Catalog quote reading issues several statements for Variant, Price, assortment, menu, and modifiers ([`active_record_commercial_terms_reader.rb`, lines 16–59 and 79–118](../../backend/app/contexts/catalog/infrastructure/persistence/active_record_commercial_terms_reader.rb)). It is not evidence of an atomic multi-line confirmation snapshot. The implementation package must define and prove one of: a batch query in a transaction snapshot, a publication-revision fence with recheck, or an equivalent Catalog-owned consistency contract. Per-line HTTP calls or several unconstrained reads are insufficient. The selected semantic point should be “commercially valid at the locked confirmation decision snapshot,” not an impossible promise that no Catalog fact can change immediately after sale.

## 8. Concurrency and idempotency analysis

| Race/replay | Required result |
|---|---|
| Two Draft mutations | Both lock the same Order. One applies; the stale expected version on the other returns `concurrent_modification`. No last-write-wins and no Payment touch. |
| Draft mutation vs confirmation | Both lock Order. Whichever obtains it first applies; the second rechecks status/version. A mutation after confirmation fails `order_not_editable`; confirmation after mutation must validate the new version and accepted quote state. |
| Same confirmation key/same fingerprint | Return the original committed Order and Payment reference with replay metadata. Do not requote, recreate Payment, extend deadline, or append another event. |
| Same confirmation key/different fingerprint | `idempotency_conflict`; never treat the key alone as proof of semantic equality. |
| Different confirmation keys concurrently | Order lock serializes. One confirms; the other returns invalid transition/conflict according to the approved public contract, without a second Payment. |
| Confirmation vs Hold | Hold sees Draft and rejects before Payment lookup if it locks first; if confirmation commits first, Hold locks the now-Confirmed Order then exact Payment and applies normal unpaid rules. |
| Confirmation vs Expire | An unconfirmed Draft is not an expiry candidate. A candidate must recheck the locked Confirmed status/deadline/Payment after confirmation commit. |
| Catalog change vs confirmation | Batch revalidate at the authoritative confirmation snapshot. If it differs from accepted Draft evidence, fail with a price/version conflict and require explicit reprice review. |
| Interrupted response after commit | Retry by the same key/fingerprint returns the durable result. The client must not infer rollback from timeout. |
| Interrupted request before commit | PostgreSQL rollback leaves no partial Payment/status/snapshot/Audit; retry may apply normally. |

**Recommended idempotency ownership:** Orders Application owns creation, item mutation, repricing/review, and confirmation command identities. Every mutation key is scoped at least to Branch/Order plus operation identity, persists a versioned SHA-256 request fingerprint over authoritative normalized fields, and retains enough result identity to replay after process failure. Browser totals and transient evaluated output are not fingerprint authority. Confirmation's fingerprint must bind the Order identity, caller/authorization identity required by the approved contract, expected Draft revision or accepted-pricing revision, and operation version. The exact canonical encoding and retention period must be specified before implementation; reusing the current key without a fingerprint is insufficient for the expanded confirmation semantics.

## 9. Audit Evidence analysis

**Required proposed producer operations, pending Owner approval:**

- Draft created under the new no-Payment semantics (either a new version of `order.created` or an explicitly approved compatible contract);
- item added;
- item changed;
- item removed;
- Draft repriced;
- revised quote reviewed/accepted; and
- Order confirmed with frozen commercial revision and Payment reference (new event version/contract if metadata or meaning changes).

Orders owns their business meaning and a narrow Audit port. Trusted Identity authorization supplies human actor/session/Branch provenance; a browser actor UUID is never sufficient. Each event needs an approved stable key, target, safe metadata allowlist, outcome, failure class, time semantics, store selection, and privacy treatment. Existing Branch event rows do not automatically approve an Organization-store producer or the new event vocabulary.

**Recommended failure semantics:** mutation, snapshots/total, idempotency receipt, Payment creation where applicable, and required Audit append participate in the same outer transaction. Required Audit failure aborts the business mutation. A retry with the same semantic identity must either replay the committed result or complete one full transaction; it must not duplicate the event. No after-commit best-effort append is acceptable for these authorized mutations.

## 10. Pricing and Commercial Quote boundary

### 10.1 What POS 2C actually provides

**Verified:** `QuoteVariantCommercialTerms#call` accepts a typed Catalog scope containing Branch, a typed Variant, selected modifier IDs, and a server `Time`. It combines sellability and selection validation and returns a `CommercialQuote` with Branch/Variant/product/category/names, acceptance/rejection, modifier facts, `menu_revision`, and `evaluated_at` ([`quote_variant_commercial_terms.rb`, lines 13–83](../../backend/app/contexts/catalog/application/queries/quote_variant_commercial_terms.rb); [`commercial_quote.rb`, lines 4–33](../../backend/app/contexts/catalog/application/contracts/commercial_quote.rb)). Its effective Price carries Branch, Variant, immutable Price-version ID, amount/currency, effective start, and resolution time ([`effective_variant_price.rb`, lines 4–7](../../backend/app/contexts/catalog/application/contracts/effective_variant_price.rb)).

**Verified:** the HTTP controller permits only `variant_id` and `selections`, supplies `Time.now.utc`, and rejects extra keys such as client `amount_minor` ([`catalog_controller.rb`, lines 96–110 and 211–229](../../backend/app/controllers/api/v1/catalog_controller.rb); [`catalog_commercial_reads_spec.rb`, lines 99–125](../../backend/spec/requests/catalog_commercial_reads_spec.rb)).

**Verified limitation:** the presenter ID is the derived string `branch_id:variant_id`, not a durable quote ID. The contract has no signed token, nonce, expiry/TTL, quantity, line total, Order total, or persisted acceptance identity ([`commercial_quote_presenter.rb`, lines 4–35](../../backend/app/presenters/api/v1/commercial_quote_presenter.rb)). `evaluated_at` and immutable `price_version_id` are evidence, but they do not prove that an earlier browser response remains sellable at confirmation.

### 10.2 Required Orders–Catalog seam

**Recommended:** Orders Application consumes Catalog Application through a narrow server-side port/adaptor; it does not call the HTTP controller and does not access Catalog Active Record classes.

On Draft mutation, Orders requests authoritative terms, rejects non-accepted/unavailable/inconsistent results, derives quantity × authoritative amount within the approved formula, and persists Orders-owned accepted quote evidence. The accepted evidence should include at least Branch/Variant/product/category identities and sold names, selected option identities/names, immutable Price-version ID, unit amount/currency, quantity, menu revision, evaluation time, and a deterministic accepted-evidence fingerprint. It is not a substitute for confirmation validation.

On confirmation, a Catalog-owned batch validation compares every accepted line to one authoritative snapshot. Unchanged evidence may be frozen as the sold snapshot. Changed evidence returns a structured difference; a separate reprice command persists revised evidence and requires explicit operator review before confirmation. “Revalidate and silently update” violates `ODB-CAT-09`.

`CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY` remains unresolved. The architecture is feasible with controlled test evidence, but real-price creation, mutation, confirmation, or payment-target creation must fail closed unless an actual eligible Published Price exists under approved authority. Internal cost, margin, approximate price bands, browser values, and defaults are not selling-price authority.

## 11. Compatibility and recovery analysis

### 11.1 Existing and historical rows

- Existing Orders and Payments are not silently rewritten, deleted, or backfilled with fabricated items, accepted quotes, or sold snapshots.
- Existing Drafts normally have one exact Payment because current application creation makes both atomically. The new database rule permits that legacy shape.
- A legacy Draft with Payment but without authoritative POS 2D items/snapshots must not enter new item/reprice/confirmation behavior through fabricated conversion. Keep the current bounded internal compatibility path if still needed, or block and require a separately approved, explicit, audited conversion policy.
- If an explicitly approved conversion later becomes necessary, it must prove the Payment is exact, unpaid, idle, and has no attempt/financial history; lock Order then Payment; and record provenance. This investigation does not authorize conversion.
- Migration preflight must report orphan, duplicate, missing-required, mismatched, illegal-zero, and lifecycle-inconsistent rows. Any such data blocks the migration for explicit remediation; no auto-repair.

### 11.2 API and consumer behavior

- New POS 2D Draft creation must not return a fabricated Payment reference. Current internal `CreateDraft::Result` does, so its composition/tests require deliberate versioned adaptation.
- The integrated POS 2B Payment read may continue returning `404 resource_not_found` for a Draft with no Payment; that behavior already exists and is tested.
- Confirmed/Held/Expired rows retain exactly one Payment, so settlement, Hold, Expire, review, and Preparation consumers keep their required lookup.
- Hold must check the locked Order's lifecycle before requiring a Payment snapshot so Draft-without-Payment fails by domain state, not storage absence.
- POS 2C remains a Catalog source and is not modified by this decision; the new batch validation port is a separately authorized integration contract.

### 11.3 Operational recovery

- Database rollback is the recovery for partial confirmation; no compensating Payment deletion is needed after a failed transaction.
- Retry after serialization, deadlock, connection loss, or uncertain HTTP response must use the same command key/fingerprint and read durable result state.
- Automatic retry is safe only for database-defined transient classes and only with semantic idempotency. No retry count/backoff policy is approved here.
- Integrity monitoring should detect lifecycle presence/equality drift, but monitoring is not enforcement and must never mutate rows silently.
- Restore and migration rehearsal must validate deferred triggers, unique/FK state, and the historical compatibility classification before activation.

## 12. Recommended architecture

The recommendation is **B + C: deferred Payment-target creation with a lifecycle-dependent exact database invariant**.

Target state model:

```text
new POS 2D Draft
  total >= 0; Payment absent; items mutable; accepted quote evidence mutable/reviewed
          |
          | one locked confirmation transaction
          | validate unchanged Catalog snapshot
          | freeze sold snapshots + positive total
          | create exact Payment + append Audit
          v
Confirmed
  positive frozen total; exactly one exact Payment; sold snapshots immutable
      | Hold (confirmed + unpaid)       | deadline expiry (confirmed + unpaid)
      v                                 v
Held                                  Expired
  exact Payment retained                exact Payment retained
```

The existing lifecycle statuses `cancelled` and `closed` are outside this POS 2D task. The migration design must preserve their existing data and may not infer new transition policy. Because any such row can only follow confirmation under the recommended new path, retaining its Payment is the conservative integrity behavior; changing cancellation/closure semantics requires separate Owner approval.

Why this is the strongest supported option:

1. It aligns the Payment aggregate with the point at which an Order becomes payable.
2. It makes empty Draft and mutable server pricing possible without dummy money.
3. It removes Payment locks from the high-frequency cart-edit path.
4. It preserves the existing local atomic transaction and Order-first lock discipline.
5. It strengthens the database from conditional equality to lifecycle presence plus equality.
6. It preserves downstream assumptions once an Order becomes settlement-eligible.
7. It provides a bounded legacy coexistence rule without fabricating history.

This recommendation becomes an approved architecture only after the decisions in the next section and a separately authorized ADR/change manifest.

## 13. Owner decisions required

| Decision | Requested Owner disposition | Why explicit approval is required |
|---|---|---|
| `OPP-ARCH-15` lifecycle | Approve B + C: no Payment for new Draft; exact Payment created atomically at confirmation | Changes established application behavior and resolves an ADR-listed open decision |
| PostgreSQL semantics | Approve Draft-optional / Confirmed-Held-Expired-required Payment presence, exact equality for every existing Payment, and zero only for Draft | Changes schema constraints and trigger coverage |
| Legacy Draft policy | Choose preserve current compatibility path, block from POS 2D mutation, or authorize a separately designed conversion | Historical rows lack authoritative items/quote/sold snapshots |
| Quote acceptance point | Approve authoritative confirmation-snapshot validation plus explicit reprice review on change | Current quote has no durable acceptance token/TTL and multi-read consistency is unproven |
| Audit producer contract | Approve event operations/versions, provenance, stable keys, metadata/failure classes, target store, and atomic fail-closed behavior | Existing writer presence does not authorize new producers or changed semantics |
| Exact Price dependency | Provide `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY` and actual Published Price evidence before real-price happy paths | Architecture feasibility is not commercial authority |
| Currency/initial formula bound | Confirm that the initial POS 2D slice consumes the current VND-only Catalog contract and identify the authorized total components | No multi-currency, modifier-price, promotion, tax, or rounding behavior may be inferred |
| Hold/Expire | Approve preservation with no policy change; only adapt Hold's early Draft rejection and rely on the stronger committed presence invariant | This task must not silently change exception behavior |

`ODB-CAT-39_PRODUCT_LIFECYCLE_POLICY` requires no decision here; it remains an Owner-confirmed exclusion.

## 14. Implementation work packages and dependency order

No package below is authorized by this investigation.

1. **2D-0 decision closure and manifest.** Owner dispositions above; ADR/change proposal; exact in-scope files, APIs, errors, capabilities, Audit registrations, formula bound, and legacy policy.
2. **2D-1 executable characterization.** Preserve current creation/confirmation/Hold/Expire/settlement behavior, lock order, rollback, POS 2B missing-Payment read, and populated legacy shapes before changing code.
3. **2D-2 Orders domain contract.** Draft nonnegative versus payable positive total; items; accepted/repriced/reviewed evidence; immutable sold snapshots; lifecycle and semantic fingerprint rules. No source work until authorized.
4. **2D-3 Catalog confirmation seam.** Batch Branch-scoped commercial validation with one decision time, consistency/fence semantics, structured differences, unavailable/inconsistent handling, and controlled evidence tests. Exact publication authority remains a runtime gate.
5. **2D-4 database and migration proof.** Add item/snapshot/idempotency persistence; lifecycle-aware total check; full deferred Order/Payment trigger coverage; populated-data refusal report; direct-SQL and concurrency proof; `structure.sql` update. Do not repair historical rows automatically.
6. **2D-5 Audit producer authorization and adapter.** Approved events/versions/provenance/store, atomic append, replay/conflict and failure-injection evidence.
7. **2D-6 application use cases.** Empty Draft create, Draft item mutation, reprice/review, and B+C confirmation transaction. Preserve Order-first locking and adapt legacy/replay behavior explicitly.
8. **2D-7 Presentation/API authorization.** Versioned POS 2D command resources, trusted Branch/actor scope, CSRF, exact capabilities, `If-Match`, idempotency headers, safe errors, and no client money authority.
9. **2D-8 compatibility and acceptance.** Hold/Expire/settlement regression; POS 2B/2C non-regression; migration rehearsal; concurrent race suite; failure recovery; no frontend, settlement, Preparation, inventory, reporting, cancellation, or closure expansion.

## 15. Risks and recorded limitations

1. **Owner approval is pending.** The recommendation is evidence-backed but not a final decision or ADR.
2. **Current quote is not a durable acceptance object.** It has price/version/evaluation evidence but no quote identity, token, TTL, quantity, or atomic multi-line snapshot.
3. **Catalog read consistency needs executable proof.** Current quote assembly spans multiple reads; the new batch/fence contract is design work.
4. **Exact Price publication authority is unresolved.** Real-price success must remain unavailable even if the lifecycle code is otherwise complete.
5. **Total formula scope is not fully approved.** Tax, promotions, modifier price deltas, service charge, complimentary items, and rounding cannot be inferred.
6. **Confirmation idempotency is currently key-only.** Expanded semantics require a versioned fingerprint/receipt.
7. **Current trigger has coverage gaps.** It does not run for Order insert or Payment delete and does not require Payment presence by status.
8. **Legacy Drafts have no truthful item/sold history.** Automatic conversion would fabricate commercial evidence.
9. **Hold currently assumes Payment before checking lifecycle.** It needs a bounded ordering adaptation for Draft-without-Payment while preserving Order-then-Payment locks.
10. **Runtime integration is not deployment approval.** POS 2B/2C source integration and any future 2D source do not establish Operational Acceptance, Production Authorization, or launch readiness.
11. **No application or database execution occurred.** This documentation investigation relied on source, schema, migration, test, ADR, and current-roadmap inspection only.

## Evidence inventory inspected

The decision used repository primary sources only, including:

- architecture: [ADR-0011](../architecture/adr/0011-project-wide-layered-ddd.md), [ADR-0012](../architecture/adr/0012-ordering-payment-preparation-ddd-boundaries.md), [ADR-0013](../architecture/adr/0013-integrated-security-program-architecture.md), the [Owner Decision Baseline](../architecture/after_four_owner_decision_baseline.md), [Business Domain Model](../architecture/after_four_business_domain_model.md), [Data Dictionary](../architecture/after_four_data_dictionary.md), current [API contract](../architecture/after_four_api_contract.md), [master POS report](../architecture/after_four_pos_master_execution_readiness_report.md), [feature status](../architecture/after_four_pos_business_features_status.md), and [project status register](../architecture/after_four_project_status_and_milestone_register.md);
- current POS 2D evidence: [scope discovery report](after_four_pos_2d_scope_discovery_and_implementation_planning_2026_12_04.md);
- Orders Domain/Application/Infrastructure: [`Order`](../../backend/app/contexts/orders/domain/aggregates/order.rb), [`Money`](../../backend/app/contexts/orders/domain/value_objects/money.rb), [`CreateDraft`](../../backend/app/contexts/orders/application/use_cases/create_draft.rb), [`Confirm`](../../backend/app/contexts/orders/application/use_cases/confirm.rb), [`Hold`](../../backend/app/contexts/orders/application/use_cases/hold.rb), [`ExpirePending`](../../backend/app/contexts/orders/application/use_cases/expire_pending.rb), repository/mapper, Payment port, unit of work, and Audit adapter;
- Payments Domain/Application/Infrastructure: Payment aggregate/snapshot, [`ConfirmSettlement`](../../backend/app/contexts/payments/application/use_cases/confirm_settlement.rb), repository, [`OrderingPaymentGateway`](../../backend/app/contexts/payments/infrastructure/adapters/ordering_payment_gateway.rb), Payment status query/reader/controller, and Payment records;
- Catalog quote boundary: quote query/contracts, commercial terms reader, effective Price, presenter/controller, Price-version/catalog integrity migrations, and request/domain tests;
- Audit: current Branch writer/schema, append-only/uniqueness protections, failure-injection tests, and the [Organization Audit logical contract](organization_level_audit_logical_contract_design.md);
- database: [`structure.sql`](../../backend/db/structure.sql), foundation migrations, [`20261202121000_enforce_order_payment_contract.rb`](../../backend/db/migrate/20261202121000_enforce_order_payment_contract.rb), Catalog commercial/integrity migrations, FKs, indexes, functions, and deferred triggers; and
- tests: Orders use-case/persistence/concurrency specs, Payment integrity/concurrency/deadline specs, transaction failure evidence, Catalog quote/read specs, POS read request specs, and architecture dependency/composition specs.

The evidence is sufficient to recommend B + C for Owner decision. It is not sufficient to claim approval, implementation completeness, commercial price authority, or production readiness.
