# AFTER FOUR — Commercial delegated specification primary research

**Document status:** ACTIVE

**Retrieval date:** 2026-12-03

**Scope:** Decision-enabling primary research for Commercial Workstream 03 Work Packages A–D: the 24 `MAKE_IN_HOUSE` Products, four `BUY_FINISHED` Products, 104 Product/Variant/channel packaging requirements, and Ingredient purchase-unit/market-reference evidence for the First Branch context.

**Authority boundary:** `INTERNAL_RESEARCH_AND_SPECIFICATION_SUPPORT_ONLY — NO_EXTERNAL_ACTION — NO_PHYSICAL_VALIDATION — NO_PROCUREMENT_OR_COST_CLAIM`

## 1. Purpose and non-authority

This note supplies a bounded evidence route for internal specification decisions. It does not approve a Recipe, BOM, Ingredient, substitute, finished Product, package, supplier, quotation, purchase unit, cost, margin, storage rule, food-safety conclusion or legal-compliance conclusion. It does not authorize supplier contact, RFQ, sample request, purchase, spending, travel, physical preparation, tasting, measurement, packaging trial or professional engagement.

The existing [public Recipe and quantity research](after_four_commercial_v1_recipe_quantity_research.md) already provides at least one quantified reference, comparator or partial quantity source for all 24 MAKE Products and correctly records that zero AFTER FOUR Recipes are approved. The existing [external Ingredient and supplier research](after_four_commercial_v1_external_ingredient_supplier_research.md) already inventories public Da Nang/nearby and national leads and correctly separates public listings from accepted quotations and actual costs. The existing [full gap-closure primary technical research](AFTER_FOUR_FULL_GAP_CLOSURE_PRIMARY_TECHNICAL_RESEARCH_2026_12_02.md) already establishes unit, measurement, food-contact, traceability and competence boundaries. This note does not duplicate those catalogues. It adds the internal specification structure and source-to-decision routing needed for the delegated Work Packages.

## 2. Evidence classifications used here

| Classification | Meaning | What it never proves |
| --- | --- | --- |
| `INTERNAL_CANONICAL_STATE` | A current repository baseline, Owner record or exact register row. | External truth, supplier acceptance, physical performance or legal compliance. |
| `PRIMARY_TECHNICAL_REFERENCE` | An official regulator/standards-body publication or a first-party manufacturer's technical material. | Suitability of an untested candidate for AFTER FOUR. |
| `PRIMARY_RECIPE_REFERENCE` | An original publisher's or ingredient/equipment manufacturer's quantified Recipe. | An approved AFTER FOUR Recipe, Product equivalence, yield on AFTER FOUR equipment or commercial availability. |
| `PRIMARY_PRODUCT_IDENTITY` | A manufacturer's label, declaration or exact product page identifying formulation/package facts. | Local availability, delivered price, Recipe approval or actual receipt. |
| `PUBLIC_MARKET_REFERENCE` | A public manufacturer/retailer listing with a displayed package and, where present, a public price. | Quotation, reserved stock, Hoi An delivery, VAT treatment for a future transaction, landed cost or actual cost. |
| `INTERNAL_DERIVED_REQUIREMENT` | A conservative evidence field or gate derived from the cited sources and canonical scope. | A selected specification or authorization to execute it. |
| `MISSING_INPUT` | Required evidence is absent or insufficiently attributable. | Permission to fill the gap by assumption. |
| `REQUIRES_PHYSICAL_VALIDATION` | Fit, output, leakage, handling, sensory or process performance can only be established with the exact candidate under controlled observation. | Authority to obtain or test the candidate. |

## 3. Work Package A — practical Recipe/BOM structure for 24 MAKE Products

### 3.1 The minimum decision-ready structure

The external Recipes demonstrate why an AFTER FOUR Recipe cannot be only a list of ingredients. For example, Nguyen Coffee Supply specifies coffee dose, water, bloom and service method for Vietnamese coffee; King Arthur Baking's first-party baking Recipes bind ingredient masses to equipment, sequence, time, temperature and yield; and Vitamix's orange-juice Recipe binds input identity to a named device and serving count. These are useful structural patterns, not authority to adopt their formulas ([Nguyen Coffee Supply Vietnamese coffee](https://nguyencoffeesupply.com/blogs/news/how-to-make-vietnamese-coffee), [King Arthur Baker's Croissants](https://www.kingarthurbaking.com/recipes/bakers-croissants-recipe), [Vitamix Orange Juice](https://www.vitamix.com/ca/en_us/recipes/orange-juice-r000004857); `PRIMARY_RECIPE_REFERENCE`; retrieved 2026-12-03).

Each internal MAKE candidate therefore needs all of the following before it can be treated as a complete specification:

| Block | Required fields | Evidence/status rule |
| --- | --- | --- |
| Recipe identity | Product; exact Variant; candidate version; parent source track; intended hot/cold/frozen service; target serving vessel; author/reviewer/date. | One Product/Variant/version per record. Preserve conflicting external tracks separately; never average them silently. |
| BOM line | Exact Ingredient identity/form; brand/SKU only when selected; gross input; unit; measurement method; permitted substitute or `NONE`; allergen/cross-contact information source; purchase-unit evidence link. | Ingredient category or public listing is not an approved Ingredient. Product-dependent conversions remain blocked without exact evidence. |
| Process step | Ordered step; equipment; setting; time; temperature where relevant; observable endpoint; hold/serve condition; sanitation or separation control where relevant. | A Recipe source supports only its own stated method. Equipment substitution needs review and, where performance changes, physical validation. |
| Batch and portion | Gross inputs; measured finished output; number of saleable portions; portion allocation; retained/unused output; preparation loss; rejected output; reason codes. | Source yield is a benchmark. AFTER FOUR yield/waste must be measured on the exact candidate. |
| Variant scaling | Independent S, M and L quantities, vessel capacity, ice/garnish/foam allocation and finished fill. | No current source establishes AFTER FOUR S/M/L scaling; linear scaling is prohibited as an assumption. |
| Channel allocation | Dine-in and Takeaway component identities and per-sale quantities, including lid, utensil or secondary component where applicable. | The 104 packaging rows are separate dependencies; no Recipe page supplies an AFTER FOUR packaging allocation. |
| Acceptance evidence | Run IDs, raw observations, deviations, repeat count, reviewer disposition and unresolved conditions. | Remains `REQUIRES_PHYSICAL_VALIDATION` until authorized trials occur. A research comparison is not a run. |
| Cost link | Exact Recipe quantity → exact purchase unit → evidenced conversion → price class/date/location → yield/waste → channel packaging. | Do not calculate a verified cost if any link is missing or uses only a public reference. |

The unit control is material: the BIPM SI Brochure supplies coherent quantity/unit expression and UCUM supplies machine-readable unit semantics, but neither provides Ingredient density, pack count, drained weight, usable yield or loss. A Recipe quantity in `ml` cannot be costed from a package in `g` without exact-product conversion evidence, and a carton cannot be divided into saleable portions without pack/receipt evidence ([BIPM SI Brochure](https://www.bipm.org/en/web/guest/publications/si-brochure), [UCUM 2.2](https://ucum.org/ucum); `PRIMARY_TECHNICAL_REFERENCE`; retrieved 2026-12-03).

### 3.2 Complete 24-Product routing matrix

The exact canonical Product/Variant set comes from the [48-row MAKE Recipe/BOM input](../architecture/after_four_commercial_v1_make_recipe_bom_input.csv); the source IDs and limitations below are retained from the [existing Recipe research](after_four_commercial_v1_recipe_quantity_research.md). “Practical structure emphasis” is an `INTERNAL_DERIVED_REQUIREMENT`, not a completed Recipe.

| # | MAKE Product / Variants | Retained source track | Practical structure emphasis before any approval |
| ---: | --- | --- | --- |
| 1 | Cà phê đen — Một cỡ | R01 direct; R03 phin comparator | Coffee identity/grind, dose, bloom, water temperature/time, filtered output, ice/service mode and vessel. |
| 2 | Cà phê sữa — Một cỡ | R02 and R03 direct tracks | Keep each coffee/condensed-milk ratio separate; measure extraction output and finished fill. |
| 3 | Bạc xỉu — Một cỡ | R03 direct; R02 comparator | Fresh-milk identity, coffee output, condensed-milk amount, ice and final vessel. |
| 4 | Cà phê muối — Một cỡ | R04 and R05 direct, materially different foam systems | Preserve two independent tracks; do not compare salt mass outside each foam denominator; capture foam output/loss. |
| 5 | Cà phê dừa — Một cỡ | R06/R28 comparators | Select hot/iced/blended direction and exact coconut form before BOM work; coconut syrup, milk and flesh are not substitutes. |
| 6 | Latte — Một cỡ | R07/R08 direct | Coffee basis, milk quantity, hot/iced direction, foam allowance, equipment and final fill. |
| 7 | Trà đào cam sả — S/M/L | R12/R13/R14 direct tracks | Tea dry dose and filtered yield, peach form/liquid, citrus/lemongrass treatment, garnish, ice and independent size trials. |
| 8 | Trà vải — S/M/L | R15 comparator | Select tea and lychee form; source promotional additions are not implied; define independent size quantities. |
| 9 | Trà chanh — S/M/L | R09 direct syrup track; R16 fresh-lemon comparator | Choose fresh versus syrup system and document tea dose, filtered yield, acidity/sweetness and size fills. |
| 10 | Trà tắc mật ong — S/M/L | R17 direct | Replace fruit-count ambiguity with attributable fruit input and measured juice yield; specify honey/tea and sizes. |
| 11 | Trà chanh dây — S/M/L | R15/R20 same-manufacturer tracks | Choose fruit form and tea; do not import boba/cream; record filtered/batch yield and sizes. |
| 12 | Nước chanh — S/M/L | R16/R21 direct batch tracks | Retain batch ratios separately; measure fruit incoming/usable mass, juice output, batch output and per-size allocation. |
| 13 | Chanh dây đá — S/M/L | R22/R15 comparators | Decide still/sparkling base and fresh/purée/syrup identity; measure pulp/seed treatment and sizes. |
| 14 | Cam ép — S/M/L | R37 direct batch method without measured total output | Exact orange grade, incoming/peeled mass, device, juice output, pulp loss and independent size allocation. |
| 15 | Soda chanh — S/M/L | R25/R16 partial references | Select lemon/lime and soda identities; record carbonation handling, final volume and size-specific ice. |
| 16 | Bơ xay dừa non — S/M/L | R36 direct; R18/R19 comparators | Avocado maturity, young-coconut form, dairy/syrup SKUs, blender/equipment, output/loss and independent sizes. |
| 17 | Sinh tố xoài — S/M/L | R26/R15 comparators | Fresh/frozen/concentrate direction, companion ingredients, trim/yield, blender output and sizes. |
| 18 | Sinh tố dâu — S/M/L | R27/R19 comparators | Select fruit/dairy system; do not import boba/avocado by implication; measure output and sizes. |
| 19 | Cà phê dừa đá xay — Một cỡ | R28/R29 direct, materially different | Preserve coffee-liquid versus espresso-mass bases; specify coconut identity, ice, blender output/loss and vessel. |
| 20 | Matcha latte — Một cỡ | R10/R11 direct, different matcha ratios | Matcha grade/SKU, hot/iced direction, water temperature, milk/sweetness, whisking and final fill. |
| 21 | Cacao sữa — Một cỡ | R38 direct; R30/R31 comparators | Cocoa identity, source-unit measurement, sugar/milk, hot/iced direction and vessel; no teaspoon-to-mass inference. |
| 22 | Sữa chua trái cây — Một cỡ | R32/R33 texture comparators | Decide spoonable versus drink presentation, yoghurt/fruit identity, cold handling, output and utensil/container. |
| 23 | Sandwich jambon phô mai — Một phần | R34 direct | Exact bread/ham/cheese identities and masses, included accompaniments, assembly/hold, portion and channel package. |
| 24 | Khoai tây chiên — Một phần | R39 portion comparators; R35 process context | Select exact potato/frozen SKU and manufacturer instructions, oil/seasoning allocation, cook/hold loss, portion and vented/grease package. |

### 3.3 Work Package A finding

All 24 Products can be advanced internally to a versioned candidate-specification format using the retained source tracks, but none can be promoted from `PROVISIONAL_RECOMMENDATION` to `VERIFIED` by research alone. The largest common blockers remain exact Ingredient identity, independent S/M/L design, actual output/yield/waste, equipment-specific performance, sensory disposition and exact channel packaging. Those conclusions reproduce the evidence boundary already established by the [24-Product research matrix](after_four_commercial_v1_recipe_quantity_research.md#4-complete-24-product-evidence-matrix), not a new completion claim.

## 4. Work Package B — exact product-direction constraints for four BUY Products

The current Owner baseline records all four BUY specification decisions as deferred. CRO, CHE and BRO have previously approved Product preferences that remain incomplete technical directions; MUF has no selected direction. The exact non-authorizing state is in the [Owner Decision Baseline](../architecture/after_four_owner_decision_baseline.md#commercial-workstream-03-decisions) and the [Commercial Phase 1 Owner acceptance decision](AFTER_FOUR_COMMERCIAL_PHASE_1_OWNER_ACCEPTANCE_DECISION.md#7-buy-owner-decision-package-01-commercial-preferences) (`INTERNAL_CANONICAL_STATE`).

| BUY Product | Direction that may constrain an internal draft | Primary reference contribution | Mandatory exact evidence before a complete specification can exist | Current disposition |
| --- | --- | --- | --- | --- |
| `CRO` — Bánh croissant | Traditional plain butter croissant; no filling; one whole item; fully baked and ready to serve; preferred flaky layers, crisp exterior and soft airy interior. | King Arthur's first-party Recipe shows that a traditional croissant is a laminated, butter-layered yeasted pastry and provides a bounded vocabulary for dough, butter block, folds, proof, bake and whole-item yield. It does **not** identify a BUY SKU or prove received-product performance ([Baker's Croissants](https://www.kingarthurbaking.com/recipes/bakers-croissants-recipe); `PRIMARY_RECIPE_REFERENCE`; retrieved 2026-12-03). | Exact manufacturer/SKU; attributable full ingredients and allergens; weight and dimensions; pack/portion; fully-baked receipt state; storage/transport; shelf life and minimum remaining shelf life; handling; traceability/label; defect/rejection criteria; technical/food-safety documents. | `OWNER_APPROVED_DEFERRED_SPECIFICATION`; no acquisition or evaluation authority. |
| `CHE` — Cheesecake | Traditional New York-style; one pre-portioned ready-to-serve slice; smooth, moderately firm, clear cheese flavor, not excessively sweet. | King Arthur's first-party New York cheesecake reference describes a dense creamy filling with cream cheese and sour cream, a crust, controlled baking/cooling and refrigerated service. It supports style vocabulary only, not an exact commercial SKU, slice or shelf-life rule ([NY Cheesecake](https://www.kingarthurbaking.com/recipes/ny-cheesecake-recipe); `PRIMARY_RECIPE_REFERENCE`; retrieved 2026-12-03). | Exact manufacturer/SKU; attributable formulation/allergens; slice weight/dimensions; pack count; chilled/frozen receipt state; thaw/serve instructions; cold-chain/storage; shelf life and remaining shelf life; label/lot/expiry; defects/rejection; technical/food-safety documents. | `OWNER_APPROVED_DEFERRED_SPECIFICATION`; no acquisition or evaluation authority. |
| `BRO` — Brownie chocolate | Traditional chocolate brownie; no added nuts; one pre-portioned ready-to-serve piece; moist, moderately dense, clear chocolate flavor. No positive “free-from” claim is approved. | King Arthur's first-party Fudge Brownies use cocoa/chocolate with a defined pan, bake endpoint and cut yield; their ingredient list is not evidence about any third-party BUY Product. “No added nuts” is a formulation constraint, not evidence of absence of cross-contact ([Fudge Brownies](https://www.kingarthurbaking.com/recipes/fudge-brownies-recipe); `PRIMARY_RECIPE_REFERENCE`; retrieved 2026-12-03). FDA explains that allergen cross-contact is inadvertent introduction and that advisory wording is not a substitute for process controls; this is a technical risk reference from a US regulator, not Vietnamese legal advice ([FDA Food Allergies](https://www.fda.gov/food/nutrition-food-labeling-and-critical-foods/food-allergies), [FDA allergen Q&A](https://www.fda.gov/media/117410/download); `PRIMARY_TECHNICAL_REFERENCE`; retrieved 2026-12-03). | Exact manufacturer/SKU; full ingredients and attributable allergen/cross-contact statements; evidence for any permitted wording; piece weight/dimensions; pack count; receipt/storage/handling; shelf life and remaining shelf life; label/lot/expiry; defects/rejection; technical/food-safety documents. | `OWNER_APPROVED_DEFERRED_SPECIFICATION`; positive free-from claims remain prohibited without exact admissible evidence and a new decision. |
| `MUF` — Muffin | **No Product direction is selected.** Vanilla, chocolate, fruit or another formulation must not be inferred from public listings. | King Arthur's first-party basic muffin Recipe explicitly presents a base that can be changed with fruit, oats or other additions, demonstrating that “muffin” alone does not identify one formulation. It is not a recommendation to MAKE or select any BUY flavor ([Mix-and-Match Basic Muffins](https://www.kingarthurbaking.com/recipes/mix-and-match-basic-muffins-recipe); `PRIMARY_RECIPE_REFERENCE`; retrieved 2026-12-03). | First: a new explicit Owner Product-direction choice. Then the same exact manufacturer/SKU, formulation/allergen, weight/dimension, pack, receipt/storage, shelf-life, handling, traceability, defect/rejection and technical-document evidence required for other BUY Products. | `OWNER_APPROVED_DEFERRED_SPECIFICATION`; remains `MISSING_INPUT` at Product direction. |

The BUY acceptance envelope already recorded in the [Milestone A evidence intake workbook](../architecture/after_four_milestone_a_evidence_intake_workbook.md#82-four-buy-evidence-checklists) remains appropriate: a public listing, similar appearance, category name or public price cannot establish exact-Product equivalence. No research source above closes a BUY decision.

## 5. Work Package C — functional packaging requirements for 104 channel rows

### 5.1 Exact population and functional families

The [Commercial Packaging Specification Register](AFTER_FOUR_COMMERCIAL_PACKAGING_SPECIFICATION_REGISTER.csv) contains exactly 104 rows: 52 `DINE_IN` and 52 `TAKEAWAY`, one of each for every priced Product/Variant. The canonical [52-row costing input](../architecture/after_four_commercial_v1_costing_input.csv) comprises 45 beverage combinations, one Sữa chua trái cây combination and six food combinations. Therefore the evidence workload is 90 beverage channel rows, two yoghurt/dessert channel rows and 12 food channel rows (`INTERNAL_CANONICAL_STATE`). This arithmetic groups the rows for research; it does not authorize one package to be reused across a family.

| Functional family | Dine-in evidence direction | Takeaway evidence direction | Conditions that must stay Product/Variant-specific |
| --- | --- | --- | --- |
| Beverage (45 combinations × 2) | Exact reusable vessel identity; usable capacity; hot/cold suitability; handle/insulation where relevant; cleanability; presentation; breakage/reuse allocation evidence. | Exact cup plus compatible lid/closure; straw or sip interface only where selected; usable fill; rim/lid code; temperature/condensation/acid/fat/carbonation compatibility; leak/spill and carry behavior. | Product service temperature; foam/garnish/ice; carbonation; blender output; S/M/L usable fill; lid geometry; secondary carrier/bag. |
| Sữa chua trái cây (1 × 2) | Exact bowl/cup and spoon; usable capacity; cold-food suitability; cleanability; presentation. | Exact food-contact container, closure and spoon; cold/condensation behavior; seal/reclose requirement; carry orientation. | Spoonable versus drink direction, fruit-piece size, fill/headspace, cold handling and leakage. |
| Baked goods: CRO/BRO/MUF | Plate/liner/utensil as selected; cleanability and grease/crumb handling. | Bag, sleeve, wrap or box selected from exact dimensions and required protection; grease barrier and closure where applicable. | Whole-item/piece dimensions, surface grease, fragility/crushing and service temperature. |
| Cheesecake | Plate plus fork; chilled-service compatibility and portion support. | Rigid slice container/box and fork; closure, structural support, condensation and cold handling. | Exact slice geometry, topping, chilled/frozen handling, movement and contact surfaces. |
| Sandwich | Plate/basket/liner and utensil/napkin as selected. | Wrap, sleeve or container with food-contact, grease/moisture and closure evidence. | Exact assembled dimensions, hot/cold state, moisture/grease and hold time. |
| Fries | Plate/basket/liner and utensil/napkin as selected. | Fry carton/scoop/bag/container with grease resistance, retention and ventilation direction. | Exact portion volume/mass, temperature, steam venting, hold time and bag interaction. |

Huhtamaki's first-party portfolio separates paper hot cups, paper cold cups, plastic cold cups, containers, lids and accessories rather than treating “cup” or “container” as one interchangeable class. Its product catalogue pairs exact cup capacities and rim diameters with exact lid diameters/codes; Graphic Packaging likewise separates cold cups/lids and describes fry packaging around grease transfer and spill retention. These pages support the need for category and fit fields; they do not prove that any product shown is available in Vietnam, compliant for an AFTER FOUR use, or physically suitable ([Huhtamaki foodservice products](https://www.huhtamaki.com/en/foodservice/products/), [Huhtamaki 2026 catalogue, rPET cup/lid example](https://www.huhtamaki.com/globalassets/foodservice-eao/foodservice-germany/product-catalog/huh_product-catalogue_2026_q1.pdf#page=13), [Graphic Packaging cold cups](https://www.graphicpkg.com/cold-cups-lids-and-accessories/), [Graphic Packaging fry packaging](https://www.graphicpkg.com/products/fry-packaging/); `PRIMARY_TECHNICAL_REFERENCE`; retrieved 2026-12-03).

### 5.2 Evidence envelope required for every row

Every one of the 104 rows should retain these eight independently reviewable blocks:

1. **Use identity:** Product, Variant, channel, service temperature/state, nominal and measured usable fill, food/liquid properties relevant to the package, and included components.
2. **Exact material construction:** manufacturer/SKU, all food-contact materials/coatings/inks/adhesives where attributable, recycled-content claims only when documented, and declared intended use/limitations.
3. **Dimensional compatibility:** internal/external dimensions, capacity and tolerance; cup rim and lid diameter/code; assembled stack/nesting; Product fit and required headspace.
4. **Functional performance:** closure/retention, leakage/spill, condensation, grease/moisture, heat/cold, carbonation/venting, crushing/stacking and carry orientation as applicable.
5. **Food-contact evidence:** exact candidate declaration/test/report reference, issuing party, date/version, materials and intended contact conditions covered; applicable Vietnamese classification reviewed by a qualified person where required.
6. **Storage and handling:** clean storage, humidity/light/temperature constraints, contamination/damage control, case/inner-pack identity and traceability.
7. **Inspection and physical acceptance:** attributable sample/lot, assembled fit, fill/leak/handling observations, defects and rejection threshold. This remains `REQUIRES_PHYSICAL_VALIDATION` and is not authorized by this research.
8. **Commercial evidence:** exact purchase unit, case count, MOQ, expected wastage/breakage, conversion, quote validity, tax, delivery and landed-cost fields. A public price cannot populate accepted quotation or actual-cost fields.

Vietnam's current official-source boundary must remain explicit. The official Gazette text of Resolution 15/2026/NQ-CP records the suspension/transition described in the prior technical note, while Ministry of Health Circular 27/2026/TT-BYT associates synthetic-resin direct-food-contact packaging with `QCVN 12-1:2011/BYT` and Decree 15 Article 4 self-declaration. The Circular also gives precedence to amended/replaced/newly issued referenced texts. Neither instrument classifies an unknown exact cup, paper coating, lid, ink, adhesive or composite, so a generic “food grade” statement is insufficient ([Resolution 15/2026/NQ-CP official Gazette PDF](https://congbaocdn.chinhphu.vn/180507251028987904/2026/4/22/469344-1776837714_v1_1776849804_signed.pdf), [Circular 27/2026/TT-BYT official PDF](https://datafiles.chinhphu.vn/cpp/files/vbpq/2026/7/27-byt.signed.pdf); `PRIMARY_TECHNICAL_REFERENCE`; retrieved 2026-12-03). This is evidence routing, not legal advice or a compliance finding.

### 5.3 What research can and cannot close

Internal work can assign functional categories and mandatory evidence fields to all 104 rows. Research cannot establish exact Product fit, leakage, usable fill, thermal behavior, reusability, breakage, cleaning performance or service presentation without the exact Product/Variant and package candidate. It also cannot substitute a catalogue's nominal capacity for an AFTER FOUR measured fill. Those fields must remain `REQUIRES_PHYSICAL_VALIDATION`; the absence of authorization must not be treated as a failed test.

## 6. Work Package D — Ingredient purchase units and public market references

### 6.1 Evidence chain

For every Ingredient, keep the following stages separate:

| Stage | Minimum attributable evidence | Permitted use | Prohibited upgrade |
| --- | --- | --- | --- |
| Recipe form | Exact Ingredient form and Recipe quantity/unit in a retained candidate track. | Internal comparison and trial planning. | Do not infer brand/SKU, purchase unit or conversion. |
| Product identity | Manufacturer label/declaration/page: exact name, formulation, allergens, package quantity/material, storage/use and shelf-life fields where stated. | Candidate identity and evidence-request preparation. | Do not infer local stock, price or Recipe approval. |
| Public market reference | Dated public first-party manufacturer/retailer page, exact SKU/package, displayed price/conditions, store/location context and stock display if visible. | Scenario/reference comparison labelled `PUBLIC_MARKET_REFERENCE`. | Never call it an accepted quotation, delivered price, actual price or stable availability. |
| Accepted quotation | Named supplier, exact SKU/unit, quantity/MOQ, price/currency, tax, discounts, delivery location/charge, payment, issue/validity dates and attributable document. | Prospective commercial comparison after separate authorization. | Never call it an actual transaction or receipt. |
| Purchase/receipt | Order/invoice/payment plus received quantity, lot/expiry, condition, location, freight/tax/discount and acceptance/rejection evidence. | Actual-cost and yield work within separately authorized execution. | Never generalize one receipt to future pricing/availability without stated validity. |
| Usable conversion | Exact pack quantity/count, drained/usable yield, density or piece weight where needed, method/conditions, source and measurement record. | Recipe-to-purchase-unit conversion when all dimensions align. | Never infer `ml↔g`, count↔mass, pack↔saleable portion or raw↔usable yield from a category name. |

Vinamilk provides a useful identity-versus-market example. Its manufacturer product declaration identifies Ông Thọ sweetened condensed milk, ingredient/allergen information and exact package formats; its label material states storage and post-opening handling for the 380 g tin. Its public shop separately displays several 380 g, 1 kg and 1.284 kg formats and public prices. The declaration/label can support `PRIMARY_PRODUCT_IDENTITY`; the shop can support only a dated `PUBLIC_MARKET_REFERENCE`. Neither proves that a format is selected for AFTER FOUR, available or deliverable to the First Branch, or cost-effective after use/waste ([Vinamilk product declaration](https://www.vinamilk.com.vn/cong-bo-san-pham/wp-content/uploads/cbsp/pa-000154-cbttsp-10-ncpt-20-final.pdf), [Vinamilk 380 g label notification](https://www.vinamilk.com.vn/cong-bo-san-pham/wp-content/uploads/cbsp/pc-000042-tb-cts-ncpt-04-ncpt-22-final.pdf), [Vinamilk condensed-milk collection](https://www.vinamilk.com.vn/collections/sua-dac?src=ALL); retrieved 2026-12-03).

A retailer page can show another time- and channel-specific observation. Co.op Online displayed a 380 g Ông Thọ listing with package, ingredient/allergen, storage and public-price fields on the retrieval date; WinMart's transaction terms say its displayed prices include VAT but exclude delivery. These facts remain retailer-page facts, not a supplier quote or a Hoi An landed-cost basis ([Co.op Online 380 g Ông Thọ](https://cooponline.vn/sua-dac-co-duong-ong-tho-nhan-do-380g--s250515045), [WinMart transaction policy](https://winmart.vn/info/transaction-policy); `PUBLIC_MARKET_REFERENCE`; retrieved 2026-12-03).

### 6.2 Hội An/Đà Nẵng/Vietnam boundary

The existing first-party supplier review found Da Nang or nearby presence for several leads and national comparison sources, but no source combined exact selected Ingredient, current stock, accepted commercial terms, tax, delivery to the First Branch and effective date. The detailed provenance and source limitations remain in [Commercial V1 External Ingredient & Supplier Research §§3, 9 and 12](after_four_commercial_v1_external_ingredient_supplier_research.md#3-supplier-landscape-and-geographic-relevance) (`INTERNAL_CANONICAL_STATE` based on its cited first-party pages).

Accordingly:

- “Da Nang address,” “Central-province service,” “nationwide delivery,” or a website delivery statement is a geographic lead, not evidence of delivery to the exact Hội An First Branch.
- Search/storefront stock and public prices are point-in-time observations and may vary by selected store, location, promotion, quantity and delivery method.
- Fresh produce, cold-chain dairy and frozen Products additionally require exact grade/SKU, pack, receipt temperature/condition, usable yield and loss evidence; generic category availability is not a conversion.
- A national public reference can support an internal scenario range only when labelled with its source, retrieval date, package and location limitation. It cannot be used as `quoted_price`, `actual_unit_purchase_price`, `landed_cost_basis` or a verified margin input.
- The [13-row R04/R05 market-price register](after_four_r04_r05_ingredient_market_prices.csv) correctly labels every retained row `MARKET_REFERENCE_ONLY`, records Hoi An delivery as unverified where applicable and leaves ice without a retained public price. Those controls should be preserved.

### 6.3 Food handling and storage evidence boundary

WHO's Five Keys to Safer Food provide a sound general technical checklist: keep clean; separate raw and cooked; cook thoroughly; keep food at safe temperatures; and use safe water and raw materials. WHO's poster gives general time/temperature guidance, but it does not replace the exact manufacturer's label, a validated local process, applicable Vietnamese requirements or qualified review for an AFTER FOUR Product ([WHO Five Keys manual](https://iris.who.int/bitstream/handle/10665/43546/9789241594639_eng.pdf), [WHO Five Keys poster](https://www.who.int/docs/default-source/food-safety/five-keys-to-safer-food-poster/5keys-en.pdf); `PRIMARY_TECHNICAL_REFERENCE`; retrieved 2026-12-03).

Therefore storage/handling fields for MAKE Ingredients and BUY finished Products must cite the exact attributable label/technical document and preserve unopened/opened, chilled/frozen/ambient, thawing, hold and expiry conditions separately. Research may prepare those fields but cannot invent them or validate that the First Branch can meet them.

## 7. Decision-enabling conclusions

| Work Package | Internally achievable output supported by this research | Evidence that must remain open |
| --- | --- | --- |
| A — 24 MAKE Products | Versioned candidate Recipe/BOM records using the exact Product/Variant matrix and retained source tracks; explicit alternatives; no silent averaging; full measurement/yield/packaging fields. | Exact Ingredient selection, equipment-specific output, S/M/L fills, yield/waste, sensory acceptance and physical validation. |
| B — four BUY Products | Draft evidence-request/acceptance envelopes constrained by the three approved preferences and MUF's unresolved direction; precise allergen representation boundary. | MUF Owner direction; every exact SKU/formulation/portion/storage/shelf-life/traceability/defect document; new Owner specification decisions. |
| C — 104 packaging rows | Functional category and eight-block evidence envelope for every row; exact separation of Dine-in and Takeaway dependencies. | Exact candidate materials/SKUs, legal classification, physical fit/leak/thermal/grease/cleaning validation, quotation and actual cost. |
| D — Ingredient market evidence | Strict staged evidence chain and reusable classification for manufacturer identity, public reference, quotation, receipt and conversion. | Accepted quotes, Hoi An delivery, actual transaction/receipt, usable yield, current availability and landed cost. |

Nothing in this note changes the current commercial state. A research source cannot create authorization, a source formulation cannot create an approved Recipe, a catalogue cannot create a validated package, and a public price cannot create a verified unit cost or gross margin.

## 8. Source register and limitations

All external sources below were retrieved 2026-12-03. Existing repository research retains its own earlier retrieval dates.

| Source group | Primary/first-party sources | Evidence use | Limitation |
| --- | --- | --- | --- |
| MAKE Recipe structure | [Nguyen Coffee Supply](https://nguyencoffeesupply.com/blogs/news/how-to-make-vietnamese-coffee); [Vitamix](https://www.vitamix.com/ca/en_us/recipes/orange-juice-r000004857); [existing 39-source Recipe register](after_four_commercial_v1_recipe_quantity_research.md#8-source-register) | Original Recipe fields, methods, quantities and source-track routing. | Promotional/professional reference; not AFTER FOUR approval, yield or availability. |
| BUY Product vocabulary | [King Arthur Croissants](https://www.kingarthurbaking.com/recipes/bakers-croissants-recipe); [NY Cheesecake](https://www.kingarthurbaking.com/recipes/ny-cheesecake-recipe); [Fudge Brownies](https://www.kingarthurbaking.com/recipes/fudge-brownies-recipe); [Basic Muffins](https://www.kingarthurbaking.com/recipes/mix-and-match-basic-muffins-recipe) | Bounded technical vocabulary and evidence of formulation variability. | Recipes, not BUY specifications or supplier evidence. |
| Allergen controls | [FDA Food Allergies](https://www.fda.gov/food/nutrition-food-labeling-and-critical-foods/food-allergies); [FDA allergen Q&A](https://www.fda.gov/media/117410/download) | Cross-contact and advisory-wording risk concepts. | US regulator material; not Vietnamese law or Product-specific evidence. |
| Packaging categories/fit | [Huhtamaki foodservice portfolio](https://www.huhtamaki.com/en/foodservice/products/); [Huhtamaki catalogue](https://www.huhtamaki.com/globalassets/foodservice-eao/foodservice-germany/product-catalog/huh_product-catalogue_2026_q1.pdf#page=13); [Graphic Packaging cold cups](https://www.graphicpkg.com/cold-cups-lids-and-accessories/); [Graphic Packaging fry packaging](https://www.graphicpkg.com/products/fry-packaging/) | Demonstrates category separation and exact cup/lid/dimensional pairing fields. | Manufacturer examples from other markets; no Vietnam availability, compliance or AFTER FOUR fit claim. |
| Vietnam food-contact routing | [Resolution 15/2026/NQ-CP](https://congbaocdn.chinhphu.vn/180507251028987904/2026/4/22/469344-1776837714_v1_1776849804_signed.pdf); [Circular 27/2026/TT-BYT](https://datafiles.chinhphu.vn/cpp/files/vbpq/2026/7/27-byt.signed.pdf) | Official transition text and synthetic-resin direct-food-contact reference route. | Exact legal applicability/material classification requires current qualified review. |
| Ingredient identity/market example | [Vinamilk declaration](https://www.vinamilk.com.vn/cong-bo-san-pham/wp-content/uploads/cbsp/pa-000154-cbttsp-10-ncpt-20-final.pdf); [Vinamilk label](https://www.vinamilk.com.vn/cong-bo-san-pham/wp-content/uploads/cbsp/pc-000042-tb-cts-ncpt-04-ncpt-22-final.pdf); [Vinamilk public shop](https://www.vinamilk.com.vn/collections/sua-dac?src=ALL); [Co.op Online](https://cooponline.vn/sua-dac-co-duong-ong-tho-nhan-do-380g--s250515045); [WinMart terms](https://winmart.vn/info/transaction-policy) | Demonstrates manufacturer identity versus public-market versus delivery/tax evidence separation. | Point-in-time web evidence; not selection, quotation, local availability, receipt or landed cost. |
| Units/measurement | [BIPM SI Brochure](https://www.bipm.org/en/web/guest/publications/si-brochure); [UCUM 2.2](https://ucum.org/ucum) | Quantity/unit and machine-encoding boundary. | Does not supply Ingredient density, yield or purchase conversion. |
| General food handling | [WHO Five Keys manual](https://iris.who.int/bitstream/handle/10665/43546/9789241594639_eng.pdf); [WHO Five Keys poster](https://www.who.int/docs/default-source/food-safety/five-keys-to-safer-food-poster/5keys-en.pdf) | General hygiene/handling checklist. | Not a local Product-specific process, legal opinion or validation. |

Final limitations and prohibitions:

1. No external party was contacted and no non-public information was requested or received.
2. No sample, Product, Ingredient or package was acquired, reserved, purchased, prepared, tasted, measured or tested.
3. No public price in this note is an accepted quotation, actual purchase cost, Hoi An delivered cost or evidence of future availability.
4. No Recipe quantity was converted across mass, volume, count, package, usable yield or portion without attributable exact-product evidence.
5. No packaging candidate was classified as compliant, food-safe for an exact use, physically fitting, leak-resistant or accepted.
6. No allergen-free, nut-free or other positive safety claim is established. `BRO`'s “no added nuts” direction remains distinct from cross-contact and absence claims.
7. No local/disposable research conclusion is a production, food-safety, legal, regulatory, professional or commercial assurance.
8. All physical validation, supplier engagement, quotations, procurement, spending and professional engagements remain outside this research authority and require their own prerequisites and explicit authorization.
