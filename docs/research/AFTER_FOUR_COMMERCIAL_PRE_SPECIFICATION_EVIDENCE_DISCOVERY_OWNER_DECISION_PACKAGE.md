# AFTER FOUR — Pre-Specification Evidence Discovery Owner Decision Package

**Document status:** ACTIVE

**Prepared:** 2026-11-28
**Decision-package status:** `PROPOSED_NOT_APPROVED`
**Execution status:** `NOT_AUTHORIZED`
**Scope:** Bánh croissant (`CRO`), Cheesecake (`CHE`), Brownie chocolate (`BRO`)
**MUF:** `DEFER`; outside this proposal
**Current CE-03 version reviewed:** `f2c50c967d6c923c1a089a3a2314cfc60516c24c9e5fe2e3068708fafe39cdc6`

## 1. Executive recommendation

Recommend a new, bounded pre-specification discovery framework, implemented through three independent Product-scoped authorizations. The framework would permit narrowly controlled requests for existing supplier/manufacturer technical documents before `CE03-BUY-*-01`, while keeping the resulting material preliminary, quarantined from CE-02 acceptance and unusable for downstream reliance until it later passes the normal CE-02 protocol.

This package does **not** approve that framework, add a ballot, modify a dependency or authorize contact. An Owner decision is required first. Even an Owner approval of the framework would authorize canonical governance remediation only: supplier contact could begin only after the CE-03/CE-02 controls described in §10 exist, pass validation, and the Owner separately authorizes the exact Product-scoped discovery record with named parties and limits.

The alternative—retain the current sequence—preserves existing documents but leaves CRO, CHE and BRO blocked unless attributable technical material becomes lawfully available without contact. Reusing current `-02` early or treating public listings as evidence is rejected because it would weaken explicit controls.

## 2. Controlling sources and verified baseline

| Source | Controlling point |
|---|---|
| [CE-03 Owner Authorization Ballot Register](AFTER_FOUR_COMMERCIAL_CE03_OWNER_AUTHORIZATION_BALLOT_REGISTER.md), §§3.2, 4.2 and 5 | `-01` is the complete Product-specification decision; only afterward does `-02` become eligible. `-02` is currently a contact/RFQ activity, not pre-specification discovery. All 69 ballots remain `NOT_AUTHORIZED` / `PENDING_OWNER_DECISION`. |
| [CE-02 Evidence Intake Integrity and Authorization Package](AFTER_FOUR_COMMERCIAL_CE02_EVIDENCE_INTAKE_INTEGRITY_AUTHORIZATION_PACKAGE.md), Lane 6 and §§6–8 | Lane 6 currently requires the exact specification first. Evidence collected outside active authority is rejected; originals, provenance, conflict quarantine and separate write authority are mandatory. |
| BUY Specification Evidence Request Matrix (`git:12e244847bf67686d1e1fa6150e6ed4b041c1011:docs/research/AFTER_FOUR_COMMERCIAL_BUY_SPECIFICATION_EVIDENCE_REQUEST_MATRIX.md`), §§2–7 | CRO/CHE/BRO preferences are approved, but 36 supplier-evidence, nine qualified-input and six later physical-evidence cells remain. It supplies the bounded future question set, not contact authority. |
| BUY Specification Readiness Matrix (`git:12e244847bf67686d1e1fa6150e6ed4b041c1011:docs/research/AFTER_FOUR_COMMERCIAL_BUY_SPECIFICATION_READINESS_MATRIX.md`), §§6–10 | CRO/CHE/BRO remain technically incomplete; MUF remains deferred. |
| [Commercial Owner decision record](AFTER_FOUR_COMMERCIAL_PHASE_1_OWNER_ACCEPTANCE_DECISION.md#7-buy-owner-decision-package-01-commercial-preferences), §7 | Records the exact 2026-11-28 Owner commercial preferences and their non-authorizing effect. |
| [Canonical BUY procurement input](../architecture/after_four_commercial_v1_buy_finished_procurement_input.csv) | All four rows remain `MISSING_INPUT`; no accepted specification, supplier, quotation, transaction or receiving data may be written by discovery. |

Verified current state:

- `CE03-BUY-CRO-01`, `CE03-BUY-CHE-01` and `CE03-BUY-BRO-01` remain unauthorized and technically incomplete.
- `CE03-BUY-MUF-01` remains `DEFER` and is not reopened.
- No supplier contact, evidence collection, professional engagement, purchase, physical activity, evidence acceptance, canonical recording or costing work is authorized.
- CE-02, CE-03, the BUY CSV, Costing CSV and evidence registers remain unchanged by this package.

## 3. Exact sequencing conflict

### Current state

```text
Approved Owner commercial preference
  -> complete exact technical specification required
     -> CE03-BUY-P-01 Owner specification decision
        -> separate CE-02 acceptance of decision/provenance
           -> CE03-BUY-P-02 supplier contact/RFQ may be submitted
              -> supplier/SKU documents and correspondence
                 -> separate CE-02 evidence acceptance
```

For `P = CRO, CHE or BRO`, the complete `-01` decision requires exact or defensible size/weight, receipt condition, storage, shelf-life, handling and rejection requirements. Current repository evidence shows that many of those fields depend on an exact offered Product/SKU, attributable manufacturer facts, or qualified interpretation of those facts. Current `-02` cannot collect them until after `-01`.

This is a governance deadlock, not permission to skip either control. Public listings, unsupported claims and generic professional guidance cannot fill it.

### Proposed bounded insertion

```text
Approved Owner commercial preference
  -> separately approved Product-scoped discovery control
     -> separately authorized named-supplier discovery activity
        -> preliminary source material retained outside canonical artifacts
           -> later CE-02 submission and acceptance/rejection under exact scope
              -> qualified input, if separately authorized and needed
                 -> CE03-BUY-P-01 Owner specification decision
                    -> normal existing BUY chain; no downstream authority implied
```

Discovery material is not accepted evidence merely because it was received. It cannot support `-01` until admitted through CE-02, and its receipt never authorizes a professional engagement, `-01`, `-02`, `-01R`, quotation, purchase, receiving, costing or publication.

## 4. Missing-information dependency map

| Information class | Examples for CRO/CHE/BRO | Correct source | Discovery treatment |
|---|---|---|---|
| Owner commercial preference | Product direction, saleable-unit form, ready-to-serve intent, preferred sensory profile | Existing 2026-11-28 Owner decision | Already settled; do not reopen or expand. |
| Supplier/manufacturer information | Exact SKU/formulation, ingredients/allergens, size/weight, pack mapping, supply state, storage/transport, shelf life, handling, labeling, traceability and supplier-defined nonconformance | Existing attributable manufacturer/supplier documents for one exact SKU | May be requested under the proposed bounded discovery authorization; retain as preliminary and unaccepted. |
| Qualified professional input | Internal safe storage/transition/display controls, defensible remaining shelf life and AFTER FOUR safety rejection criteria | Separately authorized competent food-safety, food-technology or food-operations professional using exact Product facts | Explicitly outside discovery; requires its own existing/future engagement authority and later CE-02 review. |
| Physical evidence | Actual delivered identity, condition, quantity, loss and packaging fit | Later authorized purchase/delivery/receiving or fit activity | Cannot be created by discovery and remains blocked by downstream authorities. |
| Owner technical specification decision | Exact Product requirements and disposition of supported evidence/constraints | Product-specific `CE03-BUY-P-01` | Remains a later separate decision; discovery never makes it automatically ready or approved. |

## 5. Governance alternatives

| Design | Benefits | Limitations and risks | Canonical impact | Assessment |
|---|---|---|---|---|
| A — Retain current sequence | No governance-document change; strict specification-before-contact rule remains simple. | CRO/CHE/BRO remain blocked unless attributable technical documents become lawfully available independently. Encourages delay and creates pressure to misuse public listings or guess technical fields. | None. | Valid but operationally stagnant. Choose only if the Owner prefers indefinite deferment over controlled discovery. |
| B — Add independent pre-specification discovery controls | Resolves the deadlock without authorizing RFQ, negotiation, purchase or acceptance. Produces attributable facts for later CE-02 review and qualified interpretation. | Adds three controls and a preliminary-material state; creates confidentiality, scope-drift and supplier-claim risks that require strict quarantine and stopping rules. | Future CE-03 and CE-02 amendments required; 69 current ballots remain untouched until separately authorized remediation. | **Recommended**, subject to the two-stage approval and safeguards in §§6–10. |
| C — Treat current `-02` as usable before `-01` by waiver or interpretation | Minimal drafting effort. | Contradicts explicit CE-03 dependency and CE-02 Lane 6 prerequisite; conflates discovery with RFQ/contact; weakens stable ballot meaning and auditability. | Would silently change existing ballot semantics. | Reject. |

## 6. Recommended authorization model

### 6.1 Two-stage control

1. **Framework decision:** the Owner approves, conditions, defers or rejects Design B. Approval authorizes preparation of exact CE-03/CE-02 governance amendments only; it does not authorize supplier contact.
2. **Product execution decisions:** after those amendments are reviewed and validated, the Owner decides CRO, CHE and BRO discovery authorizations independently. No shared or blanket authorization is permitted.

Proposed future stable IDs may be assigned during canonical remediation; this package does not create them. The remediation should define one new discovery control for each of CRO, CHE and BRO and must not rename, repurpose or silently reorder any of the existing 69 ballots.

### 6.2 Exact permitted actions under a future Product authorization

- finalize the already prepared Product-specific questions and request document;
- identify candidate suppliers from public business information, recording source URL/location and access date without treating the listing as supplier verification;
- contact only the supplier identities and representatives explicitly named in that Product authorization;
- disclose only the approved AFTER FOUR Product preference and minimum business context necessary to request existing documents;
- request only existing Product/SKU specification, ingredient/allergen, size/weight, pack, storage/transport, shelf-life, handling, labeling, traceability and supplier-defined acceptance/rejection documents;
- receive, preserve and index responses as `PRELIMINARY_DISCOVERY_MATERIAL — NOT_CE02_ACCEPTED`; and
- send at most one approved initial request and one clarification per named supplier, unless the Owner records a stricter limit.

### 6.3 Product independence and required Owner inputs

CRO, CHE and BRO require separate execution decisions. A single review session is permitted, but each record must independently name:

- Product and approved preference version;
- authorized sender and communication channel;
- supplier legal/trading identity and named representative or role;
- public source used to identify that party;
- exact question/document list and disclosure text;
- supplier count, with each supplier individually enumerated;
- start date/time, timezone and expiry;
- message/contact limit;
- confidentiality conditions and permitted recipients; and
- incident reporter and revocation authority.

An incomplete field remains `OWNER_INPUT_REQUIRED` and blocks execution. Authorization for one Product, supplier, representative or channel cannot be reused for another.

### 6.4 Explicitly prohibited actions

- formal RFQ, price request, quote solicitation, negotiation or discussion of commercial terms;
- supplier selection, approval, endorsement, commitment or exclusivity;
- samples, test purchases, orders, payments, deposits, shipping or delivery arrangements;
- tasting, inspection, physical trial, receiving or acceptance of goods;
- professional contact or engagement;
- requesting custom technical work, laboratory work, certification or an opinion not already held by the supplier;
- accepting a technical specification, supplier claim or document under CE-02;
- entering any item in a canonical evidence register or writing BUY CSV, Costing CSV, Workbook or other canonical fields;
- calculating cost, landed cost, margin or commercial viability;
- contacting MUF suppliers or changing the Muffin decision;
- quotation, purchase, receiving or any other downstream CE-03 activity; and
- onward disclosure, publicity or production use.

Unsolicited pricing, quotations, samples, payment links or expanded offers must not be acted on. Preserve the unsolicited item in the preliminary packet, mark it out of scope, notify the incident authority and stop any related response pending Owner direction.

## 7. Communications, provenance and preliminary-material controls

### 7.1 Approved communication content

Each outgoing request must contain only:

- exact AFTER FOUR Product identity and approved preference statement;
- statement that the inquiry requests existing technical information only and is not an RFQ, supplier approval, order or commitment;
- exact document/questions authorized for that Product;
- confidentiality/retention notice approved by the Owner; and
- authorized reply channel and deadline.

Do not disclose customer/staff data, credentials, payment data, nonpublic recipes, unrelated Products, budgets, target prices, volumes or future commitments.

### 7.2 Required provenance packet

For every contact and received item, preserve independently from canonical artifacts:

- Product and discovery-authorization reference;
- supplier legal/trading identity and identity source;
- representative name or business role, claimed authority and contact channel;
- sender/recipient, timestamps and timezone;
- exact outgoing message and attachments;
- original incoming message and unaltered attachments;
- Product/SKU, issuer, issue date, version, validity and stated scope;
- source location and receipt method;
- digest where practical;
- limitations, missing fields, conflicts and unsolicited content; and
- custody/access log and later CE-02 submission reference, if authorized.

No canonical evidence ID, acceptance status or destination is assigned during discovery. A later authorized CE-02 submission assigns its own stable identity and records acceptance or rejection.

### 7.3 Preliminary, conflicting and unverifiable information

- mark every item `PRELIMINARY_DISCOVERY_MATERIAL — NOT_CE02_ACCEPTED — NOT_CANONICAL`;
- preserve originals immutably; normalized extracts must link to originals and record transformations;
- keep supplier claims distinct from verified facts and qualified conclusions;
- quarantine incomplete, stale, contradictory, unverifiable or Product/SKU-ambiguous material;
- preserve conflicts rather than selecting the preferred answer;
- do not aggregate claims across suppliers or Products; and
- block downstream reliance until the exact item receives a later CE-02 disposition for the exact scope.

Supplier documents may establish what a supplier or manufacturer claims. They cannot determine AFTER FOUR policy, professional adequacy, actual delivered condition or commercial acceptance.

## 8. Stop, expiry, revocation and incident controls

Stop the affected Product/supplier contact immediately on:

- unnamed supplier, representative, Product or SKU;
- identity, authority, provenance, confidentiality or version ambiguity;
- request or response outside the approved question/disclosure scope;
- message, supplier or expiry limit reached;
- request for payment, purchase commitment, sample acceptance or non-approved disclosure;
- attempted negotiation or unsolicited commercial path requiring a reply;
- data-security, privacy, misdirection or credential incident;
- material conflict with the approved Product preference; or
- Owner revocation.

Authorization expires at the recorded date/time, when all named suppliers have reached their contact limit, or on revocation/stop—whichever occurs first. It does not renew automatically.

The authorized sender must preserve the record, cease communication, notify the named incident authority, describe any disclosure or external commitment, and await a new Owner decision. A correction or narrowed re-contact requires a fresh or expressly amended Product authorization; it cannot be inferred from the original.

## 9. Product-by-Product application

| Product | Discovery target | Product-specific safeguards | Independent outcome |
|---|---|---|---|
| CRO | Existing documents for an exact traditional plain butter, no-filling, fully baked, ready-to-serve whole-item SKU: formulation, ingredients/allergens, item dimensions/weight, pack, supply state, storage/transport, shelf life, handling, labeling and traceability. | Do not treat a frozen/bake-off or filled candidate as conforming; do not infer butter composition, allergen status, layer/crispness performance or service condition. | CRO material may later be submitted and accepted/rejected only for CRO. It gives no CHE/BRO authority or conclusion. |
| CHE | Existing documents for an exact traditional New York-style, finished, pre-portioned, ready-to-serve slice SKU, including formulation/crust/topping, ingredients/allergens, slice dimensions/weight, pack, supply state/cold-chain or other controls, shelf life, handling, labeling and traceability. | Do not infer temperature, thaw/display limits, sweetness, cheese content or slice conformance from category names or photographs. | CHE material is separately scoped and cannot be copied to another Product. |
| BRO | Existing documents for an exact traditional chocolate, no-added-nuts, finished, pre-portioned, ready-to-serve piece SKU, including complete ingredients and nut/allergen/cross-contact disclosures. | “Without added nuts” is not nut-free or allergen-free. Stop any unsupported safety representation and keep supplier claims separate from qualified communication controls. | BRO material is separately scoped; it cannot authorize an allergen claim or another Product. |

## 10. Impact and required canonical remediation after a future Owner decision

| Area | Current impact of this package | Required only if the Owner approves Design B |
|---|---|---|
| Existing 69 CE-03 ballots | None; all remain `NOT_AUTHORIZED` / `PENDING_OWNER_DECISION`. | Add three new Product-scoped discovery controls without renaming, bundling or changing the meaning/status of the 69 existing ballots. If implemented as three new stable ballots, the future inventory would become 72; §3 inventory, §4 controls/parity, §5 graph, counts and validation must all be updated consistently under separate authority. |
| CE-02 | None; no lane is active and no item is accepted. | Amend Lane 6 and acceptance controls to recognize authorized pre-spec discovery, preliminary quarantine, and later submission/acceptance without treating receipt as acceptance. Preserve all existing rejection and provenance rules. |
| `CE03-BUY-CRO-01`, `-CHE-01`, `-BRO-01` | Remain incomplete and unauthorized. | Add only a possible upstream source-material path. Each `-01` remains a separate Owner business decision after accepted evidence and applicable qualified input. |
| MUF | Remains `DEFER`. | No new MUF discovery control; no dependency or decision change. |
| BUY CSV / Costing CSV | Unchanged. | No discovery destination or write. Existing exact-manifest recording controls remain mandatory. |
| Evidence register / Workbook | Unchanged. | No discovery write. Later CE-02 submission or recording requires its own explicit authority and exact destination. |
| Owner decision records | No decision is recorded by this proposal. | Record the actual selected framework outcome and later Product authorization outcomes exactly once, with dates, provenance, conditions and current hashes. |

No application, database, schema or new commercial system is needed. Canonical amendments must be documentation-only, separately scoped, validated for unique IDs/parity/acyclicity/links and reviewed before any execution authorization can become effective.

## 11. Draft Owner decision text — unsigned

**Decision ID:** `OWNER_INPUT_REQUIRED`
**Decision date/time/timezone:** `OWNER_INPUT_REQUIRED`
**Decision authority:** Project Owner

**Framework outcome — select exactly one:**

- [ ] `APPROVE_BOUNDED_PRE_SPECIFICATION_DISCOVERY_DESIGN`
- [ ] `APPROVE_WITH_RECORDED_CONDITIONS`
- [ ] `DEFER`
- [ ] `REJECT`

**Recorded conditions, if any:** `OWNER_INPUT_REQUIRED`

> I decide the Pre-Specification Evidence Discovery framework outcome selected above. If approved, this decision authorizes only the preparation and validation of the exact CE-03 and CE-02 canonical governance amendments described in this package. It does not authorize supplier contact, evidence acceptance, professional engagement, purchase, physical activity, canonical data entry, costing or any existing CE-03 ballot. Supplier contact may occur only after the amended controls exist and I separately authorize the exact CRO, CHE or BRO discovery record with named suppliers, sender, channel, questions, disclosure, dates, limits and conditions. MUF remains deferred.

**Future Product execution selections:** not available until the approved canonical controls exist and are separately presented. CRO, CHE and BRO must each receive an independent Owner decision; no selection is inferred from the framework outcome.

**Owner attestation/signature:** `OWNER_INPUT_REQUIRED`

## 12. Risks, safeguards and residual limitations

| Risk | Safeguard | Residual limitation |
|---|---|---|
| Discovery drifts into RFQ, negotiation or commitment | Fixed technical-only request, named parties, message limits and stop on commercial content | Suppliers may send unsolicited commercial material; it must be quarantined and not acted on. |
| Supplier claim is treated as accepted fact | Preliminary status label, immutable source retention and later CE-02 disposition | CE-02 acceptance verifies evidence integrity/scope, not professional adequacy or Owner policy. |
| Cross-Product or cross-supplier inference | Independent Product decisions, packets and later CE-02 scope | Shared category characteristics remain unusable without exact evidence. |
| Privacy/confidentiality incident | Minimum disclosure, approved recipients/channels and incident stop | External transmission cannot be recalled; incident response mitigates but cannot erase disclosure. |
| Qualified conclusion is implied | Explicit separation and separate engagement authority | Some `-01` fields remain blocked after supplier documents arrive. |
| Governance count or dependency error | Separate canonical remediation and structural validation before execution | Approval of this design alone cannot safely activate discovery. |

## 13. Implementation sequence after a future Owner decision

1. Record the exact framework outcome and conditions; if deferred/rejected, stop.
2. If approved, prepare a documentation-only remediation proposal for CE-03 and CE-02; do not contact anyone.
3. Validate proposed stable IDs, §3/§4 parity, dependency acyclicity, 69-existing-ballot preservation, CE-02 acceptance semantics, links, hashes and no-unrelated-change scope.
4. Obtain Owner approval of the canonical remediation and apply it under separate write authority.
5. Prepare three independent Product discovery records; complete every named supplier/sender/channel/question/date/limit/confidentiality field.
6. Obtain a separate explicit Owner outcome for each Product record. Unselected or incomplete Products remain unauthorized.
7. Execute only an authorized Product record within its validity window; retain all material as preliminary and stop on any condition in §8.
8. Under later separate authority, submit exact preliminary items to CE-02 for acceptance/rejection. No receipt-based or retroactive acceptance is permitted.
9. Obtain separately authorized qualified input where the accepted supplier facts require it.
10. Present each complete Product specification under its existing `-01` ballot independently. Continue the existing BUY chain only through its normal separate decisions and evidence acceptances.

## 14. Final status

**Recommendation:** `APPROVE_BOUNDED_PRE_SPECIFICATION_DISCOVERY_DESIGN` for later canonical implementation, with independent CRO/CHE/BRO execution authorizations.

**Current legal/governance effect:** none. This package is `PROPOSED_NOT_APPROVED` and `NOT_AUTHORIZED`. It creates no supplier-contact authority, evidence acceptance, canonical write or downstream eligibility. An explicit Owner framework decision, validated canonical remediation and later Product-specific Owner authorization are all required before any supplier contact.
