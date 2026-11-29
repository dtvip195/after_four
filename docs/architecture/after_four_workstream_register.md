# AFTER FOUR — Workstream register

**Document status:** CANONICAL

**Governance state:** Canonical workstream-routing register

**Owner:** AFTER FOUR repository maintainers

**Last reconciled:** 2026-11-30

**Scope:** Ownership, active sources and gate routing; no implementation authorization

| Workstream | Accountable domain or function | Active source(s) | Current classification | Historical or supporting material |
|---|---|---|---|---|
| Owner governance | Owner / project governance | [Owner Decision Baseline](after_four_owner_decision_baseline.md) | `CANONICAL` | Decision packages and ballots retain their stated candidate/accepted status. |
| Architecture | Cross-project architecture | [Architecture and ADR index](after_four_architecture_and_adr_index.md), [DDD Foundation](after_four_ddd_foundation.md) | `ACCEPTED_WITH_FORWARD_COMPLIANCE` | Earlier design phases remain historical evidence where they conflict with accepted ADRs. |
| Organization | Organization context | [Business Domain Model](after_four_business_domain_model.md), Organization sections of the [Data Dictionary](after_four_data_dictionary.md) | `IMPLEMENTED_BOUNDED_FOUNDATION` | Organization-audit design is a separately gated workstream. |
| Identity and authorization | Identity context | [Identity Authorization](after_four_identity_authorization.md), [Identity Technical Design](after_four_identity_technical_design.md) | `IMPLEMENTED_BOUNDED_SLICES` | Security reviews and owner-led gate evidence retain their own exact status. |
| Workforce | Workforce context | [Workforce implementation record](../research/workforce_employee_foundation_implementation.md) | `IMPLEMENTED_EMPLOYEE_FOUNDATION_REVIEWED` | Review evidence and follow-ups are consolidated in the implementation record; B2 assignment specimens are preserved externally and inactive. |
| Catalog and Pricing | Catalog and Pricing contexts | [Catalog Core Technical Design](after_four_catalog_core_technical_design.md), [Catalog Owner clarifications](../research/after_four_catalog_core_owner_clarifications.md), [Real Menu Pricing Specification](after_four_real_menu_pricing_specification.md) | `MIXED_IMPLEMENTATION_AND_PREPARATION` | Six superseded readiness/review iterations are Git-archived; commercial cost evidence cannot silently become canonical price data. |
| Orders, Payments and Preparation | Orders, Payments and Preparation contexts | [ADR-0012](adr/0012-ordering-payment-preparation-ddd-boundaries.md), [Order/Payment Phase 1](after_four_order_payment_implementation_phase1.md) | `IMPLEMENTED_BOUNDED_PHASE_1` | Later policy closure documents are preparation unless the baseline records Owner approval. |
| POS authorization | Identity, Organization and Workforce integration contracts | [POS status](after_four_pos_business_features_status.md), [Milestone 2A authorization foundation](after_four_pos_milestone_2a_authorization_foundation_design.md) | `GATED` | B2 runner-build history is in the [controlled archive](../archive/pos-2a-b2/2026-11-30-runner-build-authorization-chain.md). |
| Commercial validation | Commercial governance; consuming domain ownership remains explicit in each artifact | [Commercial executive report](../research/AFTER_FOUR_COMMERCIAL_PROGRAM_EXECUTIVE_REPORT.md), [primary-source inventory](../research/AFTER_FOUR_COMMERCIAL_PROGRAM_PRIMARY_SOURCE_INVENTORY.md) | `EVIDENCE_AND_DECISION_GATED` | Status and handoff iterations are consolidated; validators are read-only and fail closed; original Keynote/PDF sources are external artifacts. |
| Organization audit | Organization scope with Identity/security integration contracts | [Audit decision package](../research/organization_level_audit_foundation_decision_package.md), [security closure](../research/organization_level_audit_security_design_closure.md) | `DESIGN_AND_AUTHORIZATION_PREPARATION` | No audit database or runtime capability is activated by the documents. |
| Frontend product experience | Presentation layer, partitioned by business feature | [`frontend/src/features/`](../../frontend/src/features/) and [`design/`](../design/) | `EXISTING_IMPLEMENTATION_AND_HISTORY` | Historical prototypes do not establish business decisions. |

## Routing rules

- Determine the owning Bounded Context in the Business Domain Model before a source change.
- Route Owner decisions to the Owner Decision Baseline; route implementation state to the project status register.
- Route evidence identities and external locations to the evidence provenance index.
- Keep research with its workstream, but do not promote it to authority by cross-link alone.
