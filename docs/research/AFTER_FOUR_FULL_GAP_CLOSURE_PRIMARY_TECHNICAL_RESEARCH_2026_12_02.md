# AFTER FOUR — Full Gap-Closure Primary Technical Research

**Document status:** PROPOSED

- Prepared and sources accessed: 2026-12-02
- Scope: measurement repeatability and uncertainty, food/beverage trial design, unit conversion, fixed-point financial calculations, invoice/refund replay controls, food-contact packaging evidence and traceability, and related competence/independence criteria
- Result: `INTERNAL_CONTROL_DESIGN_CAN_PROCEED`; physical facts, legal/tax conclusions, qualified protocol design, accredited testing, professional conclusions, and Owner policy choices remain outside this note
- Authorization effect: none; this note does not authorize acquisition, contact, trials, testing, implementation, publication, or external engagement

## 1. Authority, classifications, and limitations

This is research evidence, not legal, tax, accounting, statistical, metrological, sensory, food-safety, laboratory, or engineering advice. It does not approve a Recipe, BOM, trial, supplier, package, laboratory, professional, unit-conversion policy, calculation policy, invoice workflow, refund workflow, or system implementation.

Each finding is classified as one of the following:

- **Official law or regulator text:** official Vietnamese legal or regulator material. Its application still depends on the entity, transaction, product, material, activity, date, transition, and other facts.
- **International standard or official technical guidance:** a standards-body, metrology-body, regulator, or public technical-institute source. It is not represented as Vietnamese law.
- **Industry standard or provider behavior:** a primary industry or service-provider source. It is not represented as law or as the selected AFTER FOUR implementation.
- **Internal policy candidate:** a fail-closed control that AFTER FOUR can design or record internally. It is not an Owner decision unless separately approved.
- **Professional judgment required:** a conclusion that depends on qualified interpretation, study design, evidence evaluation, or application of law/standards to facts.
- **Owner choice required:** a commercial or risk-policy selection reserved to the Owner.

The canonical Vietnamese tax, invoice, VND, food-contact packaging, and regulated-profession source ledger remains [Official Tax, Packaging, and Professional Qualification Research](AFTER_FOUR_COMMERCIAL_OFFICIAL_TAX_PACKAGING_AND_PROFESSIONAL_QUALIFICATION_RESEARCH.md). This note adds technical controls and does not replace that legal-source baseline.

## 2. Executive findings

1. The existing three-independent-conforming-run rule is defensible only as an **internal bounded screening rule**. NIST says sample size depends on the parameter or decision, prior information, variability, desired precision, cost, and chosen risk; therefore three runs alone cannot support an unspecified statistical-assurance claim ([NIST e-Handbook, “Selecting Sample Sizes”](https://www.itl.nist.gov/div898/handbook/ppc/section3/ppc333.htm), official technical guidance; accessed 2026-12-02). This is a research inference, not a new sample-size prescription.
2. A displayed scale division is resolution, not accuracy, calibration, or uncertainty. BIPM defines resolution as the smallest measured-quantity change causing a perceptible indication, defines calibration as a two-step relation involving standards and uncertainty, and defines measurement uncertainty as dispersion attributed to the measurand ([VIM 4.14](https://jcgm.bipm.org/vim/en/4.14.html), [VIM 2.39](https://jcgm.bipm.org/vim/en/2.39.html), and [VIM 2.26](https://jcgm.bipm.org/vim/en/2.26.html); international metrology vocabulary; accessed 2026-12-02).
3. Exact SI conversions, evidence-dependent conversions, decimal arithmetic, rounding, aggregation, publication, correction, payment refund, and retry/idempotency are different controls. The current SI brochure supports coherent unit expression; PostgreSQL `numeric` and Ruby `BigDecimal` provide decimal capabilities; none selects AFTER FOUR's legally or commercially correct calculation policy ([BIPM SI Brochure, ninth edition updated 2026](https://www.bipm.org/en/web/guest/publications/si-brochure), [PostgreSQL 18 numeric types](https://www.postgresql.org/docs/18/datatype-numeric.html), and [Ruby BigDecimal source](https://github.com/ruby/bigdecimal); accessed 2026-12-02).
4. HTTP method semantics do not make a refund or invoice-correction command replay-safe. RFC 9110 defines which standard methods are idempotent and warns against automatically retrying non-idempotent methods without additional knowledge; a current IETF `Idempotency-Key` proposal remains an active Internet-Draft, not a published RFC ([RFC 9110 §9.2.2](https://www.rfc-editor.org/rfc/rfc9110.html#section-9.2.2), June 2022 Standards Track; [draft-ietf-httpapi-idempotency-key-header-09](https://datatracker.ietf.org/doc/html/draft-ietf-httpapi-idempotency-key-header), published 2026-11-21, expires 2027-05-25; accessed 2026-12-02).
5. Packaging closure requires exact-SKU/material/use evidence plus exact laboratory-method/accreditation-scope evidence. ISO describes ISO/IEC 17025:2017 as a competence and valid-results framework for testing, sampling, and calibration, while Vietnam's VILAS program applies ISO/IEC 17025 to laboratory competence; neither a generic accreditation logo nor a directory entry proves competence for an unlisted method/material/analyte ([ISO/IEC 17025 overview](https://www.iso.org/ISO-IEC-17025-testing-and-calibration-laboratories.html) and [Vietnam National Accreditation Bureau VILAS](https://www.boa.gov.vn/en/vilas); accessed 2026-12-02). The last sentence is a conservative evidence inference requiring scope verification.
6. A credential is evidence only for its actual scope and current status. SCA publishes coffee-evaluation methods and professional competencies, but those industry standards do not establish legal, tax, accounting, laboratory, statistical, or engagement-independence competence ([SCA published standards](https://sca.coffee/research/coffee-standards/); accessed 2026-12-02). Independence and conflicts must be checked separately for each deliverable.

## 3. Measurement repeatability, uncertainty, and trial design

### 3.1 Terms that must not be collapsed

| Term | Primary-source meaning | AFTER FOUR boundary |
| --- | --- | --- |
| Repeatability condition | Same measurement procedure, operators, measuring system, operating conditions and location, with replicate measurements on the same or similar objects over a short time ([BIPM VIM 2.20](https://jcgm.bipm.org/vim/en/2.20.html); accessed 2026-12-02). | Call a set “measurement repeatability” only when the recorded conditions establish this definition. A separately prepared beverage can also contain preparation-process variation, not merely instrument repeatability. |
| Intermediate precision condition | Same procedure and location over an extended period, potentially with changed calibrations, operators or measuring systems; the changed and unchanged conditions should be specified ([BIPM VIM 2.22](https://jcgm.bipm.org/vim/en/2.22.html); accessed 2026-12-02). | When days, operators, calibrations or tools vary, record them. Do not silently relabel the result as strict repeatability. |
| Reproducibility condition | Different locations, operators and measuring systems, with replicate measurements on the same or similar objects; changed and unchanged conditions should be specified ([BIPM VIM 2.24](https://jcgm.bipm.org/vim/en/2.24.html); accessed 2026-12-02). | The repository's local trial design does not establish reproducibility unless such a study is actually designed and executed. |
| Resolution | Smallest change causing a perceptible indication; it may depend on noise, friction and the measured value ([BIPM VIM 4.14](https://jcgm.bipm.org/vim/en/4.14.html); accessed 2026-12-02). | A `0.1 g` display is not evidence of `±0.1 g` accuracy, calibration, traceability, or total uncertainty. |
| Calibration | Under specified conditions, establishes relations from standards and their uncertainties to indications and then to measurement results; it is not the same as adjustment or verification ([BIPM VIM 2.39](https://jcgm.bipm.org/vim/en/2.39.html); accessed 2026-12-02). | Record the certificate/result, conditions, date, standard/reference, uncertainty and applicability; do not treat a “check passed” note as a calibration certificate. |
| Measurement uncertainty | A non-negative parameter characterizing dispersion attributed to a measurand, based on the information used; components may be evaluated statistically (Type A) or from other information (Type B) ([BIPM VIM 2.26](https://jcgm.bipm.org/vim/en/2.26.html); accessed 2026-12-02). | Preserve raw observations and instrument/reference information so a qualified reviewer can construct or review an uncertainty evaluation. |

ISO 5725-1:2023 supplies general definitions and a statistical framework for trueness and precision studies on continuous-scale measurement methods under controlled conditions; its official public abstract does not provide the full methods of calculation ([ISO 5725-1:2023 official abstract](https://www.iso.org/standard/69418.html), Edition 2, published 2023-07; accessed 2026-12-02). The full standard is paywalled, so this research does not claim compliance with unreviewed clauses.

### 3.2 Uncertainty evidence

NIST Technical Note 1297 states that a measurement result is complete only when accompanied by a quantitative uncertainty statement; it distinguishes statistically evaluated components from components evaluated by other means ([NIST TN 1297 §2](https://www.nist.gov/pml/nist-technical-note-1297/nist-tn-1297-2-classification-components-uncertainty), 1994 edition; accessed 2026-12-02). NIST lists standard deviation of independent observations, least squares, and ANOVA as Type A methods, and lists prior data, material/instrument knowledge, manufacturer specifications, calibration reports, and reference-data uncertainty as Type B inputs ([NIST TN 1297 §3](https://www.nist.gov/pml/nist-technical-note-1297/nist-tn-1297-3-type-evaluation-standard-uncertainty) and [§4](https://www.nist.gov/pml/nist-technical-note-1297/nist-tn-1297-4-type-b-evaluation-standard-uncertainty); accessed 2026-12-02).

The NIST reporting page asks for the combined or expanded uncertainty, coverage factor where relevant, uncertainty components, and how each component was evaluated, but NIST labels that web page “no longer being updated” and potentially out of date ([NIST TN 1297 §7](https://www.nist.gov/pml/nist-technical-note-1297/nist-tn-1297-7-reporting-uncertainty); accessed 2026-12-02). Treat it as transparent technical guidance, not current Vietnamese law or a mandatory commercial-trial format.

### 3.3 Trial-design controls that can be prepared internally

NIST identifies operator, time and room temperature as example nuisance factors and recommends blocking controllable nuisance factors and randomizing remaining nuisance effects; replication is separate from randomization and blocking ([NIST randomized block designs](https://www.itl.nist.gov/div898/handbook/pri/section3/pri332.htm) and [DOE glossary](https://www.itl.nist.gov/div898/handbook/pri/section7/pri7.htm); accessed 2026-12-02). These are official technical-design concepts, not a prescribed café protocol.

The following are **internal policy candidates** that can be added to blank evidence records without conducting a trial or selecting acceptance limits:

- immutable protocol version, study objective, Product/Variant/Recipe candidate, response/measurand definition and unit;
- predeclared factors, factor levels, nuisance factors, blocking/randomization rule and run order;
- ingredient and packaging SKU, lot/batch, storage state, operator, date/time, location and environmental observations;
- equipment and instrument identity, resolution, range, check/calibration evidence, uncertainty information and use conditions;
- complete raw readings, intermediate calculations, outputs, losses, sensory observations, deviations, failed/excluded runs, exclusion rationale, and disposition;
- separation of instrument repeat measurements from independently prepared runs;
- a sample-size rationale tied to the objective, variability, precision and decision risk, with no automatic inference that three runs provide statistical assurance; and
- a signed conflict/role record separating trial execution, evidence review and Owner disposition where independence is required by internal policy.

Codex CAC/GL 50-2004 discusses lot/consignment sampling, representativeness, homogeneity, sampling error, acceptance risks and sampling reports for food-compliance sampling ([Codex General Guidelines on Sampling CAC/GL 50-2004](https://www.fao.org/uploads/media/Codex_2004_sampling_CAC_GL_50.pdf); accessed 2026-12-02). Its scope does not make it a Recipe-development sample-size rule; use it only as background for defining the population, characteristic, risk and evidence chain.

### 3.4 What remains externally or professionally blocked

- The statistical estimand, minimum detectable difference, confidence/coverage target, consumer/producer risk and sample-size calculation require qualified study-design judgment plus the Owner's decision-risk tolerance; the sources do not select those values ([NIST sample-size guidance](https://www.itl.nist.gov/div898/handbook/ppc/section3/ppc333.htm); accessed 2026-12-02).
- Measurement tolerances and pass/fail rules require the intended commercial use, equipment capability, Recipe/process variability and consequence of error. A scale's display division cannot supply those facts ([BIPM VIM 4.14](https://jcgm.bipm.org/vim/en/4.14.html) and [VIM 2.26](https://jcgm.bipm.org/vim/en/2.26.html); accessed 2026-12-02).
- Sensory protocol selection and assessor competence remain professional/Owner questions. SCA publishes `SCA-102` through `SCA-105` and `SCA-710`, but the public list alone does not prove a particular assessor's current credential, scope, independence, or suitability for an AFTER FOUR Product decision ([SCA standards](https://sca.coffee/research/coffee-standards/); accessed 2026-12-02).

## 4. Units, fixed-point calculation, invoice/correction/refund replay

### 4.1 Unit semantics

The BIPM's current SI publication is the ninth edition, updated in 2026, with a stable DOI; it is the primary source for SI units, quantity values and decimal multiples/submultiples ([BIPM SI Brochure](https://www.bipm.org/en/web/guest/publications/si-brochure), DOI [10.59161/AUEZ1291](https://doi.org/10.59161/AUEZ1291); accessed 2026-12-02). UCUM 2.2, dated 2024-06-17, is designed for unambiguous machine communication of quantities and units ([UCUM specification](https://ucum.org/ucum); accessed 2026-12-02); it is an internal implementation candidate, not law or an approved dependency.

**Internal policy candidate:** maintain a versioned unit registry that permits only declared exact conversions within the same quantity kind. Each accepted conversion should retain source unit, target unit, exact factor, factor source/version, input value/scale, output value/scale and policy version. Mass-to-volume, count-to-mass, pack-to-piece, usable-yield and density conversions must remain blocked until exact-product evidence states the relationship and conditions. SI/UCUM semantics do not supply product density, pack count, drained weight, waste or Recipe yield ([BIPM SI Brochure](https://www.bipm.org/en/web/guest/publications/si-brochure) and [UCUM 2.2](https://ucum.org/ucum); accessed 2026-12-02).

### 4.2 Decimal arithmetic is a capability, not a policy

Ruby's maintained `BigDecimal` project describes an arbitrary-precision decimal floating-point number class ([Ruby BigDecimal](https://github.com/ruby/bigdecimal); accessed 2026-12-02). PostgreSQL 18 documents `numeric`/`decimal` as exact, selectable-precision types, but also documents that a declared column scale coerces and rounds values on storage and that `numeric` tie values round away from zero ([PostgreSQL 18 numeric types](https://www.postgresql.org/docs/18/datatype-numeric.html); accessed 2026-12-02). These sources support an implementation feasibility claim only; they do not select a lawful VND, VAT, invoice, refund, margin, reporting, or publication rule.

**Internal engineering gaps that can be closed after Owner and qualified-policy inputs exist:**

- one versioned calculation contract per boundary: input/storage scale, intermediate precision, rounding mode, rounding boundary, aggregation order, displayed/published scale and residual allocation;
- explicit prevention or testing of unintended PostgreSQL scale coercion before the approved boundary;
- golden vectors spanning positive/negative values, exact ties, mixed rates, discounts, split tenders, partial/full correction, partial/full refund, reversals and aggregation-order differences;
- parity tests across Ruby, PostgreSQL, serialization, exports and any external invoice/payment adapter; and
- immutable retention of unrounded basis, rounded result, residual, currency, policy version, operation type and source-event lineage.

The canonical Vietnam note remains controlling for the distinction between transaction calculation and financial-statement publication rounding; this technical research supplies no legal rounding conclusion ([Official Tax, Packaging, and Professional Qualification Research §3](AFTER_FOUR_COMMERCIAL_OFFICIAL_TAX_PACKAGING_AND_PROFESSIONAL_QUALIFICATION_RESEARCH.md#3-core-od-0304-tax-invoice-vnd-rounding-aggregation-correction-and-publication)).

### 4.3 Replay and idempotency

RFC 9110 defines idempotence by intended server effect for multiple identical requests and identifies standard `PUT`, `DELETE` and safe methods as idempotent; it says a client should not automatically retry a non-idempotent method without knowing the semantics are idempotent or detecting that the original was not applied ([RFC 9110 §9.2.2](https://www.rfc-editor.org/rfc/rfc9110.html#section-9.2.2), June 2022; accessed 2026-12-02).

The IETF HTTPAPI working group's version `-09` draft proposes unique keys, prohibits reuse with a different payload, allows a request fingerprint, calls for documented expiry, and distinguishes completed retry, concurrent request and payload-conflict handling ([active Internet-Draft](https://datatracker.ietf.org/doc/html/draft-ietf-httpapi-idempotency-key-header), published 2026-11-21; accessed 2026-12-02). Because it is an expiring Internet-Draft, it is non-final technical input, not a standard or legal rule.

Provider behavior is not uniform. Square's current refund endpoint requires an idempotency key and amount/currency, and its general guidance returns the first successful response for a same-key/same-request payment retry while warning behavior can vary by API ([Square RefundPayment, API version 2026-11-18](https://developer.squareup.com/reference/square/refunds-api/refund-payment) and [Square idempotency guidance](https://developer.squareup.com/docs/build-basics/common-api-patterns/idempotency); accessed 2026-12-02). Stripe API v1 retains the first result after execution begins, including `500` results, permits pruning after at least 24 hours, rejects parameter mismatch, and does not save results for pre-execution validation or concurrent conflict ([Stripe idempotent requests](https://docs.stripe.com/api/idempotent_requests); accessed 2026-12-02). These are provider-specific examples, not selected AFTER FOUR contracts.

**Internal policy candidate for each externally consequential command:**

1. Bind a unique operation ID/key to an immutable canonical request fingerprint, actor/authority, organization/branch scope, original order/invoice/payment reference, operation type, amount, currency, unrounded basis, calculation-policy version and adapter/provider.
2. Persist `received`, `in_progress`, terminal result, external reference, attempts, timestamps and failure classification transactionally with the local command boundary.
3. Same key and same fingerprint returns a result consistent with the original intent; same key with a different fingerprint fails closed; concurrent/in-progress, timeout, validation failure, external unknown-state, terminal failure and expiry each require explicit behavior.
4. Never infer safe replay solely from HTTP method, provider key retention or a client timeout. Reconcile provider state before a retry where the external outcome is unknown.
5. Keep invoice correction/replacement lineage separate from payment-refund lineage and accounting/tax reporting. Technical deduplication does not determine statutory correction treatment.

If JSON is used to fingerprint exact decimal requests, RFC 8785 provides a repeatable canonical form but constrains JSON numeric data to IEEE 754 double precision and recommends strings when higher precision or longer integers are required ([RFC 8785](https://www.rfc-editor.org/rfc/rfc8785.html), Informational, June 2020; accessed 2026-12-02). Therefore an exact-decimal fingerprint schema must define the value and scale representation explicitly; JCS is an optional candidate, not an approved requirement.

**Still blocked:** key lifetime, legal retention, statutory correction sequence, provider contract, retry authority, reconciliation window and final rounding/aggregation policy require actual provider/entity/transaction facts, qualified conclusions and Owner decisions. No source above converts a payment refund into an invoice or VAT correction.

## 5. Food-contact packaging evidence, traceability, and laboratory competence

### 5.1 Vietnam source-state revalidation

The official Gazette text of Resolution 15/2026/NQ-CP, dated and effective 2026-04-06, suspends Decree 46/2026 and Resolution 66.13/2026 until amended food-safety legislation and its implementing decree take effect and states that Decree 15/2018 and its implementing guidance continue during the suspension ([official Gazette PDF](https://congbaocdn.chinhphu.vn/180507251028987904/2026/4/22/469344-1776837714_v1_1776849804_signed.pdf); accessed 2026-12-02). This records the source text, not a conclusion about how the transition applies to an AFTER FOUR SKU or activity.

The Ministry of Health's Circular 27/2026/TT-BYT is effective 2026-07-01 and its appendix associates synthetic-resin direct-food-contact packaging with `QCVN 12-1:2011/BYT` and Decree 15 Article 4 self-declaration; the instrument also says amended, replaced or newly issued referenced texts control ([official Circular 27 PDF](https://datafiles.chinhphu.vn/cpp/files/vbpq/2026/7/27-byt.signed.pdf); accessed 2026-12-02). It does not classify paper, coated paper, composites, inks, adhesives, lids or any exact AFTER FOUR candidate without material and product facts.

The detailed legal-source baseline, including Food Safety Law Article 18, other QCVN material families, declarations, labels, and unresolved transition questions, remains in the [canonical commercial research note §4](AFTER_FOUR_COMMERCIAL_OFFICIAL_TAX_PACKAGING_AND_PROFESSIONAL_QUALIFICATION_RESEARCH.md#4-food-contact-packaging-evidence-package). A qualified Vietnamese reviewer must confirm the controlling law and exact classification on the decision date.

### 5.2 Exact evidence linkage

ISO states that ISO/IEC 17025:2017 is for organizations performing testing, sampling or calibration and is intended to demonstrate competence and valid results ([ISO public overview](https://www.iso.org/ISO-IEC-17025-testing-and-calibration-laboratories.html); accessed 2026-12-02). Vietnam's National Accreditation Bureau states that VILAS applies ISO/IEC 17025 to assess testing/calibration laboratory competence and provides an official laboratory search ([VILAS](https://www.boa.gov.vn/en/vilas); accessed 2026-12-02). The public overview is not the full paywalled ISO standard, and a laboratory name or scheme membership must not be treated as proof that the exact required method is within a current accredited scope.

**Internal packaging-evidence record candidate:** link all of the following without substitution:

- exact manufacturer, legal supplier, product name, SKU/model, production site, component/layer construction, lot/batch, purchase/receipt record and source-file checksum;
- exact food/beverage type and relevant characteristics, temperature, time, fill/storage/reheat/freezing conditions, single/repeated use and supplier restrictions;
- declaration/certificate/report identity, declarant, issue/effective/expiry dates, exact SKU and manufacturer match, applicable legal/QCVN classification and qualified rationale;
- test sample identity and sampling chain, component/layer, method and version, analyte, simulant/extraction medium, temperature, duration, result, limit, uncertainty and conformity decision rule;
- laboratory legal identity, issuing location, current accreditation/designation, exact accredited scope and validity on the test date; and
- source label/instructions, traceability markings, storage/transport conditions, change-control trigger and disposition.

GS1's ratified Global Traceability Standard 2.0 (August 2017) supplies a sector-neutral framework for interoperable traceability, including identification, critical tracking events, data recording, sharing, roles and responsibilities; it expressly permits sector/regional extensions for regulatory requirements ([GS1 Global Traceability Standard](https://ref.gs1.org/standards/global-traceability/); accessed 2026-12-02). GS1 is an optional internal data-model reference, not Vietnamese law and not evidence that a supplier or package complies.

### 5.3 Separation of evidence purposes

| Evidence | What it may support | What it cannot prove alone |
| --- | --- | --- |
| Declaration or legal dossier | Evidence for the exact product/legal route identified in the dossier, subject to qualified review of status and scope ([Vietnam legal baseline](AFTER_FOUR_COMMERCIAL_OFFICIAL_TAX_PACKAGING_AND_PROFESSIONAL_QUALIFICATION_RESEARCH.md#4-food-contact-packaging-evidence-package)). | Physical fit, leak resistance, usable capacity, operational durability, current supplier identity, price, MOQ, landed cost or gross margin. |
| Laboratory report | Results for the identified sample, method and conditions, subject to report validity and scope ([ISO/IEC 17025 overview](https://www.iso.org/ISO-IEC-17025-testing-and-calibration-laboratories.html); accessed 2026-12-02). | Untested layers/components, different SKU or manufacturer, conditions outside the test envelope, or future changed materials. |
| VILAS/other accreditation | Competence within the current accredited scope that must be inspected ([VILAS](https://www.boa.gov.vn/en/vilas); accessed 2026-12-02). | Universal competence, legal classification, supplier approval, or independence from an undisclosed conflict. |
| Local three-unit screen | Bounded physical observations under the preregistered internal conditions. | Statistical assurance, migration compliance, accredited test results, lot-wide conformity or a qualified legal conclusion. |
| GS1-style traceability fields | Structured identity/event/relationship capture for interoperability ([GS1 GTS 2.0](https://ref.gs1.org/standards/global-traceability/); accessed 2026-12-02). | Compliance, safety, truth of supplier evidence or adoption by counterparties. |

## 6. Competence and independence criteria

The regulated accounting, audit, legal, privacy and governance source ledger is already recorded in [Official Tax, Packaging, and Professional Qualification Research §5](AFTER_FOUR_COMMERCIAL_OFFICIAL_TAX_PACKAGING_AND_PROFESSIONAL_QUALIFICATION_RESEARCH.md#5-professional-competence-registration-and-independence). This note adds technical acceptance criteria without changing that ledger.

| Deliverable | Primary evidence to verify | Internal acceptance criterion | Remaining limitation |
| --- | --- | --- | --- |
| Measurement/uncertainty review | Relevant metrology/statistics education and experience; evidence of uncertainty-budget and method-review work aligned to BIPM/NIST concepts ([BIPM VIM](https://jcgm.bipm.org/vim/en/) and [NIST TN 1297](https://www.nist.gov/publications/guidelines-evaluating-and-expressing-uncertainty-nist-measurement-results-1994-edition); accessed 2026-12-02). | Named person, current CV/evidence, exact scope, method, deliverable, assumptions, signed conflict statement, and reviewer separate from evidence fabrication/approval. | Public sources do not identify a Vietnam-mandated credential for AFTER FOUR's internal beverage screening; legal applicability requires qualified advice. |
| Trial/statistical design | Demonstrated DOE/sample-size competence relevant to the response and decision, using documented objectives, nuisance-factor handling and risk ([NIST DOE blocking](https://www.itl.nist.gov/div898/handbook/pri/section3/pri332.htm) and [sample size](https://www.itl.nist.gov/div898/handbook/ppc/section3/ppc333.htm); accessed 2026-12-02). | Predeclared protocol, estimand, design, sample-size rationale, analysis and limitations; no retrospective threshold selection. | Qualification evidence does not select Owner risk tolerance or commercial acceptance. |
| Coffee sensory assessment | Current credential/status and experience relevant to the selected SCA method or another justified method; SCA lists assessment standards and evaluator competencies ([SCA standards](https://sca.coffee/research/coffee-standards/); accessed 2026-12-02). | Exact method/version, assessor identity, calibration/training evidence, conflicts, blinding/order where applicable, raw forms and bounded conclusion. | SCA evidence is industry competence evidence, not law, Recipe approval, laboratory accreditation, or independence by itself. |
| Food-contact laboratory testing | Current laboratory identity, report-issuing site, ISO/IEC 17025/VILAS or other accepted accreditation, and exact scope covering the material, method and analyte ([ISO overview](https://www.iso.org/ISO-IEC-17025-testing-and-calibration-laboratories.html) and [VILAS](https://www.boa.gov.vn/en/vilas); accessed 2026-12-02). | Verify scope and validity directly in the official directory/certificate; require sample/method/condition/report linkage and conflict/impartiality evidence. | Eligibility for a specific Vietnamese declaration or regulatory route remains a qualified legal/regulatory question. |
| Packaging legal/classification review | Current Vietnamese entitlement where legal services are provided, plus direct food-contact/material/classification experience, using the official legal corpus in the canonical note ([professional source ledger](AFTER_FOUR_COMMERCIAL_OFFICIAL_TAX_PACKAGING_AND_PROFESSIONAL_QUALIFICATION_RESEARCH.md#5-professional-competence-registration-and-independence)). | Article-level dated opinion tied to exact SKU, construction, entity, activity, use and transition; assumptions and unresolved facts stated. | Credential alone does not establish laboratory, chemical, trial, commercial or accounting competence. |

For every role, independence is a separate check: financial/ownership relationships, prior design or advocacy, supplier/laboratory/referral relationships, contingent fees, self-review, access to unpublished facts, and organizational reporting lines should be declared and evaluated. This is an **internal policy candidate**; whether a statutory independence rule applies depends on the profession and engagement and requires qualified interpretation.

## 7. Gap-closure routing

### 7.1 Internally achievable without inventing external facts

| Internal work item | Safe current output | Required boundary |
| --- | --- | --- |
| Trial evidence schema | Add the fields in §3.3 to blank templates; define versioning, immutability, deviation and failed-run retention. | Do not select thresholds, claim statistical power, execute a trial or call three runs assurance. |
| Measurement register | Record instrument identity, resolution, range, calibration/check evidence and uncertainty placeholders. | Do not convert display division into accuracy or fabricate calibration/uncertainty. |
| Unit registry design | Define quantity kinds, exact conversion factors, provenance and blocked evidence-dependent conversions. | Do not infer density, count, yield, waste or pack conversion. |
| Calculation contract/test design | Prepare schemas and boundary/golden-vector matrices for scales, rounding, aggregation, corrections and refunds. | Values and legal policies remain blank until qualified/Owner decisions. |
| Replay state machine design | Define key/fingerprint/result/conflict/in-progress/unknown-state records and adapter-specific reconciliation hooks. | No external call or provider assumption; no claim that idempotency resolves invoice/VAT law. |
| Packaging evidence index | Prepare exact-SKU/material/use/report/lab-scope/lot/change-control fields and fail-closed admission checks. | Do not approve a candidate or fill absent supplier/lab facts. |
| Qualification dossier template | Record person/firm, credential/status, scope, evidence, conflicts, deliverable, assumptions and conclusion limits. | Do not name an unverified person “qualified” or “independent.” |

### 7.2 Externally blocked or professionally reserved

- actual Ingredient, package, equipment, supplier, lot, purchase, price, freight, tax and physical-availability evidence;
- physical measurements, preparation runs, sensory observations, migration/testing samples and laboratory results;
- the intended statistical claim, sample size, tolerances, uncertainty model and conformity decision rule;
- exact packaging construction, intended-use envelope, Vietnamese material/QCVN/declaration classification and transition analysis;
- current laboratory designation/accreditation scope for the exact test and report-issuing site;
- entity-specific VAT, invoice, correction, refund, VND rounding, aggregation, accounting and publication conclusions;
- external payment/invoice provider selection, contract, retention/replay behavior and production credentials;
- engaged-professional identity, entitlement, current status, exact competence, conflicts and signed conclusion; and
- Owner selections of commercial risk, acceptance thresholds, calculation policy, external engagement and implementation authority.

No public source can fill these facts. They must remain `MISSING_INPUT`, `QUALIFIED_PROFESSIONAL_REQUIRED`, `OWNER_DECISION_REQUIRED`, or `EXTERNAL_AUTHORIZATION_REQUIRED` as applicable.

## 8. Source register and currency

All URLs below were accessed 2026-12-02.

| Source | Publication/version/effective date visible from primary source | Authority and limitation |
| --- | --- | --- |
| [BIPM/JCGM International Vocabulary of Metrology](https://jcgm.bipm.org/vim/en/) | VIM3 online annotated entries; site identifies its update history | International metrology vocabulary; not Vietnam law and not a café acceptance specification. |
| [BIPM SI Brochure](https://www.bipm.org/en/web/guest/publications/si-brochure) | Ninth edition (2019), updated 2026; DOI `10.59161/AUEZ1291` | Primary international SI source; does not provide product-dependent conversions. |
| [NIST Technical Note 1297](https://www.nist.gov/publications/guidelines-evaluating-and-expressing-uncertainty-nist-measurement-results-1994-edition) | 1994 edition; individual web pages carry NIST's maintenance/out-of-date caveat | Official technical guidance; not a current legal or mandatory trial standard. |
| [NIST/SEMATECH e-Handbook](https://www.itl.nist.gov/div898/handbook/) | Official online handbook; individual cited pages expose no reliable publication date | Official technical/statistical guidance; not a prescribed AFTER FOUR study. |
| [ISO 5725-1:2023](https://www.iso.org/standard/69418.html) | Edition 2, published 2023-07 | Only the public abstract was reviewed; no claim of full-standard compliance. |
| [Codex CAC/GL 50-2004](https://www.fao.org/uploads/media/Codex_2004_sampling_CAC_GL_50.pdf) | 2004 | Food-compliance sampling guidance; not a Recipe-development sample-size mandate. |
| [UCUM](https://ucum.org/ucum) | Version 2.2, 2024-06-17 | Machine unit-code specification; optional internal candidate, not law. |
| [Ruby BigDecimal](https://github.com/ruby/bigdecimal) | Maintained primary project source; version selection remains repository-specific | Decimal arithmetic capability only. |
| [PostgreSQL 18 numeric types](https://www.postgresql.org/docs/18/datatype-numeric.html) | PostgreSQL major-version 18 documentation | Database behavior; not an approved monetary policy. |
| [RFC 9110](https://www.rfc-editor.org/rfc/rfc9110.html) | Standards Track, June 2022 | HTTP semantics; does not make business commands safe by itself. |
| [Idempotency-Key draft `-09`](https://datatracker.ietf.org/doc/html/draft-ietf-httpapi-idempotency-key-header) | Active Internet-Draft, published 2026-11-21, expires 2027-05-25 | Non-final working-group proposal; not an RFC. |
| [RFC 8785](https://www.rfc-editor.org/rfc/rfc8785.html) | Informational, June 2020 | Optional JSON canonicalization; numeric constraints require explicit exact-decimal design. |
| [Square RefundPayment](https://developer.squareup.com/reference/square/refunds-api/refund-payment) | API version 2026-11-18 | Provider-specific example; no provider selection or production assurance. |
| [Stripe idempotent requests](https://docs.stripe.com/api/idempotent_requests) | Live provider documentation accessed 2026-12-02 | Provider-specific behavior; retention and failure semantics can change by API version. |
| [Resolution 15/2026/NQ-CP official Gazette PDF](https://congbaocdn.chinhphu.vn/180507251028987904/2026/4/22/469344-1776837714_v1_1776849804_signed.pdf) | Dated and effective 2026-04-06 | Official Vietnamese legal text; application and later-law check require qualified advice. |
| [Circular 27/2026/TT-BYT official PDF](https://datafiles.chinhphu.vn/cpp/files/vbpq/2026/7/27-byt.signed.pdf) | Effective 2026-07-01 | Official Vietnamese regulator text; exact product/material classification remains fact-specific. |
| [ISO/IEC 17025 public overview](https://www.iso.org/ISO-IEC-17025-testing-and-calibration-laboratories.html) | Current standard identified as ISO/IEC 17025:2017 | Public overview only; full standard is not reproduced or claimed reviewed. |
| [Vietnam National Accreditation Bureau VILAS](https://www.boa.gov.vn/en/vilas) | Live scheme and directory information accessed 2026-12-02 | Official accreditation source; exact scope/current status must be checked for the selected lab and method. |
| [GS1 Global Traceability Standard](https://ref.gs1.org/standards/global-traceability/) | Version 2.0, ratified August 2017 | Industry interoperability standard; not Vietnam law or supplier evidence. |
| [SCA Coffee Standards](https://sca.coffee/research/coffee-standards/) | Live published-standards register accessed 2026-12-02 | Industry standards/competencies; not legal, laboratory, accounting or independence proof. |

## 9. Research conclusion

The repository can safely strengthen blank schemas, invariants, blocked-state logic and future test matrices now. It cannot convert three runs into statistical assurance, a display division into accuracy, decimal types into an approved rounding rule, an idempotency key into statutory correction treatment, a generic package claim into exact-SKU compliance, a laboratory logo into exact-method competence, or a credential into engagement-specific competence and independence. Those boundaries must remain explicit until actual evidence, qualified conclusions and Owner decisions exist.
