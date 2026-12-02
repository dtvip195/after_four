# AFTER FOUR — Commercial Professional-Review Dossiers

**Document status:** ACTIVE

**Review state:** `REVIEW_DOSSIERS_READY__NO_REVIEW_COMMISSIONED_OR_PERFORMED`

**Prepared:** 2026-12-03

**Work package:** H — Professional Review and Unresolved Governance

**Authority:** Internal scoping, fail-closed policy and review-package preparation only

**External activity:** `NOT_PERFORMED_NOT_AUTHORIZED`

**Professional conclusions received:** 0 of 7

**Owner engagement decisions recorded:** 0 of 7

## 1. Purpose and controlling boundary

This document gives each current professional-review blocker its own bounded dossier. It determines why the review is needed, the smallest useful factual package, the exact questions, what internal work may continue, and the temporary fail-closed rule while the review is absent.

`REVIEW_DOSSIERS_READY` means only that the scope, questions, evidence envelope and acceptance criteria are ready. It does **not** mean that the prerequisite facts are complete, a reviewer is selected, funding is approved, an engagement exists, a conclusion was received, an Owner policy was decided, a runtime permission exists, an official report may be issued, or an independent review was performed.

The seven dossiers remain independent. A conclusion for one may not close, supply facts to, or authorize another. The two historical `CORE-OD-03/04` Tax/Accounting packages remain `OUT_OF_CURRENT_SCOPE` and are not revived here.

## 2. Dossier index and necessity decision

| Dossier | Dependency / ballot | Exact purpose | Necessity decision | Qualified review discipline | Current state |
|---|---|---|---|---|---|
| `AF-COM-QPI-DOS-03` | `QPI-WS-C02-07` / `CE03-QPI-03` | Customer-custody evidence privacy and records governance | Necessary before policy approval or operational handling of attributable customer-custody evidence; not necessary for synthetic/internal template work | Vietnam Privacy/Legal/Governance and records competence tied to actual data flows | `BLOCKED_PROFESSIONAL_REVIEW` |
| `AF-COM-QPI-DOS-04` | `QPI-WS-C04-06` / `CE03-QPI-04` | Cash discrepancy investigation and consequences | Necessary before adopting materiality, consequence or release rules; not necessary to preserve the current zero-tolerance hold | POS Cash control plus Accounting/Reporting competence | `BLOCKED_PROFESSIONAL_REVIEW` |
| `AF-COM-QPI-DOS-05` | `QPI-WS-C04-07` / `CE03-QPI-05` | Reconciliation sufficiency | Necessary before claiming a reconciliation is authoritative or sufficient | Accounting/reconciliation and systems data-lineage competence | `BLOCKED_PROFESSIONAL_REVIEW` |
| `AF-COM-QPI-DOS-06` | `QPI-WS-C04-08` / `CE03-QPI-06` | Report issuance preconditions and exceptions | Necessary before an authoritative report-issuance policy; not necessary for clearly labelled synthetic/draft analytical work | Accounting/Reporting control and cut-off competence | `BLOCKED_PROFESSIONAL_REVIEW` |
| `AF-COM-QPI-DOS-07` | `QPI-WS-C04-09` / `CE03-QPI-07` | Report/category/purpose/Branch access | Necessary before granting operational read/export/delegation authority where privacy/governance duties apply | Identity/Governance/Privacy; technical authorization input where required | `BLOCKED_PROFESSIONAL_REVIEW` |
| `AF-COM-QPI-DOS-08` | `QPI-WS-C04-10` / `CE03-QPI-08` | Record retention, disposal and hold | Necessary before category-specific retention/disposal policy or deletion automation | Vietnam Legal/Privacy/records and Accounting-record competence appropriate to each class | `BLOCKED_PROFESSIONAL_REVIEW` |
| `AF-COM-QPI-DOS-09` | `QPI-WS-RPT-01` / `CE03-QPI-09` | Cross-midnight allocation by fact type | Necessary before authoritative category-specific allocation; not necessary to preserve distinct timestamps and hold unresolved facts | Accounting cut-off, operational-day and systems data-lineage competence | `BLOCKED_PROFESSIONAL_REVIEW` |

These necessity decisions are bounded internal routing decisions under `AF-COM-DEC-PRF-01` through `AF-COM-DEC-PRF-07`. They are not professional opinions.

## 3. Common commissioning and acceptance envelope

No dossier may be sent or commissioned until the human Owner separately approves the exact corresponding `CE03-QPI-*` ballot with the selected provider, scope, fee/funding limit, delivery date, permitted recipients, confidentiality terms and expiry/revocation conditions.

Every professional engagement, real-data transfer and external commitment remains `REQUIRES_EXTERNAL_AUTHORIZATION`.

Each submitted package must contain only the facts needed by that dossier and must include:

- one immutable manifest listing every file/record, version, date, source owner and SHA-256 digest;
- exact factual scope, Branch, jurisdiction, effective date and intended decision/control;
- an explicit distinction between observed facts, intended design, assumptions, unknowns and conflicts;
- de-identification or minimization unless real data is separately authorized and necessary;
- the requested output, exclusions, reliance conditions, permitted recipients and correction/version route;
- provider identity, current qualification/entitlement evidence appropriate to the exact service, relevant recent experience and primary-authority method;
- conflict disclosure covering employment, management participation, custody/posting, control design, report preparation, implementation, referral, contingent fee, prior authorship and self-review; and
- one independent acceptance reviewer who checks completeness and scope without converting the conclusion into an Owner decision.

A written output is acceptable only when it is dated and signed; binds itself to the exact fact-pack digest; answers every dossier question; distinguishes controlling authority, professional analysis and Owner policy choices; states assumptions, alternatives, limitations, conflicts and residual questions; cites current primary authority where relevant; and makes none of the Owner-reserved decisions. Missing facts, silent scope substitution, stale authority, unsupported assertion, undisclosed conflict or a claim of authority outside the dossier causes rejection or quarantine.

## 4. `AF-COM-QPI-DOS-03` — Customer-custody evidence privacy and records governance

- **Decision record:** `AF-COM-DEC-PRF-01`
- **Dependency / ballot:** `QPI-WS-C02-07` / `CE03-QPI-03`
- **Depends on it:** `WS-C02-07`, CORE-02 evidence-governance closure and `CP3-E03` readiness.

### 4.1 Exact purpose and necessity

The review must determine lawful and defensible handling boundaries for attributable customer-custody evidence: data minimization, purpose, role, flow, access/disclosure, correction/dispute, retention, disposal, hold and incident governance. It is genuinely necessary before AFTER FOUR adopts a policy or operationally handles such evidence. Public-source research and an internal template cannot apply current privacy/legal duties to unknown actual data flows.

### 4.2 Reviewer and smallest useful package

Use a reviewer with current Vietnam personal-data Privacy/Legal/Governance competence tied to actual data flows and records practice. A lawyer credential alone does not establish technical identity, systems or records competence; a technical specialist may supplement but not replace legal/privacy analysis. The control owner or statutory internal assignee must not be presented as independent review without an explicit threat/safeguard assessment.

The smallest useful package is one populated inventory containing: evidence category and fields; data-subject class; purpose and necessity; collection/source and authority basis; controller/processor/recipient roles; storage/transfer path; Branch and jurisdiction; readers and disclosure; correction/dispute route; proposed retention trigger/period; hold/disposal route; incident path; current safeguards; known conflicts; and one de-identified example per materially different flow. Do not include real customer data unless separately authorized and demonstrably necessary.

### 4.3 Exact questions

1. Which roles, purposes and handling conditions apply to each inventoried flow, and which facts remain insufficient?
2. What is the minimum data required for each purpose, and what collection or copying must be prohibited?
3. Which access, disclosure, cross-Branch and third-party transfer constraints apply?
4. What correction, challenge, dispute and incident routes are required?
5. What category-specific retention trigger, hold precedence and defensible disposal constraints apply?
6. Which responsibilities belong to AFTER FOUR policy, an internal personal-data role, a processor/recipient or a future system control?
7. What primary authority, effective date, assumptions, alternatives and limitations support each conclusion?

### 4.4 Independent internal work and provisional policy

Internal work may inventory known categories/purposes using placeholders, define minimization fields, design immutable provenance/correction links, create synthetic tests and identify unresolved roles. Until an accepted conclusion and Owner policy exist: collect no new customer-custody evidence under this dossier; use no real personal data for tests; grant no new access or disclosure; do not infer cross-Branch authority; do not delete or dispose; and quarantine any unexpectedly received material with minimum handling and no downstream use. This is a temporary risk-control boundary, not a lawful-retention conclusion.

**Exit:** complete attributable inventory + authorized `CE03-QPI-03` engagement + accepted scoped conclusion + separate Owner policy. External state remains `NOT_PERFORMED_NOT_AUTHORIZED`.

## 5. `AF-COM-QPI-DOS-04` — Cash discrepancy investigation and consequences

- **Decision record:** `AF-COM-DEC-PRF-02`
- **Dependency / ballot:** `QPI-WS-C04-06` / `CE03-QPI-04`
- **Depends on it:** discrepancy investigation/materiality/consequence policy, CORE-04 reconciliation release and `CP3-E04` readiness.

### 5.1 Exact purpose and necessity

The review must test a complete discrepancy taxonomy and evaluate investigation evidence, waiting states, materiality alternatives, posting/report consequences and release criteria without inventing a tolerance or taking the Owner's disposition decision. It is necessary before AFTER FOUR adopts such rules. It is not needed to keep the existing rule that every nonzero variance is held and escalated.

### 5.2 Reviewer and smallest useful package

Use a reviewer with practical POS Cash-control and Accounting/Reporting competence. The reviewer must not have custody, posting or final disposition responsibility for sampled evidence without recorded safeguards.

The smallest useful package is: confirmed drawer/float facts; intended Cash Session and Operating Day states; proposed discrepancy classes; amount is not the only risk axis; opening, handover, payment, change, count, close, bank and correction scenarios; evidence available per scenario; responsible actors/capabilities; waiting/escalation states; candidate consequence alternatives; report/reconciliation effects; and de-identified examples. Actual events, if ever used, require separate data authority.

### 5.3 Exact questions

1. Is the taxonomy complete across shortage, overage, timing, denomination/change, custody, duplicate/omitted posting, bank mismatch and correction cases?
2. What evidence and segregation are proportionate for each class?
3. Which non-amount factors prevent a simple materiality threshold from being sufficient?
4. When must facts remain held from reconciliation or authoritative reporting?
5. What posting, correction, escalation and consequence alternatives exist without automatic guilt or write-off?
6. What may an Owner decide, what must remain separately executable, and what requires a capability not yet assigned?
7. Which assumptions, limitations and residual policy choices remain?

### 5.4 Independent internal work and provisional policy

Internal work may maintain the zero-actual-operation control design, enumerate scenarios, preserve immutable close/correction links and test state transitions synthetically. Until closure, every nonzero or unexplained variance is `HELD_FROM_AUTHORITATIVE_REPORTING`; no tolerance, write-off, sanction, repayment, correction or release is inferred; Owner-only disposition remains separate from execution; closed totals never reopen.

**Exit:** complete scenario/taxonomy pack + authorized `CE03-QPI-04` engagement + accepted scoped conclusion + separate Owner policy. External state remains `NOT_PERFORMED_NOT_AUTHORIZED`.

## 6. `AF-COM-QPI-DOS-05` — Reconciliation sufficiency

- **Decision record:** `AF-COM-DEC-PRF-03`
- **Dependency / ballot:** `QPI-WS-C04-07` / `CE03-QPI-05`
- **Depends on it:** authoritative reconciliation criteria, `WS-C04-08` prerequisites and `CP3-E04` readiness.

### 6.1 Exact purpose and necessity

The review must determine whether the intended source-to-source reconciliation covers every required fact, lineage break, conflict, correction and timing state. It is genuinely necessary before any reconciliation is labelled complete, authoritative or sufficient. A validator can prove structural consistency but cannot prove that an unknown operational source inventory is complete.

### 6.2 Reviewer and smallest useful package

Use a reviewer with Accounting/reconciliation and systems data-lineage competence. Preparation and final approval should be separated or protected by explicit safeguards.

The smallest useful package is an exact source inventory for Orders, Payments by method, Refunds, cancellations/reversals, Cash Session/Operating Day, bank evidence, corrections and report inputs; authoritative owner and stable IDs; event/record/correction times; join keys; expected totals; missing/duplicate/conflict cases; correction/supersession rules; cut-off; unresolved discrepancy route; and reproducible worked examples. Do not invent an absent system or data source.

### 6.3 Exact questions

1. Is every fact needed for each claimed reconciliation present exactly once with an authoritative owner?
2. Are keys, timing, status and correction chains sufficient to reproduce the result?
3. How must missing, duplicate, late, conflicting, reversed and Unknown facts be classified?
4. Which differences are merely timing and which remain unresolved discrepancies?
5. What completeness and evidence criteria must pass before release?
6. How are failed checks retained, corrected and re-performed without overwriting history?
7. What limitations prevent a reconciliation from supporting a report or other conclusion?

### 6.4 Independent internal work and provisional policy

Internal work may document known source contracts, require stable IDs, model conflict states and use synthetic reconciliation tests. Until closure, any missing source, broken lineage, unresolved conflict, unmatched correction or incomplete discrepancy input makes the reconciliation `INSUFFICIENT__HELD`; no authoritative report precondition is satisfied and absence never becomes zero.

**Exit:** complete real/intended source and exception inventory + accepted `WS-C04-06` input where relevant + authorized `CE03-QPI-05` engagement + accepted conclusion + Owner criteria. External state remains `NOT_PERFORMED_NOT_AUTHORIZED`.

## 7. `AF-COM-QPI-DOS-06` — Report issuance preconditions and exceptions

- **Decision record:** `AF-COM-DEC-PRF-04`
- **Dependency / ballot:** `QPI-WS-C04-08` / `CE03-QPI-06`
- **Depends on it:** authoritative report-issuance preconditions, exception/hold routes and `CP3-E04` readiness.

### 7.1 Exact purpose and necessity

The review must assess which source-completeness, reconciliation, close, cut-off, approval and exception gates are required for each exact report purpose. It is necessary before an authoritative issuance policy is adopted. It is not needed to retain synthetic fixtures or clearly marked internal drafts that carry no official issuance claim.

### 7.2 Reviewer and smallest useful package

Use a reviewer with Accounting/Reporting control, source-completeness and cut-off competence, independent from report production wherever assurance is claimed.

The smallest useful package is a report inventory containing stable report ID/version; purpose and non-purpose; Branch/period; facts and sources; calculation/version; reconciliation dependency; close/cut-off state; preparer/reviewer/issuer; missing/conflict/correction cases; draft/official label; exception/hold path; recipient/access handled separately; and one output example per materially different report. Accepted `WS-C04-07` analysis is a prerequisite.

### 7.3 Exact questions

1. Which exact preconditions must pass for each report and purpose?
2. Which missing, conflict, correction, discrepancy, close or cut-off states require a hold?
3. Which exceptions are reject, wait, qualify or issue-new-version cases?
4. What evidence must bind an issued version to its sources, calculations, period and approvals?
5. How must later corrections preserve the originally issued version?
6. Which claims/labels are permitted for internal draft, provisional and authoritative outputs?
7. Which matters remain Owner issuance decisions or separate reader/export/delivery authorizations?

### 7.4 Independent internal work and provisional policy

Internal work may maintain the read-only analytical model, synthetic tests, deterministic digests and draft templates. Until closure, all outputs are `INTERNAL_DRAFT_NOT_AUTHORITATIVE`; a failed or unknown prerequisite causes a hold; only the Owner may later issue an official report under separate runtime/data authority; issuance grants no read, export, delivery, retention or recipient authority.

**Exit:** exact report inventory + accepted `WS-C04-07` input + authorized `CE03-QPI-06` engagement + accepted conclusion + Owner precondition policy. External state remains `NOT_PERFORMED_NOT_AUTHORIZED`.

## 8. `AF-COM-QPI-DOS-07` — Report/category/purpose/Branch access

- **Decision record:** `AF-COM-DEC-PRF-05`
- **Dependency / ballot:** `QPI-WS-C04-09` / `CE03-QPI-07`
- **Depends on it:** report read/export/delegation policy, `CORE-OD-16B` and `CP3-E04` readiness.

### 8.1 Exact purpose and necessity

The review must test least-privilege access across report, data category, purpose, Branch, recipient, operation and lifecycle. It is genuinely necessary before operational access is granted where privacy/governance duties apply. Authentication, employment title, generic role or report issuance authority does not itself establish access authority.

### 8.2 Reviewer and smallest useful package

Use qualified Identity/Governance/Privacy review, with technical authorization input for enforcement design where needed. No reviewer may approve their own privileged access.

The smallest useful package is a matrix of report/data category; purpose; Branch; subject/sensitivity; proposed actor/recipient; read/export/deliver/admin operation; minimum fields; identity proofing; approval basis; start/expiry/revocation; segregation/conflicts; logging/review; emergency route; and real-data restrictions. Include no named person or real access grant unless separately authorized.

### 8.3 Exact questions

1. What minimum category and operation is necessary for each purpose and Branch?
2. What identity, authorization, segregation and approval evidence is required?
3. Which combinations must always be denied or independently approved?
4. How do start, expiry, transfer, revocation and periodic review work?
5. What logging, alerting and evidence are needed for read, export, delivery and privilege changes?
6. What emergency-access safeguards and post-review are defensible, if any?
7. Which privacy/legal constraints or technical limitations require the Owner to narrow the policy?

### 8.4 Independent internal work and provisional policy

Internal work may design a deny-by-default matrix, purpose/Branch attributes, audit-event requirements and synthetic authorization tests. Until closure, grant no new report/data access, export, delivery or delegation; generic Staff/Owner labels create no implicit reader scope; official issuance and reader access remain separate; no Production authorization change is allowed.

**Exit:** complete attributable access inventory + authorized `CE03-QPI-07` engagement + accepted scoped conclusion + separate Owner access policy and runtime authority. External state remains `NOT_PERFORMED_NOT_AUTHORIZED`.

## 9. `AF-COM-QPI-DOS-08` — Record retention, disposal and hold

- **Decision record:** `AF-COM-DEC-PRF-06`
- **Dependency / ballot:** `QPI-WS-C04-10` / `CE03-QPI-08`
- **Depends on it:** category-specific records policy, `CORE-OD-16F`, disposal authority and `CP3-E04` readiness.

### 9.1 Exact purpose and necessity

The review must determine category-specific retention start events, minimum/maximum constraints, holds, conflicts, disposal method and proof. It is genuinely necessary before AFTER FOUR selects retention periods, disposes of records or automates deletion. A universal period cannot be inferred from one record class, and a temporary no-delete rule is not a compliant long-term schedule.

### 9.2 Reviewer and smallest useful package

Use Vietnam Legal/Privacy/records competence and Accounting-record competence appropriate to the actual classes. More than one specialist may be required; a single credential is not presumed to cover every class.

The smallest useful package is a classified inventory with record class/fields; purpose; owner; subject/sensitivity; source/system/location; legal/contractual/business basis asserted by the facts owner; authoritative version; start event; proposed period; active disputes/holds; correction/supersession; access; disposal method; proof; downstream dependencies; and conflict/precedence cases. The professional tests bases and conflicts; the business owner supplies purpose facts.

### 9.3 Exact questions

1. What record classes and authoritative/copy distinctions exist?
2. What basis and start trigger apply to each class, and what facts are missing?
3. What minimum, maximum or event-driven boundaries apply?
4. Which legal, dispute, investigation, audit or operational holds override disposal?
5. How are corrections, linked versions, backups and derived reports treated?
6. What disposal authority, method, verification and proof are required?
7. What precedence resolves conflicting requirements, and which choices remain Owner policy?

### 9.4 Independent internal work and provisional policy

Internal work may classify known records, model holds and require immutable disposal authorization/proof fields. Until closure, no deletion, purge or disposal automation is authorized; known holds must be preserved; new collection remains minimized; copies must not proliferate; and unexpected records are quarantined. This temporary hold does not claim that indefinite retention is lawful or appropriate.

**Exit:** complete classified inventory + authorized `CE03-QPI-08` engagement + accepted scoped conclusion + Owner records policy + separately authorized implementation. External state remains `NOT_PERFORMED_NOT_AUTHORIZED`.

## 10. `AF-COM-QPI-DOS-09` — Cross-midnight allocation by fact type

- **Decision record:** `AF-COM-DEC-PRF-07`
- **Dependency / ballot:** `QPI-WS-RPT-01` / `CE03-QPI-09`
- **Depends on it:** category-specific cross-midnight allocation, report cut-off rules and `CP3-E04` readiness.

### 10.1 Exact purpose and necessity

The review must evaluate allocation alternatives for each fact type across the ten `SCN-RPT-01..10` scenarios while preserving event, recorded and correction timestamps. It is genuinely necessary before an authoritative allocation rule is adopted. It is not needed to preserve source timestamps or to hold ambiguous facts out of authoritative results.

### 10.2 Reviewer and smallest useful package

Use a reviewer with Accounting cut-off, POS operational-day and systems data-lineage competence. Unsupported management override of cut-off criteria is prohibited.

The smallest useful package is all ten scenarios with fact category; stable source ID; Branch and `+07:00` context; event, recorded, correction and settlement times; Operating Day and close/reopen state; Order/Payment/Refund/cancellation/correction links; candidate allocation alternatives; effect on quantity, revenue, receipt, Cash/bank reconciliation, COGS and report versions; and unresolved assumptions. Use synthetic/de-identified scenarios unless actual-data authority exists.

### 10.3 Exact questions

1. Which timestamp and business event should govern each fact category, and why?
2. How do late posting, close/reopen, correction, Refund, cancellation, shift, settlement and bank timing differ?
3. Which allocation alternatives preserve reconciliation without rewriting source times?
4. How must an original report and a later correction version relate?
5. Which fact types may be allocated differently without creating double counting or omission?
6. What happens when an essential timestamp, state or link is missing or conflicting?
7. Which alternatives and consequences must the Owner decide separately?

### 10.4 Independent internal work and provisional policy

Internal work may preserve separate timestamps, the declared `+07:00` offset, half-open analytical periods and synthetic scenarios. Until closure, no source timestamp is rewritten; no one rule is copied across all fact types; ambiguous cross-midnight facts are `UNRESOLVED_CROSS_MIDNIGHT__HELD_FROM_AUTHORITATIVE_REPORTING`; a later correction must be linked and versioned, never backdated into the original result.

**Exit:** completed ten-scenario pack + authorized `CE03-QPI-09` engagement + accepted scoped conclusion + Owner category-specific allocation policy. External state remains `NOT_PERFORMED_NOT_AUTHORIZED`.

## 11. Campaign and commercial state after dossier preparation

- Seven of seven current professional-review scopes now have independent review-ready internal dossiers.
- Zero prerequisite fact packs are asserted complete merely by this document.
- Zero reviewers/providers are selected, contacted or commissioned; zero fees or funding are approved.
- Zero professional conclusions, compliance opinions or independent-review results exist.
- Every corresponding dependency remains `BLOCKED_PROFESSIONAL_REVIEW` and every external action remains `NOT_PERFORMED_NOT_AUTHORIZED`.
- Internal synthetic/template work may proceed only inside the explicit provisional boundaries above.
- Costing remains 0/52 verified and 0/52 calculable.
- Commercial Milestone A remains `NOT_COMPLETE`.

## 12. Authoritative references

- [Owner Decision Baseline](../architecture/after_four_owner_decision_baseline.md)
- [Milestone A Evidence Intake Workbook §9](../architecture/after_four_milestone_a_evidence_intake_workbook.md#9-nine-qualified-input-packages)
- [CE-03 Owner Authorization Ballot Register](AFTER_FOUR_COMMERCIAL_CE03_OWNER_AUTHORIZATION_BALLOT_REGISTER.md)
- [Official Tax, Packaging and Professional-Qualification Research](AFTER_FOUR_COMMERCIAL_OFFICIAL_TAX_PACKAGING_AND_PROFESSIONAL_QUALIFICATION_RESEARCH.md)
- [External Dependency Closure Register](AFTER_FOUR_COMMERCIAL_EXTERNAL_DEPENDENCY_CLOSURE_REGISTER.csv)
- [Internal Management Reporting Policy](AFTER_FOUR_COMMERCIAL_MANAGEMENT_REPORTING_POLICY.md)
- [First-Branch Operational Control Policy](AFTER_FOUR_COMMERCIAL_OPERATIONAL_CONTROL_POLICY.md)
- [Delegated Decision Register](AFTER_FOUR_COMMERCIAL_DELEGATED_DECISION_REGISTER.csv)

This document is an internal control artifact. It is not legal, privacy, accounting, reporting, records, identity or other professional advice.
