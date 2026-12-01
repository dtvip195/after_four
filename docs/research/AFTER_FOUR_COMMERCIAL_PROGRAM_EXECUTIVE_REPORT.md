# AFTER FOUR — Commercial foundation and validation status

**Document status:** CANONICAL

**Governance state:** Canonical commercial status summary

**Owner:** Commercial validation workstream; Owner decisions remain controlled by the [Owner Decision Baseline](../architecture/after_four_owner_decision_baseline.md)

**Last reconciled:** 2026-12-01 from Owner-decision closure base `development` / `146715520cff2ebe4e102b1f73cf005337164522`

**Authority boundary:** Evidence and decision routing only; no procurement, external contact, price publication, implementation, or production authority

## Current verdict

| Boundary | Current state | Controlling source |
|---|---|---|
| Phase 1 documentation | `PHASE_1_COMPLETE`; Owner acceptance is `ACCEPTED_DOCUMENTATION_ONLY` | [COMM-P1-ACCEPT-01](AFTER_FOUR_COMMERCIAL_PHASE_1_OWNER_ACCEPTANCE_DECISION.md) |
| Phase 2 internal validation | `ALL_INTERNALLY_EXECUTABLE_WORK_COMPLETE_EXTERNAL_DEPENDENCIES_REMAIN` | [Execution manifest](AFTER_FOUR_COMMERCIAL_WORKSTREAM_03_EXECUTION_MANIFEST.md) and [primary-source inventory](AFTER_FOUR_COMMERCIAL_PROGRAM_PRIMARY_SOURCE_INVENTORY.md) |
| Milestone A | `NOT_COMPLETE_BUT_ALL_INTERNAL_WORK_CLOSED` | [Owner Decision Baseline](../architecture/after_four_owner_decision_baseline.md) |
| Real costs and margins | `NOT_ESTABLISHED` | Read-only validator and canonical commercial CSV inputs |
| Procurement or evidence collection | `NOT_AUTHORIZED_BY_THIS_REPORT` | Applicable CE-02/CE-03 authorization package and exact Owner decision |

Phase 1 acceptance is documentation/governance acceptance only. Phase 2 remains incomplete because physical, procurement, professional, independent-review, and accepted canonical evidence is absent. No report or passing validator converts missing evidence into a commercial fact.

## Verified baseline

- 28 Products and 52 Product/Variant costing combinations are in the bounded baseline.
- 48 combinations are MAKE and four are BUY.
- All 52 costing rows lack accepted cost evidence; 48 MAKE rows remain unapproved and all four BUY chains remain incomplete.
- No accepted unit cost or gross margin exists. The governing gap count is 32.
- The CE-03 register contains 75 stable, unique ballot identifiers, including three packaging recording-only controls; every ballot remains pending/unauthorized unless an exact later Owner decision says otherwise.
- The supporting evidence register contains 77 rows. Count reconciliation is not evidence acceptance.
- Row 30 is closed only for the current baseline and reopens on its stated trigger; 31 gaps remain Owner- or external-evidence-dependent.

## Retained operating controls

| Need | Active source |
|---|---|
| Source classification and original-artifact routing | [Primary Source Inventory](AFTER_FOUR_COMMERCIAL_PROGRAM_PRIMARY_SOURCE_INVENTORY.md) |
| Evidence intake integrity and acceptance boundary | [CE-02 authorization package](AFTER_FOUR_COMMERCIAL_CE02_EVIDENCE_INTAKE_INTEGRITY_AUTHORIZATION_PACKAGE.md) |
| Pending authorization choices | [CE-03 ballot register](AFTER_FOUR_COMMERCIAL_CE03_OWNER_AUTHORIZATION_BALLOT_REGISTER.md) |
| BUY pre-specification discovery boundary | [BUY discovery authorization package](AFTER_FOUR_COMMERCIAL_BUY_PRE_SPECIFICATION_DISCOVERY_OWNER_AUTHORIZATION_PACKAGE.md) |
| Evidence intake procedure | [Evidence Intake Runbook](AFTER_FOUR_COMMERCIAL_EVIDENCE_INTAKE_RUNBOOK.md) |
| External dependency sequencing | [22-row closure register](AFTER_FOUR_COMMERCIAL_EXTERNAL_DEPENDENCY_CLOSURE_REGISTER.csv) and [closure plan](AFTER_FOUR_COMMERCIAL_EXTERNAL_DEPENDENCY_CLOSURE_PLAN.md) |
| Owner-decision response surface | [Consolidated Owner decision and evidence-intake packet](AFTER_FOUR_COMMERCIAL_OWNER_DECISION_CLOSURE_AND_EVIDENCE_INTAKE_PACKET.md), covering exactly four BUY specification rows and packaging acquisition while keeping `CORE-OD-04` separate |
| Trial execution readiness | [R04/R05 protocol](after_four_commercial_v1_signature_practical_test_protocol.md), [52-row checklist](AFTER_FOUR_COMMERCIAL_R04_R05_TRIAL_EVIDENCE_CHECKLIST.csv), and the [2026-12-02 primary technical research](AFTER_FOUR_FULL_GAP_CLOSURE_PRIMARY_TECHNICAL_RESEARCH_2026_12_02.md) |
| MAKE shared-component readiness | [48-row shared-component register](AFTER_FOUR_COMMERCIAL_MAKE_SHARED_COMPONENT_READINESS_REGISTER.csv), with 0 approved components and 48 explicit non-identifiable states pending accepted Recipe/BOM evidence |
| Packaging execution readiness | [Packaging package](AFTER_FOUR_COMMERCIAL_PACKAGING_SPECIFICATION_AND_EVIDENCE_PACKAGE.md) and [104-row exact mapping](AFTER_FOUR_COMMERCIAL_PACKAGING_SPECIFICATION_REGISTER.csv) |
| Tax/rounding and professional-source readiness | [Official-source research](AFTER_FOUR_COMMERCIAL_OFFICIAL_TAX_PACKAGING_AND_PROFESSIONAL_QUALIFICATION_RESEARCH.md) and [CORE-OD-04 decision paper](AFTER_FOUR_COMMERCIAL_CORE_OD_04_DECISION_PAPER.md) |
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
- No qualified professional or independent reviewer has been engaged and accepted for the applicable gap.
- No canonical commercial CSV has been populated with accepted evidence.
- The 22-row external dependency register is planning/control evidence only: every external activity remains unauthorized, every unit-economics result remains blocked, and no row represents a completed external fact.
- The five Owner-decision dependencies are exactly `BUY-CRO`, `BUY-CHE`, `BUY-BRO`, `BUY-MUF` and `PKG-ACQUISITION`. Their consolidated packet reduces future interaction but records no Owner answer; all five remain blocked.
- The campaign now retains 52 exact trial checks, including blank measurement-capability and nuisance-control records grounded in primary technical research; 48 MAKE shared-component assessments; 104 Product/Variant/channel packaging mappings; 20 independent-review index items; and a 21-task internal/external state ledger. Missing evidence and external action remain explicit; these controls create no observation, shared-component finding, declaration, review, test result or cost.

Supplier identity, quotations, prices, budgets, professional providers, and reviewers must not be invented. Restricted supplier, personal, or payment data must not enter canonical files; payment credentials are prohibited.

## Fail-closed execution sequence

1. The Owner selects an exact, ready CE-03 ballot and supplies every required scope, role, limit, and expiry input.
2. Authorized real-world work occurs outside the repository and returns originals through the CE-02 intake boundary.
3. Evidence is accepted separately from collection and from any canonical recording authorization.
4. Only an exact accepted manifest may update a canonical commercial artifact.
5. The validator is rerun and only the affected combination or gap is reassessed.

MAKE and BUY scopes progress independently. Packaging acquisition, fit, and commercial acceptance remain separate gates. E03/E04 commissioning waits for stated upstream closure. Quotation, transaction, receiving, Product approval, evidence acceptance, and data recording are distinct events.

VND publication remains blocked by `CORE-OD-04`. Integer display and framework defaults do not establish the rounding boundary, mode, sequence, residual treatment, correction/refund behavior, or tax interaction.

The campaign recommends boundary-specific fixed-point arithmetic for later Owner/qualified review, not as an approved policy. All 52 readiness rows remain `CORE_OD_04_UNRESOLVED_NO_PUBLICATION`.

## Integrity anchors

| Artifact | SHA-256 |
|---|---|
| Owner Decision Baseline at the Phase 1 control point | `dcff89c0e9d8aafdb7be79925ff698453b9229d03f02a59415f7ab322a2cfed3` |
| CE-02 control point | `fd48325dc3e89fcc34bb0c633f230bafca268dfc955d2f411ad8b7c41e8127fe` |
| Buy-vs-Make CSV | `0a38e636bf204ba29c1b6949318cdb2e604ee5090191f2e596235c7920eeb5e4` |
| MAKE CSV | `ff9c014580bd25b5ad76f8f73e5efa05d8e5fa10a3c218d4ce526a9ef2c20b38` |
| BUY CSV | `96e2d877d00b5671af5881c9da352dda64b552c28ec69703bee1390f7e758588` |
| Costing CSV | `3685a95253c042f7c156ef50546c5af670f4aeb8f533d0c194bee3aa16f1d827` |

The current CE-03 hash is `03e2f10c2a06d709d491077de265d18bd176e5306c314afd2befdf1021044be5`; the exact current 52-row readiness projection is `161231af822ab0b1ab62bdf950cc8ec93fd3b0712e79b0a0fc4f96da376ae8a7`. Historical Phase 1 acceptance remains anchored to `e12f3566a03987d628f2998b0150d48cddd53e04cb7a937e6e44eeca647ea1e8`; later discovery and packaging-recording amendments do not retroactively change that historical acceptance.

## Known risks and completion rule

- Public research and synthetic fixtures are reference/test inputs only.
- Waste, freight, tax, packaging, and rounding require one explicit basis and independent reproduction to avoid double counting.
- Evidence must never be copied across Product, Variant, channel, supplier, or R04/R05 scope without an accepted applicability rule.
- A successful validator run proves structural consistency only.

Commercial completion requires accepted source evidence, evidence-backed canonical inputs, reproducible calculations, resolved governing gaps, and the exact required Owner approvals. Until then, the program remains evidence- and decision-gated.

The delegated workstream assessment is **`COMPLETE_WITH_EXTERNAL_DEPENDENCIES`**: all repository-internal preparation and validation currently achievable under the mandate is complete, while Milestone A remains **`NOT_COMPLETE`** because the stated external facts, activities, evidence, decisions, professional input, and independent review do not exist.
