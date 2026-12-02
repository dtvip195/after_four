# AFTER FOUR — Commercial Program Primary-Source Inventory

**Document status:** ACTIVE

**Prepared:** 2026-11-27  
**Reconciled:** 2026-12-03 delegated A–I internal closure from base `development` / `39dccbd8abad48af9597f3ba85a7addf44777f4e`
**Scope:** Commercial Foundation and Validation Program, repository-only reconnaissance  
**Repository:** `/Users/tad/project/after_four`  
**Integrated baseline inspected:** `development` / `39dccbd8abad48af9597f3ba85a7addf44777f4e`
**Authority:** Bounded internal research, specification and delegated decision work only; no supplier contact, procurement, spending, receipt, physical trial, professional engagement, external commitment or Production change

## 1. Current-state conclusion

The current repository supports the established commercial baseline without numerical conflict:

- 28 Owner-confirmed Products;
- 52 unique Product/Variant costing combinations;
- 48 `MAKE_IN_HOUSE` combinations across 24 Products;
- four `BUY_FINISHED` Products/combinations;
- 52/52 costing rows at `MISSING_INPUT` and `NOT_CALCULABLE_MISSING_EVIDENCE`;
- 48/48 MAKE rows at `MISSING_INPUT_NOT_OWNER_APPROVED`;
- four/four BUY rows at `MISSING_INPUT`;
- zero populated evidence-backed unit-cost or gross-margin results; and
- the historical 32-gap inventory preserved, with two `CORE-OD-03/04` rows reclassified out of current scope and one synchronization row closed.

The commercial foundation is extensive and internally aligned, but it is not evidence-backed commercial completion. The governing verdict is `MILESTONE_A_NOT_COMPLETE_EXTERNAL_EVIDENCE_REMAIN`. Twenty-four MAKE Product directions/48 candidate Variant records, 48 exact validation plans, eight unapproved shared-component hypotheses, 43 Ingredient requirement families, 37 dated public listings, six bounded Ingredient scenarios, four BUY internal Product directions, 104/104 packaging functional mappings, one strict read-only management-reporting period model and seven independent professional-review dossiers are now recorded. Every MAKE formula remains provisional and untested; actual and accepted MAKE run counts remain 0/0; actual AFTER FOUR reporting datasets remain 0; professional conclusions remain 0/7; exact supplier/SKU, quotation, procurement, receipt, physical, approved Recipe/BOM, actual-cost, operational-reporting and independent-review evidence remains absent. The single canonical dependency model contains 29 rows—27 in scope and two preserved `OUT_OF_CURRENT_SCOPE`—including six explicit operational-control activation gates; every row carries exact delegated/human-Owner decision authority, prerequisite, state, evidence, acceptance, next action and exit definition. Professional accounting, Tax and invoice conclusions are not current Milestone prerequisites. Sources: [Owner Decision Baseline](../architecture/after_four_owner_decision_baseline.md), [Delegated Decision Register](AFTER_FOUR_COMMERCIAL_DELEGATED_DECISION_REGISTER.csv), [External Dependency Closure Register](AFTER_FOUR_COMMERCIAL_EXTERNAL_DEPENDENCY_CLOSURE_REGISTER.csv), [MAKE Recipe and Ingredient Foundation](AFTER_FOUR_COMMERCIAL_MAKE_AND_INGREDIENT_FOUNDATION.md), [MAKE-48 Validation Program](AFTER_FOUR_COMMERCIAL_MAKE_48_VALIDATION_PROGRAM.md), [Internal Management Reporting Policy](AFTER_FOUR_COMMERCIAL_MANAGEMENT_REPORTING_POLICY.md), [Professional-Review Dossiers](AFTER_FOUR_COMMERCIAL_PROFESSIONAL_REVIEW_DOSSIERS.md), [Commercial Program Executive Report](AFTER_FOUR_COMMERCIAL_PROGRAM_EXECUTIVE_REPORT.md), [Evidence Intake Workbook](../architecture/after_four_milestone_a_evidence_intake_workbook.md), and the canonical registers listed below.

## 2. Repository and authority baseline

The original reconnaissance started on `development` at `7efb60b028de02126e8fc01762203f385005019e`. It was reconciled after PRs #168–#170 and re-opened for the Owner-decision closure campaign from `146715520cff2ebe4e102b1f73cf005337164522`; no unrelated workstream artifact is included in the Commercial Workstream 03 continuation.

The commercial authority order is:

1. [Owner Decision Baseline](../architecture/after_four_owner_decision_baseline.md) for historical human Owner decisions and fixed business scope.
2. [Delegated Decision Register](AFTER_FOUR_COMMERCIAL_DELEGATED_DECISION_REGISTER.csv) for bounded current Acting Owner decisions under the later mandate.
3. [Real Menu & Pricing Specification](../architecture/after_four_real_menu_pricing_specification.md) for the exact `CORE-OD-18` 52-combination Commercial V1 baseline.
4. [Commercial Program Executive Report](AFTER_FOUR_COMMERCIAL_PROGRAM_EXECUTIVE_REPORT.md) for current management-reporting semantics and blocker effects.
5. [Milestone A Evidence Intake Workbook](../architecture/after_four_milestone_a_evidence_intake_workbook.md) for the operational intake route across the same 32 gaps.
6. [Milestone A comprehensive gap report](after_four_milestone_a_comprehensive_evidence_and_decision_gap_report.md) for preserved historical 32-gap identities and point-in-time classifications.
7. Canonical Commercial V1 and current internal specification registers for Product/Variant, MAKE/BUY, Recipe/BOM, procurement, packaging and costing state.

Repository presence does not create authority. Research, templates, blank capture records, market listings, recommendations, and ballot definitions remain subordinate to explicit Owner decisions and accepted attributable evidence.

## 3. Canonical commercial artifacts

| Artifact | Current parsed state | Authority and use |
|---|---|---|
| [Buy-vs-Make Owner input](../architecture/after_four_commercial_v1_buy_vs_make_owner_input.csv) | 28 rows: 24 `MAKE_IN_HOUSE`, four `BUY_FINISHED`; all 28 `OWNER_CONFIRMED` | Canonical Product-level MAKE/BUY allocation. |
| [MAKE Recipe/BOM input](../architecture/after_four_commercial_v1_make_recipe_bom_input.csv) | 48 rows / 24 Products / 48 unique Product-Variant keys; 48 unapproved | Canonical MAKE evidence destination after separately authorized evidence acceptance and recording. |
| [BUY procurement input](../architecture/after_four_commercial_v1_buy_finished_procurement_input.csv) | Four Products: Bánh croissant, Cheesecake, Brownie chocolate, Muffin; four `MISSING_INPUT` | Canonical BUY specification-to-receiving destination after Product-scoped authority. |
| [Commercial V1 costing input](../architecture/after_four_commercial_v1_costing_input.csv) | 52 rows / 28 Products / 52 unique keys; 48 MAKE and four BUY; 52 `MISSING_INPUT`; zero unit costs/margins | Canonical costing evidence and result destination. Unsupported results remain blank. |
| [Proposed Launch Menu v3](../architecture/after_four_proposed_launch_menu_v3.md) | 28 named Product rows and six menu groups | Approved by reference under `CORE-OD-01`; no Recipe/BOM, implementation, or publication authority. |
| [Real Menu & Pricing Specification](../architecture/after_four_real_menu_pricing_specification.md) | Exact 52 Product/Variant combinations and proposed selling-price inputs | Approved by `CORE-OD-18` for costing inputs only; not final publication, tax, rounding, Recipe, cost, margin, schema, API, or runtime authority. |

Current SHA-256 values for the four CSVs are:

- Buy-vs-Make: `0a38e636bf204ba29c1b6949318cdb2e604ee5090191f2e596235c7920eeb5e4`
- MAKE: `ff9c014580bd25b5ad76f8f73e5efa05d8e5fa10a3c218d4ce526a9ef2c20b38`
- BUY: `96e2d877d00b5671af5881c9da352dda64b552c28ec69703bee1390f7e758588`
- Costing: `5f5946e73aa3a94f8941d1d38bc908f4dfeaf5e8a553da43f8c4ed3ba188a179`

The first three remain byte-identical to the CE-02 frozen manifest. The Costing CSV changed only by removing the obsolete qualified Tax/Accounting evidence-class gate; its evidence fields and 0/52 fail-closed results remain unchanged.

## 4. CE-01, CE-02, and CE-03 status

### 4.1 CE-01

CE-01 Initialization Report (`git:12e244847bf67686d1e1fa6150e6ed4b041c1011:docs/research/AFTER_FOUR_COMMERCIAL_WORKSTREAM_03_INITIALIZATION_REPORT.md`) correctly reconciles 28/52/48/4, 32 gaps, 52 missing costing rows, 48 unapproved MAKE rows, four incomplete BUY chains, and zero supported results. Its Git snapshot is historical and must not be treated as the current worktree state.

### 4.2 CE-02

[CE-02 Evidence Intake Integrity & Authorization Package](AFTER_FOUR_COMMERCIAL_CE02_EVIDENCE_INTAKE_INTEGRITY_AUTHORIZATION_PACKAGE.md) defines:

- a required evidence envelope with identity, provider/attester, authority basis, dates, source, digest, class, exact scope, version, supersession, limitations/conflicts, review, disposition, and destination;
- immutable originals, linked normalized extracts, append-only corrections, scoped supersession, duplicate/conflict handling, reproducibility, and rejection rules;
- nine dormant evidence lanes covering R04, R05, MAKE, BUY, packaging, qualified input, and independent review; and
- a fail-closed Commercial V1 integrity contract preserving 28/52/48/4 and blank unsupported results.

The package is operationally usable as an intake protocol. Its own verdict is `READY_FOR_OWNER_CE02_PACKAGE_REVIEW`; the CE-03 register records that the Owner later accepted CE-02 as `ACCEPT_DOCUMENTATION_ONLY`. That acceptance authorizes documentation preparation only and does not activate any lane.

Current CE-02 SHA-256: `c71f05ae7888b5ede0564ec3e23a098f742f45050c2d49fb48970d6c25293ce5`. Historical evidence anchors recorded inside CE-02 remain point-in-time control values rather than hashes of later preparation amendments.

### 4.3 CE-03

[CE-03 Owner Authorization Ballot Register](AFTER_FOUR_COMMERCIAL_CE03_OWNER_AUTHORIZATION_BALLOT_REGISTER.md) currently contains 75 stable ballot definitions and matching execution-control records. Every ballot remains `NOT_AUTHORIZED`; the four BUY `-01` controls record `OWNER_DEFERRED_2026-12-02`, and the other 71 remain `PENDING_OWNER_DECISION`.

The register separates:

- R04 and R05 procurement, receipt, readiness, trial, review, Recipe/BOM approval, and recording;
- each BUY Product's specification decision, RFQ/contact, quotation decision, purchase, receiving, evidence acceptance, and Product-scoped recording;
- operational activity dependencies from recording branches (`-04` does not depend on `-03R`; `-05` does not depend on `-04R`);
- packaging acquisition, fit evidence, commercial acceptance, and the three separate exact-manifest recording-only controls;
- professional engagement from independent review; and
- `CP3-E03`, `CP3-E04`, and one-trigger/one-baseline synchronization authority.

Current post-reconciliation CE-03 SHA-256: `62fa8b9893470c0e396192f934b34689ecbf1082068c0853a186352f76047bd4`. The Phase 1 Owner acceptance remains historically anchored to `e12f3566a03987d628f2998b0150d48cddd53e04cb7a937e6e44eeca647ea1e8`; later discovery, packaging-recording controls and non-authorizing deferral cross-references do not retroactively change that historical acceptance.

The Phase 1 remediation resolved the original `CE03-PKG-01` ambiguity. The 2026-12-01 completion pass then created `CE03-PKG-01R`, `CE03-PKG-02R`, and `CE03-PKG-03R` as recording-only controls. They authorize nothing by existence, require separate evidence acceptance and an exact Owner-approved manifest, and never gate the next packaging activity or decision.

## 5. Supporting execution and evidence artifacts

| Family | Primary artifact(s) | Current evidentiary boundary |
|---|---|---|
| R04/R05 physical evidence | [Signature Practical Test Protocol](after_four_commercial_v1_signature_practical_test_protocol.md); [Workbook §7](../architecture/after_four_milestone_a_evidence_intake_workbook.md#7-r04r05-physical-evidence-routing) | Stable independent run identities, readiness checks, and blank capture records exist. No trial is authorized or completed. |
| MAKE research and internal candidates | [Recipe quantity research](after_four_commercial_v1_recipe_quantity_research.md); [external Ingredient/supplier research](after_four_commercial_v1_external_ingredient_supplier_research.md); [MAKE/Ingredient Foundation](AFTER_FOUR_COMMERCIAL_MAKE_AND_INGREDIENT_FOUNDATION.md); [48-row Candidate Recipe Register](AFTER_FOUR_COMMERCIAL_MAKE_CANDIDATE_RECIPE_REGISTER.csv); [24-row Yield/Waste Scenario Register](AFTER_FOUR_COMMERCIAL_MAKE_YIELD_WASTE_SCENARIO_REGISTER.csv) | Public reference and internal candidate material only; supplies no approved Recipe/BOM, actual Ingredient, observed yield/waste, accepted conversion, supplier, transaction, or physical packaging allocation. |
| Ingredient requirements and public scenarios | [43-row Requirements Register](AFTER_FOUR_COMMERCIAL_INGREDIENT_MASTER_REQUIREMENTS_REGISTER.csv); [37-row Public Market Register](AFTER_FOUR_COMMERCIAL_INGREDIENT_PUBLIC_MARKET_EVIDENCE_REGISTER.csv); [six-row Scenario Register](AFTER_FOUR_COMMERCIAL_INGREDIENT_PUBLIC_SCENARIO_REGISTER.csv); [ten-row Unit Conversion Register](AFTER_FOUR_COMMERCIAL_UNIT_CONVERSION_REGISTER.csv) | Public listings and bounded scenarios are planning references, never accepted quotations, purchases, landed costs, approved substitutes or canonical cost inputs. |
| BUY internal specification and procurement evidence definition | [Four-row BUY Product Specification Register](AFTER_FOUR_COMMERCIAL_BUY_PRODUCT_SPECIFICATION_REGISTER.csv); [Cost Evidence Collection Gaps](after_four_commercial_v1_cost_evidence_collection_gaps.md) | Four internal directions are decided; no exact supplier/SKU, quote, purchase, delivery, receiving, physical or cost evidence is accepted. |
| Market candidates | [R04/R05 market research](after_four_r04_r05_market_price_research.md), [Ingredient observations](after_four_r04_r05_ingredient_market_prices.csv), [equipment observations](after_four_r04_r05_equipment_market_prices.csv), [trial-kit mapping](after_four_r04_r05_trial_kit_market_mapping.csv) | `MARKET_REFERENCE_ONLY`; candidate planning, never procurement, physical identity, actual cost, Recipe, tolerance, or trial authority. |
| Broader evidence map | [Comprehensive evidence report](after_four_comprehensive_evidence_research_and_closure_report.md); [evidence register](after_four_comprehensive_evidence_register.csv) | Supporting cross-domain research index. Current authority and gap state remain in the baseline, workbook, and governing gap report. |
| External dependency closure | [29-row closure register](AFTER_FOUR_COMMERCIAL_EXTERNAL_DEPENDENCY_CLOSURE_REGISTER.csv); [closure plan](AFTER_FOUR_COMMERCIAL_EXTERNAL_DEPENDENCY_CLOSURE_PLAN.md) | Single current model across trials, MAKE, BUY, packaging, qualified conclusions, independent reviews, unit economics, actual management-reporting data and six operational-control activation gates, including exact delegated/human-Owner decision authority per row. It grants no execution authority and supplies no external evidence. |
| Trial machine controls | [52-row R04/R05 checklist](AFTER_FOUR_COMMERCIAL_R04_R05_TRIAL_EVIDENCE_CHECKLIST.csv) and [2026-12-02 primary technical research](AFTER_FOUR_FULL_GAP_CLOSURE_PRIMARY_TECHNICAL_RESEARCH_2026_12_02.md) | Exact scope/material/tool/run/deviation/review/handoff, measurement-capability and nuisance-control checks; all evidence is `NONE_SUBMITTED` and all results `NOT_RECORDED`. |
| MAKE shared-component controls | [48-row shared-component readiness register](AFTER_FOUR_COMMERCIAL_MAKE_SHARED_COMPONENT_READINESS_REGISTER.csv) | Exact MAKE identity/order; 0 approved shared components and 48 non-identifiable states because no accepted Recipe/BOM exists. Cross-Variant reuse remains prohibited. |
| MAKE-48 validation design | [MAKE-48 Validation Program](AFTER_FOUR_COMMERCIAL_MAKE_48_VALIDATION_PROGRAM.md); [48-row Validation Plan Register](AFTER_FOUR_COMMERCIAL_MAKE_48_VALIDATION_PLAN_REGISTER.csv); [eight-row Shared Component Candidate Register](AFTER_FOUR_COMMERCIAL_MAKE_SHARED_COMPONENT_CANDIDATE_REGISTER.csv) | Exact candidate mapping, six-factor priority evidence, unique ranks/four waves, mode-specific samples/equipment, three-run bounded-repeatability minimum and separate R04 3 + R05 3 sets, immutable failure retention and revision/cost handoff. All plans remain execution-unauthorized; actual/accepted runs are 0/0; eight groups are hypotheses and zero reuse is approved. |
| Packaging machine controls | [Full Packaging Specification Foundation](AFTER_FOUR_COMMERCIAL_FULL_PACKAGING_SPECIFICATION_FOUNDATION.md); [16-profile component register](AFTER_FOUR_COMMERCIAL_PACKAGING_COMPONENT_REGISTER.csv); [Packaging package](AFTER_FOUR_COMMERCIAL_PACKAGING_SPECIFICATION_AND_EVIDENCE_PACKAGE.md); [104-row register](AFTER_FOUR_COMMERCIAL_PACKAGING_SPECIFICATION_REGISTER.csv) | Exact 52-combination × two-channel mapping with 104 internal functional specifications; 0 physical validations and 0 cost verifications; exact material/SKU/declaration/supplier evidence remains absent. |
| Management-reporting analytical contract | [Internal Management Reporting Policy](AFTER_FOUR_COMMERCIAL_MANAGEMENT_REPORTING_POLICY.md); read-only [period model](commercial_validation/management_reporting_period_model.rb); [synthetic tests](commercial_validation/management_reporting_period_model_test.rb) | Strict sales, cancellation, receipt, correction, comparison, COGS and estimated-profit semantics with missing/provisional/synthetic propagation; 0 actual AFTER FOUR datasets and no runtime implementation. |
| Operational-control foundation | [First-Branch Operational Control Policy](AFTER_FOUR_COMMERCIAL_OPERATIONAL_CONTROL_POLICY.md) | Sixteen minimum controls and six decisions cover Cash, handover, bank, correction, Refund/cancellation, Discount, reporting and close; 0 actual controlled Operating Days and no runtime/capability assignment. |
| Professional-review dossiers | [Seven current-purpose dossiers](AFTER_FOUR_COMMERCIAL_PROFESSIONAL_REVIEW_DOSSIERS.md) | Each scope has an independent necessity decision, minimum fact pack, exact questions, safe provisional policy and acceptance/exit criteria; 0 engagements and 0 conclusions exist; all seven dependencies remain blocked. |
| Independent-review machine controls | [20-row evidence index](AFTER_FOUR_COMMERCIAL_INDEPENDENT_REVIEW_EVIDENCE_INDEX.csv) | Ten exact items per E03/E04 review; upstream gaps, absent reviewer and absent signed output remain explicit. Indexing is not review performance. |
| Campaign task controls | [21-row task ledger](AFTER_FOUR_COMMERCIAL_SEVEN_WORKSTREAM_CAMPAIGN_TASK_LEDGER.csv) | Twenty internal tasks are documentation-only or structurally verified; external execution remains blocked. No internal completion closes an external dependency. |
| Owner and delegated decision records | [Five sequential historical dossiers](AFTER_FOUR_COMMERCIAL_FIVE_OWNER_DECISION_DOSSIERS.md); [historical five-row register](AFTER_FOUR_COMMERCIAL_FIVE_OWNER_DECISION_REGISTER.csv); [Delegated Decision Register](AFTER_FOUR_COMMERCIAL_DELEGATED_DECISION_REGISTER.csv); [consolidated packet](AFTER_FOUR_COMMERCIAL_OWNER_DECISION_CLOSURE_AND_EVIDENCE_INTAKE_PACKET.md) | Preserves the exact 2026-12-02 approvals and records 52 later bounded internal decisions across A–I; records no execution authorization. |
| Historical minimal packaging slice | [Two-row historical specification](AFTER_FOUR_COMMERCIAL_MINIMAL_FUNCTIONAL_PACKAGING_SPECIFICATION.md) | Preserves the initial two-row approval and non-acquisition boundary; current internal scope is the full 104-row foundation. |
| Delegated specification primary research | [2026-12-03 research note](AFTER_FOUR_COMMERCIAL_DELEGATED_SPECIFICATION_PRIMARY_RESEARCH_2026_12_03.md) | Primary/first-party source routing for A–D; research is not Recipe, supplier, packaging, physical or cost evidence. |
| Official tax/packaging/qualification research | [Primary-source research note](AFTER_FOUR_COMMERCIAL_OFFICIAL_TAX_PACKAGING_AND_PROFESSIONAL_QUALIFICATION_RESEARCH.md); [CORE-OD-04 paper](AFTER_FOUR_COMMERCIAL_CORE_OD_04_DECISION_PAPER.md) | Current-source questions and proposed internal controls only; no legal/tax/compliance/professional conclusion or Owner policy. |

Current Protocol SHA-256 is `1e50891c2e56cf92b94ce7fbc4507065a484faacf086a1076edfd6ed5bfb32f1`. Current Workbook SHA-256 is `4d9f5be50fb0a822578af08b4f3b7f3a8ce2929f4c2dc7240f48ba91ef31ea65`. They differ from CE-02's historical control-point hashes because later authorized internal preparation added trial-readiness, review-index, Owner-decision intake and the non-authorizing MAKE-48 handoff; this does not rewrite the historical anchors or claim new evidence.

## 6. Accepted Owner decisions and unresolved decisions

### Accepted and preserved

- `CORE-OD-01`: the 28 named Products, six menu groupings, presented Variant labels, and presented Modifier lists form the draft launch-menu baseline. It does not approve Recipes, prices by SKU, availability or implementation.
- `CORE-OD-18`: the exact 52 combinations and proposed VND selling-price inputs are approved for Commercial V1 costing; dine-in and takeaway share the proposed price; scope is the First Branch's first Price Version with no active chain default or Branch override. It does not approve final publication, Recipe, cost, margin, schema, API or runtime behavior.
- The Buy-vs-Make CSV records 24 MAKE Products and four BUY Products as Owner-confirmed.
- The Owner's five exact 2026-12-02 Commercial outcomes are recorded: `BUY-CRO`, `BUY-CHE`, `BUY-BRO` and `BUY-MUF` are `DEFER_SPECIFICATION`; internal minimal-functional specification preparation only is approved for Cà phê muối / Một cỡ / TAKEAWAY then DINE_IN. No execution or acquisition authority follows.
- The later delegated decisions preserve those historical records while superseding their active internal implementation state: 24 MAKE Product directions/48 candidate records, one size-target rule, one Ingredient evidence/scenario rule, four BUY Product directions, all 104 packaging functional profiles, three MAKE validation-design decisions, four internal management-reporting decisions and six operational-control decisions are recorded. No Recipe approval, supplier/SKU acceptance, external activity, acquisition, physical validation, actual reporting/control dataset, runtime capability, approved component reuse or cost conclusion follows.
- The R04 provisional checkpoint is retained only as trial-preparation evidence; it is not an Ingredient, supplier, acquisition, Recipe, or trial approval.
- First Branch non-operation, intended dine-in/takeaway scope, and limited receipt plans are recorded as Owner facts/plans, not verified legal/tax/bank/transaction evidence.

### Out of current scope or deferred

- `CORE-OD-03`: statutory tax treatment/display/invoice applicability is out of current application and Commercial Milestone scope.
- `CORE-OD-04`: the historical qualified Accounting/formal-publication package is out of current scope; formal customer-facing publication policy remains deferred.
- Deferred First Branch seller/entity/registration/premises/rent/tax documentary facts until the Owner voluntarily resumes them.
- All residual CORE-02/CORE-04 Owner-decision gaps and seven current-purpose qualified-input gaps tracked for their separate operational/governance purpose.
- R04/R05 physical readiness, separate trial authorizations, real run evidence, Recipe review, Recipe/BOM approval, and canonical recording.
- All 48 MAKE evidence chains; all four BUY supplier/procurement/receipt/physical/cost chains after internal specification; and all channel-specific packaging fit/cost evidence.
- `CP3-E03` and `CP3-E04` independent review authorization, reviewer selection, performance, and acceptance.

## 7. Preserved 32-gap disposition and current scope

The historical [gap report](after_four_milestone_a_comprehensive_evidence_and_decision_gap_report.md) preserves its original 32-row classification arithmetic. The current scope decision reclassifies `CORE-OD-03/04` as out of scope without deleting their identities.

| Disposition | Rows | Current implication |
|---|---:|---|
| Closed current baseline | 1 | Post-decision synchronization only; reopens on an applicable accepted decision/evidence trigger. |
| Out of current scope | 2 | `CORE-OD-03/04`; preserved, not completed, and reopen only through explicit scope expansion. |
| Current open rows | 29 | Require external facts, attributable events/evidence, Owner decisions, applicable separate-purpose professional judgment, or genuine independent review. |

The current commercial subset is R04/R05 readiness and trials, 48 MAKE combinations, four BUY chains, channel packaging, applicable First Branch management facts, later synchronization and the relevant review path. Preparation of a procedure or template does not close any external evidence row.

## 8. Internal work versus external dependency

### Internally resolved by the 2026-12-01 completion pass

- Revalidated the PKG-01 boundary and added the three missing recording-only controls without authorizing them.
- Produced an exact 52-combination readiness projection with source references, missing-input classes, calculation outcome, unresolved dependency, and next action.
- Added fail-closed exact schema, key, sourcing, selling-price, scope, evidence-register, gap-register, CE-03 parity, and missing-input validation.
- Added a fail-closed external-dependency register with exact group counts, required evidence, acceptance criteria, responsibility, prerequisites, authorization state, next action, destination and blocker validation; the 2026-12-02 re-baseline contained 23 rows after adding the missing management-reporting-data dependency, and Work Package I extends the current canonical model to 29 with six explicit operational-control activation gates.
- Added exact trial, packaging and all-52 campaign-state validation, plus adversarial rejection of unsupported Recipe quantity, public-listing quotation, trial result, packaging compliance and readiness claims.
- Added an exact 48-row MAKE shared-component assessment, recording zero approved components and explicit non-identifiability until accepted Recipe/BOM evidence exists; adversarial validation rejects fabricated reuse approval.
- Added a 20-row E03/E04 evidence index and 21-row campaign task ledger; adversarial validation rejects fabricated signed review, task-state upgrades and false external completion.
- Reconciled the exact five Owner-decision dependencies into one bounded record/future-response packet, recorded all five exact approvals dated 2026-12-02, and added fail-closed audit coverage for approval identity, scope and non-execution boundaries.
- Preserved historical artifacts and canonical CSV headers while reconciling the current status sources.

These actions improve execution readiness but do not close an evidence gap.

### Requires external or Owner action

- Owner selection/authorization for every CE-03 ballot actually used.
- Physical identification/acquisition, readiness inspection, and separately authorized R04/R05 trials.
- Accepted Recipes/BOMs, measurements, yield/loss, actual purchase/receiving, and packaging evidence.
- Exact BUY supplier/SKU technical evidence, supplier contact, quotations, purchases, deliveries, receiving, physical validation and loss evidence; internal Product directions are already recorded.
- Qualified Vietnamese Tax/Accounting/Privacy/Legal/Governance or other scoped professional input.
- Actual operational events after lawful operation.
- Genuine independent reviews `CP3-E03` and `CP3-E04` after upstream closure and synchronization.

## 9. Duplicate, superseded, stale, and conflicting material

No controlling conflict was found among the Owner Decision Baseline, Real Menu & Pricing Specification, canonical CSVs, Workbook, and governing gap report.

The following material requires classification rather than deletion:

- CORE-01 Qualified Commercial Input — Sprint 1 (`git:12e244847bf67686d1e1fa6150e6ed4b041c1011:docs/research/after_four_core_01_qualified_commercial_input_sprint_1.md`) explicitly marks its pre-`CORE-OD-18` missing-price assessment as historical. Its `CORE-OD-03/04` blocker language is also historical and is superseded for current Commercial scope by the 2026-12-02 Owner re-baseline; the source remains preserved for provenance.
- CORE-01 Commercial Evidence Closure — Sprint 2 (`git:12e244847bf67686d1e1fa6150e6ed4b041c1011:docs/research/after_four_core_01_commercial_evidence_closure_sprint_2.md`) predates the final Commercial V1 reconciliation and is supporting history, not current commercial authority.
- Public Recipe, supplier, packaging, and market documents deliberately retain alternative candidates. These are evidence limitations, not canonical decision conflicts.
- R04 and R05 repeat similar fields intentionally. Their evidence must remain independent and must not be copied, averaged, or hybridized.
- The [Comprehensive Evidence Research and Closure Report](after_four_comprehensive_evidence_research_and_closure_report.md) has been reconciled to the current [machine-readable register](after_four_comprehensive_evidence_register.csv): 77 current rows, with its earlier 61-item count explicitly classified as historical. This does not change the canonical 32-gap register.
- CE-01, CE-02, and CE-03 Git-status narratives are accurate historical snapshots, not the current worktree state.

## 10. Integrity snapshot

| Artifact | SHA-256 |
|---|---|
| Owner Decision Baseline | `aadb7449d7ac2b8ffaf76105fcdf539f32451674d664f145e48ff041effb8516` |
| Owner Decision Worksheet | `969ff569bd7cd850e41ed8ce753a02cd6c564b72637c8234c5730c43ebbd18a4` |
| Evidence Intake Workbook (current campaign content) | `4d9f5be50fb0a822578af08b4f3b7f3a8ce2929f4c2dc7240f48ba91ef31ea65` |
| Historical 32-gap report with current supersession notice | `c8f3a405976d0120cfd07993f6cebf2c13481a01533fd5d43f9279b806401cb8` |
| Signature Practical Test Protocol (current campaign content) | `1e50891c2e56cf92b94ce7fbc4507065a484faacf086a1076edfd6ed5bfb32f1` |
| MAKE-48 Validation Plan Register | `746a2ddfca7d0f3afbd2b58d73153ecd2cbb0b6780fa3f3b32843e6ada091b0a` |
| Shared Component Candidate Register | `5fbb92f84d57764aec8908fe5f64bfb4463df88cb1309725dae2d53de27083b1` |
| CE-02 (current file; its embedded historical anchors remain unchanged) | `c71f05ae7888b5ede0564ec3e23a098f742f45050c2d49fb48970d6c25293ce5` |
| CE-03 (current; historical acceptance hash remains recorded separately) | `62fa8b9893470c0e396192f934b34689ecbf1082068c0853a186352f76047bd4` |
| 52-combination readiness matrix | `45e6f5f35dd6e7ad9633b414260d90712bc3600434e4a9456c317ce8626b5e77` |
| Comprehensive evidence register | `8c1306cb976e72b9fcd4de9bfc17f0b79a5c42ffffd01f2c0818a580cd5c29de` |

## 11. Research verdict

`PRIMARY_SOURCE_BASELINE_REBASELINED`

The repository contains a coherent and usable commercial governance foundation. Delegated Work Packages A–I are internally complete and reconciled. The repository does not contain the real-world evidence required for evidence-backed Recipe/BOM approval, procurement completion, unit-cost calculation, gross-margin calculation, actual management/control results, professional conclusions, external Phase 2 closure, independent review, or Milestone A completion.
