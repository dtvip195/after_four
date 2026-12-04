---
status: accepted
date: 2026-12-04
---

# ADR-0014: POS 2D Order operations and lifecycle-dependent Payment targets

**Document status:** CANONICAL

**Decision status:** Accepted

**Implementation status:** Implemented

**Owner classification:** `OWNER_DELEGATED_POS_2D_TECHNICAL_DECISION`

**Decision date:** 2026-12-04

**Provenance:** The Owner's POS 2D Autonomous End-to-End Delivery authorization delegated the technical decisions required to deliver Order Operations. This ADR is not a claim that the Owner separately approved each implementation detail or supplied exact selling prices.

## Context

ADR-0012 left `OPP-ARCH-15`, the timing of Payment-target creation, unresolved. The former Phase 1 path required a positive caller-supplied Order total and created Payment with the Draft. That shape could not safely support POS 2D: Draft Order is the Cart, may be empty, is priced only from server-authoritative Catalog evidence, and remains mutable until confirmation.

PostgreSQL already uses deferred constraint triggers for cross-table financial integrity and the system already requires Order-first locking. POS 2C supplies Branch-scoped sellability, modifier validation, Published Price-version evidence, and menu revision. It does not supply a durable browser quote token, and exact Price publication authority remains unresolved.

## Decision

### Aggregate and lifecycle

- Draft Order is the Cart. No separate Cart aggregate is introduced.
- A new POS 2D Draft uses commercial schema version `2`, may contain no items, has total `0 VND`, and has no Payment.
- Order owns Order Item entities, accepted commercial evidence, line totals, Order total, confirmation, and immutable sold evidence.
- Only Draft Orders are editable. Confirmation freezes every item and its commercial provenance. Later Catalog changes never rewrite sold evidence.
- Legacy schema-version `1` Orders remain readable and keep their existing Payment and total evidence. Migration does not invent historical items, actors, prices, or Payments.

### Authoritative commercial terms and calculation

- The client supplies Variant identity, modifier selections, quantity, and optional note. It never supplies authoritative price, line total, Order total, discount, tax, fee, or sold evidence.
- Orders Application consumes Catalog Application through a composition adapter. Orders never accesses Catalog Infrastructure directly or calls the HTTP quote endpoint.
- Accepted evidence contains Branch, category/product/variant identities and names, selected modifier identities and names, immutable Price-version ID, publication-decision reference, unit amount/currency, menu revision, evaluation/acceptance times, and a deterministic semantic fingerprint.
- A Published Price is usable only when Catalog accepts it and it carries a publication-decision reference. Missing, invalid, unavailable, or inconsistent evidence fails closed.
- The semantic fingerprint excludes evaluation time so unchanged terms revalidate stably. Evaluation time remains recorded evidence.
- Confirmation runs in a PostgreSQL `REPEATABLE READ` transaction and revalidates all lines at one post-lock decision time. Any semantic difference returns `price_version_conflict`; only explicit repricing may accept revised terms.

The bounded calculation policy is:

```text
currency              = VND integer minor units
quantity              = integer 1..99
line_total            = unit_price_amount × quantity
order_total           = sum(line_total for every current item)
rounding               = none; inputs and results are integers
tax/discount/fee       = absent from this slice
modifier price delta   = excluded from this slice
zero/free item         = excluded from this slice
manual price override  = prohibited
overflow               = fail before exceeding signed bigint
```

This formula is a delegated bounded technical decision. It does not resolve future tax, promotion, service-charge, complimentary-item, or price-changing Modifier policy.

### Payment timing and database integrity

- Payment is optional only while Order is Draft. Draft mutation and repricing do not create or retarget Payment.
- Confirmation creates the exact Payment target in the same transaction as Order transition, sold-evidence freeze, and Audit append.
- A legacy Draft Payment may be reused only when exact, unpaid, idle, financially zero, and without attempts. Other shapes fail closed.
- PostgreSQL requires any Payment to match its Order amount and currency. Confirmed, Held, and Expired Orders require exactly one Payment. Payment `order_id` is immutable; required Payment deletion is rejected.
- PostgreSQL permits `Draft.total_amount >= 0` and requires every non-Draft total to be positive.
- PostgreSQL requires Order total/currency to equal its Order Items, forbids confirmed evidence on Draft, requires confirmed evidence after Draft, and requires a nonempty schema-version `2` Order after confirmation.
- Populated migration preflight refuses incompatible required-Payment history without repair. Rollback refuses when zero-total Drafts make restoration unsafe; retained commercial evidence is irreversible.

### Transactions, locking, versioning, and replay

- Draft mutations and confirmation lock Order first. Confirmation then creates Payment or locks an existing legacy Payment. Settlement, Hold, and Expire retain Order-then-Payment lock order.
- `lock_version` changes with every applied Order mutation or lifecycle transition. `If-Match` is required for item, repricing, and confirmation commands.
- Creation is Branch/key scoped. Item and repricing commands persist append-only `(Order, operation, key)` receipts with versioned SHA-256 semantic fingerprints and result identity.
- Confirmation persists its key and fingerprint on Order and returns Payment reference. Identical replay does not re-quote, recreate Payment, extend deadline, or append Audit. Changed input under the same key is `idempotency_conflict`.
- Required Audit append participates in the same transaction. Any persistence, Payment, receipt, or Audit failure rolls the command back.
- Hold checks locked Order lifecycle before Payment lookup, so a Payment-less Draft fails by domain state rather than storage absence.

### Authorization and HTTP boundary

- Identity supplies sealed `BusinessAuthorization`. A composition adapter verifies the exact capability and issues operation-specific sealed Orders authorization.
- `pos.orders.create`, `pos.orders.update`, and `pos.orders.confirm` are distinct capabilities. Staff receives bounded update under the existing exact-Branch policy; Owner and Branch Manager rules are unchanged.
- Mutation routes are Branch nested and require session authentication, same origin, CSRF, exact Branch authorization, opaque `Idempotency-Key`, and—except creation—quoted Order `If-Match`.
- Branch mismatch is concealed as `resource_not_found`. Client actor, role, capability, or price claims never create authority.

## Alternatives considered

- Payment at Draft creation and retargeting after each edit: rejected because it couples non-payable Cart state to Payment, cannot represent an empty Draft without a dummy target, and expands lock surface.
- Deferred Payment without database presence enforcement: rejected because Confirmed could commit without its financial target.
- Separate Cart aggregate: rejected because Draft Order satisfies the lifecycle without conversion duplication.
- Silent quote adoption at confirmation: rejected by `ODB-CAT-09`; repricing is explicit and audited.
- Client quote/total or internal cost/margin: rejected because none is selling-price authority.

## Consequences

POS 2D operates with controlled eligible Published Price evidence. Real-price operation remains fail-closed until `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY` supplies actual authorized Published Prices. This ADR authorizes no Price publication, frontend, Payment settlement, Preparation, inventory, reporting, cancellation, closure, deployment, or Production Authorization.

`OPP-ARCH-15` is resolved by this ADR. `OPP-ARCH-13`, `OPP-ARCH-14`, and `OPP-ARCH-16` remain unresolved.
