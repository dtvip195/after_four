# AFTER FOUR — BUY Specification Readiness Matrix

**Prepared:** 2026-11-28
**Scope:** Bánh croissant (`CRO`), Cheesecake (`CHE`), Brownie chocolate (`BRO`), Muffin (`MUF`)
**Authority:** Documentation analysis only; no ballot, CE-02 lane, external activity, evidence acceptance or canonical write is authorized
**Current CE-03 SHA-256 reviewed:** `f2c50c967d6c923c1a089a3a2314cfc60516c24c9e5fe2e3068708fafe39cdc6`

## 1. Source and classification rules

The classification in each matrix cell describes the current best repository-supported status of that exact field. Public listings remain candidate comparisons; they are never accepted AFTER FOUR specifications, suppliers, quotations, transactions or operational evidence.

| Key | Primary source and exact location |
|---|---|
| `S1` | [Canonical BUY procurement input](../architecture/after_four_commercial_v1_buy_finished_procurement_input.csv), row selected by `product`, exact column named in the matrix |
| `S2` | [Proposed Launch Menu v3](../architecture/after_four_proposed_launch_menu_v3.md), rows `BA001`–`BA004` |
| `S3` | [Real Menu & Pricing Specification](../architecture/after_four_real_menu_pricing_specification.md), Commercial V1 rows for the four BUY Products |
| `S4` | [Comprehensive evidence register](after_four_comprehensive_evidence_register.csv), evidence IDs `CE-COM-009`–`CE-COM-013` and `CE-COM-018` |
| `S5` | [CE-03 register](AFTER_FOUR_COMMERCIAL_CE03_OWNER_AUTHORIZATION_BALLOT_REGISTER.md), §§3.2, 4.2, 4.5 and 5 |
| `S6` | [CE-02 package](AFTER_FOUR_COMMERCIAL_CE02_EVIDENCE_INTAKE_INTEGRITY_AUTHORIZATION_PACKAGE.md), Lane 6 and §§6–8 |
| `S7` | [Cost evidence gaps](after_four_commercial_v1_cost_evidence_collection_gaps.md), §3 and §§4–5 |
| `S8` | [Commercial Owner decision record](AFTER_FOUR_COMMERCIAL_PHASE_1_OWNER_ACCEPTANCE_DECISION.md), §6 subsequent CE-03 decision record |
| `S9` | [Commercial Owner decision record](AFTER_FOUR_COMMERCIAL_PHASE_1_OWNER_ACCEPTANCE_DECISION.md#7-buy-owner-decision-package-01--commercial-preferences), explicit 2026-11-28 CRO/CHE/BRO preference approval |

Allowed classifications are used exactly as requested: `CONFIRMED_OWNER_FACT`, `EXISTING_DOCUMENTARY_FACT`, `OBSERVED_OPERATIONAL_EVIDENCE`, `SUPPLIER_EVIDENCE_REQUIRED`, `QUALIFIED_PROFESSIONAL_INPUT_REQUIRED`, `OWNER_DECISION_REQUIRED`, `NOT_APPLICABLE_WITH_JUSTIFICATION`, and `UNKNOWN_BLOCKING`.

## 2. Verified canonical baseline

| Product | Stable ballot | Confirmed identity / variant | Confirmed Commercial scope | Current canonical specification state | Current ballot state |
|---|---|---|---|---|---|
| CRO | `CE03-BUY-CRO-01` | Bánh croissant / `Một phần` | `BUY_FINISHED`; Dine-in + Takeaway; proposed price 33,000 VND | Canonical specification fields remain blank and `MISSING_INPUT`; `S9` separately approves commercial preferences only | `NOT_AUTHORIZED` / `PENDING_OWNER_DECISION` |
| CHE | `CE03-BUY-CHE-01` | Cheesecake / `Một phần` | `BUY_FINISHED`; Dine-in + Takeaway; proposed price 43,000 VND | Canonical specification fields remain blank and `MISSING_INPUT`; `S9` separately approves commercial preferences only | `NOT_AUTHORIZED` / `PENDING_OWNER_DECISION` |
| BRO | `CE03-BUY-BRO-01` | Brownie chocolate / `Một phần` | `BUY_FINISHED`; Dine-in + Takeaway; proposed price 33,000 VND | Canonical specification fields remain blank and `MISSING_INPUT`; `S9` separately approves commercial preferences only | `NOT_AUTHORIZED` / `PENDING_OWNER_DECISION` |
| MUF | `CE03-BUY-MUF-01` | Muffin / `Một cái` | `BUY_FINISHED`; Dine-in + Takeaway; proposed price 29,000 VND | Same required specification fields blank; `verification_status = MISSING_INPUT` | Register state `NOT_AUTHORIZED` / `PENDING_OWNER_DECISION`; latest non-authorizing Owner outcome `DEFER` on 2026-11-28 because the complete specification and applicable qualified constraints are unavailable (`S8`) |

Sources: `S1` columns `product`, `approved_costing_variant`, `proposed_selling_price_vnd`, `channel_scope`, `buy_vs_make_decision`, specification fields and `verification_status`; `S2`; `S3`; `S5`; `S8`. Confidence is high for these canonical identities and blank states. They are insufficient to approve a finished-product specification.

## 3. Four-product field-by-field matrix

Abbreviations in current-fact text are Product-specific; classifications are not shared values. “Insufficient” means insufficient for a future positive `-01` decision without the missing decision/evidence described.

| Required specification field | CRO | CHE | BRO | MUF | Source, provenance, confidence/limitations | Sufficient now? |
|---|---|---|---|---|---|---|
| Menu Product identity | `CONFIRMED_OWNER_FACT` — Bánh croissant | `CONFIRMED_OWNER_FACT` — Cheesecake | `CONFIRMED_OWNER_FACT` — Brownie chocolate | `CONFIRMED_OWNER_FACT` — Muffin | `S1` `product` and Owner decision provenance; `S2` BA001–BA004; high confidence, but name alone is not formulation | Yes for identity only; no for specification |
| Exact formulation or finished-product type | `CONFIRMED_OWNER_FACT` — traditional plain butter croissant, no filling; exact attributable formulation remains missing | `CONFIRMED_OWNER_FACT` — traditional New York-style cheesecake; exact attributable formulation remains missing | `CONFIRMED_OWNER_FACT` — traditional chocolate brownie without added nuts; exact attributable formulation and allergen evidence remain missing | `OWNER_DECISION_REQUIRED` — blank | `S9` establishes commercial direction only; `S1` accepted fields remain blank and `S5` still requires a complete exact specification | Preference sufficient; technical specification insufficient |
| Flavor / variant | `CONFIRMED_OWNER_FACT` — plain butter, no filling | `CONFIRMED_OWNER_FACT` — traditional New York style | `CONFIRMED_OWNER_FACT` — chocolate, without added nuts | `EXISTING_DOCUMENTARY_FACT` — vanilla/chocolate public candidates; Owner selected neither | `S9` for CRO/CHE/BRO; `S1`/`S4` public candidates remain non-authoritative; no technical ingredient/allergen conclusion | Yes for preference only |
| Shape / form | `CONFIRMED_OWNER_FACT` — one whole item | `CONFIRMED_OWNER_FACT` — one pre-portioned slice | `CONFIRMED_OWNER_FACT` — one pre-portioned piece | `OWNER_DECISION_REQUIRED` | `S9`; exact dimensions, weight and supplier format remain unresolved | Yes for commercial form only |
| Individual saleable-portion label | `CONFIRMED_OWNER_FACT` — `Một phần` | `CONFIRMED_OWNER_FACT` — `Một phần` | `CONFIRMED_OWNER_FACT` — `Một phần` | `CONFIRMED_OWNER_FACT` — `Một cái` | `S1` `approved_costing_variant`; `S2`; `S3`; high confidence, but label lacks measurable definition | Yes for label only; no for exact portion |
| Unit of sale | `CONFIRMED_OWNER_FACT` — one whole item | `CONFIRMED_OWNER_FACT` — one slice | `CONFIRMED_OWNER_FACT` — one piece | `CONFIRMED_OWNER_FACT` — one item label, but exact item specification absent | `S9` for CRO/CHE/BRO; `S1` accepted canonical portion remains blank | Yes for sale-unit preference; weight/dimensions unresolved |
| Whole / piece / weight basis | `CONFIRMED_OWNER_FACT` — whole item | `CONFIRMED_OWNER_FACT` — pre-portioned slice | `CONFIRMED_OWNER_FACT` — pre-portioned piece | `OWNER_DECISION_REQUIRED` | `S9`; no weight basis or measurable dimensions are approved | Yes for form basis only |
| Physical dimensions / net weight | `EXISTING_DOCUMENTARY_FACT` — one candidate: 3 pieces/150 g total; no AFTER FOUR mapping | `UNKNOWN_BLOCKING` — public candidate says one portion, weight absent | `EXISTING_DOCUMENTARY_FACT` — one candidate: 22 g/piece | `UNKNOWN_BLOCKING` — public candidate says one item, weight absent | `S1` `pack_size`; `S4` CE-COM-010/011/013/018. Candidate-specific, retail and not accepted; medium confidence in source transcription only | No |
| Required appearance | `CONFIRMED_OWNER_FACT` — flaky layers and crisp exterior preferred | `CONFIRMED_OWNER_FACT` — smooth, moderately firm structure preferred | `CONFIRMED_OWNER_FACT` — moist, moderately dense presentation preferred | `OWNER_DECISION_REQUIRED` | `S9` records qualitative preferences; measurable supplier conformance and receipt criteria remain unresolved | Preference sufficient; acceptance criteria insufficient |
| Texture / quality attributes | `CONFIRMED_OWNER_FACT` — crisp exterior, soft airy interior | `CONFIRMED_OWNER_FACT` — smooth, moderately firm, clear cheese flavor, not excessively sweet | `CONFIRMED_OWNER_FACT` — moist, moderately dense, clear chocolate flavor | `OWNER_DECISION_REQUIRED` | `S9`; qualitative preferences are not technical tolerances or food-safety criteria | Preference sufficient; technical criteria insufficient |
| Freshness requirements | `QUALIFIED_PROFESSIONAL_INPUT_REQUIRED` | `QUALIFIED_PROFESSIONAL_INPUT_REQUIRED` | `QUALIFIED_PROFESSIONAL_INPUT_REQUIRED` | `QUALIFIED_PROFESSIONAL_INPUT_REQUIRED` | `S1` fields blank. Safe/product-appropriate freshness constraints cannot be invented by Owner preference alone; exact commercial quality preference remains a later Owner decision | No |
| Acceptable receipt condition | `OWNER_DECISION_REQUIRED` | `OWNER_DECISION_REQUIRED` | `OWNER_DECISION_REQUIRED` | `OWNER_DECISION_REQUIRED` | `S1` `condition_on_receipt` blank; `S5` requires exact receipt specification and keeps `-05` separate | No |
| Defect / rejection criteria | `QUALIFIED_PROFESSIONAL_INPUT_REQUIRED` | `QUALIFIED_PROFESSIONAL_INPUT_REQUIRED` | `QUALIFIED_PROFESSIONAL_INPUT_REQUIRED` | `QUALIFIED_PROFESSIONAL_INPUT_REQUIRED` | `S1` `defect_or_rejection_criteria` blank. Safety-related rejection limits need competent food-safety/operations input; Owner may separately choose stricter quality preferences | No |
| Packaging / protection requirements | `OWNER_DECISION_REQUIRED` — public listing says box only | `OWNER_DECISION_REQUIRED` | `OWNER_DECISION_REQUIRED` | `OWNER_DECISION_REQUIRED` | `S1` `packaging_configuration`; only CRO has a public candidate statement. No accepted protection/transport requirement | No |
| Supply state: frozen/chilled/ambient | `OWNER_DECISION_REQUIRED` — public frozen lead does not select AFTER FOUR state | `OWNER_DECISION_REQUIRED` | `OWNER_DECISION_REQUIRED` | `OWNER_DECISION_REQUIRED` | `S1` candidate context and blank accepted specification. Choice is Product-specific and must respect qualified/supplier constraints | No |
| Storage temperature / conditions | `EXISTING_DOCUMENTARY_FACT` — one public candidate says frozen at/below -5°C | `SUPPLIER_EVIDENCE_REQUIRED` | `EXISTING_DOCUMENTARY_FACT` — one public candidate says sealed, dry, cool | `SUPPLIER_EVIDENCE_REQUIRED` | `S1` `storage_handling_constraints`; `S4` candidate limitations. Public statements apply only to candidates and are not accepted requirements | No |
| Shelf life under stated conditions | `EXISTING_DOCUMENTARY_FACT` — one public candidate says 30 days | `SUPPLIER_EVIDENCE_REQUIRED` | `EXISTING_DOCUMENTARY_FACT` — one public candidate says 5 days | `SUPPLIER_EVIDENCE_REQUIRED` | `S1` `shelf_life`; `S4`. Candidate claims lack accepted SKU/supplier/transaction provenance | No |
| Minimum remaining shelf life on receipt | `OWNER_DECISION_REQUIRED` | `OWNER_DECISION_REQUIRED` | `OWNER_DECISION_REQUIRED` | `OWNER_DECISION_REQUIRED` | `S1` `required_remaining_shelf_life_on_receipt` blank. Owner commercial threshold must be informed by supported product safety/shelf-life constraints | No |
| Thawing / temperature-transition instructions | `SUPPLIER_EVIDENCE_REQUIRED` — public lead lacks finishing instructions | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `S1` `handling_and_preparation_instructions` blank; `S4` CE-COM-010 expressly identifies missing finishing status/instructions | No; applicability itself unresolved |
| Handling and display limits | `QUALIFIED_PROFESSIONAL_INPUT_REQUIRED` | `QUALIFIED_PROFESSIONAL_INPUT_REQUIRED` | `QUALIFIED_PROFESSIONAL_INPUT_REQUIRED` | `QUALIFIED_PROFESSIONAL_INPUT_REQUIRED` | No accepted values in `S1`; safe internal time/temperature/display rules need product-specific supplier facts and competent food-safety/operations interpretation | No |
| Ready-to-serve versus preparation required | `CONFIRMED_OWNER_FACT` — fully baked finished product, ready to serve | `CONFIRMED_OWNER_FACT` — finished, pre-portioned and ready to serve | `CONFIRMED_OWNER_FACT` — finished, pre-portioned and ready to serve | `OWNER_DECISION_REQUIRED` | `S9`; supplier handling, temperature transition and display instructions remain separate evidence | Yes for commercial service model only |
| Permitted preparation steps | `CONFIRMED_OWNER_FACT` — ready to serve; no additional preparation preference stated | `CONFIRMED_OWNER_FACT` — ready to serve and pre-portioned; no additional preparation preference stated | `CONFIRMED_OWNER_FACT` — ready to serve and pre-portioned; no additional preparation preference stated | `OWNER_DECISION_REQUIRED` | Limited to the explicit ready-to-serve/pre-portioned preference in `S9`; safe storage/handling and any supplier-required transition instructions remain unresolved | Yes for intended service; no technical method inferred |
| Heating / thawing / cutting / plating / portioning instructions | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | Exact candidate/SKU instructions required; generic recipes or category norms are rejected by `S6` | No |
| Required equipment / special handling constraints | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | No accepted fields in `S1`; depends on actual product state and supplier/manufacturer documentation | No |
| Actual received condition, saleable portions and service loss | `OBSERVED_OPERATIONAL_EVIDENCE` | `OBSERVED_OPERATIONAL_EVIDENCE` | `OBSERVED_OPERATIONAL_EVIDENCE` | `OBSERVED_OPERATIONAL_EVIDENCE` | Future real delivery/inspection only under Product-specific `-04`/`-05`; current `S1` receipt/loss fields blank. Template, listing or recollection is not actual evidence | No current evidence |

No field is classified `NOT_APPLICABLE_WITH_JUSTIFICATION` because the accepted product form, supply state and service method are not yet known well enough to justify non-applicability.

## 4. Shared governance versus Product-specific values

### Shared Commercial specification policy

The four Products may share only the structure and controls:

- the mandatory field list in §3;
- stable Product/Variant identity and decision version;
- source/provenance, date, reviewer and limitations;
- unknowns remain blocking rather than defaulting;
- supplier evidence remains distinct from public listings;
- decision, CE-02 acceptance, external activity and canonical recording remain separate;
- receipt mismatch fails closed;
- corrections append/supersede rather than overwrite; and
- each Product has independent stop, rejection and redecision rules.

### Values that must remain Product-specific

Flavor/formulation, form, dimensions/weight, exact portion, supply state, appearance, texture, freshness, receipt condition, packaging/protection, storage, shelf life, remaining shelf life, thawing/heating, handling/display, equipment and rejection criteria must be decided/evidenced independently for CRO, CHE, BRO and MUF. No public candidate or accepted value may be copied between Products.

### Qualified questions; no engagement authorized

Appropriate qualification: a food-safety professional or food-operations specialist competent in bakery/pastry storage, cold chain, thawing/heating, display and receiving controls in the intended operating context. Exact questions:

1. Given an exact supplier/manufacturer specification and proposed supply state, what receipt-condition failures create a food-safety rejection?
2. What storage, thawing/temperature-transition, heating and display limits are necessary for that exact Product?
3. What evidence is required to set a defensible minimum remaining shelf life on receipt?
4. Which Product-specific handling controls must be mandatory, and which are commercial-quality preferences for the Owner?

These questions cannot be commissioned under any `-01` ballot.

## 5. Missing-information resolution plan

| Missing class | Exact missing information | Why it matters | Acceptable source | Owner can supply now? | Governing path | Acceptance / recording |
|---|---|---|---|---|---|---|
| Owner commercial preference | CRO/CHE/BRO type, form, sale unit, finished/ready-to-serve direction and preferred quality profile are approved in `S9`; technical values remain unresolved | Defines the commercial target against which later evidence is assessed | Dated Product-scoped Owner decision in `S9` | Already supplied for the stated preferences; do not reopen or expand them | Input to each future Product-specific `-01`; not itself ballot authorization | No CE-02 acceptance or canonical recording is implied; later `-01R` remains separate |
| Supplier/manufacturer evidence | Exact offered SKU/formulation, dimensions/net weight, pack, storage, shelf life, transition/preparation instructions, traceability and handling constraints | Verifies a real candidate against the Owner specification | Attributable current manufacturer specification and supplier document | No | Only after an accepted specification and separate Product-specific `-02` contact/RFQ authority | CE-02 intake/acceptance; no CSV write without separate recording ballot |
| Qualified input | Safety-related freshness/rejection, receipt, cold-chain/ambient, thawing/heating/display and remaining-shelf-life constraints for an exact product state | Owner must not invent technical safety limits | Dated scoped opinion from a competent bakery/pastry food-safety or food-operations professional, based on exact facts | No, except factual operating context | Requires a separately authorized professional engagement; no existing BUY `-01`/`-02` ballot supplies it | CE-02 acceptance of opinion; later Owner specification decision remains separate |
| Physical/operational evidence | Actual delivered identity/condition, quantity, lot/expiry, saleable portions, preparation/service loss and mismatch | Needed for receiving and eventual costing; cannot be established by listings | Actual authorized purchase/delivery and attributable receiving/observation record | No | `-04` purchase then actual delivery and `-05` receiving, each Product-specific and separately authorized | CE-02 transaction/receiving acceptance; later `-04R`/`-05R` exact-manifest recording |
| Canonical specification write | Accepted exact values and provenance for BUY CSV fields | Canonical row must not precede decision/evidence | Already-decided `-01` record plus CE-02 acceptance and exact before/after manifest | Not through ordinary Owner answer alone | Product-specific `-01R` | Separate Owner authorization; no costing or downstream authority |

## 6. Per-Product readiness

| Product | Status | Basis |
|---|---|---|
| CRO | `EXTERNAL_EVIDENCE_REQUIRED` | Owner preference is approved. Exact attributable formulation/ingredients/allergens, weight/dimensions, packaging, storage/transport, shelf life, handling, traceability and technical acceptance/rejection criteria remain unsupported. |
| CHE | `EXTERNAL_EVIDENCE_REQUIRED` | Owner preference is approved. Exact attributable formulation/ingredients/allergens, slice weight/dimensions, packaging, storage/transport, shelf life, handling, traceability and technical acceptance/rejection criteria remain unsupported. |
| BRO | `EXTERNAL_EVIDENCE_REQUIRED` | Owner preference is approved, including no added nuts. Exact attributable formulation/ingredient and allergen evidence, piece weight/dimensions, packaging, storage/transport, shelf life, handling, traceability and technical acceptance/rejection criteria remain unsupported. |
| MUF | `DEFER` | `S8` records the Owner's 2026-11-28 decision: complete specification unavailable and applicable qualified constraints not established. |

No Product is `READY_FOR_OWNER_SPECIFICATION_DECISION`. CRO/CHE/BRO no longer need the earlier commercial-direction answers; they require attributable supplier evidence and applicable qualified input under separately authorized paths. Public research does not change readiness.

## 7. Approved preference reconciliation and residual request

The earlier CRO/CHE/BRO Owner-direction questions are resolved by `S9`. They are not repeated. MUF remains excluded because its `DEFER` outcome is controlling.

| Product | Settled commercial preference | Residual evidence request |
|---|---|---|
| CRO | Traditional plain butter, no filling; one whole item; fully baked and ready to serve; flaky, crisp exterior and soft airy interior preferred | Exact supplier/manufacturer identity and SKU; formulation, ingredients/allergens; weight/dimensions; packaging; storage/transport; shelf life; handling; labeling/traceability; technical acceptance/rejection criteria |
| CHE | Traditional New York style; one pre-portioned slice; ready to serve; smooth, moderately firm, clear cheese flavor and not excessively sweet preferred | Same evidence classes, specific to the exact cheesecake slice/SKU, including temperature-chain and display constraints where applicable |
| BRO | Traditional chocolate, without added nuts; one pre-portioned piece; ready to serve; moist, moderately dense and clear chocolate flavor preferred | Same evidence classes, specific to the exact brownie piece/SKU; ingredient/allergen evidence must support, not be inferred from, the no-added-nuts preference |

See the [BUY Specification Evidence Request Matrix](AFTER_FOUR_COMMERCIAL_BUY_SPECIFICATION_EVIDENCE_REQUEST_MATRIX.md) for the complete field classifications, supplier-document questions, qualified-input questions and the unsent future request template.

## 8. Optimized decision sequence

1. Preserve the approved CRO/CHE/BRO preference baseline and prepare Product-specific supplier and qualified-input questions in parallel.
2. Before any external activity, obtain an explicit Owner-authorized path that resolves the current sequencing constraint: `-02` requires an accepted `-01`, while exact technical `-01` fields still require attributable supplier or qualified evidence. Do not bypass this constraint.
3. Route any subsequently authorized evidence through separate CE-02 acceptance; preparation of a request is not collection or acceptance.
4. Reassess CRO, CHE and BRO independently. Present a Product's `-01` only after all applicable technical fields and qualified constraints are supported.
5. After a positive `-01` and separate acceptance, consider Product-scoped `-01R` recording and `-02` contact independently. Neither depends on the other or authorizes downstream stages.
6. Keep quotation, purchase, receiving, recording and costing sequential and separately authorized for each Product.

Parallelizable now: internal documentation preparation for CRO/CHE/BRO. Sequential after future authorization: complete specification support → `-01` decision → CE-02 decision/provenance acceptance → independently authorized `-01R` and/or `-02` → contact evidence acceptance → `-03` → quotation/decision acceptance → independent `-03R` and/or `-04` → transaction acceptance/`-04R` and delivery/`-05` → receiving acceptance/`-05R` → separately authorized costing work.

## 9. Downstream BUY dependency map

For each Product `P ∈ {CRO,CHE,BRO,MUF}` independently:

| Stage | Exact prerequisite | Authority boundary |
|---|---|---|
| `CE03-BUY-P-01` specification decision | Complete exact Product requirements; applicable qualified constraints | Business decision only; no contact or write |
| CE-02 specification acceptance | Completed `-01` decision/provenance | Evidence acceptance only; no recording/contact |
| `CE03-BUY-P-01R` specification recording | Accepted `-01` decision/provenance; exact file/row/field manifest; before/after and validation plan | Separate recording authorization; not prerequisite for `-02` |
| `CE03-BUY-P-02` contact/RFQ | Accepted specification decision/provenance; named contacts/questions/disclosure/contact limit | External contact only; no supplier/quote acceptance or write |
| CE-02 contact/quotation intake | Attributable `-02` outputs | Evidence acceptance only |
| `CE03-BUY-P-03` quotation decision | Exact valid attributable quotation matching specification | Commercial decision only; no purchase/write |
| CE-02 quotation/decision acceptance | Exact quote plus `-03` decision/provenance | Required before reliance for purchase or recording |
| `CE03-BUY-P-03R` quotation recording | Accepted quote/decision; exact manifest | Separate and never a prerequisite for `-04` |
| `CE03-BUY-P-04` purchase/acquisition | Accepted exact quotation evidence and applicable `-03` decision; quantity/budget/payer/location/window | One bounded purchase only; no receiving/write |
| CE-02 transaction acceptance | Completed `-04` source transaction evidence | Does not imply receiving |
| `CE03-BUY-P-04R` transaction recording | Accepted transaction evidence; exact manifest | Separate and never a prerequisite for `-05` |
| `CE03-BUY-P-05` physical receiving | Completed `-04` plus actual delivery and criteria | Physical decision only; no cost/Product approval/write |
| CE-02 receiving acceptance | Completed `-05` evidence/provenance | Evidence acceptance only |
| `CE03-BUY-P-05R` receiving recording | Accepted receiving evidence; exact manifest | Separate recording only |
| Downstream costing | Complete accepted and separately recorded specification, actual transaction/landed cost, receiving/saleable portion/loss and channel packaging evidence; separate costing authority | No automatic calculation, margin approval or publication |

## 10. Conclusion

The Owner commercial directions for CRO, CHE and BRO are settled, but their technical specifications are not complete. None is ready for a positive `-01` decision because attributable supplier facts, applicable qualified constraints and technical acceptance criteria remain missing. MUF remains deferred. The evidence request package may be reviewed internally, but no supplier contact, professional engagement, physical activity, evidence acceptance or canonical recording is authorized by this matrix.
