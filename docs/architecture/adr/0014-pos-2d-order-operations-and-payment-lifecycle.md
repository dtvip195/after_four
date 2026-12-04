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
- Every changed item in an explicit repricing command appends an Orders-owned Repricing Acceptance before the transaction commits. It records the prior and newly accepted Price Version, commercial fingerprint, unit amount, publication-decision reference, currency, quantity, trusted actor/time, correlation, and the `(Order, operation, key)` receipt identity. A per-item sequence preserves every transition; the current item terms do not replace that history.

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
- PostgreSQL permits `Draft.total_amount >= 0` generally, but an empty schema-version `2` Draft must have exactly zero total; every non-Draft total is positive.
- PostgreSQL requires Order total/currency to equal its Order Items, forbids confirmed evidence on Draft, requires confirmed evidence after Draft, and requires a nonempty schema-version `2` Order after confirmation. Order Item ownership is immutable in both the application persistence model and PostgreSQL; reparenting is not a supported business operation.
- The Repricing Acceptance relation is append-only, references its exact Order/Branch and operation receipt, and rejects update/delete at the database boundary. Item, receipt, repricing evidence, and Audit append commit atomically.
- Populated migration preflight refuses incompatible required-Payment history without repair. Rollback refuses when zero-total Drafts make restoration unsafe; retained commercial evidence is irreversible.

### Transactions, locking, versioning, and replay

- Draft mutations and confirmation lock Order first. Confirmation then creates Payment or locks an existing legacy Payment. Settlement, Hold, and Expire retain Order-then-Payment lock order.
- `lock_version` changes with every applied Order mutation or lifecycle transition. `If-Match` is required for item, repricing, and confirmation commands.
- Creation is Branch/key scoped. Item and repricing commands persist append-only `(Order, operation, key)` receipts with versioned SHA-256 semantic fingerprints and result identity.
- Organization Audit attempts use `orders/<operation>/<order-id>/<sha256(client-key)>`. This collision-safe producer identity matches the command receipt scope without weakening Organization Audit uniqueness: same Order/operation retries are singular, while the same client key remains valid for another Order or another operation.
- Confirmation persists its key and fingerprint on Order and returns Payment reference. Identical replay does not re-quote, recreate Payment, extend deadline, or append Audit. Changed input under the same key is `idempotency_conflict`.
- Required Audit append participates in the same transaction. Any persistence, Payment, receipt, or Audit failure rolls the command back.
- Confirmation rejects an ambient transaction whose actual isolation is weaker than `REPEATABLE READ` before locking or mutating the Order. An ambient `REPEATABLE READ` transaction is joined through a nested savepoint while retaining the same Audit transaction identity.
- Hold checks locked Order lifecycle before Payment lookup, so a Payment-less Draft fails by domain state rather than storage absence.

### Audit evidence and authorization provenance

- The six human POS 2D commands append only through the Audit Evidence Application boundary under registered producer `orders.pos_operations`, event schema version `1`, target `orders.order`, and outcome `succeeded`.
- The sealed Identity authorization is the sole source of Organization, Branch, actor User, Session, capability, authority kind, Role Assignment, Employee reference when present, assurance reference when present, and correlation. Client provenance fields are rejected by the HTTP boundary.
- Audit metadata stores canonical before/after evidence plus SHA-256 digests. Repricing Audit evidence describes every accepted transition; the Orders-owned acceptance relation retains queryable commercial history.
- Organization and Branch are not interchangeable: Organization scopes the Audit event, while the exact Branch remains required registered metadata and must match the authorized Order scope.
- The pre-existing internal Hold and Expire lifecycle paths are not among the six POS 2D human command routes. They retain their legacy Branch Audit events until a separately approved system-actor producer contract exists; this ADR does not fabricate human Session or authorization provenance for them.

### Authorization and HTTP boundary

- Identity supplies sealed `BusinessAuthorization`. A composition adapter verifies the exact capability and issues operation-specific sealed Orders authorization.
- `pos.orders.create`, `pos.orders.update`, and `pos.orders.confirm` are distinct capabilities. Staff receives bounded update under the existing exact-Branch policy; Owner and Branch Manager rules are unchanged.
- Mutation routes are Branch nested and require session authentication, same origin, CSRF, exact Branch authorization, opaque `Idempotency-Key`, and—except creation—quoted Order `If-Match`.
- Branch mismatch is concealed as `resource_not_found`. Client actor, role, capability, or price claims never create authority.
- Quantities are actual JSON integers from 1 through 99. Floating-point JSON numbers (including `1.0`), strings, booleans, null, missing members, and out-of-range values receive structured validation errors; programming defects are not converted by a blanket controller rescue.

### Shared application support

Add-item, quantity-change, repricing, and confirmation share one narrow `CommercialQuoteSupport` component for accepted-quote validation, accepted-term construction, and selection reconstruction. Their authorization, scope, fingerprints, receipts, replay results, and mutations remain explicit because their inputs and evidence differ. A generic command envelope was rejected: it would couple unrelated use cases, obscure transaction ordering, and make commercial and Audit evidence harder to review merely to remove superficial repetition.

## Alternatives considered

- Payment at Draft creation and retargeting after each edit: rejected because it couples non-payable Cart state to Payment, cannot represent an empty Draft without a dummy target, and expands lock surface.
- Deferred Payment without database presence enforcement: rejected because Confirmed could commit without its financial target.
- Separate Cart aggregate: rejected because Draft Order satisfies the lifecycle without conversion duplication.
- Silent quote adoption at confirmation: rejected by `ODB-CAT-09`; repricing is explicit and audited.
- Client quote/total or internal cost/margin: rejected because none is selling-price authority.
- A generic mutation-command framework: rejected because only quote validation is a stable shared responsibility; authorization and receipt similarities do not justify hiding each use case's distinct domain and evidence sequence.

## Consequences

POS 2D operates with controlled eligible Published Price evidence. Real-price operation remains fail-closed until `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY` supplies actual authorized Published Prices. This ADR authorizes no Price publication, frontend, Payment settlement, Preparation, inventory, reporting, cancellation, closure, deployment, or Production Authorization.

`OPP-ARCH-15` is resolved by this ADR. `OPP-ARCH-13`, `OPP-ARCH-14`, and `OPP-ARCH-16` remain unresolved.
