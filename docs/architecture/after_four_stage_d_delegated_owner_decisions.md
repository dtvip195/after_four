# AFTER FOUR Stage D Delegated Owner Decisions

**Document status:** ACTIVE
**Decision date:** 2026-12-13 (Asia/Tokyo)
**Authority:** Owner-delegated Stage D implementation authority
**Decision classification:** `DELEGATED_OWNER_DECISION_APPROVED`

These records define system and first-Branch operating policy within the authorized Stage D scope. They do not claim that the Owner personally signed each individual policy. They do not create factual Recipes, counts, supplier prices, receipts or waste history.

## Decision register

### `STAGE-D-DD-01` — Inventory bounded-context ownership

- **Selected policy:** A dedicated Inventory context owns material master, operational Recipe lifecycle, receipt/count/consumption/waste evidence, ledger, position projection and management valuation. Catalog retains Product/Variant and sellability; Preparation retains execution.
- **Alternatives:** extend Catalog; extend Preparation; generic shared inventory module.
- **Rationale:** Inventory has independent aggregates, authorization, audit, persistence and concurrency rules. See [ADR-0022](adr/0022-stage-d-inventory-context-and-ledger.md).
- **Risk/impact:** one new context and explicit adapters; no cross-context Active Record relation.
- **Acceptance:** strict package boundary, Application contracts, no duplicate product/price authority.

### `STAGE-D-DD-02` — Branch-owned material identity

- **Selected policy:** Material identity is stable and unique by canonical code inside an exact Branch. The first-Branch model has no transfers or shared/central location. `ingredient`, `buy_finished` and `packaging` are explicit; only BUY finished material may reference a Catalog Variant.
- **Alternatives:** Organization-wide material; supplier-SKU identity; automatic fuzzy merge.
- **Rationale:** matches `P2B-INV-OD-01`, avoids premature multi-location policy, and prevents supplier names from becoming stock identity.
- **Risk/impact:** later chain expansion needs an explicit migration/consolidation workflow; no automatic merge.
- **Acceptance:** Branch unique constraints and concealed cross-Branch access.

### `STAGE-D-DD-03` — Exact UOM and conversion policy

- **Selected policy:** Base units are `g`, `ml`, and `each`; exact built-in conversions are kg↔g and l↔ml. A package/custom purchase unit requires an explicit positive purchase-to-base factor. Density conversions are unavailable without future material-specific authority.
- **Alternatives:** floats; arbitrary free-form conversions; density assumptions.
- **Rationale:** preserves exact quantities and rejects ambiguous cross-dimension conversion.
- **Risk/impact:** operator must establish a verified pack factor before receiving that unit.
- **Acceptance:** BigDecimal only, incompatible dimensions rejected, original and normalized quantities retained.

### `STAGE-D-DD-04` — Operational Recipe lifecycle

- **Selected policy:** Each Recipe is a versioned Branch/Catalog-Variant aggregate with immutable components and lifecycle `draft → submitted → approved → effective → superseded`. Approval and activation are distinct attributable operations. Each activated version has a non-overlapping effective interval; scheduling a later version retains the prior version until the new effective timestamp.
- **Alternatives:** overwrite one Recipe; publish on save; import Commercial candidates as approved.
- **Rationale:** separates factual authoring from governance and preserves the version used by consumption.
- **Risk/impact:** actual operations remain gated until formulas and yields are entered and approved.
- **Acceptance:** one current/scheduled effective version per Branch/Variant; Preparation resolves the version whose interval contains Item start; historical versions retained; no candidate import.

### `STAGE-D-DD-05` — MAKE and BUY behavior

- **Selected policy:** MAKE automation requires an effective Recipe. BUY finished goods use received finished-good quantities and actual-cost evidence, not a fabricated Recipe.
- **Alternatives:** infer classification from name/category; create one-line Recipe for BUY.
- **Rationale:** classification is a business fact and cannot be guessed.
- **Risk/impact:** variant linkage remains manual and attributable.
- **Acceptance:** no automated consumption without effective Recipe; BUY has direct material/Variant linkage.

### `STAGE-D-DD-06` — Lightweight supplier receiving

- **Selected policy:** Supplier plus posted Goods Receipt is the minimum procurement boundary. Accepted quantity posts stock once; rejected quantity and document evidence remain visible. A price is `verified_actual` only with amount and evidence; otherwise quantity is `missing` cost and unvalued.
- **Alternatives:** full Purchase Order/AP; supplier quote as actual cost; mandatory invented cost.
- **Rationale:** physical receipt is authoritative for what entered the café; invoice does not imply payment.
- **Risk/impact:** PO planning and payable status remain out of scope.
- **Acceptance:** idempotent receipt, normalized quantity, actor/time/evidence, no false zero cost.

### `STAGE-D-DD-07` — Ledger and position projection

- **Selected policy:** Every non-zero physical change appends a movement. A lock-versioned position is updated in the same transaction and can be reconciled to ledger sequence. Evidence is immutable; corrections/reversals are new facts.
- **Alternatives:** mutable balance only; recompute every request; edit erroneous movements.
- **Rationale:** balances stay fast while history remains attributable and auditable.
- **Risk/impact:** forward-only schema correction and operational correction commands are required.
- **Acceptance:** row locking, sequence/idempotency uniqueness, append-only triggers, no lost update.

### `STAGE-D-DD-08` — Uninitialized and negative stock

- **Selected policy:** `NOT_INITIALIZED`, verified zero, positive unvalued and positive valued are distinct. Silent negative stock is prohibited. No fictitious movement is created to allow preparation.
- **Alternatives:** initialize at zero; allow negative and reconcile later.
- **Rationale:** implements `P2B-INV-OD-02` and preserves factual boundaries.
- **Risk/impact:** an effective Recipe can block Item start until a count/receipt establishes sufficient stock.
- **Acceptance:** database nonnegative constraint and domain failure codes `stock_not_initialized`/`insufficient_stock`.

### `STAGE-D-DD-09` — Stocktake and opening inventory

- **Selected policy:** A count session captures book quantity, movement sequence, physical quantity and optional verified unit cost at its cutoff. Owner/exact Branch Manager posts a reason-bound variance correction after action-level WebAuthn. Movements recorded after the cutoff are preserved because the captured variance is applied to the current balance. An uninitialized opening count fails closed and requires recount if another operation initializes stock before posting. A zero physical opening count initializes authoritative zero without fabricating a movement.
- **Alternatives:** count immediately overwrites balance; silent auto-adjustment; fictional opening seed.
- **Rationale:** implements `P2B-INV-OD-06` and preserves original count evidence.
- **Risk/impact:** operators still need a controlled cutoff; an opening count raced by first receipt is deliberately rejected instead of guessed.
- **Acceptance:** original lines immutable, later movement preserved, correction attributable, stale version rejected.

### `STAGE-D-DD-10` — Consumption at Preparation Item start

- **Selected policy:** Expected material consumption is recognized exactly once when a Preparation Item successfully starts. The selected effective Recipe version and cost basis are persisted. The call shares the Preparation transaction boundary.
- **Alternatives:** Order acceptance, payment, dispatch, completion.
- **Rationale:** start best approximates physical use, avoids consuming cancelled-before-start items, and retains use if an already-started Order later cancels.
- **Risk/impact:** preparation-before-start physical behavior would need procedure correction/waste evidence.
- **Acceptance:** retries replay; start rolls back on Inventory intervention; accepted Order/Payment never rewritten.

### `STAGE-D-DD-11` — No ingredient reservation in first Branch

- **Selected policy:** Do not reserve ingredients at Order acceptance/payment/dispatch. Serialize and check physical stock at Preparation start.
- **Alternatives:** full reservation/release/expiry lifecycle.
- **Rationale:** the small single-Branch operation already has explicit manual sellability and does not justify another state machine.
- **Risk/impact:** concurrent accepted Orders can exceed remaining ingredients; staff receive a recoverable preparation intervention and use stockout/cancellation/remake procedures.
- **Acceptance:** no reservation tables, no double deduction, no retroactive Order mutation.

### `STAGE-D-DD-12` — Manual sellability remains authoritative when evidence is incomplete

- **Selected policy:** Missing/unapproved Recipe or unavailable Inventory read never makes a Product available and never fabricates consumption. Existing Catalog manual stockout remains controlling. With an effective Recipe, verified stock is enforced at start.
- **Alternatives:** derive all sellability from Recipe immediately; fail open on Inventory errors.
- **Rationale:** current real Recipe/count coverage is incomplete; Stage C stockout is already safe and explicit.
- **Risk/impact:** automatic pre-sale availability is deferred.
- **Acceptance:** no Recipe permits manual flow; effective Recipe shortage fails closed at start.

### `STAGE-D-DD-13` — Waste taxonomy

- **Selected policy:** Record `expired_spoiled`, `preparation_error`, `dropped_damaged`, `remake`, `stocktake_discrepancy`, or `other` with explanation, actor, time, Branch, quantity and movement. Expected Recipe loss is not actual waste.
- **Alternatives:** generic adjustment; erase normal consumption; infer waste automatically.
- **Rationale:** implements `P2B-INV-OD-04B` with a small operational taxonomy.
- **Risk/impact:** staff training is required for consistent reason selection.
- **Acceptance:** separate append-only waste evidence and cost when the basis is known.

### `STAGE-D-DD-14` — Moving weighted average valuation

- **Selected policy:** Use moving weighted average per material in VND with exact decimals. Receipts with missing cost make the positive balance explicitly unvalued. Consumption/waste snapshot the applicable average at posting; later receipts do not rewrite history.
- **Alternatives:** FIFO; standard-only cost; zero for missing price.
- **Rationale:** appropriate operational complexity for one café while preserving historical cost evidence.
- **Risk/impact:** an unknown-cost layer conservatively makes valuation unavailable until factual reconciliation.
- **Acceptance:** exact arithmetic, immutable movement cost, missing never becomes zero.

### `STAGE-D-DD-15` — Management reporting boundary and authorization

- **Selected policy:** Quantity views are available to Staff; Staff may record receiving/count/waste. Owner and exact Branch Manager manage master/Recipe and read costs. Recipe approval/activation and stocktake posting require action-bound step-up. Reports are management estimates, never general-ledger, tax or statutory output.
- **Alternatives:** expose costs to every Staff user; treat management margin as accounting profit.
- **Rationale:** cost data is sensitive and the requested scope explicitly excludes accounting.
- **Risk/impact:** management reporting is cohort-based and refund allocation is an explicit estimate; it must not be presented as statutory accounting.
- **Acceptance:** distinct capabilities, fail-closed backend, missing assurance labels, no frontend-only authorization.

### `STAGE-D-DD-16` — Historical sales, refund and margin definition

- **Selected policy:** For Inventory consumption in the selected period, gross sales use the immutable historical Order Item `line_total_amount` once per source Order Item. A remake adds consumption cost but no second sale. Only succeeded refunds are included, allocated pro rata across the Order's historical line totals. Net sales is gross sales less that allocation. Management gross margin is net sales less actual snapshotted consumption cost; contribution after waste is shown separately. Any missing or inconsistent Order, Payment, refund, currency or cost evidence makes the dependent result unavailable.
- **Alternatives:** latest Catalog Price; current Payment refunded total for historical periods; double-count remake sales; treat waste as hidden COGS; return zero on missing evidence.
- **Rationale:** preserves historical Price authority, Stage B refund evidence and the physical economics of remakes while avoiding false precision.
- **Risk/impact:** Order-level partial refunds have no item attribution, so pro-rata allocation is a labeled management estimate. Reports are consumption-cohort views, not a revenue-recognition ledger.
- **Implementation impact:** Inventory consumes Orders and Payments Application read contracts through a composition-root adapter; Inventory never reads foreign tables or models.
- **Acceptance:** historical price tests, succeeded-refund cutoff tests, remake de-duplication, source reconciliation, product visibility and fail-closed assurance.

## Business-data gate

As of the Stage D implementation baseline, 48 candidate MAKE combinations remain proposals, 0 are approved operational Recipes, and 0/52 combinations have verified/calculable cost evidence. Runtime remains empty until authorized operators enter factual records. Test fixtures use explicit `synthetic` names and disposable databases only.
