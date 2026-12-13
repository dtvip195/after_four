# AFTER FOUR Stage D Completion Report

**Document status:** ACTIVE

**Report date:** 2026-12-13 (Asia/Tokyo)

**Software verdict:** `STAGE_D_COMPLETE`

**Operational verdict:** `STAGE_D_OPERATIONAL_ACCEPTANCE_PARTIAL`

The software is complete for review and non-Production rehearsal. Operational acceptance remains partial because no factual material register, physical opening count, approved operational Recipe, supplier purchase evidence, or Staff rehearsal was created by this workstream.

## 1. Executive result

Stage D delivers six integrated capabilities for the first Branch:

- Branch-owned ingredient/material master with exact UOM and provenance.
- Versioned Recipe/BOM authoring, approval, activation, effective intervals, and history.
- Lightweight supplier and receiving evidence with accepted/rejected quantity and optional verified actual cost.
- Append-only movement ledger, explicit uninitialized positions, controlled stocktake, and cutoff-safe variance posting.
- Exactly-once Recipe consumption at Preparation Item start plus attributable waste.
- Moving-weighted-average valuation and management-only product cost, sales, refund, margin, contribution, and trend visibility.

No real Recipe, stock quantity, supplier price, receipt, stocktake, waste, or historical consumption was fabricated. No Stage E capability, shared Development database mutation, Production operation, merge, or deployment is part of this delivery.

## 2. Repository baseline and delivery scope

- Source repository: `/Users/tad/project/after_four`
- Dedicated worktree: `/Users/tad/project/after_four-stage-d`
- Branch: `feat/stage-d-inventory-cost-visibility`
- Pull Request base: `development`
- Verified starting SHA and `origin/development`: `d1271eba5db63ef21ce539f44308f2029725a7e7`
- The baseline already contained Stage A, Stage B PR #204, Stage C PR #205, LR-A04, Payments, Cash, Refund, Daily Closing, Preparation, Handoff, Printing, and manual stockout contracts.
- Four unrelated `.DS_Store` files already present in the original repository were preserved and never copied into or staged from the Stage D worktree.

## 3. D-01 — Material master: complete in software

Inventory owns stable Branch material codes, operational kind (`ingredient`, `buy_finished`, `packaging`), category, canonical base unit, purchase unit/factor, active flag, storage/perishability/lot attributes, optional BUY Catalog Variant linkage, actor, and provenance. Positions begin `NOT_INITIALIZED`; creation never invents quantity or cost.

Supported exact conversions are kg↔g, l↔ml, and count `each`. A custom purchase unit requires an explicit positive factor. Incompatible dimensions, invalid decimals, and duplicate Branch codes fail closed. Automatic fuzzy merging and density assumptions are excluded.

## 4. D-02 — Recipe/BOM: complete in software

Operational Recipes are immutable-component, Branch/Variant versions with batch yield, serving yield, factual evidence reference, creator/reviewer evidence, optimistic versioning, and lifecycle `draft → submitted → approved → effective → superseded`. Approval and activation require distinct commands; action-bound step-up applies to both approval and activation.

Effective intervals do not overlap. A scheduled later version preserves the prior version through its cutoff, and Preparation resolves the version whose interval contains Item start. Commercial candidate files are not imported or approved. BUY finished goods use direct receiving evidence rather than a fabricated Recipe.

## 5. D-03 — Supplier and receiving: complete in software

The lightweight Supplier/Goods Receipt boundary records supplier, document reference, original purchase quantity/unit, accepted/rejected quantity, normalized base quantity, condition/lot/expiry evidence, actor, and posting time. Accepted quantity posts once; a fully rejected line remains evidence and creates no stock movement.

Actual cost is accepted only as `verified_actual` with amount and evidence. Missing cost is explicitly `missing`; quantity may be received but valuation becomes unavailable. Purchase Order, Accounts Payable, supplier marketplace, and invoice-payment inference remain excluded.

## 6. D-04 — Ledger and stocktake: complete in software

Every non-zero stock change appends an immutable movement with Branch, material, sequence, quantity, balance, cost snapshot, source, actor, time, and idempotency evidence. A row-locked position projection is updated in the same transaction. Negative stock is prohibited.

Stocktake stores the count cutoff, original physical/book quantity, movement sequence, optional verified unit cost, and actor. Posting requires Owner/exact Branch Manager action-bound step-up and a reason. It applies the captured variance to the current position, preserving later movements. A first count raced by another initializing operation fails closed and requires recount. Cursor pagination is stable for histories larger than the 200-row page maximum.

## 7. D-05 — Consumption and waste: complete in software

Preparation calls an Inventory Application port inside the same Item-start transaction. With an effective Recipe, the system locks positions, validates initialized/sufficient stock, snapshots the Recipe/cost basis, and appends one consumption per Preparation Item. Retry replays. Failure rolls the Item start back without modifying Order or Payment.

Cancellation after start does not erase consumption. A remake's distinct Preparation Item produces additional consumption without another sale. No ingredient reservation state machine was added for the single-Branch model. Missing Recipe retains Stage C manual sellability control; effective-Recipe shortage creates a recoverable intervention. Waste is a separate attributable event with the approved reason taxonomy.

## 8. D-06 — Cost and margin: complete in software

Moving weighted average in exact decimals is the primary valuation method. Receipt, consumption, and waste movements retain their applicable cost basis; later purchases do not rewrite history. Unknown cost propagates `missing_input`, never zero.

Management reporting includes inventory value, effective Recipe standard cost, actual consumption/waste cost, product cost visibility, and daily cost trend. Gross sales use historical Order Item line snapshots once per source item. Succeeded Refunds before the reporting cutoff are allocated pro rata. Remakes increase cost without duplicating sales. Gross margin is net cohort sales less actual consumption; contribution after waste is separate. Missing/inconsistent Order, Payment, Refund, currency, or cost evidence fails closed. These are management estimates, not tax, general-ledger, statutory, or certified accounting results.

## 9. Architecture and authorization

[ADR-0022](../architecture/adr/0022-stage-d-inventory-context-and-ledger.md) establishes the dedicated Inventory bounded context. Inventory owns physical material/Recipe/ledger/valuation facts; Catalog retains Product/Variant and manual sellability; Preparation retains execution; Orders and Payments retain commercial and financial authority. Composition-root adapters consume typed Application contracts, and Inventory never reads foreign Infrastructure.

Authorization is Branch-scoped and backend authoritative:

- Staff: Inventory read and receiving/count/waste recording.
- Owner and exact Branch Manager under Session MFA: Staff operations plus material/supplier/Recipe management and cost reporting.
- Recipe approval/activation and stocktake posting: action-bound step-up in addition to the capability check.
- Cross-Branch and untrusted authorization are concealed or denied fail-closed.

No new gem or frontend runtime dependency was added; existing Rails, PostgreSQL, React, shadcn/ui, Lucide, and exact-decimal string contracts were sufficient.

## 10. API and frontend workflows

All API routes are under `/api/v1/branches/:branch_id`:

- `GET /inventory`
- `GET /inventory/cost-report`
- `POST /inventory/materials`
- `POST /inventory/suppliers`
- `POST /inventory/recipes`
- `POST /inventory/recipes/:id/submissions`
- `POST /inventory/recipes/:id/approvals`
- `POST /inventory/recipes/:id/activations`
- `POST /inventory/receipts`
- `POST /inventory/stocktakes`
- `POST /inventory/stocktakes/:id/postings`
- `POST /inventory/waste-events`

Frontend route `/inventory` provides Vietnamese tabs for positions/movements, material master, receiving, Recipes, stocktake, waste, and management cost. It distinguishes unknown, uninitialized, verified zero, unvalued, pending approval, failure, and success. Commands use idempotency, optimistic versions where required, CSRF/same-origin checks, and existing action-step-up. The browser suite verifies 390 px phone, 768 px tablet, and 1,440 px desktop layouts, named controls, touch targets, missing-data semantics, and the Recipe request contract.

## 11. Database and migration

Migration `20261213030000_create_stage_d_inventory_and_cost_visibility` creates:

- `inventory_materials`, `inventory_suppliers`;
- `inventory_recipe_versions`, `inventory_recipe_components`;
- `inventory_positions`, `inventory_movements`;
- `inventory_goods_receipts`, `inventory_goods_receipt_lines`;
- `inventory_stocktakes`, `inventory_stocktake_lines`;
- `inventory_consumptions`, `inventory_consumption_lines`;
- `inventory_waste_events`, `inventory_audit_events`.

It includes explicit foreign keys, checks, unique idempotency/identity/sequence indexes, history indexes, append-only triggers, and PostgreSQL runtime privilege classification. It is intentionally irreversible because historical operational evidence must be preserved; correction requires a forward migration or attributable compensating fact. Fresh migration replay and `structure.sql` semantic equivalence pass on disposable PostgreSQL. The migration was not applied to `after_four_development` or any Production database.

## 12. Delegated decisions

The complete alternatives, rationale, risks, impact, and acceptance criteria are in [Stage D Delegated Owner Decisions](../architecture/after_four_stage_d_delegated_owner_decisions.md). Sixteen records are `DELEGATED_OWNER_DECISION_APPROVED`: bounded-context ownership, Branch material identity, UOM, Recipe lifecycle/effective intervals, MAKE/BUY, receiving, ledger/projection, uninitialized/negative stock, stocktake cutoff, Preparation-start consumption, no reservation, manual sellability, waste taxonomy, moving weighted average, management authorization/reporting, and historical sales/refund/margin definition.

## 13. Acceptance matrix

All fixtures named below are synthetic and existed only in invocation-owned disposable databases.

| # | Scenario | Status | Evidence |
|---:|---|---|---|
| 1 | Create material | PASS | Repository/request specs |
| 2 | Validate unit configuration | PASS | Measurement/material specs |
| 3 | Permitted conversions | PASS | kg/g, l/ml, each domain specs |
| 4 | Reject incompatible units | PASS | Measurement/Recipe/receipt specs |
| 5 | Duplicate identity conflicts | PASS | unique constraint/repository specs |
| 6 | Branch and authorization rules | PASS | policy/request/full regression |
| 7 | Create Draft Recipe | PASS | Recipe/repository/browser specs |
| 8 | Add ingredients | PASS | component contract specs |
| 9 | Validate quantities/conversions | PASS | Recipe/measurement specs |
| 10 | Reject missing components | PASS | Recipe domain specs |
| 11 | Submit for approval | PASS | lifecycle specs |
| 12 | Authorized approval | PASS | policy/request lifecycle specs |
| 13 | Unauthorized approval rejected | PASS | action-step-up request specs |
| 14 | Publish effective version | PASS | lifecycle/repository specs |
| 15 | Supersede prior version | PASS | effective-interval repository spec |
| 16 | Preserve historical version | PASS | interval/persistence/immutability specs |
| 17 | MAKE and BUY distinction | PASS | material/Recipe constraints and policy |
| 18 | Record supplier | PASS | repository/UI/API coverage |
| 19 | Receive actual goods | PASS | repository/API coverage |
| 20 | Normalize quantities | PASS | receipt/UOM coverage |
| 21 | Supported cost evidence | PASS | verified/missing cost specs |
| 22 | Reject invalid cost/unit | PASS | domain/repository constraints |
| 23 | Post inventory once | PASS | receipt idempotency specs |
| 24 | Prevent duplicate receipt posting | PASS | idempotent replay/unique keys |
| 25 | Preserve receipt actor/evidence | PASS | snapshots, audit, immutability specs |
| 26 | Verified opening stock | PASS | stocktake repository specs |
| 27 | Retrieve current balance | PASS | dashboard/API specs |
| 28 | Record movements | PASS | ledger repository specs |
| 29 | Prevent unauthorized negative stock | PASS | StockPosition/database checks |
| 30 | Conduct stocktake | PASS | repository/UI/API coverage |
| 31 | Calculate variance | PASS | cutoff tests |
| 32 | Post authorized correction | PASS | step-up/request/repository specs |
| 33 | Preserve count/movement history | PASS | triggers/structure specs |
| 34 | Concurrent movement/count safety | PASS | row-lock, cutoff, real-thread receipt tests |
| 35 | Resolve effective approved Recipe | PASS | effective-interval spec |
| 36 | Consume at Preparation start | PASS | Preparation integration specs |
| 37 | Prevent duplicate consumption | PASS | preparation-item uniqueness/replay specs |
| 38 | Preserve started-item consumption after cancellation | PASS | transaction point and full cancellation regression |
| 39 | Account for remake consumption | PASS | distinct item/cost and no-duplicate-sale specs |
| 40 | Record attributable waste | PASS | repository/UI/API coverage |
| 41 | Verify waste cost | PASS | valuation/report specs |
| 42 | Handle insufficient material | PASS | fail-closed StockPosition/adapter specs |
| 43 | Stockout/sellability integration | PASS | no-Recipe manual control plus effective-Recipe intervention |
| 44 | Accepted/paid Orders unchanged | PASS | atomic rollback/full regression |
| 45 | Material unit cost | PASS | moving-average specs |
| 46 | Inventory valuation | PASS | cost report specs |
| 47 | Recipe standard cost | PASS | report specs |
| 48 | Actual consumption cost | PASS | immutable cost snapshot specs |
| 49 | Waste cost | PASS | movement/report specs |
| 50 | Historical valuation | PASS | later-receipt and effective-version specs |
| 51 | Missing supplier cost | PASS | unvalued assurance specs |
| 52 | Unapproved Recipe | PASS | no-consumption lifecycle specs |
| 53 | Prevent false zero cost | PASS | missing-input domain/UI specs |
| 54 | Historical Order-price margin | PASS | sales projection specs |
| 55 | Refund/cancellation treatment | PASS | cutoff/full/pending/failed refund specs |
| 56 | Reconcile report totals | PASS | product and aggregate report specs |
| 57 | Stage A Draft recovery | PASS | full backend/real-browser regression |
| 58 | Stage B Cash/Refund | PASS | full backend/real-browser regression |
| 59 | Daily Closing | PASS | full backend/real-browser regression |
| 60 | Stage C Handoff/Printing | PASS | full backend/real-browser regression |
| 61 | Stage C stockout authorization | PASS | full backend/real-browser regression |
| 62 | Branch isolation | PASS | Inventory and full regression |
| 63 | Staff/Manager authorization unchanged | PASS | policy and full regression |
| 64 | Concurrent Orders/Preparation | PASS | full concurrency regression |
| 65 | No Stage E activation | PASS | routes/schema/source review |

## 14. Reliability, performance, and validation evidence

The final backend rerun completed with `1,360 examples, 0 failures`, line coverage `88.96%`, and branch coverage `65.49%`. The real-API browser suite completed with `55 passed, 1 intentionally skipped, 0 failed`.

Additional completed gates:

| Check | Result |
|---|---|
| Focused Inventory persistence/request suite | 10 examples, 0 failures |
| Real concurrent receipt test | 2 threads; final 2,000 g, MWA 60 VND/g, sequences `[1, 2]` |
| Large movement history | 205 immutable movements, 200+5 cursor pages, stable order/no gaps |
| Stocktake during movement | captured variance preserves later receipt; concurrent opening initialization rejected |
| Focused Stage D mocked Playwright | 3 passed |
| Complete real-API Playwright | 55 passed, 1 intentionally skipped, 0 failed |
| Complete backend RSpec | 1,360 examples, 0 failures; line 88.96%, branch 65.49% |
| `bundle exec rubocop` | 1,375 files, 0 offenses |
| `bundle exec rails zeitwerk:check` | `All is good!` |
| `bundle exec packwerk check` | no offenses; no stale violations |
| `bundle exec packwerk validate` | successful |
| `bundle exec brakeman --no-pager` | 0 warnings |
| `bundle exec bundler-audit check` | no vulnerabilities found |
| `npm run lint` | exit 0 |
| `npm run build` | production build complete; existing >500 kB main-chunk advisory only |
| Development image build | success; dependency image built without database/volume mutation |
| Production image build | success as non-root `10001:10001` |
| Production image content probe | `STAGE_D_PRODUCTION_IMAGE_CONTENT_OK` under read-only, no-network controls |

No arbitrary warehouse-scale throughput target was invented. The first-Branch proof instead covers real row-lock contention, idempotent retries, stocktake cutoffs, exact conversions, 205-row pagination, indexed position/history queries, report reconciliation, and the complete regression suite.

The first full-suite run exposed one pre-existing order-dependent Identity test assertion: it selected the first MFA assurance in the database rather than the record created for its own Session. The assertion was scoped to its exact `session_id` and `action_code`; no Identity runtime behavior changed. Its isolated rerun passed 5/5, and the subsequent full suite passed 1,360/1,360.

## 15. Operational Test Pack

[Stage D First-Branch Operational Test Pack](after_four_stage_d_operational_test_pack.md) separates software/synthetic evidence from factual suppliers, opening counts, Recipes, costs, and Staff rehearsal. It covers material setup, receiving, opening count, Recipe lifecycle/effective cutoff, Preparation consumption, cancellation/remake, waste, stocktake, variance, cost/margin, stockout, daily reconciliation, stop conditions, and evidence capture.

## 16. Real business-data prerequisites

The verified Commercial baseline remains a factual gate:

- 24 MAKE products and 48 candidate BOM combinations are reference evidence only.
- 0 operational Recipes are approved.
- 4 BUY specifications have no Stage D factual receiving activation.
- 0 supplier quotations/actual receipt-cost records were imported.
- 0 actual opening counts, receipts, waste events, or historical consumption facts were created.
- 0/52 menu combinations have a currently verified/calculable operational cost.

Required next inputs are an Owner/Manager-confirmed material register, actual supplier/document references, actual physical opening count, actual MAKE formulations/yields with approval evidence, confirmed BUY mappings, verified purchase costs, and a Staff rehearsal with reconciliation.

## 17. Residual limitations and Stage E exclusions

- Automated pre-sale Recipe-derived availability remains deferred; Stage C manual Branch sellability remains authoritative.
- No ingredient reservation exists; concurrent demand can surface an intervention at Item start.
- Unknown-cost inventory remains conservatively unvalued until factual reconciliation.
- Order-level partial Refund allocation is a labeled pro-rata management estimate.
- Evidence-bearing schema uses forward-only correction.
- Physical operations, Staff training, supplier documents, formulas, counts, and costs remain external operational gates.
- Customer/CRM, Loyalty, Promotion automation, public APIs, offline-first sync, AI forecasting, delivery marketplaces, multi-Branch inventory, general ledger, tax, payroll, supplier marketplace, full Procurement/AP, advanced warehouse/storage, and speculative cold-chain/batch genealogy remain excluded.

## 18. Recommended next step

Review the regular Stage D Pull Request. After review, use a separately authorized non-Production rehearsal database and execute the Operational Test Pack. Enter factual data incrementally, approve only evidenced Recipes/counts, reconcile one rehearsal day, and retain `STAGE_D_OPERATIONAL_ACCEPTANCE_PARTIAL` until every real-data prerequisite is verified. Do not merge or deploy without the Owner's normal review and separate authority.
