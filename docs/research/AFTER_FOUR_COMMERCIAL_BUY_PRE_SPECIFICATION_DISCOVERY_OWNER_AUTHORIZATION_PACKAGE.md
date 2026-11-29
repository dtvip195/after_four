# AFTER FOUR — CRO / CHE / BRO Pre-Specification Discovery Owner Authorization Package

**Document status:** PROPOSED

**Prepared:** 2026-11-28
**Governance state:** `DRAFT — NOT CANONICAL — NOT EFFECTIVE`
**EXECUTION:** `NOT_AUTHORIZED`
**Purpose:** Three independent Owner-ready decision records; preparation only

> This package does not authorize contact, evidence collection or acceptance, supplier selection, professional engagement, RFQ, pricing, quotation, sample, purchase, trial, receiving, canonical recording, costing or downstream execution.

## 1. Controlling governance and use

| Source | Use |
|---|---|
| [CE-02 Evidence Intake Integrity and Authorization Package](AFTER_FOUR_COMMERCIAL_CE02_EVIDENCE_INTAKE_INTEGRITY_AUTHORIZATION_PACKAGE.md), Lane 6 and §§6.1–6.3 | Preliminary-material, provenance, quarantine, separate submission and explicit disposition controls. |
| [CE-03 Owner Authorization Ballot Register](AFTER_FOUR_COMMERCIAL_CE03_OWNER_AUTHORIZATION_BALLOT_REGISTER.md), §§3.2, 4.2, 5 and 9 | Stable IDs, execution controls, optionality, Product isolation and non-authorization boundaries. |
| BUY Specification Evidence Request Matrix (`git:12e244847bf67686d1e1fa6150e6ed4b041c1011:docs/research/AFTER_FOUR_COMMERCIAL_BUY_SPECIFICATION_EVIDENCE_REQUEST_MATRIX.md`), §§2–5 | Approved preferences and Product-specific technical-document questions. |
| [Commercial Owner decision record](AFTER_FOUR_COMMERCIAL_PHASE_1_OWNER_ACCEPTANCE_DECISION.md#7-buy-owner-decision-package-01-commercial-preferences), §7 | Authoritative provenance for the approved CRO, CHE and BRO Commercial preferences. |
| Approved bounded-discovery amendment draft (`git:12e244847bf67686d1e1fa6150e6ed4b041c1011:docs/research/AFTER_FOUR_COMMERCIAL_CE02_CE03_BOUNDED_DISCOVERY_GOVERNANCE_AMENDMENT_DRAFT.md`) | Reviewed design history only; current CE-02 and CE-03 control. |

Each record below must be decided separately. Approval of one Product does not decide another. Review in one session is permitted, but a shared signature, supplier pool, substitute supplier, affiliate, intermediary, additional supplier or reusable authority is not.

## 2. Common fail-closed controls

- One future authorization covers exactly one Product, one individually named supplier and one identifiable named representative.
- Supplier and representative remain `BLOCKED_PENDING_OWNER_SELECTION`. A public listing may identify a candidate source but is not supplier verification or representative authority.
- The default contact cap is one initial request and one clarification. A stricter Owner cap is permitted. Any increase, additional contact, renewal, reuse or another supplier requires a new explicit Owner decision and separate authorization record.
- Requests are limited to existing SKU-specific technical documents and factual Product information. They are not RFQs, purchase inquiries, commitments, negotiations or supplier approvals.
- Every response remains `PRELIMINARY_DISCOVERY_MATERIAL — NOT_CE02_ACCEPTED — NOT_CANONICAL` until separately submitted and explicitly disposed under CE-02.
- Receipt, preservation, indexing or an `ADMISSIBILITY_REVIEW_OPINION` is not technical acceptance. A `TECHNICAL_QUALIFIED_CONCLUSION` requires an exact CE-02-accepted claim/scope and separate qualified authority.
- `REJECTED` or `QUARANTINED` material cannot support a `TECHNICAL_QUALIFIED_CONCLUSION` or a Product `-01` specification decision.
- No field completion or approval in this package authorizes a canonical write or downstream ballot.

### 2.1 Owner-answerable versus supplier-dependent inputs

| Classification | Inputs | Control |
|---|---|---|
| Owner-answerable | Supplier and named representative selection; identity-source review; sender and authorized business email account; fixed start and expiry timestamps with timezone; confidentiality wording approval; packet recipients, custodian and storage location; incident reporter and revocation authority; decision outcome, conditions and attestation. | Every value must be explicit in the applicable Product record before authorization can become effective. |
| Supplier-dependent | Exact SKU and issuer; formulation and ingredient information; allergen and cross-contact statements; dimensions, weight and pack mapping; supply state, storage, transport and handling; shelf life and applicable conditions; packaging, labels, traceability, existing food-safety documents and supplier-defined rejection indicators. | These facts must remain unresolved until lawfully obtained through authorized discovery. The Owner is not asked to invent or pre-approve them. |

### 2.2 Recommended administrative defaults — not approved facts

| Field | Recommended default | Unresolved requirement |
|---|---|---|
| Revocation authority | Project Owner. | Owner must confirm the actual authority in each record. |
| Incident recipient | Owner plus one named Commercial evidence custodian. | Custodian identity remains `OWNER_INPUT_REQUIRED`. |
| Channel | Published supplier business email, not a personal messaging account. | Exact account and channel remain `OWNER_INPUT_REQUIRED`. |
| Start | Only after the complete authorization record is effective. | Exact fixed start timestamp and timezone remain `OWNER_INPUT_REQUIRED`. |
| Expiry | A fixed Owner-selected timestamp; no automatic renewal. | Exact fixed expiry timestamp and timezone remain `OWNER_INPUT_REQUIRED`. |
| Contact | One initial request and at most one clarification. | A stricter Owner limit is permitted; any increase requires a new decision. |
| Packet recipients | Owner, authorized sender and one evidence custodian. | Actual names, storage location and custodian remain `OWNER_INPUT_REQUIRED`. |

## 3. CRO independent authorization record

### 3.1 Identity, preference and status

| Field | Prepared value |
|---|---|
| Product | Bánh croissant / Croissant (`CRO`) |
| Ballot | `CE03-BUY-CRO-00D` — bounded pre-specification CRO technical-document discovery |
| Current status | `NOT_AUTHORIZED` / `PENDING_OWNER_DECISION` |
| Approved preference | Traditional plain butter croissant; no filling; one whole item per sale; fully baked finished product; ready to serve; preferred qualities are flaky layers, crisp exterior and soft airy interior. |
| Preference provenance | Commercial Owner decision record §7, decision date 2026-11-28. |
| Limitation | Preference only; it establishes no ingredient/allergen claim, dimensions, weight, storage, shelf life, receipt criterion, supplier approval or technical acceptance. |

### 3.2 Exact execution fields

| Required field | Prepared value / requirement |
|---|---|
| Purpose | Request existing attributable technical documents for one exact CRO Product/SKU that may match the approved preference. |
| Supplier legal/trading identity | `BLOCKED_PENDING_OWNER_SELECTION` |
| Named representative | `BLOCKED_PENDING_OWNER_SELECTION` — one identifiable individual; role-only placeholder is insufficient. |
| Supplier identity public source | `OWNER_INPUT_REQUIRED` — exact URL/location, access date and limits of what the source establishes. |
| Representative identity/authority source | `OWNER_INPUT_REQUIRED` — exact source and limits; missing authority fails closed. |
| Authorized sender | `OWNER_INPUT_REQUIRED` — named individual. |
| Approved channel and sender account | `OWNER_INPUT_REQUIRED` — exact business channel; no substitution. |
| Initial request | CRO communication template (`git:12e244847bf67686d1e1fa6150e6ed4b041c1011:docs/research/AFTER_FOUR_COMMERCIAL_BUY_CRO_00D_COMMUNICATION_TEMPLATES.md`), exact approved version required. |
| Clarification | Same template; maximum one clarification limited to omissions/ambiguities in the initial response. |
| Template version / revision date | `2026-11-28-r1` / 2026-11-28 |
| Initial-request template filename / exact hash scope | `AFTER_FOUR_COMMERCIAL_BUY_CRO_00D_COMMUNICATION_TEMPLATES.md`; exact bytes between `INITIAL_REQUEST_TRANSMISSION_TEXT_START` and `INITIAL_REQUEST_TRANSMISSION_TEXT_END`, excluding marker lines and boundary newlines. |
| Initial-request candidate SHA-256 | `ed9a978cfd4cf6bf9a84380a23b0c5a05859214e9007db110a58077a56590fca` |
| Initial-request approved SHA-256 | `PENDING_FINAL_TEXT_APPROVAL` |
| Clarification-template filename / exact hash scope | `AFTER_FOUR_COMMERCIAL_BUY_CRO_00D_COMMUNICATION_TEMPLATES.md`; exact bytes between `CLARIFICATION_TRANSMISSION_TEXT_START` and `CLARIFICATION_TRANSMISSION_TEXT_END`, excluding marker lines and boundary newlines. |
| Clarification candidate SHA-256 | `43550df2a5242dc7f1bd8e37c50872b30816f3745692f85dd7f3de3aa73ad6b7` |
| Clarification approved SHA-256 | `PENDING_FINAL_TEXT_APPROVAL` |
| Hash invalidation rule | Any change to exact transmission text invalidates the recorded approval hash and requires renewed Owner approval before transmission. |
| Minimal disclosure | CRO identity and approved preference only, plus the minimum context needed to request existing documents. |
| Contact cap | Maximum one initial request and one clarification to the named supplier; Owner may impose a stricter cap. |
| Start / expiry / timezone | `OWNER_INPUT_REQUIRED` / `OWNER_INPUT_REQUIRED` / `OWNER_INPUT_REQUIRED` |
| Revocation authority | `OWNER_INPUT_REQUIRED` |
| Incident reporter | `OWNER_INPUT_REQUIRED` |
| Confidentiality / recipients / retention | Proposed notice in the CRO template; exact notice, permitted recipients, restricted packet location and retention period remain `OWNER_INPUT_REQUIRED`. |
| Preliminary packet custodian/location | `OWNER_INPUT_REQUIRED`; non-canonical and access-restricted. |

### 3.3 Product-specific request scope

Request only existing documents or factual statements for the exact named SKU covering: formulation and confirmation of plain butter/no filling/fully baked/ready-to-serve status; complete ingredients and allergen/cross-contact declaration; dimensions, net weight and tolerances; items per pack and sale-unit mapping; supply state; storage, transport, transition, opening, holding and display instructions; shelf life and conditions; handling/service instructions; packaging and delivery-condition requirements; supplier-defined acceptance/rejection indicators; label, lot/date/origin traceability; applicable Product/facility food-safety documents; and an explicit list of facts the supplier cannot substantiate.

Do not ask for price, quotation, volume, samples, delivery terms, custom work, negotiation or commercial offers. Do not infer butter content, allergen status, sensory performance, safe storage or receipt criteria from the preference.

### 3.4 Provenance, quarantine, stops and prohibitions

Preserve Product/ballot, named supplier and representative, identity sources and limits, sender/recipient, channel, sent/received timestamps with timezone, exact messages, original attachments, issuer/date/version/validity, exact SKU/scope, receipt source, digest where practical, custody/access history, limitations, conflicts and unsolicited material. Normalized extracts must link to immutable originals and record transformations.

Stop without substantive reply on unsolicited price/quotation, sample/payment/purchase offer, commitment/negotiation request, supplier or representative mismatch, unverifiable authority, unrequested/sensitive disclosure, ambiguous SKU, scope/cap breach, expiry or revocation. Preserve the item, record the incident and await Owner direction.

Prohibited: supplier substitution/pool/affiliate/intermediary/additional supplier; RFQ or commercial discussion; supplier approval; sample, purchase, payment, trial, receipt or inspection; professional contact; CE-02 submission/disposition; technical conclusion; `-01` decision; canonical write; costing; other Product or downstream activity.

### 3.5 Owner decision — CRO only

- [ ] `APPROVE` — record as `AUTHORIZE_AS_WRITTEN`
- [ ] `APPROVE_WITH_CONDITIONS` — record as `AUTHORIZE_WITH_RECORDED_CONDITIONS`
- [ ] `DEFER`
- [ ] `REJECT`

| Decision field | Owner entry |
|---|---|
| Decision date/time/timezone | `OWNER_INPUT_REQUIRED` |
| Supplier and representative confirmed | `BLOCKED_PENDING_OWNER_SELECTION` |
| Sender/channel confirmed | `OWNER_INPUT_REQUIRED` |
| Start/expiry confirmed | `OWNER_INPUT_REQUIRED` |
| Confidentiality/retention/recipients confirmed | `OWNER_INPUT_REQUIRED` |
| Incident reporter/revocation authority confirmed | `OWNER_INPUT_REQUIRED` |
| Conditions | `NONE` only when the Owner approves exactly as written. Otherwise list every explicit condition and incorporate it into the effective authorization before execution. Blank or unresolved conditions never constitute approval. |
| Owner name and attestation | `OWNER_INPUT_REQUIRED` |

**Execution readiness:** `NOT_READY — BLOCKED_PENDING_OWNER_SELECTION` and all remaining `OWNER_INPUT_REQUIRED` fields. No selection above is effective unless every required field and condition is explicit and a dated Owner decision is recorded.

## 4. CHE independent authorization record

### 4.1 Identity, preference and status

| Field | Prepared value |
|---|---|
| Product | Cheesecake (`CHE`) |
| Ballot | `CE03-BUY-CHE-00D` — bounded pre-specification CHE technical-document discovery |
| Current status | `NOT_AUTHORIZED` / `PENDING_OWNER_DECISION` |
| Approved preference | Traditional New York-style cheesecake; one slice per sale; finished product supplied pre-portioned and ready to serve; preferred qualities are smooth texture, moderately firm structure, clear cheese flavor and not excessively sweet. |
| Preference provenance | Commercial Owner decision record §7, decision date 2026-11-28. |
| Limitation | Preference only; it establishes no formulation, cheese-content, crust/topping, temperature, allergen, shelf-life, supplier or acceptance conclusion. |

### 4.2 Exact execution fields

| Required field | Prepared value / requirement |
|---|---|
| Purpose | Request existing attributable technical documents for one exact CHE Product/SKU that may match the approved preference. |
| Supplier legal/trading identity | `BLOCKED_PENDING_OWNER_SELECTION` |
| Named representative | `BLOCKED_PENDING_OWNER_SELECTION` — one identifiable individual; role-only placeholder is insufficient. |
| Supplier identity public source | `OWNER_INPUT_REQUIRED` — exact URL/location, access date and limits. |
| Representative identity/authority source | `OWNER_INPUT_REQUIRED` — exact source and limits; missing authority fails closed. |
| Authorized sender | `OWNER_INPUT_REQUIRED` |
| Approved channel and sender account | `OWNER_INPUT_REQUIRED`; no substitution. |
| Initial request | CHE communication template (`git:12e244847bf67686d1e1fa6150e6ed4b041c1011:docs/research/AFTER_FOUR_COMMERCIAL_BUY_CHE_00D_COMMUNICATION_TEMPLATES.md`); exact approved version required. |
| Clarification | Same template; maximum one clarification limited to omissions/ambiguities in the initial response. |
| Template version / revision date | `2026-11-28-r1` / 2026-11-28 |
| Initial-request template filename / exact hash scope | `AFTER_FOUR_COMMERCIAL_BUY_CHE_00D_COMMUNICATION_TEMPLATES.md`; exact bytes between `INITIAL_REQUEST_TRANSMISSION_TEXT_START` and `INITIAL_REQUEST_TRANSMISSION_TEXT_END`, excluding marker lines and boundary newlines. |
| Initial-request candidate SHA-256 | `7e6bca87a61f30b957e417a9ad3e2383c98e986d550aaf35bfee5d9bc2423170` |
| Initial-request approved SHA-256 | `PENDING_FINAL_TEXT_APPROVAL` |
| Clarification-template filename / exact hash scope | `AFTER_FOUR_COMMERCIAL_BUY_CHE_00D_COMMUNICATION_TEMPLATES.md`; exact bytes between `CLARIFICATION_TRANSMISSION_TEXT_START` and `CLARIFICATION_TRANSMISSION_TEXT_END`, excluding marker lines and boundary newlines. |
| Clarification candidate SHA-256 | `c18ff484da9fcdac6f88b4186fc17d74defa045c28d4f5c597fc659031d423fc` |
| Clarification approved SHA-256 | `PENDING_FINAL_TEXT_APPROVAL` |
| Hash invalidation rule | Any change to exact transmission text invalidates the recorded approval hash and requires renewed Owner approval before transmission. |
| Minimal disclosure | CHE identity and approved preference only, plus minimum request context. |
| Contact cap | Maximum one initial request and one clarification; stricter Owner cap permitted. |
| Start / expiry / timezone | `OWNER_INPUT_REQUIRED` / `OWNER_INPUT_REQUIRED` / `OWNER_INPUT_REQUIRED` |
| Revocation authority / incident reporter | `OWNER_INPUT_REQUIRED` / `OWNER_INPUT_REQUIRED` |
| Confidentiality / recipients / retention | Proposed notice in CHE template; exact approval, recipients, packet location and retention remain `OWNER_INPUT_REQUIRED`. |
| Preliminary packet custodian/location | `OWNER_INPUT_REQUIRED`; non-canonical and access-restricted. |

### 4.3 Product-specific request scope

Request only existing exact-SKU documents covering: formulation and New York-style/crust/topping description; finished pre-portioned ready-to-serve state; ingredients and allergens/cross-contact; slice dimensions/weight/tolerance; pack mapping; supply state and cold-chain or other storage/transport controls; transition/opening/holding/display instructions; shelf life and conditions; handling/service; packaging/delivery condition; supplier rejection indicators; label/lot/date/origin traceability; applicable Product/facility food-safety documents; and unsubstantiated fields.

Do not ask for commercial information. Do not infer temperature, thaw/display limits, cheese content, sweetness, texture, safe handling or conformance from category names, photographs or the preference.

### 4.4 Provenance, quarantine, stops and prohibitions

Preserve Product/ballot, named supplier and representative, identity sources and limits, sender/recipient, channel, sent/received timestamps with timezone, exact messages, original attachments, issuer/date/version/validity, exact SKU/scope, receipt source, digest where practical, custody/access history, limitations, conflicts and unsolicited material. Mark every item `PRELIMINARY_DISCOVERY_MATERIAL — NOT_CE02_ACCEPTED — NOT_CANONICAL`; normalized extracts must link to immutable originals and record transformations.

Stop without substantive reply on unsolicited price/quotation, sample/payment/purchase offer, commitment/negotiation request, supplier or representative mismatch, unverifiable authority, unrequested/sensitive disclosure, ambiguous SKU, scope/cap breach, expiry or revocation. Preserve the item, record the incident and await Owner direction.

Prohibited: supplier substitution/pool/affiliate/intermediary/additional supplier; RFQ or commercial discussion; supplier approval; sample, purchase, payment, trial, receipt or inspection; professional contact; CE-02 submission/disposition; technical conclusion; `-01` decision; canonical write; costing; CRO/BRO/MUF or downstream authority.

### 4.5 Owner decision — CHE only

- [ ] `APPROVE` — record as `AUTHORIZE_AS_WRITTEN`
- [ ] `APPROVE_WITH_CONDITIONS` — record as `AUTHORIZE_WITH_RECORDED_CONDITIONS`
- [ ] `DEFER`
- [ ] `REJECT`

| Decision field | Owner entry |
|---|---|
| Decision date/time/timezone | `OWNER_INPUT_REQUIRED` |
| Supplier and representative confirmed | `BLOCKED_PENDING_OWNER_SELECTION` |
| Sender/channel confirmed | `OWNER_INPUT_REQUIRED` |
| Start/expiry confirmed | `OWNER_INPUT_REQUIRED` |
| Confidentiality/retention/recipients confirmed | `OWNER_INPUT_REQUIRED` |
| Incident reporter/revocation authority confirmed | `OWNER_INPUT_REQUIRED` |
| Conditions | `NONE` only when the Owner approves exactly as written. Otherwise list every explicit condition and incorporate it into the effective authorization before execution. Blank or unresolved conditions never constitute approval. |
| Owner name and attestation | `OWNER_INPUT_REQUIRED` |

**Execution readiness:** `NOT_READY — BLOCKED_PENDING_OWNER_SELECTION` and all remaining `OWNER_INPUT_REQUIRED` fields.

## 5. BRO independent authorization record

### 5.1 Identity, preference and status

| Field | Prepared value |
|---|---|
| Product | Brownie chocolate / Chocolate Brownie (`BRO`) |
| Ballot | `CE03-BUY-BRO-00D` — bounded pre-specification BRO technical-document discovery |
| Current status | `NOT_AUTHORIZED` / `PENDING_OWNER_DECISION` |
| Approved preference | Traditional chocolate brownie without added nuts; one piece per sale; finished product supplied pre-portioned and ready to serve; preferred qualities are moist, moderately dense texture and clear chocolate flavor. |
| Preference provenance | Commercial Owner decision record §7, decision date 2026-11-28. |
| Limitation | “Without added nuts” is a formulation preference, not a nut-free, allergen-free or cross-contact claim. No technical or safety conclusion follows. |

### 5.2 Exact execution fields

| Required field | Prepared value / requirement |
|---|---|
| Purpose | Request existing attributable technical documents for one exact BRO Product/SKU that may match the approved preference. |
| Supplier legal/trading identity | `BLOCKED_PENDING_OWNER_SELECTION` |
| Named representative | `BLOCKED_PENDING_OWNER_SELECTION` — one identifiable individual; role-only placeholder is insufficient. |
| Supplier identity public source | `OWNER_INPUT_REQUIRED` — exact URL/location, access date and limits. |
| Representative identity/authority source | `OWNER_INPUT_REQUIRED` — exact source and limits; missing authority fails closed. |
| Authorized sender / channel | `OWNER_INPUT_REQUIRED` / `OWNER_INPUT_REQUIRED`; no substitution. |
| Initial request | BRO communication template (`git:12e244847bf67686d1e1fa6150e6ed4b041c1011:docs/research/AFTER_FOUR_COMMERCIAL_BUY_BRO_00D_COMMUNICATION_TEMPLATES.md`); exact approved version required. |
| Clarification | Same template; maximum one clarification limited to omissions/ambiguities in the initial response. |
| Template version / revision date | `2026-11-28-r1` / 2026-11-28 |
| Initial-request template filename / exact hash scope | `AFTER_FOUR_COMMERCIAL_BUY_BRO_00D_COMMUNICATION_TEMPLATES.md`; exact bytes between `INITIAL_REQUEST_TRANSMISSION_TEXT_START` and `INITIAL_REQUEST_TRANSMISSION_TEXT_END`, excluding marker lines and boundary newlines. |
| Initial-request candidate SHA-256 | `1a6d9c59230ef61ab87e198ecfe5d7b200b9c5ca238c3b2b49d3a416d74e1b9d` |
| Initial-request approved SHA-256 | `PENDING_FINAL_TEXT_APPROVAL` |
| Clarification-template filename / exact hash scope | `AFTER_FOUR_COMMERCIAL_BUY_BRO_00D_COMMUNICATION_TEMPLATES.md`; exact bytes between `CLARIFICATION_TRANSMISSION_TEXT_START` and `CLARIFICATION_TRANSMISSION_TEXT_END`, excluding marker lines and boundary newlines. |
| Clarification candidate SHA-256 | `fe6b26fe2906cb2dc2b71bb81d1710ed924f8c4af8095116a07c10a17243716d` |
| Clarification approved SHA-256 | `PENDING_FINAL_TEXT_APPROVAL` |
| Hash invalidation rule | Any change to exact transmission text invalidates the recorded approval hash and requires renewed Owner approval before transmission. |
| Minimal disclosure | BRO identity, approved preference and explicit non-allergen claim boundary only. |
| Contact cap | Maximum one initial request and one clarification; stricter Owner cap permitted. |
| Start / expiry / timezone | `OWNER_INPUT_REQUIRED` / `OWNER_INPUT_REQUIRED` / `OWNER_INPUT_REQUIRED` |
| Revocation authority / incident reporter | `OWNER_INPUT_REQUIRED` / `OWNER_INPUT_REQUIRED` |
| Confidentiality / recipients / retention | Proposed notice in BRO template; exact approval, recipients, packet location and retention remain `OWNER_INPUT_REQUIRED`. |
| Preliminary packet custodian/location | `OWNER_INPUT_REQUIRED`; non-canonical and access-restricted. |

### 5.3 Product-specific request scope

Request only existing exact-SKU documents covering: chocolate-brownie formulation and whether nuts are added; complete ingredients; the supplier's exact existing allergen statement and any exact existing cross-contact/shared-facility statement, preserving original wording; finished pre-portioned ready-to-serve state; piece dimensions/weight/tolerance; pack mapping; storage/transport/supply state; transitions/opening/holding/display; shelf life and conditions; handling/service; packaging/delivery condition; supplier rejection indicators; label/lot/date/origin traceability; applicable Product/facility food-safety documents; and unsubstantiated fields.

Do not ask for commercial information. Never describe the Product as nut-free or allergen-free. Do not infer safety, cross-contact status, storage controls, sensory conformance or acceptance criteria.

### 5.4 Provenance, quarantine, stops and prohibitions

Preserve Product/ballot, named supplier and representative, identity sources and limits, sender/recipient, channel, sent/received timestamps with timezone, exact messages, original attachments, issuer/date/version/validity, exact SKU/scope, receipt source, digest where practical, custody/access history, limitations, conflicts and unsolicited material. Preserve complete ingredient/allergen documents and the precise scope of every supplier claim. Mark every item `PRELIMINARY_DISCOVERY_MATERIAL — NOT_CE02_ACCEPTED — NOT_CANONICAL`; normalized extracts must link to immutable originals and record transformations.

Stop without substantive reply on unsupported allergen representation, unsolicited price/quotation, sample/payment/purchase offer, commitment/negotiation request, supplier or representative mismatch, unverifiable authority, unrequested/sensitive disclosure, ambiguous SKU, scope/cap breach, expiry or revocation. Preserve the item, record the incident and await Owner direction.

Prohibited: supplier substitution/pool/affiliate/intermediary/additional supplier; RFQ or commercial discussion; supplier approval; sample, purchase, payment, trial, receipt or inspection; professional contact; CE-02 submission/disposition; technical or allergen/safety conclusion; `-01` decision; canonical write; costing; CRO/CHE/MUF or downstream authority.

### 5.5 Owner decision — BRO only

- [ ] `APPROVE` — record as `AUTHORIZE_AS_WRITTEN`
- [ ] `APPROVE_WITH_CONDITIONS` — record as `AUTHORIZE_WITH_RECORDED_CONDITIONS`
- [ ] `DEFER`
- [ ] `REJECT`

| Decision field | Owner entry |
|---|---|
| Decision date/time/timezone | `OWNER_INPUT_REQUIRED` |
| Supplier and representative confirmed | `BLOCKED_PENDING_OWNER_SELECTION` |
| Sender/channel confirmed | `OWNER_INPUT_REQUIRED` |
| Start/expiry confirmed | `OWNER_INPUT_REQUIRED` |
| Confidentiality/retention/recipients confirmed | `OWNER_INPUT_REQUIRED` |
| Incident reporter/revocation authority confirmed | `OWNER_INPUT_REQUIRED` |
| Conditions | `NONE` only when the Owner approves exactly as written. Otherwise list every explicit condition and incorporate it into the effective authorization before execution. Blank or unresolved conditions never constitute approval. |
| Owner name and attestation | `OWNER_INPUT_REQUIRED` |

**Execution readiness:** `NOT_READY — BLOCKED_PENDING_OWNER_SELECTION` and all remaining `OWNER_INPUT_REQUIRED` fields.

## 6. Parallel review and readiness summary

| Product | Ballot | Supplier / representative | Decision state | Execution readiness |
|---|---|---|---|---|
| CRO | `CE03-BUY-CRO-00D` | `BLOCKED_PENDING_OWNER_SELECTION` / `BLOCKED_PENDING_OWNER_SELECTION` | `PENDING_OWNER_DECISION` | `NOT_READY` |
| CHE | `CE03-BUY-CHE-00D` | `BLOCKED_PENDING_OWNER_SELECTION` / `BLOCKED_PENDING_OWNER_SELECTION` | `PENDING_OWNER_DECISION` | `NOT_READY` |
| BRO | `CE03-BUY-BRO-00D` | `BLOCKED_PENDING_OWNER_SELECTION` / `BLOCKED_PENDING_OWNER_SELECTION` | `PENDING_OWNER_DECISION` | `NOT_READY` |

MUF remains `DEFER` and untouched. No Product is execution-ready. The Owner may decide the records independently only after each record names its one supplier, one representative, sender, channel, dates, confidentiality/retention terms, incident authority and revocation authority.

## 7. Validation checklist

- [ ] Exactly three independent Product records and the exact three `-00D` IDs.
- [ ] Each exact approved preference is preserved without converting it into a technical or allergen claim.
- [ ] Supplier and representative remain `BLOCKED_PENDING_OWNER_SELECTION` until the Owner supplies exact identities.
- [ ] One supplier, one named representative, no pool/substitution/affiliate/intermediary/additional supplier.
- [ ] One initial request plus one clarification maximum, or stricter Owner cap.
- [ ] Templates request existing technical documents only and exclude RFQ/pricing/purchase/samples/commercial negotiation.
- [ ] Provenance, preliminary classification, quarantine, separate CE-02 submission/disposition and opinion-type distinction are explicit.
- [ ] All decision blocks remain unsigned and no authorization is represented as granted.
- [ ] MUF remains `DEFER`; CE-02, CE-03 and canonical data remain unchanged.

**Prepared outcome:** `OWNER_REVIEW_PACKAGE_READY — EXECUTION_NOT_AUTHORIZED`
