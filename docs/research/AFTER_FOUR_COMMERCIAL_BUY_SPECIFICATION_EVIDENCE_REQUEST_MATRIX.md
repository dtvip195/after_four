# AFTER FOUR — BUY Specification Evidence Request Matrix

**Prepared:** 2026-11-28
**Products:** Bánh croissant (`CRO`), Cheesecake (`CHE`), Brownie chocolate (`BRO`)
**Authority:** Documentation and evidence-readiness preparation only
**Owner-decision provenance:** Explicit Owner approval of BUY Owner Decision Package 01 in the conversation dated 2026-11-28
**Current CE-03 SHA-256 reviewed:** `f2c50c967d6c923c1a089a3a2314cfc60516c24c9e5fe2e3068708fafe39cdc6`

## 1. Scope and governing sources

This matrix records three approved Commercial preference directions and identifies the evidence still required before any complete technical specification can be considered. The Owner approval is not `CE03-BUY-*-01` authorization or completion. It does not accept supplier claims, technical constraints, evidence, canonical values, procurement, receiving, costing or margin.

| Source | Exact use and boundary |
|---|---|
| [Commercial Owner decision record](AFTER_FOUR_COMMERCIAL_PHASE_1_OWNER_ACCEPTANCE_DECISION.md#7-buy-owner-decision-package-01--commercial-preferences), §7 | Primary recorded provenance for the explicit 2026-11-28 CRO, CHE and BRO Commercial preference decision. The Owner approved all three directions without amendments. |
| [BUY Specification Readiness Matrix](AFTER_FOUR_COMMERCIAL_BUY_SPECIFICATION_READINESS_MATRIX.md), §§3–9 | Prior field inventory, public-listing limitations, missing-information paths and BUY authority chain. Its earlier `OWNER_INPUT_REQUIRED` findings are superseded only for the exact preference fields decided in §2 below. |
| [CE-03 Owner Authorization Ballot Register](AFTER_FOUR_COMMERCIAL_CE03_OWNER_AUTHORIZATION_BALLOT_REGISTER.md), §§3.2, 4.2, 4.5 and 5 | Stable ballot scope, acceptance controls, verified destinations and dependency graph. All relevant ballots remain `NOT_AUTHORIZED` / `PENDING_OWNER_DECISION`. |
| [CE-02 Evidence Intake Integrity and Authorization Package](AFTER_FOUR_COMMERCIAL_CE02_EVIDENCE_INTAKE_INTEGRITY_AUTHORIZATION_PACKAGE.md), Lane 6 and §§6–8 | Evidence provenance, admission and rejection rules. Documentation acceptance does not activate Lane 6. |
| [Canonical BUY procurement input](../architecture/after_four_commercial_v1_buy_finished_procurement_input.csv), CRO/CHE/BRO rows | Current canonical schema and blank accepted-specification state. Each row remains `MISSING_INPUT`; this document does not change it. |
| [Cost Evidence Collection Gaps](after_four_commercial_v1_cost_evidence_collection_gaps.md), §§3–5 | Separates Owner requirements, supplier evidence, qualified input, physical results and actual cost. |
| [Commercial Owner decision record](AFTER_FOUR_COMMERCIAL_PHASE_1_OWNER_ACCEPTANCE_DECISION.md#6-subsequent-ce-03-owner-decision-record), §6 | Controlling MUF `DEFER` outcome. MUF is outside this matrix and is not reopened. |

Public listings and candidate products remain discovery references only. They are not accepted specifications, verified suppliers, attributable technical sheets, quotations, transactions, received products or actual cost.

## 2. Owner Commercial preferences recorded

Decision date for each preference: **2026-11-28**. Provenance for each: explicit Owner approval in the conversation, approving BUY Owner Decision Package 01 without amendments.

| Product / ballot | Approved Commercial preference | Exact limitation |
|---|---|---|
| Bánh croissant (`CRO`) / `CE03-BUY-CRO-01` | Traditional plain butter croissant; no filling; one whole item per sale; fully baked finished product; ready to serve; preferred qualities are flaky layers, crisp exterior and soft airy interior. | Preference direction only. It does not establish exact ingredients/allergens, dimensions, weight, supply temperature state, storage/transport controls, shelf life, remaining shelf life, packaging, technical handling, receipt limits or safety rejection criteria. The ballot remains unauthorized. |
| Cheesecake (`CHE`) / `CE03-BUY-CHE-01` | Traditional New York-style cheesecake; one slice per sale; supplied pre-portioned as a finished product; ready to serve; preferred qualities are smooth texture, moderately firm structure, clear cheese flavor and not excessively sweet. | Preference direction only. It does not establish exact formulation, crust/topping, ingredients/allergens, slice dimensions/weight, supply temperature state, cold-chain controls, shelf life, packaging, technical handling, receipt limits or safety rejection criteria. The ballot remains unauthorized. |
| Brownie chocolate (`BRO`) / `CE03-BUY-BRO-01` | Traditional chocolate brownie without added nuts; one piece per sale; supplied pre-portioned as a finished product; ready to serve; preferred qualities are moist, moderately dense texture and clear chocolate flavor. | “Without added nuts” is a formulation preference, not a nut-free, allergen-free or cross-contact claim. Exact ingredients/allergens, dimensions, weight, storage/transport, shelf life, packaging, technical handling, receipt limits and safety rejection criteria remain unresolved. The ballot remains unauthorized. |

Muffin (`MUF`) remains `DEFER`. No MUF fact, preference, ballot, dependency or decision record is changed by this matrix.

## 3. Classification rules

Every Product-field cell in §4 uses exactly one classification:

- `OWNER_PREFERENCE_APPROVED`: the exact Commercial direction in §2, not technical proof;
- `SUPPLIER_EVIDENCE_REQUIRED`: attributable evidence for the exact offered Product/SKU from the manufacturer or authorized supplier;
- `QUALIFIED_INPUT_REQUIRED`: scoped food-safety, food-technology or food-operations input based on exact Product facts;
- `PHYSICAL_EVIDENCE_REQUIRED`: evidence that can exist only from a separately authorized actual delivery, inspection or fit/use observation;
- `UNKNOWN_NOT_DECIDED`: a requirement or preference the Owner has not decided and no accepted evidence establishes; or
- `NOT_APPLICABLE_WITH_JUSTIFICATION`: a field demonstrated irrelevant to the exact Product and supply state.

No field is currently `NOT_APPLICABLE_WITH_JUSTIFICATION`. Ready-to-serve status does not prove that storage, temperature transition, display or handling controls are irrelevant.

## 4. Consolidated Product evidence request matrix

The classification applies independently in each Product cell even where the same label appears three times. Supplier evidence must identify the exact Product/SKU, issuer, document date/version and scope. A public listing is insufficient.

| Evidence or decision field | CRO | CHE | BRO | Required evidence / acceptance question |
|---|---|---|---|---|
| Intended Product type and flavor direction | `OWNER_PREFERENCE_APPROVED` — traditional plain butter croissant, no filling | `OWNER_PREFERENCE_APPROVED` — traditional New York-style cheesecake | `OWNER_PREFERENCE_APPROVED` — traditional chocolate brownie without added nuts | Retain the dated Owner decision and Product scope. Do not convert it into a technical ingredient or allergen claim. |
| Intended finished supply format | `OWNER_PREFERENCE_APPROVED` — fully baked finished Product, ready to serve | `OWNER_PREFERENCE_APPROVED` — finished, pre-portioned slice, ready to serve | `OWNER_PREFERENCE_APPROVED` — finished, pre-portioned piece, ready to serve | Supplier candidate must later demonstrate conformance; “ready to serve” does not waive safe handling evidence. |
| Saleable-unit basis | `OWNER_PREFERENCE_APPROVED` — one whole item per sale | `OWNER_PREFERENCE_APPROVED` — one slice per sale | `OWNER_PREFERENCE_APPROVED` — one piece per sale | Exact measured size/weight and purchase-to-sale-unit mapping remain separate evidence. |
| Preferred sensory and quality direction | `OWNER_PREFERENCE_APPROVED` — flaky layers, crisp exterior, soft airy interior | `OWNER_PREFERENCE_APPROVED` — smooth, moderately firm, clear cheese flavor, not excessively sweet | `OWNER_PREFERENCE_APPROVED` — moist, moderately dense, clear chocolate flavor | Preference language requires later candidate conformance and objective receipt criteria; it is not a measured result. |
| Exact offered Product/SKU identity and formulation | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | Current manufacturer specification or technical sheet naming the exact Product/SKU, formulation and revision/date. |
| Ingredient statement | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | Complete current ingredient declaration attributable to the exact Product/SKU. BRO evidence must establish whether any nut ingredient is added; Owner wording alone cannot do so. |
| Allergen and cross-contact declaration | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | Manufacturer/supplier allergen statement, including applicable may-contain or shared-facility disclosures. BRO “without added nuts” must never be represented as an allergen-free claim. |
| Exact physical dimensions and net weight | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | Nominal and, if supplied, tolerance values for one offered item/slice/piece; identify whether weight is net, average or minimum. |
| Purchase unit, pack configuration and saleable-unit mapping | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | Items per pack, pack net quantity and mapping from one purchase unit to the Owner-approved saleable unit. |
| Supplier packaging and transport protection | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | Primary/secondary packaging, tamper protection where applicable, transit protection and delivery-condition requirements. |
| AFTER FOUR dine-in/takeaway packaging requirement | `UNKNOWN_NOT_DECIDED` | `UNKNOWN_NOT_DECIDED` | `UNKNOWN_NOT_DECIDED` | A separate channel packaging outcome and fit path is required. Supplier supply packaging does not decide service packaging. |
| Supplier-defined storage and transport conditions | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | Exact stated ambient/chilled/frozen condition, transport controls and permitted transitions for the offered Product/SKU. No temperature is inferred. |
| Internal safe storage, transition, display and service controls | `QUALIFIED_INPUT_REQUIRED` | `QUALIFIED_INPUT_REQUIRED` | `QUALIFIED_INPUT_REQUIRED` | A qualified food-safety/food-technology/food-operations reviewer must interpret the exact supplier facts for the intended operating context. |
| Supplier-stated shelf life | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | Shelf life, starting event, unopened/opened distinction and required conditions, all attributable to the exact Product/SKU. |
| Minimum remaining shelf life required at receipt | `QUALIFIED_INPUT_REQUIRED` | `QUALIFIED_INPUT_REQUIRED` | `QUALIFIED_INPUT_REQUIRED` | Establish a defensible receipt threshold from the exact supplier shelf-life evidence, safe-use constraints and intended operating cycle; no duration is invented here. |
| Supplier handling and ready-to-serve instructions | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | Instructions for storage transition, opening, holding, cutting/plating if applicable and service. Confirm whether any step is required despite the preferred ready-to-serve state. |
| Supplier-defined acceptance/rejection indicators | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | Manufacturer/supplier limits for package integrity, temperature/condition where applicable, expiry, visible defects and other nonconformance. |
| AFTER FOUR safety-related receipt/rejection criteria | `QUALIFIED_INPUT_REQUIRED` | `QUALIFIED_INPUT_REQUIRED` | `QUALIFIED_INPUT_REQUIRED` | Qualified reviewer distinguishes mandatory safety rejection conditions from the Owner's Commercial quality preferences. |
| Label, lot/batch, manufacture/expiry and traceability evidence | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | Label specimen and documented traceability fields/process for the exact Product/SKU, including applicable origin/manufacturer and date coding. |
| Applicable food-safety documentation | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | `SUPPLIER_EVIDENCE_REQUIRED` | Identify and provide the exact Product/facility documentation the supplier represents as applicable; qualified review determines adequacy and applicability. |
| Actual delivered identity, quantity, packaging and condition | `PHYSICAL_EVIDENCE_REQUIRED` | `PHYSICAL_EVIDENCE_REQUIRED` | `PHYSICAL_EVIDENCE_REQUIRED` | Can arise only from an authorized `-04` purchase, actual delivery and separately authorized `-05` receiving activity. |
| Actual saleable-unit conformance, damage/loss and service-packaging fit | `PHYSICAL_EVIDENCE_REQUIRED` | `PHYSICAL_EVIDENCE_REQUIRED` | `PHYSICAL_EVIDENCE_REQUIRED` | Product-scoped inspection/observation and separate packaging-fit evidence; supplier assertions do not prove actual receipt or fit. |

## 5. Product-specific evidence focus

| Product | Supplier-document questions | Qualified-input questions | Later physical questions |
|---|---|---|---|
| CRO | Does the exact SKU conform to plain butter/no filling, fully baked and ready-to-serve? What are its ingredients/allergens, item weight/dimensions, pack mapping, supply state, storage/transport, shelf life, handling, packaging and traceability? | Given the exact supply state and manufacturer instructions, what storage, transition, display and receipt-rejection controls are necessary? What evidence supports any minimum remaining shelf-life threshold? | Does the delivered item match identity, whole-item sale unit, package/label, expected condition and the preferred layered/crisp/airy quality without prohibited filling? |
| CHE | Does the exact SKU conform to traditional New York style, pre-portioned slice and ready-to-serve? What are its formulation, crust/topping, ingredients/allergens, slice weight/dimensions, pack mapping, cold/other supply state, shelf life, handling, packaging and traceability? | What exact cold-chain or other controls, transition/display limits and receipt-rejection rules follow from the manufacturer facts? What remaining shelf life is defensible for the operating cycle? | Does the delivery match the exact slice/SKU, package/label, condition and preferred smooth/moderately firm/clear-cheese/not-excessively-sweet direction? |
| BRO | Does the exact SKU conform to traditional chocolate brownie, no added nuts, pre-portioned piece and ready-to-serve? What are its ingredients, nut/allergen/cross-contact disclosures, weight/dimensions, pack mapping, storage/transport, shelf life, handling, packaging and traceability? | What controls are required for storage/display and receipt? How must the no-added-nuts preference be communicated without making an unsupported allergen-free claim? | Does the delivered piece match the exact SKU, label/allergen disclosure, package/condition and preferred moist/moderately dense/clear-chocolate direction? |

Qualified work requires a food-safety professional, food technologist or food-operations specialist competent in bakery/pastry products, the exact supply state and the intended Vietnamese operating context. No professional engagement is authorized by this matrix.

## 6. Future supplier information request template — not authorized for transmission

This template is preparation only. It may be used only after the exact Product-specific `CE03-BUY-*-02` contact/RFQ ballot is separately authorized with named contacts, disclosure limits, question set and contact limit.

### Request header

- AFTER FOUR Product: `[CRO / CHE / BRO — select exactly one]`
- Owner-approved Commercial direction: `[copy only the matching §2 statement]`
- Supplier/manufacturer legal or trading identity: `[request]`
- Exact offered Product name and SKU: `[request]`
- Document issuer, date, version and validity: `[request]`
- Response contact and authority to provide the information: `[request]`

### Requested technical and traceability documents

1. Exact Product/SKU specification and formulation description.
2. Current complete ingredient and allergen/cross-contact declaration.
3. Item/slice/piece dimensions, net weight and stated tolerances.
4. Purchase unit, items per pack and pack configuration.
5. Finished/pre-portioned state and confirmation of any required preparation or handling before service.
6. Supply state and exact storage, transport, temperature-transition, opening, holding and display instructions.
7. Shelf life, starting event, unopened/opened distinction and required conditions.
8. Supplier recommendation for remaining shelf life at delivery, identified as supplier evidence rather than AFTER FOUR acceptance.
9. Primary/secondary packaging, protection and delivery-condition requirements.
10. Supplier/manufacturer acceptance and rejection indicators.
11. Label specimen and lot/batch, manufacture/expiry, origin and traceability information.
12. Product/facility food-safety documents represented by the supplier as applicable, with issuer, scope and validity.
13. Explicit list of any requested fact the supplier cannot substantiate.

### Mandatory response boundary

The response is evidence intake only. It does not approve the supplier, accept a quotation, authorize purchase/payment, establish actual receiving condition, accept a technical specification, authorize a canonical write or establish cost. Original documents must be retained with provenance and reviewed through CE-02 before downstream reliance.

## 7. Ballot readiness and blocking conditions

| Product / ballot | Current readiness | Exact remaining blockers before a complete `-01` decision package | Later evidence that does not itself authorize `-01` |
|---|---|---|---|
| CRO / `CE03-BUY-CRO-01` | `OWNER_PREFERENCE_APPROVED`; `TECHNICAL_SPECIFICATION_INCOMPLETE`; ballot `NOT_AUTHORIZED` / `PENDING_OWNER_DECISION` | Exact size/weight requirement; receipt condition; storage/shelf-life/remaining-shelf-life requirements; handling controls; objective quality and safety rejection criteria; applicable qualified input; complete decision provenance envelope. | A future authorized `-02` may obtain exact supplier/SKU conformance evidence. Such evidence still requires CE-02 acceptance and a separate Owner decision; it does not authorize `-01R`. |
| CHE / `CE03-BUY-CHE-01` | `OWNER_PREFERENCE_APPROVED`; `TECHNICAL_SPECIFICATION_INCOMPLETE`; ballot `NOT_AUTHORIZED` / `PENDING_OWNER_DECISION` | Exact slice dimensions/weight; accepted formulation boundary beyond the Commercial direction; receipt and storage/cold-chain requirements; shelf-life/remaining-shelf-life requirements; handling/display controls; objective rejection criteria; applicable qualified input; complete provenance envelope. | Future supplier documents may evidence an exact SKU and conformance only after authorized contact. They are not an accepted specification or canonical write. |
| BRO / `CE03-BUY-BRO-01` | `OWNER_PREFERENCE_APPROVED`; `TECHNICAL_SPECIFICATION_INCOMPLETE`; ballot `NOT_AUTHORIZED` / `PENDING_OWNER_DECISION` | Exact piece dimensions/weight; precise formulation boundary consistent with “without added nuts”; receipt/storage/shelf-life/handling requirements; allergen-safe communication and rejection controls; applicable qualified input; complete provenance envelope. | Supplier ingredient/allergen/cross-contact evidence is mandatory for an offered SKU, but cannot convert the Owner preference into a nut-free claim or activate any ballot. |

There is a sequencing constraint: CE-03 currently places Product-specific `-02` contact after the accepted `-01` specification decision. Therefore this matrix prepares the future request but authorizes no contact to fill current gaps. Existing lawfully held attributable documents may be assessed through the applicable evidence protocol; public listings cannot bridge the gaps. Any proposal to change the dependency or authorize bounded pre-specification fact gathering requires a separate Owner governance decision, not an inference in this document.

## 8. Authority and stop controls

- The Owner preferences in §2 do not authorize or complete `CE03-BUY-CRO-01`, `CE03-BUY-CHE-01` or `CE03-BUY-BRO-01`.
- No CE-02 lane is activated and no evidence is admitted by this matrix.
- No supplier contact, RFQ, quotation, purchase, payment, delivery, receiving, inspection, trial or professional engagement is authorized.
- No BUY CSV, Workbook, evidence register, Recipe/BOM, Costing CSV or other canonical value may be written from this document.
- A future `-01` decision, separate CE-02 decision/provenance acceptance and separately authorized Product-scoped `-01R` exact-manifest ballot remain distinct.
- Supplier evidence, qualified input and physical results may not substitute for one another or for an Owner decision.
- Stop on unverifiable identity/provenance, Product/SKU mismatch, missing document version/scope, unsupported allergen or safety claim, missing qualified constraint, authority expiry or attempted cross-Product reuse.
- MUF remains `DEFER`; its existing decision and all downstream boundaries remain unchanged.

## 9. Prepared outcome

The Owner has supplied the Commercial direction previously missing for CRO, CHE and BRO. The three technical specifications remain incomplete. This matrix provides the bounded future evidence questions and request template needed to progress without inventing technical values or treating preparation as execution. No external evidence activity has been completed or authorized.
