# AFTER FOUR — Full packaging specification foundation

**Document status:** ACTIVE

**Specification state:** `CURRENT_INTERNAL_SPECIFICATION_AUTHORITY`

**Decision:** `AF-COM-DEC-PKG-01`

**Classification:** `OWNER_DELEGATED_DECISION`

**Decision date:** 2026-12-03

**Exact scope:** 52 Product/Variant combinations × `DINE_IN` and `TAKEAWAY` = 104 packaging requirement rows.

**Current result:** 104/104 rows have an internal functional profile; 0/104 physically validated; 0/104 cost-verified.

**Hard boundary:** `NO_ACQUISITION_AUTHORITY` — `NO_PURCHASING_AUTHORITY` — `NO_PHYSICAL_TEST_AUTHORITY` — `NO_SUPPLIER_CONTACT_AUTHORITY`.

## 1. Decision and relationship to the historical two-row slice

The 2026-12-02 Owner record authorized internal preparation only for `PKG-004-TAKEAWAY` and then `PKG-004-DINE_IN`. That historical record remains unchanged in the five-decision register and its supporting dossier.

The later delegated commercial mandate authorizes internal specification work across the full 104-row scope. Decision `AF-COM-DEC-PKG-01` therefore supersedes the earlier 102-row internal deferral for current specification work without rewriting its history and without granting external execution authority.

The canonical current artifacts are:

- [Packaging component register](AFTER_FOUR_COMMERCIAL_PACKAGING_COMPONENT_REGISTER.csv): 16 functional component profiles.
- [Packaging specification register](AFTER_FOUR_COMMERCIAL_PACKAGING_SPECIFICATION_REGISTER.csv): the exact 104-row Product/Variant/channel mapping.
- [Packaging specification and evidence package](AFTER_FOUR_COMMERCIAL_PACKAGING_SPECIFICATION_AND_EVIDENCE_PACKAGE.md): acquisition, fit, commercial-evidence, test and evidence-disposition procedures.
- [Delegated decision register](AFTER_FOUR_COMMERCIAL_DELEGATED_DECISION_REGISTER.csv): rationale, evidence, alternatives, limitations and reversibility.
- [Primary research](AFTER_FOUR_COMMERCIAL_DELEGATED_SPECIFICATION_PRIMARY_RESEARCH_2026_12_03.md): source-linked category and evidence basis.

The earlier [minimal specification](AFTER_FOUR_COMMERCIAL_MINIMAL_FUNCTIONAL_PACKAGING_SPECIFICATION.md) is historical evidence of the first two-row authorization, not the current scope statement.

## 2. Functional profile model

The 104 exact mappings use 16 profiles: eight service formats, each split by channel.

| Service format | Dine-in profile | Takeaway profile | Exact mapped rows |
| --- | --- | --- | ---: |
| Standard beverage | `PKG-PROFILE-BEV-STANDARD-DINE-IN` | `PKG-PROFILE-BEV-STANDARD-TAKEAWAY` | 62 |
| Carbonated beverage | `PKG-PROFILE-CARBONATED-DINE-IN` | `PKG-PROFILE-CARBONATED-TAKEAWAY` | 6 |
| Thick or blended beverage | `PKG-PROFILE-THICK-BEVERAGE-DINE-IN` | `PKG-PROFILE-THICK-BEVERAGE-TAKEAWAY` | 22 |
| Spoonable product | `PKG-PROFILE-SPOONABLE-DINE-IN` | `PKG-PROFILE-SPOONABLE-TAKEAWAY` | 2 |
| Dry bakery portion | `PKG-PROFILE-BAKERY-DINE-IN` | `PKG-PROFILE-BAKERY-TAKEAWAY` | 6 |
| Chilled cake slice | `PKG-PROFILE-CHILLED-SLICE-DINE-IN` | `PKG-PROFILE-CHILLED-SLICE-TAKEAWAY` | 2 |
| Savoury sandwich | `PKG-PROFILE-SANDWICH-DINE-IN` | `PKG-PROFILE-SANDWICH-TAKEAWAY` | 2 |
| Fried portion | `PKG-PROFILE-FRIES-DINE-IN` | `PKG-PROFILE-FRIES-TAKEAWAY` | 2 |
| **Total** |  |  | **104** |

Profile reuse is an internal requirements-design decision only. It does not prove that one exact SKU is suitable across the mapped Products or Variants. Every Product/Variant/channel row retains its own identity, serving dependency, costing dependency, evidence status and physical-validation requirement.

## 3. Required component and unit rules

Every profile defines a `ONE_COMPLETE_SERVICE_SET`. This is a specification and future costing unit, not an assertion that a complete set has been selected or priced.

- Dine-in beverages require a reusable service vessel and only the utensils actually supported by the approved Recipe and service test.
- Takeaway beverages require an exact cup-and-closure set; straw, sip interface, dome, spoon or secondary component is included only when justified by the approved Recipe and exact-item validation.
- Thick/blended Products require a wide-mouth and flow-compatible system; a generic beverage lid or straw is not presumed compatible.
- Carbonated Product closure/venting and pressure behavior must be validated independently.
- Sữa chua trái cây requires a spoonable container system unless a later versioned Recipe decision changes its presentation.
- Bakery, cheesecake, sandwich and fries profiles remain distinct because fragility, chilled handling, grease, moisture, structural support and ventilation differ.

Procurement pack size, component count per case, MOQ, breakage/wastage and conversion remain `MISSING_INPUT`. They may not be inferred from the complete-service-set unit.

## 4. Capacity and dimension method

No numeric cup, vessel, plate or container dimension is asserted by this foundation.

For beverages and spoonable Products:

1. Obtain the approved finished serving output for the exact Variant.
2. Measure Product, ice, foam, garnish, fruit/solid and topping displacement separately where relevant.
3. Define the safe usable-fill line and headspace for normal preparation and bounded handling.
4. Select an exact candidate only after its declared usable capacity, rim/closure interface and dimensions can be compared.
5. Physically validate fill, headspace, service interface, closure, carry, leak, temperature and customer-use behavior.

For solid foods:

1. Obtain the accepted item or approved Recipe portion dimensions, state and service temperature.
2. Record internal usable dimensions, structural support, closure, ventilation, grease/moisture and utensil clearances for the exact candidate.
3. Test fit without crushing, unsafe overhang, excess movement, leakage, unacceptable condensation or other profile-specific failure.

Nominal catalogue capacity is not AFTER FOUR usable fill. A family mapping is not dimensional compatibility. All exact numeric capacity and dimension conclusions remain `REQUIRES_PHYSICAL_VALIDATION`.

## 5. Material and food-contact evidence

The exact item evidence pack must identify, as applicable:

- manufacturer and SKU;
- every direct-contact component;
- material, grade, coating, ink and adhesive boundaries;
- declared intended food type, temperature and contact duration;
- exact cup/lid or container/closure compatibility;
- issuing party, document date/version and exact covered item;
- storage, traceability and rejection instructions; and
- current qualified review of applicable Vietnamese classification where required.

Public manufacturer catalogues show why cup, lid and container categories and interfaces must be explicit, but they do not establish availability, Vietnamese applicability or AFTER FOUR fit. The source and limitation record is in the primary research, including Huhtamaki, Graphic Packaging and the cited official Vietnamese instruments.

No row is labelled food-contact compliant. Every row retains `food_contact_declaration_evidence=MISSING_INPUT` and `supplier_technical_evidence=MISSING_INPUT`.

## 6. Functional performance and physical acceptance

The exact test plan is profile-specific and must use an attributable candidate and approved Product/Variant output. Applicable observations include:

- fill level and headspace;
- closure engagement and component compatibility;
- upright carry, tilt and leak behavior;
- temperature, condensation, distortion and safe handling;
- carbonation/venting;
- thick-product flow, spoon or wide-straw access;
- topping/garnish clearance;
- structural support, crushing and movement;
- grease, moisture, crumb and filling containment;
- ventilation and texture retention;
- cleaning/reuse suitability for dine-in components; and
- visible defects, odor, residue, chips, cracks or sharp edges.

The [evidence package](AFTER_FOUR_COMMERCIAL_PACKAGING_SPECIFICATION_AND_EVIDENCE_PACKAGE.md) remains the controlling future acquisition/fit/commercial procedure. This foundation does not perform or authorize any step. All 104 rows record `sample_inspection_acceptance=NOT_PERFORMED_NOT_AUTHORIZED`.

## 7. Supplier qualification and commercial evidence

A future candidate cannot enter comparison unless the evidence can bind:

- identifiable supplier and manufacturer;
- exact SKU and matched component set;
- attributable technical declarations and drawings;
- case/inner pack and traceability;
- quotation quantity, purchase UOM, price, currency, tax, freight, discount, MOQ, delivery location, issue date and validity;
- received quantity and condition;
- component conversion per complete service set; and
- observed breakage, damage or wastage.

A public listing or foreign catalogue is not a supplier quotation, Hoi An delivery evidence, actual purchase price or landed cost. All 104 rows retain `cost_moq_wastage_conversion_evidence=MISSING_INPUT` and 0/104 are cost-verified.

## 8. Acceptance and rejection

An exact Product/Variant/channel mapping is eligible for later acceptance only when:

1. approved serving or portion evidence exists;
2. candidate identity and complete technical/declaration evidence are attributable and internally consistent;
3. a separately authorized physical test passes every applicable profile criterion;
4. defects and deviations are recorded without suppression;
5. exact pack conversion and commercial evidence are accepted separately; and
6. the decision and any canonical recording use the then-authorized evidence and change-control path.

Reject or quarantine the candidate when identity, evidence, material, dimensions, fit, closure, leakage, temperature, pressure, structure, grease/moisture, traceability or commercial conversion is missing, conflicting or outside the accepted limit. A failed or inconclusive test is not permission to substitute another unrecorded item.

## 9. Change control

The decision, component profile and exact mapping are versioned separately.

- Changing a Product's profile, required component roles or functional envelope requires a new delegated/human decision record with rationale and affected-row inventory.
- Changing an exact candidate SKU or any matched component requires evidence review and revalidation for every affected row.
- One passing row cannot silently validate another Product, Variant or channel.
- Dine-in and Takeaway remain distinct even when they share a Product and Variant.
- Historical evidence and rejected candidates remain attributable; they are not overwritten.
- No register status may advance because a document or public listing exists alone.

Every external acquisition, supplier interaction, spend, trial or canonical evidence acceptance remains `REQUIRES_EXTERNAL_AUTHORIZATION`.

## 10. Commercial status and non-guarantees

This foundation closes the avoidable internal classification/specification gap only.

- Packaging internally specified: 104/104.
- Packaging physically validated: 0/104.
- Packaging cost-verified: 0/104.
- Costing: 0/52 verified and 0/52 calculable.
- Supplier quotation, purchase and receipt evidence: none accepted.
- Commercial Milestone A remains `NOT_COMPLETE`.

It makes no assurance of food-contact compliance, legal or regulatory compliance, supplier availability, fit, leak resistance, thermal performance, reusability, landed cost, procurement readiness or operational readiness.
