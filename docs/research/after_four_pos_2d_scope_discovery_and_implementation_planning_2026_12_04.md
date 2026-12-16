# AFTER FOUR — POS 2D Scope Discovery and Implementation Planning

**Document status:** SUPERSEDED

> **Subsequent delivery (2026-12-04):** POS 2D was later authorized, implemented, and documented by [ADR-0014](../architecture/adr/0014-pos-2d-order-operations-and-payment-lifecycle.md). This discovery report remains historical planning evidence; its “authorization required” and pre-implementation repository statements are not current status.

**Date:** 2026-12-04
**Scope:** Repository-primary-source discovery and planning only
**Implementation, migration, Git mutation, deployment, or Production authority:** None
**Outcome:** `POS_2D_ROADMAP_REBASELINE_REQUIRED`

## 1. Executive determination

**Established evidence:** The active canonical roadmap defines POS 2D as **POS Order Operations**, downstream of the 2C Commercial Foundation and 2A authorization. It calls for Draft creation/mutation/confirmation with server pricing, concurrency, and idempotency while reusing the existing confirm/hold/expire paths ([POS master execution readiness report](../architecture/after_four_pos_master_execution_readiness_report.md#4-milestone-dependency-graph)). The 2D label therefore does not conflict with the proposed Order work.

**Authoritative boundary conflict:** The same active master assigned Variant-based items, immutable Price Versions, authoritative quote/reprice, server totals, and sold snapshots to **2C**, then described 2D as consuming “2C authoritative items/pricing.” The integrated 2C intentionally delivers the Catalog Price/menu/quote foundation but explicitly excludes Order Items and sold-price snapshots ([readiness report implementation sequence](../architecture/after_four_pos_master_execution_readiness_report.md#9-recommended-implementation-sequence), [POS 2C status](../architecture/after_four_pos_business_features_status.md)). Moving those missing capabilities into 2D is coherent, but it changes the documented 2C/2D completion boundary. That requires a formal Owner-approved roadmap rebaseline rather than an implicit reinterpretation.

**Conflict:** No repository evidence was found for a currently authoritative roadmap in which 2D means Read APIs or 2E means Order Foundation. The evidenced older shorthand instead combines Payment and Preparation in 2E and calls frontend 2F ([historical 2A–2F delivery evidence](after_four_pos_2a_2f_autonomous_delivery_evidence.md#1-executive-result)). The current canonical mapping separates Payment as 2E, Preparation as 2F, frontend as 2G, and Sales/Reporting as 2J. Consequently the proposed “2G Sales/reporting” label conflicts with the active roadmap; it must remain 2J unless the Owner approves a formal rebaseline.

**Recommendation:** Keep the canonical milestone numbers, formally rebaseline delivered 2C as the Catalog commercial quote foundation, and assign Order Items, cart, Order-owned server pricing/sold snapshots, and bounded lifecycle to 2D. The first 2D slice should create/mutate/reprice/confirm a Draft with server-quoted items and immutable sold snapshots, preserve existing confirm/hold/expire behavior, and defer cancellation, closure, Payment operations, Preparation, inventory, promotions, Customer association, tax/service charges, and reporting. Whether a persisted Draft may initially be empty cannot be settled until the Payment-target timing conflict below is decided.

**Owner dependency:** A bounded 2D implementation authorization is still required because ADR-0012 explicitly leaves Order Items, sold snapshots, Price-version binding, and server repricing to separately authorized work ([ADR-0012](../architecture/adr/0012-ordering-payment-preparation-ddd-boundaries.md#explicit-scope-exclusion)). The rebaseline must also resolve or explicitly preserve `OPP-ARCH-15`: current creation immediately creates a Payment target, and deferred database triggers require that target's amount/currency to equal the Order while freezing both after Draft. Exact Price publication authority remains unresolved and blocks real published-price happy paths and launch. Product lifecycle commands are an Owner-confirmed exclusion, not an undecided prerequisite for the bounded 2D slice.

## 2. Exact repository baseline

Read-only Git inspection produced:

| Item | Observed state |
|---|---|
| Branch | `development` |
| HEAD | `522a145be1c357bea2ff683b6e509c4f8a59520d` |
| Upstream | `origin/development` at the same SHA |
| Ahead / behind | `0 / 0` |
| Pre-deliverable worktree | Clean: no staged, modified, or untracked paths before this report was created |
| Parallel work to preserve | None visible in the current worktree; re-check immediately before implementation |

Commands used were `git branch --show-current`, `git rev-parse HEAD`, `git rev-parse --verify development@{upstream}`, `git rev-list --left-right --count development...development@{upstream}`, and `git status --short --branch`. No pull, switch, merge, rebase, staging, commit, or other Git mutation was performed.

### POS 2C and PR #187 integration

**Established evidence:** `git merge-base --is-ancestor e79c839c3f4adce82704b65cb0572f341feafd45 HEAD` succeeded. Commit `e79c839c3f4adce82704b65cb0572f341feafd45` is the merge commit `Merge pull request #187 from dtvip195/fix/pos-2c-populated-price-migration-1050`, with parents `43aea56891c8b6e6871dc9ca52b6824abb7796a3` and `f8fa7fbb6795940a5c26fca40a975eebab3a1a39`. Its ancestry includes the merges for PRs #183, #184, #185, and #186. Current routes expose 2C Catalog administration, menu, and quote behavior while Order mutation routes remain absent ([routes](../../backend/config/routes.rb)).

**Documentation drift:** The current project status register still describes PR #183 as open and not integrated, and the POS feature status retains a feature-branch-candidate verdict ([project status register](../architecture/after_four_project_status_and_milestone_register.md), [POS feature status](../architecture/after_four_pos_business_features_status.md)). Those are stale factual status claims relative to Git. A separately scoped documentation refresh should record the integration without converting it into deployment, Operational Acceptance, or Production Authorization.

## 3. Roadmap reconciliation

| Milestone | Recommended canonical meaning | Basis / constraint |
|---|---|---|
| 2A | POS Authorization Foundation | Existing canonical dependency graph |
| 2B | Read Application/API | Integrated read surface is a prerequisite, not the current definition of 2D |
| 2C | Order Commercial Foundation | Integrated Catalog menu/quote foundation; no Order Item or sold snapshot |
| **2D** | **POS Order Operations** | Draft cart, Order Items, server quote/reprice, sold snapshot, bounded lifecycle |
| 2E | Payment Operations | Explicitly excluded from 2D |
| 2F | Preparation Operations | Explicitly excluded from 2D |
| 2G | Frontend integration by completed vertical slice | Not Sales/reporting |
| 2H / 2I | Cash / Branch and Table Operations | Separate dependencies and policies |
| 2J | Sales/Reporting authorization and facts | Begins only from reliable operational facts |
| 2K | Production Readiness | Separate release and operational gates |

**Established evidence:** This mapping is the one in the active readiness report and is independently restated in the cross-workstream gap package, which labels earlier frontend-as-2F shorthand noncanonical ([readiness report](../architecture/after_four_pos_master_execution_readiness_report.md#4-milestone-dependency-graph), [gap-closure package](AFTER_FOUR_CROSS_WORKSTREAM_GAP_CLOSURE_OWNER_DECISION_PACKAGE.md#4-pos-2a-through-pos-2f-delivery-reconciliation)).

**Recommendation:** Formally rebaseline the 2C/2D boundary without renumbering the milestones: record integrated 2C as Catalog commercial authority through quote evaluation, and move Order Items, Order totals, accepted/sold snapshots, and Draft mutation/confirmation into 2D. Owner approval is required because this changes canonical milestone allocation. Separately correct the stale PR/status facts; those factual corrections do not imply deployment, Production authority, or the scope decision.

## 4. Current foundation and gaps

### 4.1 What POS 2B and 2C provide

- 2B supplies authenticated, Branch-authorized Order list/detail reads and separate Payment/Preparation status reads. Active routes remain read-only for Orders ([routes](../../backend/config/routes.rb), [Order request specs](../../backend/spec/requests/pos_order_reads_spec.rb)).
- 2C supplies a server-side Branch/Variant Commercial Quote with Catalog scope, sellability, modifier-selection validity, effective published `price_version_id`, integer amount/currency, menu revision, and evaluation time ([CommercialQuote](../../backend/app/contexts/catalog/application/contracts/commercial_quote.rb), [EffectiveVariantPrice](../../backend/app/contexts/catalog/application/contracts/effective_variant_price.rb), [quote query](../../backend/app/contexts/catalog/application/queries/quote_variant_commercial_terms.rb)).
- The quote query fails closed for invalid, missing, inconsistent, and unavailable dependencies and only accepts a quote when both sellability and modifier selections are valid. Its specs prove that it does not invent a price when a menu is unpublished or no effective published Price exists ([quote query spec](../../backend/spec/domains/catalog/application/quote_variant_commercial_terms_spec.rb)).

### 4.2 What Orders currently provides

- The Order aggregate reserves `draft`, `confirmed`, `held`, `expired`, `cancelled`, and `closed`, but implements only confirm, hold, and expire transitions ([Order aggregate](../../backend/app/contexts/orders/domain/aggregates/order.rb)).
- `CreateDraft` currently accepts `total_amount` and currency from its caller, includes that total in its request fingerprint, creates a Payment target immediately, and appends `order.created` in one unit of work ([CreateDraft](../../backend/app/contexts/orders/application/use_cases/create_draft.rb)). This is an internal compatibility behavior, not a safe public POS price authority.
- The database has an `orders` table with a strictly positive total and optimistic `lock_version`, but no `order_items` table. Its deferred `payment_order_contract` freezes Order/Payment amount and currency after Draft and requires the Payment target to exactly equal the Order at transaction commit ([structure.sql](../../backend/db/structure.sql), [enforcement migration](../../backend/db/migrate/20261202121000_enforce_order_payment_contract.rb)). This makes empty-Draft creation, each Draft reprice, and Payment-target timing a hard 2D design dependency—not an incidental persistence detail.
- The Orders package has no Catalog dependency and currently depends only on itself and Preparation ([Orders package](../../backend/app/contexts/orders/package.yml)). Catalog depends only on itself and Organization ([Catalog package](../../backend/app/contexts/catalog/package.yml)). A new cross-context seam must therefore be explicit and narrow.

## 5. Recommended formal POS 2D scope

### 5.1 Order Items

**Recommendation:** Orders owns `OrderItem` and its historical sold snapshot. Catalog remains the authority for current commercial facts and is never modified through an Order workflow.

An Order Item should have a stable Orders-owned identity and contain:

- Order identity and Branch context;
- source Product/Variant identifiers as optional historical references, plus immutable Product/Variant display-name snapshots;
- positive integer quantity under a bounded, explicitly documented technical limit;
- selected modifier identifiers and immutable names/options as quoted;
- accepted Catalog `price_version_id`, menu revision, evaluated/accepted timestamps, unit amount/currency, line amount, and a snapshot schema/policy version;
- creation/update provenance and optimistic concurrency evidence.

Working Draft quote evidence may be replaced only by an explicit server reprice. On confirmation, the accepted item snapshot and derived total become immutable. Product/Variant references must not make historical display depend on mutable or later archived Catalog rows. Branch and Organization scope come from sealed Identity authorization plus authoritative Organization/Catalog facts, never from caller claims ([ADR-0013](../architecture/adr/0013-integrated-security-program-architecture.md#decision)).

### 5.2 Cart

**Recommendation:** Treat the Draft Order as the persisted cart once an Order can be created consistently. A separate Cart aggregate/table is unjustified unless an independently verified pre-Order lifecycle, sharing, abandonment, or identity emerges.

- Do not expose the current `CreateDraft(total_amount:)` signature at HTTP. An empty persisted Draft is **not currently implementable**: `orders.total_amount` must be positive and `CreateDraft` creates an exactly matching Payment target. The rebaseline must select one explicit design: (A) preserve current Payment timing and create the Draft atomically with its first accepted server-quoted item, then atomically update both Draft total and Payment target on every reprice; or (B) defer Payment-target creation and permit an empty/zero-total Draft, which changes `OPP-ARCH-15`, the API, schema, compatibility behavior, and trigger contract. No dummy, client, or invented total is acceptable.
- Add, update, and remove items only while Draft. Removal should follow the planned command-style endpoint rather than physical `DELETE` ([API contract §6.1](../architecture/after_four_api_contract.md#61-order-commands)).
- Every mutation uses an immutable idempotency key/fingerprint and expected Order version. Same-key/same-input replays return the original result; same-key/different-input conflicts.
- Lock and re-read the Order before applying a mutation. Quote at authoritative server time within the application workflow; reject Branch, Variant, selection, menu-revision, or quote inconsistency.
- Derive line totals and Order total on the server. Client amounts and client calculations are ignored, not reconciled.

### 5.3 Server-side Pricing Snapshot

**Established feasibility:** The 2C Commercial Quote is a viable current-sales-price and availability source. It carries the effective published Price identity, amount/currency, commercial hierarchy names, modifier constraints, selection result, Branch, menu revision, and evaluation time. The API explicitly accepts no client total and states that this response is not itself an Order/sold-price snapshot ([API contract §2.10](../architecture/after_four_api_contract.md#210-pos-milestone-2c-authoritative-catalog-candidate)).

**Required integration:** Define an Orders Application-owned port such as `QuoteOrderItemCommercialTerms`; composition may adapt that port to the Catalog Application query. Orders must not call Catalog HTTP, import Catalog Infrastructure/Active Record, or accept a client-returned quote as authority. Update Packwerk dependencies only for the demonstrated contract/composition path.

**Quote-to-snapshot gap:** Before confirmation, 2D still needs an Order-owned acceptance contract for quantity, line identity, deterministic line-total arithmetic, immutable selected-modifier snapshots, quote/snapshot schema version, accepted-at evidence, and stale/reprice behavior. The initial slice should use the already established integer VND amount, base Variant Price, and non-price-changing modifiers only. Tax, service charges, promotions, manual overrides, zero/free items, and price-changing modifiers are outside this slice unless separately decided.

When no accepted quote exists, the response must remain fail closed with a stable error such as `product_unavailable`, `price_version_conflict`, or dependency unavailable. It must not use the old Order total, a frontend value, a Commercial Workstream candidate price, or a fallback Price.

**Commercial evidence boundary:** Commercial Workstream 03 records 0/52 verified costs, 0/52 calculable costs, no accepted supplier quotations, and no unit-cost or margin result. Its `CORE-OD-18` selling prices are candidate costing inputs, not approved published sales Prices ([Commercial Workstream 03 manifest](AFTER_FOUR_COMMERCIAL_WORKSTREAM_03_EXECUTION_MANIFEST.md#5-recipebom-buy-packaging-and-unit-economics-result)). These facts neither supply nor invalidate a Catalog sales quote; cost/margin evidence must not enter 2D pricing authority.

### 5.4 Order Lifecycle

**Established business lifecycle:** Draft may move to Confirmed or Cancelled; Confirmed may move to Held, Expired, Cancelled, or Closed after independent completion rules; Held/Expired require explicit review and never automatically reactivate; Cancelled/Closed are terminal ([Business Domain Model](../architecture/after_four_business_domain_model.md#82-order-lifecycle)).

**Recommended first slice:**

1. `Draft`: editable, nonpayable, nondispatchable; must contain only accepted server-quoted items.
2. `Confirm`: require a nonempty Draft, expected version, idempotency key, authoritative revalidation, and explicit acceptance of any revised quote. Freeze sold snapshots and the derived Order total atomically with audit evidence.
3. Reuse existing `Confirmed -> Held` and `Confirmed -> Expired` behavior unchanged.
4. Do not implement Cancelled or Closed in the first slice. Cancellation requires an atomic Preparation-state fence and post-preparation Owner approval; completed-Order consequences remain open. Closure depends on independently authoritative Payment/Preparation/service facts.

The long-term Payment-target creation timing remains unresolved as `OPP-ARCH-15`. The current exact-amount constraint means this is a prerequisite to the cart-creation/API contract, not a later Payment concern. Preserving current timing requires first-item creation and atomic Draft Order/Payment repricing; deferring the target enables an empty Draft but requires an approved architectural and schema change. Do not let 2D implicitly choose either policy ([ADR-0012 unresolved decisions](../architecture/adr/0012-ordering-payment-preparation-ddd-boundaries.md#unresolved-decisions), [Order/Payment status](../architecture/after_four_project_status_and_milestone_register.md)).

## 6. Owner decision dependencies

| Decision | Recorded status | 2D dependency and safe work | Must remain blocked / exact unblocking decision |
|---|---|---|---|
| `ODB-CAT-39_PRODUCT_LIFECYCLE_POLICY` | The canonical `ODB-CAT-39` is **`OWNER_CONFIRMED` as an initial-MVP exclusion**: no Product Activate/Deactivate/Archive/Restore command. The future transition/authority policy is unresolved ([Owner Decision Baseline](../architecture/after_four_owner_decision_baseline.md#5-catalogpricing-mvp)). | It does **not** block Order Item/cart/snapshot design or quote consumption. 2D can query Catalog and accept only an already active/sellable result; Orders must never perform Catalog lifecycle changes. | Product lifecycle commands and any assumption that 2D can make a Product sellable remain blocked. Unblock only with an Owner-approved exact Product transition matrix, guards, roles/delegation, reason/approval/MFA requirements, plus separate implementation authorization. |
| `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY` | **`BLOCKED_OWNER_DECISION`** in the 2C contract: publication and cancellation of a Published Price fail closed ([API contract unresolved register](../architecture/after_four_api_contract.md#210-pos-milestone-2c-authoritative-catalog-candidate)). | Design and implement, once source work is authorized, the Orders quote port, negative/fail-closed paths, Draft mutations, snapshot type, and tests using controlled fixtures. Never publish or infer a Price. | Real published-price happy paths, production confirmation, data preparation, and launch remain blocked where no effective Price can be proven. Owner must decide exact publisher/canceller authority, separation of duties/approval reference, and exact launch Price evidence; implementation and operational authorization remain separate. |

## 7. Layered DDD, authorization, and audit boundaries

- **Domain:** Orders owns Order Item identity, quantity invariants, Draft editability, total derivation from accepted snapshots, snapshot immutability, and lifecycle rules. It remains framework-independent.
- **Application:** Orders owns create/mutate/reprice/confirm orchestration, lock/idempotency sequencing, quote-port calls, transaction coordination, and audit-port calls.
- **Infrastructure:** Active Record mapping, PostgreSQL constraints, migration, Catalog Application adapter, idempotency persistence, and audit implementation stay outside Domain.
- **Presentation:** Controllers validate HTTP shape and delegate to Application. They never load Catalog or Orders records directly. This follows ADR-0011's dependency direction and prohibition on cross-context Infrastructure access ([ADR-0011](../architecture/adr/0011-project-wide-layered-ddd.md#decision)).
- **Authorization:** Every command requires a code-owned capability, current sealed Identity context, persisted resource Branch, and effective Workforce Branch evidence where applicable. Foreign-Branch and unauthorized resources should use the repository's non-disclosure behavior. Caller-supplied actor, role, Organization, Branch, or device claims create no authority ([ADR-0013](../architecture/adr/0013-integrated-security-program-architecture.md#decision)).
- **Audit:** The task's label “ADR-0013 Audit Evidence” is not the repository title; ADR-0013 is *Integrated security program architecture*. It nevertheless assigns registration, provenance, append, reading, integrity, and export to Audit Evidence while producer contexts retain event meaning. At that historical checkpoint Orders wrote the separate Branch `audit_events` store directly through an adapter and had only `order.created`, `order.confirmed`, `order.held`, and `order.payment_window_expired` ([current retained Orders Branch adapter](../../backend/app/contexts/orders/infrastructure/adapters/active_record_branch_audit_log.rb)). The audit design classified those entries as `PROPOSED_NOT_OWNER_APPROVED` for the Organization catalog and said the Branch and Organization stores had no inferred equivalence ([Audit logical contract](organization_level_audit_logical_contract_design.md#72-existing-runtime-inventory)). New item/reprice events required a reviewed producer/event/failure contract; 2D could not silently register them or migrate historical events.

No new dependency is justified at discovery time. Existing Ruby/Rails, Active Record optimistic locking, PostgreSQL constraints, and existing idempotency patterns cover the demonstrated mechanisms. Any later gem proposal must complete the repository's gem-first compatibility, maintenance, license, security, footprint, and operational review before adoption.

## 8. Proposed implementation packages and dependency order

| Package | Owned paths / result | Dependencies and review boundary |
|---|---|---|
| **2D-0 Roadmap and contract closure** | Owner-approved 2C/2D rebaseline; `OPP-ARCH-15`/empty-Draft decision; quote-to-snapshot schema; capability/error/API matrix; audit-event proposal; explicit initial pricing exclusions | Hard prerequisite to source work; price-publication decision may remain pending if all unavailable-price behavior fails closed |
| **2D-1 Orders Domain** | `backend/app/contexts/orders/domain/`: Order Item, sold-price snapshot, Draft-edit and confirmation invariants; pure unit tests | No Rails, Catalog, HTTP, or persistence dependency |
| **2D-2 Quote integration** | Orders Application-owned quote port and composition adapter to Catalog Application; contract/failure mapping tests | Requires an explicit Packwerk seam; no Catalog Infrastructure or HTTP call |
| **2D-3 Persistence** | Additive Order Item/snapshot/idempotency persistence, repository/mapper changes, PostgreSQL integrity, `structure.sql`; approved adaptation of the exact Order/Payment amount contract | Separately authorized migration; depends on `OPP-ARCH-15`; populated-database and rollback/refusal proof required |
| **2D-4 Application operations** | The approved Draft-creation shape, add/update/remove, reprice/review, confirm; atomic Order/items/total/Payment-target/audit behavior where the selected contract requires it | 2D-1 through 2D-3; requires the `OPP-ARCH-15` decision or an approved coordinated Draft target-update contract; preserve confirm/hold/expire compatibility |
| **2D-5 Trusted Presentation** | Authorized routes, controllers, presenters, canonical errors; update Order reads to show items/snapshots | Stable Application contracts and capability assignments; no frontend dependency |
| **2D-6 Frontend handoff** | Contract/evidence for later 2G cart UI | 2D API stable; implementation belongs to 2G unless explicitly co-authorized |
| **2D-7 Closure evidence** | Focused/full regressions, architecture/security review, populated upgrade/rollback record, synchronized canonical status | All preceding packages; no deployment or Production claim |

Each package should be independently reviewable. 2D-3 must not invent item or price history for legacy Orders. Preexisting total-only Orders should remain explicitly legacy/read-only unless verified source evidence supports a migration. Once new snapshots are written, schema rollback that would lose them should refuse or use an approved forward-fix/compatibility plan rather than silently dropping evidence. PR #187's populated-Price migration history reinforces the need for replay/provenance and explicit recovery gates (`e79c839c3f4adce82704b65cb0572f341feafd45`; [2C security cutover and recovery](../development/after_four_pos_2c_security_cutover_and_recovery.md)).

## 9. Expected API contract

**Recommendation:** Activate only the already planned Order shapes after Application authorization and reconcile them with the `/api/v1` route convention:

- `POST /api/v1/branches/{branch_id}/orders` — no client total or currency. Exact request remains rebaseline-dependent: include an initial item if current Payment-target timing is preserved, or create an empty Draft only if deferred Payment-target timing and zero/absent Draft total are explicitly approved.
- `POST /api/v1/orders/{id}/items` — Variant, quantity, modifier selections, note; `Idempotency-Key` and `If-Match`.
- `PATCH /api/v1/order-items/{id}` — Draft-only quantity/modifier/note change; `If-Match` plus an idempotency contract.
- `POST /api/v1/order-items/{id}/removals` — Draft-only removal; `Idempotency-Key` and `If-Match`; no physical `DELETE` endpoint.
- `POST /api/v1/orders/{id}/pricing` — authoritative revalidation/reprice; no client amounts.
- `POST /api/v1/orders/{id}/confirmations` — revalidate, require acceptance of revisions, snapshot, confirm; `Idempotency-Key` and `If-Match`.
- Existing Branch-scoped list/detail reads return authoritative items, totals, version, and separate Payment/Preparation summaries.

These paths are planned contracts, not current implementation evidence ([API contract §6.1](../architecture/after_four_api_contract.md#61-order-commands)). Promotions, Customer association, cancellation, Payment, and Preparation endpoints are excluded from the first slice.

## 10. Required verification

No tests were run in this documentation-only phase. A future authorized implementation should require:

- **Domain/model:** identity, positive/bounded quantity, Draft-only edits, total derivation, snapshot immutability, nonempty confirmation, lifecycle matrix, invalid transitions.
- **Application/contract:** Catalog quote mapping; missing/unavailable/inconsistent/rejected quote; Branch/Variant/menu/Price-version mismatch; revised-quote review; no silent substitution; client price ignored.
- **Request/API:** authentication, CSRF, exact capability, canonical envelopes/errors, `If-Match`, `Idempotency-Key`, malformed/oversized inputs, replay conflict.
- **Authorization/isolation:** Owner and assigned operator success; missing/stale/foreign Branch/Organization/Workforce evidence; resource non-disclosure; caller actor/scope substitution.
- **Concurrency/idempotency:** concurrent item edits, add/remove versus confirm, reprice versus confirm, duplicate same-key replay, different-fingerprint conflict, database uniqueness.
- **Lifecycle:** existing confirm/hold/expire characterization plus Draft cart and snapshot freezing; no automatic Held/Expired reactivation.
- **Audit:** approved event registration, trusted provenance, same-transaction append, append-failure rollback, replay, append-only protection, no cross-store equivalence.
- **Persistence/migration:** fresh and populated upgrade, legacy Order preservation, direct-SQL constraints, `structure.sql` equivalence, refusal/rollback/recovery behavior.
- **Architecture/security:** Packwerk dependency direction, Zeitwerk, static security checks, no cross-context record access, no secrets or unsafe quote payload persistence.
- **Regression:** focused Orders/Catalog/Identity/Organization/Audit suites, request suites, then the repository's complete backend and frontend gates applicable to changed paths.

## 11. Principal risks

1. Exposing the current caller-supplied total would cross the pricing trust boundary.
2. Treating a transient Catalog quote response as a sufficient immutable sold snapshot would lose quantity, selected-option, acceptance, and policy-version evidence.
3. Price/menu changes between item mutation and confirmation can create stale acceptance unless confirmation revalidates under lock and requires review.
4. Direct Catalog Infrastructure access would violate ADR-0011/Packwerk and couple Orders to mutable records.
5. Branch/resource substitution could leak data or authorize foreign-Branch mutation unless scope is server-derived and rechecked.
6. Silent Payment-target timing changes could violate `OPP-ARCH-15` and existing settlement compatibility.
7. Repricing only the Order, or only the Payment, will fail the deferred exact-amount trigger; weakening the trigger without equivalent integrity would create mismatched payable targets.
8. New audit events without approved registration/provenance/failure semantics could create unaudited success or incompatible dual-store claims.
9. Inventing legacy Order Items or snapshots during a populated migration would corrupt historical evidence.
10. Cancellation/closure implemented before Payment/Preparation fences and outcomes are settled could dispatch, settle, or close incorrectly.
11. Stale canonical status documents can cause reviewers to reason from a false integration baseline.

## 12. Safe work, blocked work, and next action

### Safe immediately in this discovery boundary

- Approve the 2C/2D roadmap rebaseline and correct stale integrated-status facts.
- Decide `OPP-ARCH-15` for 2D: preserve immediate Payment-target creation with first-item Draft creation and atomic repricing, or approve deferred target creation plus its schema/API/compatibility changes.
- Specify the Orders-owned quote port, sold-snapshot fields/version, error mapping, API/idempotency/concurrency matrix, and test matrix.
- Prepare the audit producer/event decision request without registering or emitting events.
- Prepare a populated-database migration/legacy-compatibility and rollback/refusal design without creating a migration.
- Prepare a synchronized factual update for the stale PR #183/2C status claims, separately reviewed so it does not imply Production authority.

Source implementation is not safe merely because a design is technically clear; it requires an explicit bounded authorization naming the affected paths and migration status.

### Must remain blocked

- Product lifecycle commands or inferred lifecycle authority.
- Price publication/cancellation, exact launch price seeding, and real-price production confirmation until `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY` is decided and implemented.
- Any frontend-authoritative price/total or fallback/substitute price.
- Any cart/source implementation before the roadmap and `OPP-ARCH-15` contract are closed; new schema/migrations in this phase; historical snapshot fabrication in any later phase.
- Cancellation/closure beyond the confirmed policy/fences; Payment, settlement, Preparation, inventory, Sales/reporting, or accounting work.
- New audit producer activation without an approved event/provenance/transaction contract.
- Deployment, operational acceptance, First Branch launch, or Production Authorization.

### Recommended next action

The Owner should first approve a **2C/2D roadmap rebaseline and 2D-0 bounded implementation manifest** that (1) keeps the milestone numbers but moves Order Items/server totals/sold snapshots from the planned 2C boundary to 2D, (2) selects Draft Order as the cart, (3) explicitly decides `OPP-ARCH-15` and the matching exact-amount trigger/API behavior, (4) authorizes Orders-owned Item and sold-snapshot behavior, (5) restricts the first slice to integer-VND base published Prices and non-price-changing modifiers, and (6) approves the necessary audit events or explicitly bounds an interim Branch-audit treatment. Only then should implementation begin; all real-price happy paths must continue to fail closed until exact publication authority is resolved.

## Completion outcome

`POS_2D_ROADMAP_REBASELINE_REQUIRED`
