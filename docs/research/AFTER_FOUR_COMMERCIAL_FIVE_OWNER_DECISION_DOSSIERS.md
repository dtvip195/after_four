# AFTER FOUR — Five Commercial Owner decision dossiers

**Document status:** ACTIVE

**Decision record state:** `FIVE_OWNER_APPROVALS_RECORDED — IMPLEMENTATION_AND_EXECUTION_BOUNDED`

**Prepared:** 2026-12-02

**Repository baseline for approval recording:** `development` / `a94ecb96578bb35050cda207443c910b4a11c573`

**Decision sequence:** `BUY-CRO` → `BUY-CHE` → `BUY-BRO` → `BUY-MUF` → `PKG-ACQUISITION`

**Authority boundary:** `OWNER_DECISIONS_RECORDED | NO_PROCUREMENT_AUTHORITY | NO_EXTERNAL_ACTIVITY_AUTHORITY | NO_PHYSICAL_TRIAL_AUTHORITY`

**Approval provenance limitation:** The Owner supplied the five exact approvals dated 2026-12-02. No Owner identity, signature, approval channel or separate evidence reference was supplied or inferred.

**Current-scope notice (2026-12-03):** These dossiers remain immutable evidence of the five 2026-12-02 Owner decisions. The later [Delegated Decision Register](AFTER_FOUR_COMMERCIAL_DELEGATED_DECISION_REGISTER.csv) supersedes only their active internal implementation state by recording four BUY directions and the full 104-row packaging foundation. It does not rewrite these approvals or grant supplier contact, acquisition, procurement or physical-test authority.

## 0. Identity reconciliation before decision preparation

The campaign request described `BUY-CHE` as Cheese and `BUY-BRO` as Bread. The canonical menu, BUY input, readiness matrix, dependency register and existing Owner packet instead establish `BUY-CHE` = `Cheesecake` and `BUY-BRO` = `Brownie chocolate`. Cheese or bread that might later be used in the MAKE Product `Sandwich jambon phô mai` is not one of the four finished-Product BUY chains. This dossier preserves the canonical identities; it does not create a Cheese BUY chain, a Bread BUY chain or a menu change.

Evidence classifications used below are deliberately narrow. An Owner preference is a Product direction, not an exact technical specification. A public listing is planning evidence, not an accepted supplier, quotation, transaction, receipt, safety claim or costing input. A missing value remains missing rather than zero or a plausible default.

## 1. `BUY-CRO` — Bánh croissant finished Product

**Current status**

`OWNER_APPROVED_DEFERRED_SPECIFICATION`; `OWNER_APPROVAL_RECORDED_2026_12_02`. The exact Product specification remains deferred and the dependency remains `BLOCKED_OWNER_DECISION`; no implementation or execution authority is recorded.

**Affected products**

One canonical Product: `Bánh croissant`, approved Variant `Một phần`, proposed price `33,000 VND`, channel scope `Dine-in + Takeaway`. No other Product is assigned to this BUY chain.

**Affected costing combinations**

Canonical costing row `47`, one Product/Variant combination. Its channel packaging dependencies are `PKG-047-DINE_IN` and `PKG-047-TAKEAWAY`; these are two packaging requirements, not two additional costing combinations.

**Existing verified evidence**

The Owner has confirmed `BUY_FINISHED` and a preference for a traditional plain butter croissant with no filling, one whole item per sale, fully baked and ready to serve, with flaky layers, a crisp exterior and a soft airy interior. The BUY register preserves a public frozen-croissant lead identified by SKU/barcode `115516`, three pieces / 150 g and a listed `57,000 VND`; it is classified `PUBLIC_RETAIL_LISTING_NOT_QUOTATION_OR_TRANSACTION`. The listing's frozen form does not prove the approved ready-to-serve direction. The proposed selling price is a menu input, not cost evidence.

**Missing evidence**

Exact ingredient/formulation and allergen information; item weight and dimensions; saleable-portion tolerance; fully baked receipt confirmation; package identity and count; supplier/manufacturer identity; storage/transport range; shelf life and minimum remaining shelf life; handling limits; defect/rejection criteria; traceability and label/food-safety evidence; quotation, delivery, tax/freight, transaction, receipt, measured loss and both channel package mappings.

**Technical requirements**

An approvable specification must bind the plain/no-filling formulation, one whole-item portion, exact weight/dimensional tolerance, receipt state, any permitted warming or prohibited baking dependency, ingredient/allergen/cross-contact boundary, storage and transport conditions, shelf-life thresholds, handling, defect/rejection and substitution rules. Dine-in serviceware and takeaway protection must be specified separately after the exact item dimensions and handling envelope exist.

**Options considered**

1. Fully baked ready-to-serve plain butter croissant: best fit with the approved Product direction and simplest service, but exact evidence is absent. 2. Frozen ready-to-bake candidate: the public lead offers some identity/storage context but conflicts with the ready-to-serve direction and adds baking, equipment, yield and labor dependencies. 3. Defer exact specification: preserves the approved direction without promoting an incompatible or incomplete candidate.

**Recommended option**

`DEFER_SPECIFICATION_PENDING_EXACT_TECHNICAL_EVIDENCE`. Retain the approved fully baked ready-to-serve preference as the acceptance envelope; do not select the public frozen lead.

**Why this is recommended**

This is the only option consistent with both the approved Product direction and the fail-closed rule that every mandatory dimension must be exact before approval. It avoids comparing quotations for non-equivalent Products and avoids importing unapproved baking operations.

**Trade-offs and risks**

Deferral keeps unit economics blocked and delays supplier comparison. Premature approval risks wrong Product form, hidden allergens, storage mismatch, inconsistent portions and packaging waste. The ready-to-serve direction may reduce service complexity but could constrain candidate availability; no cost conclusion is supported yet.

**Operational consequences**

No receipt, storage, warming, service or rejection procedure may be treated as approved. Dine-in and takeaway package selection remains blocked. A later exact specification can bound operational review, but every supplier-facing step remains separate.

**Costing consequences**

Row `47` remains `MISSING_INPUT`; unit cost and gross margin remain blank. The public `57,000 VND` listing cannot be divided into an accepted per-item or landed cost because supplier, exact equivalence, conversion, delivery, tax, loss and acceptance evidence are absent.

**Owner input still required**

No further input is required to record this deferral. A future exact specification requires a new attributable Owner decision completing every mandatory value; the Owner need not research suppliers to preserve deferral.

**Exact approval statement**

`I approve DEFER_SPECIFICATION for BUY-CRO until the mandatory exact technical evidence is complete.`

**What becomes authorized after approval**

The recorded approval authorizes only the business decision to keep the exact specification deferred. No discovery, recording or execution step became authorized automatically.

**What remains unauthorized after approval**

Supplier contact, discovery unless separately controlled, RFQ, supplier/quotation acceptance, purchase, payment, receiving, evidence acceptance, canonical recording, physical trial, costing and publication.

## 2. `BUY-CHE` — Cheesecake finished Product

**Current status**

`OWNER_APPROVED_DEFERRED_SPECIFICATION`; `OWNER_APPROVAL_RECORDED_2026_12_02`. The exact Cheesecake specification remains deferred and the dependency remains `BLOCKED_OWNER_DECISION`; no implementation or execution authority is recorded.

**Affected products**

One canonical Product: `Cheesecake`, Variant `Một phần`, proposed price `43,000 VND`, channel scope `Dine-in + Takeaway`. This is a finished dessert Product, not a shared Cheese ingredient and not evidence for any Sandwich application.

**Affected costing combinations**

Canonical costing row `48`, one Product/Variant combination, plus dependent packaging requirements `PKG-048-DINE_IN` and `PKG-048-TAKEAWAY`.

**Existing verified evidence**

The Owner has confirmed `BUY_FINISHED` and a preference for traditional New York-style cheesecake, one pre-portioned slice per sale, ready to serve, smooth, moderately firm, clearly cheese-flavored and not excessively sweet. A public `New York Cheesecake 1P` listing carries a `65,000 VND` retail reference; it does not establish weight, accepted supplier, quotation, storage, shelf life or equivalence. A B2B category lead supplies planning context only.

**Missing evidence**

Exact formulation/flavor and ingredient/allergen constraints; slice weight and dimensions; pre-portion tolerance and package count; chilled/frozen receipt state and thaw method; cold-chain/storage range; shelf life and minimum remaining shelf life; handling, defect/rejection and traceability evidence; supplier, quote, landed cost, transaction, receipt, measured loss and exact channel packaging.

**Technical requirements**

An approvable specification must bind New York style, one pre-portioned ready-to-serve slice, exact weight/dimensions/tolerance, sensory acceptance envelope, receipt state, temperature/time conditions, thawing if any, allergen/cross-contact boundary, shelf-life thresholds, handling, rejection and substitution rules. Dine-in support and takeaway protection must reflect the slice's exact dimensions, temperature and stability.

**Options considered**

1. Exact pre-portioned New York-style slice: matches the approved preference and supports portion control, but the evidence pack is incomplete. 2. Whole-cake purchase and in-branch cutting: introduces unapproved preparation, yield, cut consistency, labor and waste. 3. Promote the public one-portion listing: rejected because retail identity and price do not prove technical equivalence. 4. Defer exact specification.

**Recommended option**

`DEFER_SPECIFICATION_PENDING_EXACT_TECHNICAL_EVIDENCE`, while retaining pre-portioned New York-style ready-to-serve as the acceptance envelope.

**Why this is recommended**

The pre-portioned direction best fits portion consistency and operational simplicity, but no exact slice, cold-chain or shelf-life basis is accepted. Deferral prevents an indicative retail Product from becoming the specification by implication.

**Trade-offs and risks**

Deferral blocks cost/margin work. Pre-portioned supply may reduce cutting waste and variability but may carry different purchase/storage economics; whole-cake handling may offer flexibility but creates unapproved yield and process risk. No comparison is supportable without exact evidence.

**Operational consequences**

No thawing, storage, display, service, rejection or leftover policy is approved. The item cannot be operationally shared with another cheese application. Both channel package requirements remain unassessed.

**Costing consequences**

Row `48` remains `MISSING_INPUT`; unit cost and margin remain blank. The `65,000 VND` retail reference is not an accepted purchase price, portion conversion or landed cost.

**Owner input still required**

No further input is required to record this deferral. A future exact specification requires a new attributable Owner decision with all mandatory values. Any proposal to use whole cake or another style requires an explicit Product amendment rather than an inferred substitution.

**Exact approval statement**

`I approve DEFER_SPECIFICATION for BUY-CHE until the mandatory exact technical evidence is complete.`

**What becomes authorized after approval**

The recorded approval authorizes only preservation of the New York-style pre-portioned direction while deferring the exact specification.

**What remains unauthorized after approval**

Supplier contact/discovery, RFQ, supplier/quotation selection, purchase, cold-chain commitment, receipt, evidence acceptance, recording, physical trial, costing and publication.

## 3. `BUY-BRO` — Brownie chocolate finished Product

**Current status**

`OWNER_APPROVED_DEFERRED_SPECIFICATION`; `OWNER_APPROVAL_RECORDED_2026_12_02`. The exact Brownie chocolate specification remains deferred and the dependency remains `BLOCKED_OWNER_DECISION`; no positive free-from claim, implementation or execution authority is recorded.

**Affected products**

One canonical Product: `Brownie chocolate`, Variant `Một phần`, proposed price `33,000 VND`, channel scope `Dine-in + Takeaway`. It is not a Bread Product or a Sandwich bread input.

**Affected costing combinations**

Canonical costing row `49`, one Product/Variant combination, plus dependent packaging requirements `PKG-049-DINE_IN` and `PKG-049-TAKEAWAY`.

**Existing verified evidence**

The Owner has confirmed `BUY_FINISHED` and a preference for a traditional chocolate brownie without added nuts, one pre-portioned ready-to-serve piece, moist, moderately dense and clearly chocolate-flavored. The known public retail lead `B03` is one 22 g piece at a listed `20,000 VND` and explicitly includes walnuts. It conflicts with the approved without-added-nuts preference and remains reference-only. “Without added nuts” is not a verified allergen-free or cross-contact-free claim.

**Missing evidence**

Exact formulation and inclusions; complete ingredient/allergen/cross-contact evidence; evidence supporting any customer-facing statement; piece weight/dimensions and portion tolerance; package/receipt condition; storage, shelf life and minimum remaining life; handling, rejection, traceability and substitution limits; supplier, quote, transaction, receipt, measured loss and channel packaging.

**Technical requirements**

An approvable specification must bind the one-piece ready-to-serve portion, exact weight/dimensions, chocolate/sensory envelope, no-added-nuts formulation direction, full ingredient/allergen/cross-contact evidence boundary, permitted wording, receipt/storage/shelf-life limits, handling, rejection and substitution rules. No positive `free-from` claim may be made without exact accepted manufacturer/supplier evidence and separate review.

**Options considered**

1. Exact no-added-nuts brownie consistent with the approved preference, with neutral safety wording until evidence supports more. 2. Public walnut brownie lead: rejected as conflicting. 3. Broader substitution/equivalence: rejected until ingredient and cross-contact constraints are exact. 4. Defer specification.

**Recommended option**

`DEFER_SPECIFICATION_PENDING_EXACT_TECHNICAL_EVIDENCE`; retain the no-added-nuts preference and `NO_POSITIVE_FREE_FROM_CLAIM_APPROVED` boundary.

**Why this is recommended**

The only concrete retail Product conflicts with the approved direction, and unsupported safety language would create material risk. Deferral preserves the desired Product without claiming a supplier, formula or allergen status that evidence does not support.

**Trade-offs and risks**

Deferral blocks economics and availability assessment. A strict no-added-nuts formula can narrow candidates; accepting walnuts would contradict Owner direction. Neutral wording is conservative but does not replace required allergen communication or qualified review once exact facts exist.

**Operational consequences**

No Product may be treated as accepted, and no allergen-free assurance may be communicated. Receipt, storage, service, rejection and channel packaging remain undefined.

**Costing consequences**

Row `49` remains `MISSING_INPUT`; cost and margin remain blank. The `20,000 VND` retail listing is both commercially unaccepted and technically conflicting, so it cannot support the cost chain.

**Owner input still required**

No further input is required to record this deferral and its no-positive-free-from-claim boundary. A future exact specification requires a new attributable Owner decision with all mandatory Product values and permitted safety wording. A change allowing added nuts would be a separate explicit Product decision.

**Exact approval statement**

`I approve DEFER_SPECIFICATION for BUY-BRO until the mandatory exact technical and allergen evidence is complete; no positive free-from claim is approved.`

**What becomes authorized after approval**

The recorded approval authorizes only the deferral and preservation of the no-added-nuts/neutral-claim business boundary.

**What remains unauthorized after approval**

Any free-from claim, supplier contact/discovery, RFQ, supplier/quote approval, purchase, receipt, evidence acceptance, recording, physical trial, costing and publication.

## 4. `BUY-MUF` — Muffin finished Product

**Current status**

`OWNER_APPROVED_DEFERRED_SPECIFICATION`; `OWNER_APPROVAL_RECORDED_2026_12_02`. Flavor/formulation remains unselected, the dependency remains `BLOCKED_OWNER_DECISION`, and no pre-specification discovery control or execution authority exists.

**Affected products**

One canonical Product: `Muffin`, Variant `Một cái`, proposed price `29,000 VND`, channel scope `Dine-in + Takeaway`.

**Affected costing combinations**

Canonical costing row `50`, one Product/Variant combination, plus dependent packaging requirements `PKG-050-DINE_IN` and `PKG-050-TAKEAWAY`.

**Existing verified evidence**

The Owner has confirmed `BUY_FINISHED`. Public vanilla and chocolate muffin leads at a listed `30,000 VND` provide market context only; neither flavor is selected, weight is unknown and no accepted supplier, quotation, technical specification, transaction or receipt exists. Unlike CRO/CHE/BRO, no prior Owner Product preference closes the formulation direction.

**Missing evidence**

Owner flavor/formulation and inclusion choice; exact ingredients/allergens/cross-contact boundary; piece weight/dimensions and portion tolerance; ready-to-serve/finishing requirement; package and receipt condition; storage, shelf life, handling, rejection, traceability and substitutions; supplier, quotation, landed cost, transaction, receipt, measured loss and channel packaging.

**Technical requirements**

Before exact supplier evidence can be compared, the Owner must define the intended flavor/formulation envelope, one-item portion, inclusion/substitution boundary and ready-to-serve expectation. A later specification must then bind exact weight/dimensions, composition/allergens, receipt/storage/shelf life, handling, rejection and traceability. Dine-in and takeaway fit must be assessed against the exact item.

**Options considered**

1. Vanilla direction: public lead exists but the Owner has not selected it. 2. Chocolate direction: same limitation. 3. Permit either as equivalent: unsupported because formulations, allergens and customer Product identity may differ. 4. Defer Product direction and exact specification. No `CE03-BUY-MUF-00D` may be invented to bypass this choice.

**Recommended option**

`DEFER_SPECIFICATION_PENDING_OWNER_PRODUCT_DIRECTION_AND_EXACT_TECHNICAL_EVIDENCE`.

**Why this is recommended**

Selecting vanilla, chocolate or equivalence would exercise Owner Product authority without a recorded preference. Deferral is the only evidence-grounded default and prevents public listings from becoming the menu definition.

**Trade-offs and risks**

Deferral leaves the Product technically unresolved and blocks its economics. A later single flavor simplifies identity and inventory; equivalence could improve sourcing flexibility but creates composition, allergen and consistency risk unless tightly specified.

**Operational consequences**

No flavor, finishing, storage, service, rejection or packaging practice is approved. The absence of a discovery control means even preliminary supplier contact remains unauthorized until a valid separate control exists.

**Costing consequences**

Row `50` remains `MISSING_INPUT`; cost and margin remain blank. The `30,000 VND` listing cannot be treated as a price for an unselected Product specification.

**Owner input still required**

No further input is required to record this deferral. A future exact specification requires a new attributable Owner decision selecting the Product direction and every mandatory exact value. Supplier research cannot substitute for the Product choice.

**Exact approval statement**

`I approve DEFER_SPECIFICATION for BUY-MUF until I select the product direction and the mandatory exact technical evidence is complete.`

**What becomes authorized after approval**

The recorded approval authorizes only keeping the Product direction and exact specification deferred.

**What remains unauthorized after approval**

An inferred flavor, a new discovery control, supplier contact, RFQ, supplier/quote approval, purchase, receipt, evidence acceptance, recording, physical trial, costing and publication.

## 5. `PKG-ACQUISITION` — Packaging specification and separate acquisition gates

**Current status**

`OWNER_APPROVED_INTERNAL_SPECIFICATION_PREPARATION_ONLY`; `OWNER_APPROVAL_RECORDED_2026_12_02`. Internal minimal-functional specification preparation is authorized only for `Cà phê muối / Một cỡ / TAKEAWAY`, then `DINE_IN`; `PKG-ACQUISITION` remains `BLOCKED_OWNER_DECISION` and no acquisition authority exists.

**Affected products**

All 28 canonical Products are in scope only through their exact channel rows. The immediate recommended specification priority is `Cà phê muối / Một cỡ / TAKEAWAY`, then the corresponding `DINE_IN` row because R04/R05 already use that Product/Variant. The four BUY Products add eight dependent rows (`PKG-047` through `PKG-050`, each channel) but require their exact accepted portions before package fit can be resolved.

**Affected costing combinations**

All 52 Product/Variant costing combinations have distinct DINE_IN and TAKEAWAY requirements, producing 104 packaging rows. This does not mean every row needs a disposable item or that one package can be copied across rows.

**Existing verified evidence**

The canonical inventory proves the 52 × 2 scope. Proposed functional requirements are now prepared only for `PKG-004-TAKEAWAY` and `PKG-004-DINE_IN`; the other 102 rows remain unassessed, and all rows remain `BLOCKED_OWNER_DECISION` with exact evidence missing. The evidence package defines the required specification, acquisition, fit and commercial stages. Public leads for PET/PP/paper cups are catalogue/price planning inputs only; none is mapped to an exact row, lid, intended-use envelope, delivered price or accepted declaration. No acquisition, fit result, food-contact declaration/certificate/lab result or packaging cost is accepted.

**Missing evidence**

For every applicable row: packaging role/component count or explicit N/A, serving quantity and dimensions, temperature/contact time/food characteristics, material/grade/layers/coating/ink/adhesive, capacity/headspace/tolerances, closure/leak/transport/reuse requirements, storage/traceability/rejection rules and required technical/declaration/test evidence. Any later acquisition additionally lacks candidate SKU, quantity, budget, supplier/location, receiver, quote, freight/tax/MOQ, delivery and acceptance evidence.

**Technical requirements**

Dine-in must first test whether reusable serviceware satisfies the exact Product/service need; consumables and optional liners, napkins or utensils must not be presumed. Takeaway drinks require only the evidenced primary vessel and compatible closure; seals, sleeves, straws, bags or carriers are conditional on temperature, leakage, handling and order evidence. Takeaway foods require only exact fit/protection/grease or moisture control evidenced for the Product. Prefer generic/unbranded functional components initially; standardize only across proven compatible rows. Specification, acquisition, budget, supplier selection and purchase are separate gates.

**Options considered**

1. Minimal functional packaging: lowest component/storage complexity and recommended starting rule, but exact row evidence is still required. 2. Standardize across compatible Products: may simplify inventory but only after capacity/material/fit equivalence is proven. 3. Product-specific packaging: may improve fit but increases SKU/storage/waste burden. 4. Branded packaging: introduces print/material/MOQ and commitment risk without a current functional need. 5. Small initial batch: reduces exposure but is only a later acquisition strategy after exact SKU/limits/authority; it is not currently authorized. 6. Large commitment: unsupported while fit, cost and demand evidence are absent.

**Recommended option**

`DEFINE_MINIMAL_FUNCTIONAL_SPECIFICATION_ONLY__NO_ACQUISITION_AUTHORITY`, beginning with `Cà phê muối / Một cỡ / TAKEAWAY`, then `DINE_IN`. Use reusable serviceware as the dine-in default hypothesis where fit and operating evidence support it; use generic/unbranded items as the takeaway default hypothesis. Hypotheses are not accepted specifications.

**Why this is recommended**

The priority shares scope with R04/R05 and can advance one bounded Recipe/packaging/costing chain. Minimal functional, specification-first work avoids unnecessary components and brand/MOQ commitments while preserving exact channel differences. It also exposes the serving facts needed before a candidate SKU can be responsibly assessed.

**Trade-offs and risks**

Minimal packaging may limit branding and may later split into more than one compatible family. Premature standardization risks leakage, deformation or poor fit; product-specific proliferation increases storage and wastage. A small batch lowers commitment but does not cure compliance, fit or cost-evidence gaps. No price/MOQ comparison is currently supportable.

**Operational consequences**

The recorded response prioritizes the two exact channel specifications only. It establishes no supplier, SKU or stock plan. Reusable dine-in items require later cleaning/handling evidence; takeaway components require later exact fit and transport screening. The other 102 rows remain independently unassessed.

**Costing consequences**

All packaging costs and all 52 unit costs/margins remain blank. Specification approval can define required evidence but cannot populate package identity, quantity, conversion or price. Acquisition alone would prove custody/identity, not fit, compliance or accepted cost.

**Owner input still required**

No further input is required to prepare the bounded internal functional specification. Exact capacity/material/dimensions and the resulting specification still require evidence and later Owner review. Any acquisition requires a separate complete decision naming SKU, quantity, budget, supplier/location, receiver and limits.

**Exact approval statement**

`I approve preparation of a minimal functional packaging specification for Cà phê muối / Một cỡ / TAKEAWAY first and DINE_IN second; this approval grants no acquisition, budget, supplier or purchasing authority.`

**What becomes authorized after approval**

The recorded approval authorizes only internal specification preparation for the stated priority and business direction; the result remains subject to exact evidence and later Owner review.

**What remains unauthorized after approval**

Supplier contact, RFQ, candidate/SKU acceptance, budget, acquisition, purchase, payment, fit test, compliance conclusion, evidence acceptance, canonical recording, costing and publication.

## 6. Cross-decision reconciliation

Canonical counts remain `28 Products / 52 Product-Variant combinations / 48 MAKE / 4 BUY / 104 channel packaging rows`. The dossiers add no Product, Variant, channel or costing row. Each BUY chain owns exactly one costing combination, and its two channel package rows are dependencies rather than duplicated BUY combinations.

| Decision | Canonical Product/scope | Costing rows | Direct relationship to another decision |
|---|---|---:|---|
| `BUY-CRO` | Bánh croissant / Một phần | 47 | Exact accepted portion is prerequisite to `PKG-047-*` fit; costing needs both BUY and packaging evidence. |
| `BUY-CHE` | Cheesecake / Một phần | 48 | Exact accepted portion is prerequisite to `PKG-048-*` fit; no Cheese/Sandwich scope is inherited. |
| `BUY-BRO` | Brownie chocolate / Một phần | 49 | Exact accepted portion is prerequisite to `PKG-049-*` fit; no Bread scope is inherited. |
| `BUY-MUF` | Muffin / Một cái | 50 | Owner Product direction and exact portion precede `PKG-050-*` fit. |
| `PKG-ACQUISITION` | all 52 combinations × two channels | 1–52 | Can start specification work on Cà phê muối independently; BUY package fit waits for exact BUY portions. |

No provisional value is represented as verified, no public candidate is selected, no item is double-counted, and no procurement or physical-trial authority is inferred. Dine-in and takeaway remain distinct. The 28-Product menu is unchanged. The five Owner outcomes are recorded, but the four BUY specifications remain deferred and packaging acquisition remains unapproved. Commercial Milestone A remains `NOT_COMPLETE`: 0/52 unit costs are verified or calculable, and supplier evidence, accepted quotations/transactions, physical fit, Recipe/BOM evidence, independent review and other external dependencies remain open.

## 7. Canonical references

- [Owner Decision Baseline](../architecture/after_four_owner_decision_baseline.md)
- [Commercial V1 BUY input](../architecture/after_four_commercial_v1_buy_finished_procurement_input.csv)
- [Commercial V1 costing input](../architecture/after_four_commercial_v1_costing_input.csv)
- [52-combination readiness matrix](AFTER_FOUR_COMMERCIAL_52_COMBINATION_COSTING_READINESS_MATRIX.csv)
- [External Dependency Closure Register](AFTER_FOUR_COMMERCIAL_EXTERNAL_DEPENDENCY_CLOSURE_REGISTER.csv)
- [Owner decision closure and evidence-intake packet](AFTER_FOUR_COMMERCIAL_OWNER_DECISION_CLOSURE_AND_EVIDENCE_INTAKE_PACKET.md)
- [Phase 1 Owner acceptance decision](AFTER_FOUR_COMMERCIAL_PHASE_1_OWNER_ACCEPTANCE_DECISION.md)
- [Packaging Specification Register](AFTER_FOUR_COMMERCIAL_PACKAGING_SPECIFICATION_REGISTER.csv)
- [Packaging specification and evidence package](AFTER_FOUR_COMMERCIAL_PACKAGING_SPECIFICATION_AND_EVIDENCE_PACKAGE.md)
- [Five Owner decision register](AFTER_FOUR_COMMERCIAL_FIVE_OWNER_DECISION_REGISTER.csv)
