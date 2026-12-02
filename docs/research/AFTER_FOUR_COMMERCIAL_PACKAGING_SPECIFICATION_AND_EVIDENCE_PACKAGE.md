# AFTER FOUR — Commercial packaging specification and evidence package

**Document status:** ACTIVE

**Campaign state:** `COMPLETED_DOCUMENTATION_ONLY`

**Prepared:** 2026-12-01; primary-source evidence controls revalidated 2026-12-02

**Authority:** Internal evidence preparation only; no acquisition, supplier contact, physical test, compliance conclusion, commercial acceptance, canonical recording, cost calculation or publication authority

## 1. Purpose and source of truth

This package closes the internally achievable packaging design work for the three existing stages: acquisition, physical fit, and commercial evidence. The machine-readable [Packaging Specification Register](AFTER_FOUR_COMMERCIAL_PACKAGING_SPECIFICATION_REGISTER.csv) is the exact scope inventory: 52 Product/Variant combinations × two channels = 104 unique requirements.

The register is a derived readiness view, not a second commercial baseline. Product, Variant, MAKE/BUY and costing-row identities remain authoritative in the [52-combination readiness matrix](AFTER_FOUR_COMMERCIAL_52_COMBINATION_COSTING_READINESS_MATRIX.csv) and canonical Commercial CSVs. Every specification remains `UNASSESSED_REQUIRES_OWNER_CHANNEL_SPECIFICATION`; every evidence field remains `MISSING_INPUT`.

## 2. Exact specification envelope

Before acquisition can be proposed, each exact Product/Variant/channel row must define or explicitly mark not applicable:

- packaging role and component count, including primary vessel, lid/closure, sleeve, carrier, utensil, liner or label;
- material identity, grade/coating and intended single-use/reuse boundary;
- nominal capacity, usable fill, dimensions, tolerances and required headspace;
- Product compatibility, temperature range, sealing/closure, leakage, deformation, migration/taint and handling risks;
- storage conditions, cleanliness, lot/batch traceability, shelf-life where applicable and damage/rejection criteria;
- food-contact declaration, technical specification and test/certificate evidence required for the exact material and intended conditions of use;
- supplier/manufacturer identity, exact SKU, pack quantity, unit conversion, MOQ, quote validity, tax/freight, receiving and loss evidence; and
- Recipe/BOM or accepted BUY specification linkage, quantity per sale, channel applicability and exact costing destination.

Blank, generic, visually similar or catalogue-only material information is insufficient. A supplier statement, test report or certificate must identify the issuing party, exact Product/material/SKU, test or declaration scope, applicable conditions, date/version and limitations. Public material descriptions are candidates only.

The [official-source research note](AFTER_FOUR_COMMERCIAL_OFFICIAL_TAX_PACKAGING_AND_PROFESSIONAL_QUALIFICATION_RESEARCH.md) identifies the current evidence questions arising from Vietnam's Food Safety Law, declaration framework, material-specific QCVN families, labeling rules and 2026 transition. It does not classify any AFTER FOUR candidate. Exact material/layer, intended food, temperature, duration and use pattern remain prerequisites to selecting the applicable rule and evidence route.

### 2.1 Laboratory and declaration evidence binding

The [2026-12-02 primary technical research](AFTER_FOUR_FULL_GAP_CLOSURE_PRIMARY_TECHNICAL_RESEARCH_2026_12_02.md#5-food-contact-packaging-evidence-traceability-and-laboratory-competence) adds a fail-closed evidence rule without classifying any package. A laboratory report must bind the exact sample/SKU, manufacturer and component or layer to the sampling chain, method/version, analyte, simulant or extraction medium, temperature, duration, result, limit, uncertainty and conformity decision rule. It must also identify the report-issuing site and the current accredited scope covering that exact method/material/analyte on the test date. A generic accreditation logo, laboratory name, supplier declaration or directory listing is insufficient by itself. Declaration evidence, laboratory evidence, physical-fit evidence and commercial evidence remain distinct and non-substitutable.

## 3. Stage 1 — acquisition evidence

### 3.1 Entry criteria

The applicable register row has an exact Owner-defined specification; the candidate SKU, quantity, budget, supplier/location boundary and receiving role are named; `CE03-PKG-01` is separately approved for that exact scope; and acquisition is lawful and funded. `CE03-PKG-01R` is not an acquisition authority and never gates physical fit testing.

### 3.2 Required source evidence

- exact supplier/manufacturer and Product/SKU identity;
- original quotation/order/transaction/receipt and delivery/receiving evidence;
- exact material and pack configuration, quantity, lot/batch where present and variance/damage record;
- available declaration, technical data, food-contact evidence, instructions and storage statements; and
- CE-02 provenance envelope, including immutable original, digest, provider/authority, dates, limitations and confidentiality.

### 3.3 Acceptance boundary

The received object must match the exact authorized item and limits. Acquisition proves only lawful custody and item identity. It does not prove physical fit, food-contact compliance, Product suitability, cost allocation, production approval or a unit cost.

## 4. Stage 2 — physical inspection and fit

### 4.1 Internal screening design

For each exact Product/Variant/channel/SKU mapping, prepare at least three separately identified packaging units from the same received lot for a repeat screening. This three-unit design is a documentation default for detecting obvious inconsistency; it is not a statistical assurance, laboratory sampling rule, legal compliance conclusion or substitute for a larger requirement stated by an applicable standard or qualified reviewer.

Record the Product or validated simulant, actual serving quantity/temperature, package unit/lot, tester, location, date/time, tools and measurement checks. If a simulant is used, its limitations remain explicit and the result cannot be promoted beyond the tested property.

### 4.2 Inspection procedure and acceptance fields

1. Verify exact package identity, cleanliness, condition, dimensions and closure components against the accepted specification.
2. Measure relevant dimensions, actual usable fill and Product quantity with attributable tools; retain every reading.
3. Apply the exact intended assembly, closure, hold, handling and transport orientation for the stated channel.
4. Observe fit, headspace, closure engagement, deformation, external wetness/leakage, handling safety and Product/material interaction relevant to the bounded test.
5. Record dwell time, temperature range and every deviation. Do not invent a tolerance where none was approved.
6. Retain failures, damaged samples and invalid tests with reasons; never relabel a failed unit as untested.
7. Produce a row-specific disposition: `INCOMPLETE`, `FAIL`, `REPEAT_REQUIRED`, or `READY_FOR_OWNER_COMMERCIAL_REVIEW`. The last state is not commercial acceptance.

All three units must have complete evidence and no unexplained mismatch before a bounded fit result may advance. Any safety concern, leakage, incompatibility, specification mismatch, missing identity, missing tool evidence or out-of-scope condition fails closed.

## 5. Stage 3 — commercial evidence

Commercial review starts only after accepted fit evidence exists. The evidence pack must contain exact quotation or actual transaction, pack conversion, received quantity, loss/rejection, tax/freight statements, effective/validity dates and the exact Product/Variant/channel mapping.

Validation must reconcile:

```text
usable units received = package units received - damaged/rejected/unsaleable units
evidenced cost per usable packaging unit = accepted landed package cost / usable units received
packaging quantity per sale = directly evidenced exact mapping quantity
packaging cost per sale = cost per usable packaging unit × quantity per sale
```

No term is zero by omission. Discounts, freight, tax, loss, shared components and multi-unit packs require one attributable basis and must not be double counted. Stage 3 disposition is separate from canonical recording (`CE03-PKG-03R`) and from the later unit-cost calculation.

## 6. Evidence record and rejection controls

Every acquisition, inspection and commercial record must retain exact Product, Variant, channel, Branch/location, transaction or test reference, provider/attester, authority basis, event/receipt dates and timezone, immutable original/digest, version/supersession, limitations/conflicts, reviewer/date, disposition and recording state.

Reject or quarantine evidence on scope mismatch, missing original, unverifiable issuer, unclear material/SKU, expired or inapplicable declaration, contradictory test conditions, missing lot or transaction lineage where required, unsupported equivalence, incomplete fit record, nonreciprocal supersession, or any attempt to infer another Product/Variant/channel.

## 7. Current result and next action

- 104/104 exact mappings are present.
- 104/104 remain `BLOCKED_OWNER_DECISION` for exact channel specification.
- 0 acquisitions, inspections, fit results, supplier declarations, certificates, laboratory results or commercial acceptances are claimed.
- 0 packaging costs are accepted.

The earliest safe next action is an Owner definition of one exact Product/Variant/channel specification. Only then may a bounded `CE03-PKG-01` proposal be prepared. No supplier contact, acquisition or test occurs under this package.
