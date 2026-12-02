# AFTER FOUR — Commercial foundation and validation status

**Document status:** CANONICAL

**Governance state:** Canonical commercial status summary

**Owner:** Commercial validation workstream; Owner decisions remain controlled by the [Owner Decision Baseline](../architecture/after_four_owner_decision_baseline.md)

**Last reconciled:** 2026-12-02 five-Owner-approval recording and two-row packaging specification from `development` / `a94ecb96578bb35050cda207443c910b4a11c573`

**Authority boundary:** Evidence and decision routing only; no procurement, external contact, price publication, implementation, or production authority

## Current verdict

| Boundary | Current state | Controlling source |
|---|---|---|
| Phase 1 documentation | `PHASE_1_COMPLETE`; Owner acceptance is `ACCEPTED_DOCUMENTATION_ONLY` | [COMM-P1-ACCEPT-01](AFTER_FOUR_COMMERCIAL_PHASE_1_OWNER_ACCEPTANCE_DECISION.md) |
| Phase 2 internal validation | `INTERNAL_REBASELINE_COMPLETE_EXTERNAL_DEPENDENCIES_REMAIN` | [Execution manifest](AFTER_FOUR_COMMERCIAL_WORKSTREAM_03_EXECUTION_MANIFEST.md) and [primary-source inventory](AFTER_FOUR_COMMERCIAL_PROGRAM_PRIMARY_SOURCE_INVENTORY.md) |
| Milestone A | `NOT_COMPLETE_EXTERNAL_EVIDENCE_AND_OWNER_ACTION_REMAIN` | [Owner Decision Baseline](../architecture/after_four_owner_decision_baseline.md) and the 23-row dependency register |
| Real costs and margins | `NOT_ESTABLISHED` | Read-only validator and canonical commercial CSV inputs |
| Procurement or evidence collection | `NOT_AUTHORIZED_BY_THIS_REPORT` | Applicable CE-02/CE-03 authorization package and exact Owner decision |
| Statutory accounting, tax and invoice scope | `OUT_OF_CURRENT_APPLICATION_AND_COMMERCIAL_MILESTONE_SCOPE` | 2026-12-02 Owner scope re-baseline |

Phase 1 acceptance is documentation/governance acceptance only. The internal re-baseline is complete, but Commercial Milestone A remains incomplete because Owner-reserved specifications, physical/procurement evidence, accepted canonical cost inputs and independent review are absent. Professional conclusions retained for separate privacy, cash, records and report-governance purposes do not become Commercial costing evidence. No report or passing validator converts missing evidence into a commercial fact.

## 2026-12-02 scope re-baseline

`COMMERCIAL_SCOPE_REBASELINE_2026_12_02`

The Owner confirmed that AFTER FOUR is an operational POS and internal business-management system, not professional accounting software. Legal-entity management, tax calculation or filing, invoice/e-invoice workflows, general ledger, statutory accounting and professional accounting workflows are outside current application scope. Historical `CORE-OD-03/04`, `QPI-01/02` and related research remain traceable, but their professional conclusions are `OUT_OF_CURRENT_SCOPE` and no longer block current Commercial Milestone A or management unit-economics readiness.

This reclassification removes no factual-evidence gate. Recipe/BOM, exact Ingredient or BUY specifications, actual price evidence, conversion, measured yield/waste, batch allocation, both channel-packaging inputs, R04/R05 evidence, evidence acceptance and independent review remain required where applicable. The 43,000 VND first-slice price remains a candidate input, not an approved or verified selling price.

The previous state was `MILESTONE_A_NOT_COMPLETE_BUT_ALL_INTERNAL_WORK_CLOSED`, with all 22 historical rows treated as current blockers and nine as professional-review blockers. The re-baseline adds the previously missing `MGMT-REPORTING-DATA` dependency, producing 23 rows: 21 remain in current scope, seven retain professional-review classification only for their separate non-costing purpose, and two preserved `CORE-OD-03/04` rows are `OUT_OF_CURRENT_SCOPE`. This is a scope correction, not Milestone completion.

## Management-reporting semantics

These definitions are current internal management semantics only:

| Metric | Calculation and evidence rule |
|---|---|
| Gross sales | Sum of completed-Order selling amounts before discounts. Cancelled Orders never completed contribute zero unless a prior recognition must be explicitly reversed. |
| Discounts | Discounts attached to completed Orders, counted once. |
| Refunds | Post-completion refunded amounts, counted once against the original recognized sale. |
| Cancellation reversals | Only amounts previously recognized and then explicitly reversed; cancellation count alone is not a monetary deduction. |
| Net sales | `gross sales - discounts - refunds - cancellation reversals`. |
| Completed/cancelled Order count | Counts by terminal Order outcome; they do not substitute for monetary facts. |
| Average Order value | `net sales / completed Order count`; unavailable when the denominator is zero. |
| Cash/bank-transfer receipts | Successful receipt facts by method. They are cash-flow evidence, not revenue recognition. |
| Unreconciled Payment difference | `cash receipts + bank-transfer receipts - net sales`; it is an exception signal, not profit. |
| COGS | Evidence-backed direct Ingredient or BUY-finished cost plus channel packaging, with conversion, measured yield/waste/loss and allocation applied exactly once. |
| Gross profit | `net sales - COGS`. |
| Operating Expenses | Attributable internal management Expenses for the period; unknown inputs remain missing rather than zero. |
| Estimated net operating profit | `gross profit - Operating Expenses`; always an internal management figure/estimate, never audited, statutory or after-tax profit. |
| Gross/operating margin | Corresponding profit divided by net sales; unavailable when net sales is zero or a required input is missing. |
| Breakdowns/trends | The same recognized facts grouped by Product, category, channel and time period; grouping must not duplicate the base transaction. |

Calculations preserve exact decimal values through intermediate management arithmetic. Formal customer-facing VND publication, statutory tax/invoice treatment and general-ledger posting remain outside this scope. Any provisional input forces `INTERNAL_MANAGEMENT_ESTIMATE`; a missing required input forces `MISSING_INPUT` and blank dependent profit/margin outputs. Illustrative test values are synthetic and are not AFTER FOUR business results.

## Blocker reconciliation and first slice

The 23-row register is the single consolidated action register; its current classifications are:

| Dependency family | Rows | Current classification and effect |
|---|---:|---|
| R04/R05 | 2 | `EXTERNAL_EVIDENCE_REQUIRED`; blocks first-slice Recipe validation and relevant MAKE costing. |
| MAKE Recipe/BOM | 1 | `EXTERNAL_EVIDENCE_REQUIRED`; blocks all 48 MAKE costs, including first slice. |
| BUY specifications/procurement | 4 | `OWNER_DEFERRED_SPECIFICATION`; a future new complete specification decision and separately authorized supplier/procurement evidence are required; does not block the MAKE first slice. |
| Packaging | 3 | Internal functional requirements are proposed for the first two rows, but one `OWNER_DECISION_REQUIRED` acquisition gate plus two `EXTERNAL_EVIDENCE_REQUIRED` fit/commercial gates remain; blocks both first-slice channels and affected costing. |
| `CORE-OD-03/04` professional conclusions | 2 | `OUT_OF_CURRENT_SCOPE`; retained historically and reopen only through explicit later scope expansion. |
| Other qualified conclusions | 7 | `PROFESSIONAL_REVIEW_REQUIRED` for separate privacy, Cash, records, access or report-governance purposes; not current Product-cost prerequisites. |
| Independent reviews | 2 | `EXTERNAL_EVIDENCE_REQUIRED`; no reviewer or signed result exists. |
| Unit economics | 1 | `EXTERNAL_EVIDENCE_REQUIRED`; aggregation remains blocked until underlying accepted inputs exist. |
| Management-reporting actual data | 1 | `EXTERNAL_EVIDENCE_REQUIRED`; blocks actual daily/monthly reports and trend/profit validation, but not first-slice physical costing or internal re-baseline. |

For `Cà phê muối / Một cỡ / DINE_IN + TAKEAWAY`, 0/1 Recipe/BOM is approved, 0/6 planned R04/R05 run records exist, and proposed functional packaging requirements now exist for exactly those two channel rows. Exact Recipe serving, material, dimension, safety, supplier, physical-validation and packaging-cost evidence remains absent, as does Ingredient price/conversion/yield/waste/allocation evidence. The smallest admissible progression is: exact Ingredient/equipment/vessel and measurement-capability facts; later Owner review of the evidence-backed packaging specification; separately authorized R04/R05 runs; accepted original evidence; separate acquisition/physical-validation authority where applicable; actual purchase/packaging price evidence; then reproducible management costing and independent review.

Prioritized remaining actions are therefore: (1) preserve the four BUY deferrals until a future complete exact Product decision is intentionally supplied; (2) obtain non-fabricated first-slice Recipe/serving and packaging evidence for later Owner review, without external action absent separate authority; (3) Owner separately authorizes any exact acquisition or physical scope only after materials, roles, location, safety and measurement prerequisites exist; (4) suppliers/operators provide attributable originals only under that authority; (5) evidence reviewers accept or reject each exact source; and (6) independent reviewers assess the closed evidence-backed baseline. `CORE-OD-03/04` professional work is not a current action.

## Verified baseline

- 28 Products and 52 Product/Variant costing combinations are in the bounded baseline.
- 48 combinations are MAKE and four are BUY.
- All 52 costing rows lack accepted cost evidence; 48 MAKE rows remain unapproved and all four BUY chains remain incomplete.
- No accepted unit cost or gross margin exists. The historical 32-gap inventory is preserved; two `CORE-OD-03/04` rows are now out of current scope rather than current blockers.
- The CE-03 register contains 75 stable, unique ballot identifiers, including three packaging recording-only controls; all remain unauthorized, with four BUY `-01` controls recorded as `OWNER_DEFERRED_2026-12-02` and the other 71 pending.
- The supporting evidence register contains 77 rows. Count reconciliation is not evidence acceptance.
- Row 30 is closed only for the current baseline and reopens on its stated trigger. Current dependency control is the 23-row register: 21 in-scope rows and two preserved out-of-scope rows.

## Retained operating controls

| Need | Active source |
|---|---|
| Source classification and original-artifact routing | [Primary Source Inventory](AFTER_FOUR_COMMERCIAL_PROGRAM_PRIMARY_SOURCE_INVENTORY.md) |
| Evidence intake integrity and acceptance boundary | [CE-02 authorization package](AFTER_FOUR_COMMERCIAL_CE02_EVIDENCE_INTAKE_INTEGRITY_AUTHORIZATION_PACKAGE.md) |
| Pending authorization choices | [CE-03 ballot register](AFTER_FOUR_COMMERCIAL_CE03_OWNER_AUTHORIZATION_BALLOT_REGISTER.md) |
| BUY pre-specification discovery boundary | [BUY discovery authorization package](AFTER_FOUR_COMMERCIAL_BUY_PRE_SPECIFICATION_DISCOVERY_OWNER_AUTHORIZATION_PACKAGE.md) |
| Evidence intake procedure | [Evidence Intake Runbook](AFTER_FOUR_COMMERCIAL_EVIDENCE_INTAKE_RUNBOOK.md) |
| External dependency sequencing | [23-row closure register](AFTER_FOUR_COMMERCIAL_EXTERNAL_DEPENDENCY_CLOSURE_REGISTER.csv) and [closure plan](AFTER_FOUR_COMMERCIAL_EXTERNAL_DEPENDENCY_CLOSURE_PLAN.md) |
| Owner-decision record and future response surface | [Five sequential dossiers](AFTER_FOUR_COMMERCIAL_FIVE_OWNER_DECISION_DOSSIERS.md) and [five-row register](AFTER_FOUR_COMMERCIAL_FIVE_OWNER_DECISION_REGISTER.csv), with the [consolidated future response-field/evidence-intake packet](AFTER_FOUR_COMMERCIAL_OWNER_DECISION_CLOSURE_AND_EVIDENCE_INTAKE_PACKET.md); all five approvals are recorded, the four BUY specifications remain deferred, packaging acquisition remains unapproved, and `CORE-OD-04` remains separate |
| Trial execution readiness | [R04/R05 protocol](after_four_commercial_v1_signature_practical_test_protocol.md), [52-row checklist](AFTER_FOUR_COMMERCIAL_R04_R05_TRIAL_EVIDENCE_CHECKLIST.csv), and the [2026-12-02 primary technical research](AFTER_FOUR_FULL_GAP_CLOSURE_PRIMARY_TECHNICAL_RESEARCH_2026_12_02.md) |
| MAKE shared-component readiness | [48-row shared-component register](AFTER_FOUR_COMMERCIAL_MAKE_SHARED_COMPONENT_READINESS_REGISTER.csv), with 0 approved components and 48 explicit non-identifiable states pending accepted Recipe/BOM evidence |
| Packaging execution readiness | [Packaging package](AFTER_FOUR_COMMERCIAL_PACKAGING_SPECIFICATION_AND_EVIDENCE_PACKAGE.md) and [104-row exact mapping](AFTER_FOUR_COMMERCIAL_PACKAGING_SPECIFICATION_REGISTER.csv) |
| Historical/deferred tax, invoice and formal-publication research | [Official-source research](AFTER_FOUR_COMMERCIAL_OFFICIAL_TAX_PACKAGING_AND_PROFESSIONAL_QUALIFICATION_RESEARCH.md) and [CORE-OD-04 decision paper](AFTER_FOUR_COMMERCIAL_CORE_OD_04_DECISION_PAPER.md); retained for provenance and not a current Commercial Milestone gate |
| Independent-review readiness | [20-row E03/E04 evidence index](AFTER_FOUR_COMMERCIAL_INDEPENDENT_REVIEW_EVIDENCE_INDEX.csv), with reviewer selection and signed outputs explicitly `NOT_STARTED` |
| Campaign task state | [21-row campaign task ledger](AFTER_FOUR_COMMERCIAL_SEVEN_WORKSTREAM_CAMPAIGN_TASK_LEDGER.csv), separating documentation-only, verified, and blocked work |
| Read-only validation | [`commercial_validation/validate_commercial_program.rb`](commercial_validation/validate_commercial_program.rb) and the exact cross-artifact [`CommercialProgramAudit`](commercial_validation/commercial_program_audit.rb) |
| Canonical source and data identities | [Canonical data and artifact register](../architecture/after_four_canonical_data_and_artifact_register.md) |

Earlier roadmaps, completion reports, handoffs, status matrices, communication templates, and readiness iterations are consolidated here. Their exact originals remain addressable at Git commit `12e244847bf67686d1e1fa6150e6ed4b041c1011`; the [disposition manifest](../archive/document-disposition-2026-11-30.csv) records every removed path and replacement.

## Required external evidence

- R04/R05 readiness inspection and real trials have not occurred.
- No MAKE Recipe/BOM is approved or calculable.
- No BUY specification, supplier quotation, transaction, or receiving chain is complete.
- No channel-specific packaging fit or actual packaging cost is proven.
- No independent reviewer has been engaged. Seven professional-review rows remain for their separate privacy, Cash, records, access or report-governance purposes; the two historical Tax/Accounting rows are out of current Commercial scope.
- No canonical commercial CSV has been populated with accepted evidence.
- The 23-row external dependency register is planning/control evidence only: every current external activity remains unauthorized, every unit-economics and actual-management-report result remains blocked, and no row represents a completed external fact.
- The five Owner-decision dependencies are exactly `BUY-CRO`, `BUY-CHE`, `BUY-BRO`, `BUY-MUF` and `PKG-ACQUISITION`. Their 2026-12-02 approvals are recorded: the four BUY exact specifications are deferred, while internal specification preparation only was approved for `PKG-004-TAKEAWAY` then `PKG-004-DINE_IN`. All five dependencies remain blocked from execution/acquisition.
- The [minimal functional packaging specification](AFTER_FOUR_COMMERCIAL_MINIMAL_FUNCTIONAL_PACKAGING_SPECIFICATION.md) distinguishes confirmed facts, proposed requirements, evidence unknowns and future validation criteria for only those two rows. The other 102 packaging rows remain unassessed; no packaging is qualified, costed or physically validated.
- The campaign now retains 52 exact trial checks, including blank measurement-capability and nuisance-control records grounded in primary technical research; 48 MAKE shared-component assessments; 104 Product/Variant/channel packaging mappings; 20 independent-review index items; and a 21-task internal/external state ledger. Missing evidence and external action remain explicit; these controls create no observation, shared-component finding, declaration, review, test result or cost.

Supplier identity, quotations, prices, budgets, professional providers, and reviewers must not be invented. Restricted supplier, personal, or payment data must not enter canonical files; payment credentials are prohibited.

## Fail-closed execution sequence

1. The Owner selects an exact, ready CE-03 ballot and supplies every required scope, role, limit, and expiry input.
2. Authorized real-world work occurs outside the repository and returns originals through the CE-02 intake boundary.
3. Evidence is accepted separately from collection and from any canonical recording authorization.
4. Only an exact accepted manifest may update a canonical commercial artifact.
5. The validator is rerun and only the affected combination or gap is reassessed.

MAKE and BUY scopes progress independently. Packaging acquisition, fit, and commercial acceptance remain separate gates. E03/E04 commissioning waits for stated upstream closure. Quotation, transaction, receiving, Product approval, evidence acceptance, and data recording are distinct events.

Current management calculations do not depend on `CORE-OD-03/04`: they preserve exact decimal intermediates, retain source classifications and publish no statutory/customer-facing result. Formal customer-facing VND publication policy remains deferred outside this campaign. All 52 readiness rows use `MANAGEMENT_REPORTING_SCOPE_NO_ACCOUNTING_TAX_GATE`, while their cost results remain blank because factual Recipe/BUY/packaging evidence is missing.

## Integrity anchors

| Artifact | SHA-256 |
|---|---|
| Owner Decision Baseline at the Phase 1 control point | `dcff89c0e9d8aafdb7be79925ff698453b9229d03f02a59415f7ab322a2cfed3` |
| CE-02 control point | `fd48325dc3e89fcc34bb0c633f230bafca268dfc955d2f411ad8b7c41e8127fe` |
| Buy-vs-Make CSV | `0a38e636bf204ba29c1b6949318cdb2e604ee5090191f2e596235c7920eeb5e4` |
| MAKE CSV | `ff9c014580bd25b5ad76f8f73e5efa05d8e5fa10a3c218d4ce526a9ef2c20b38` |
| BUY CSV | `96e2d877d00b5671af5881c9da352dda64b552c28ec69703bee1390f7e758588` |
| Costing CSV | `5f5946e73aa3a94f8941d1d38bc908f4dfeaf5e8a553da43f8c4ed3ba188a179` |

The current CE-03 hash is `62fa8b9893470c0e396192f934b34689ecbf1082068c0853a186352f76047bd4`; the exact current 52-row readiness projection is `45e6f5f35dd6e7ad9633b414260d90712bc3600434e4a9456c317ce8626b5e77`. Historical Phase 1 acceptance remains anchored to `e12f3566a03987d628f2998b0150d48cddd53e04cb7a937e6e44eeca647ea1e8`; later discovery, packaging-recording, non-authorizing deferral cross-references and scope-rebaseline amendments do not retroactively change that historical acceptance.

## Known risks and completion rule

- Public research and synthetic fixtures are reference/test inputs only.
- Waste, freight, packaging and allocation require one explicit basis and independent reproduction to avoid double counting. Tax is recorded only as stated by source evidence and is not classified by this management-costing scope.
- Evidence must never be copied across Product, Variant, channel, supplier, or R04/R05 scope without an accepted applicability rule.
- A successful validator run proves structural consistency only.

Commercial completion requires accepted source evidence, evidence-backed canonical inputs, reproducible calculations, resolved governing gaps, and the exact required Owner approvals. Until then, the program remains evidence- and decision-gated.

The delegated workstream assessment is **`INTERNAL_REBASELINE_COMPLETE_WITH_EXTERNAL_DEPENDENCIES`**: the current management-reporting scope, blocker graph, formulas and validators are internally reconciled. Commercial Milestone A remains **`NOT_COMPLETE`** because the required Owner specifications, physical/procurement evidence, accepted costing inputs and independent review do not exist.
