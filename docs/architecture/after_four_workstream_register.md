# AFTER FOUR — Workstream register

**Document status:** CANONICAL

**Governance state:** Canonical workstream-routing register

**Owner:** AFTER FOUR repository maintainers

**Last reconciled:** 2026-12-03 Commercial delegated campaign A–I reconciliation starting at `39dccbd8abad48af9597f3ba85a7addf44777f4e` after PR #176

**Scope:** Ownership, active sources and gate routing; no implementation authorization

| Workstream | Accountable domain or function | Active source(s) | Current classification | Historical or supporting material |
|---|---|---|---|---|
| Owner governance | Owner / project governance | [Owner Decision Baseline](after_four_owner_decision_baseline.md) | `CANONICAL` | Decision packages and ballots retain their stated candidate/accepted status. |
| Architecture | Cross-project architecture | [Architecture and ADR index](after_four_architecture_and_adr_index.md), [DDD Foundation](after_four_ddd_foundation.md) | `ACCEPTED_WITH_FORWARD_COMPLIANCE` | Earlier design phases remain historical evidence where they conflict with accepted ADRs. |
| Organization | Organization context | [Business Domain Model](after_four_business_domain_model.md), Organization sections of the [Data Dictionary](after_four_data_dictionary.md) | `IMPLEMENTED_BOUNDED_FOUNDATION` | Organization-audit design is a separately gated workstream. |
| Identity and authorization | Identity context | [Identity Authorization](after_four_identity_authorization.md), [Identity Technical Design](after_four_identity_technical_design.md) | `IMPLEMENTED_BOUNDED_SLICES` | Security reviews and owner-led gate evidence retain their own exact status. |
| Workforce | Workforce context | [Workforce implementation record](../research/workforce_employee_foundation_implementation.md), [Security Program completion](../research/AFTER_FOUR_SECURITY_PROGRAM_COMPLETION_REPORT.md) | `IMPLEMENTED_BOUNDED_COMMAND_FOUNDATION` | Employee creation has an atomic Organization Audit producer. Assignment commands remain route-inactive and lack their required Audit producer. |
| Catalog and Pricing | Catalog and Pricing contexts | [Catalog Core Technical Design](after_four_catalog_core_technical_design.md), [Catalog Owner clarifications](../research/after_four_catalog_core_owner_clarifications.md), [Real Menu Pricing Specification](after_four_real_menu_pricing_specification.md) | `MIXED_IMPLEMENTATION_AND_PREPARATION` | Six superseded readiness/review iterations are Git-archived; commercial cost evidence cannot silently become canonical price data. |
| Orders, Payments and Preparation | Orders, Payments and Preparation contexts | [ADR-0012](adr/0012-ordering-payment-preparation-ddd-boundaries.md), [Order/Payment Phase 1](after_four_order_payment_implementation_phase1.md) | `IMPLEMENTED_BOUNDED_PHASE_1_ROUTE_INACTIVE` | Branch and Payment commercial identity have database enforcement. Raw internal actor/scope inputs, missing exact bank-transfer capability, legacy audit provenance and the absent outbox consumer keep activation blocked. |
| POS authorization | Identity, Organization and Workforce integration contracts | [POS status](after_four_pos_business_features_status.md), [Milestone 2A authorization foundation](after_four_pos_milestone_2a_authorization_foundation_design.md) | `GATED` | B2 runner-build history is in the [controlled archive](../archive/pos-2a-b2/2026-11-30-runner-build-authorization-chain.md). |
| Commercial validation | Commercial governance; consuming domain ownership remains explicit in each artifact | [Commercial executive report](../research/AFTER_FOUR_COMMERCIAL_PROGRAM_EXECUTIVE_REPORT.md), [primary-source inventory](../research/AFTER_FOUR_COMMERCIAL_PROGRAM_PRIMARY_SOURCE_INVENTORY.md), [29-row canonical dependency register](../research/AFTER_FOUR_COMMERCIAL_EXTERNAL_DEPENDENCY_CLOSURE_REGISTER.csv) | `DELEGATED_CAMPAIGN_A_I_INTERNAL_WORK_COMPLETE__EXTERNAL_DEPENDENCIES_REMAIN` | Current scope is internal management reporting, not statutory accounting/tax/invoice software. Validators remain read-only/fail-closed: 0/52 verified/calculable, 0 intake records, 27 current dependency rows and two preserved out-of-scope rows. Eleven current rows are Owner-gated: the five Commercial external-action decisions plus six operational-control activation gates. Completed control design grants no runtime capability. |
| Organization audit | Platform package with Organization scope and Identity/security integration contracts | [Security Program completion](../research/AFTER_FOUR_SECURITY_PROGRAM_COMPLETION_REPORT.md), [Audit Evidence completion](../research/AFTER_FOUR_AUDIT_EVIDENCE_COMPLETION_REPORT.md) | `IMPLEMENTED_FIRST_PRODUCER_READER_UNACTIVATED` | Workforce employee creation is registered and atomic. Reader Application contracts exist, but composition now requires an explicit dedicated reader adapter; no reader credential/route or additional producer is active. |
| PostgreSQL and Restore security | Platform Database Security and Restore Control | [Security Program completion](../research/AFTER_FOUR_SECURITY_PROGRAM_COMPLETION_REPORT.md), [Restore hardening](../research/AFTER_FOUR_RESTORE_SECURITY_HARDENING_REPORT.md) | `IMPLEMENTED_LOCAL_FAIL_CLOSED_CONTROLS` | Exact ACL/function verification and local proofs do not establish Production credentials, provider controls, immutable backup custody or traffic exposure authority. |
| Frontend product experience | Presentation layer, partitioned by business feature | [ADR-0018](adr/0018-pos-frontend-ux-integration.md), [POS Frontend & UX Integration](after_four_pos_frontend_ux_integration.md), [`frontend/src/features/`](../../frontend/src/features/) and [`design/`](../design/) | `POS_2B_2F_INTEGRATED_WITH_RECORDED_LIMITATIONS` | Historical prototypes do not establish business decisions; source integration does not authorize deployment or Production operation. |

## Routing rules

- Determine the owning Bounded Context in the Business Domain Model before a source change.
- Route Owner decisions to the Owner Decision Baseline; route implementation state to the project status register.
- Route evidence identities and external locations to the evidence provenance index.
- Keep research with its workstream, but do not promote it to authority by cross-link alone.
