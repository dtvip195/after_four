# AFTER FOUR — Workstream Register

**Document status:** CANONICAL

**Last reconciled:** 2026-12-17

| Workstream | Owning context/function | Current source | State |
|---|---|---|---|
| Architecture | cross-project | [ADR-0026](adr/0026-brand-rooted-repository-architecture.md), [DDD Foundation](after_four_ddd_foundation.md) | Brand-rooted contract implemented |
| Brand/Branch directory | Brand Management | [Business Domain Model](after_four_business_domain_model.md) | Direct Brand ancestry implemented |
| Identity | Identity | [Identity and Authorization](after_four_identity_authorization.md) | Separate Root/Owner/workforce planes implemented |
| Access Control | Access Control | [Capability Inventory](after_four_current_capability_inventory.md) | Workforce uses exact pinned Permission Profile capabilities; Owner uses current active Brand ownership |
| Workforce | Workforce | executable source and request/domain specs | Brand employment/Branch eligibility implemented |
| Platform Administration | Platform/Identity/Brand Management | [Platform Administration](after_four_platform_administration.md) | Brand/Owner/security/support operations implemented |
| Owner Dashboard/Growth | Reporting/Owner Administration | [Owner Dashboard architecture](../development/after_four_owner_platform_dashboard_architecture.md) | implemented; production acceptance external |
| Catalog/Pricing | Catalog | Catalog source/specs; Owner baseline | implemented except Price publication decision |
| Orders/Payments/Preparation | respective contexts | ADRs 0012 and 0014–0017; executable source | implemented; provider/production gates external |
| Cash/Reporting | Cash Management/Reporting | executable source and Stage B evidence | implemented; physical rehearsal external |
| Inventory | Inventory | ADR-0022 and executable source | implemented; real master data/UAT external |
| Customers/Loyalty | Customers/Loyalty | executable source and Stage E evidence | implemented; legal/real-data gates external |
| Mobile | mobile app plus API contracts | ADR-0024 and mobile source/tests | implemented; signing/device/store gates external |
| Deployment/operations | platform operations | ADR-0023 and deployment runbooks | separately gated; not authorized by source refactor |
| Commercial validation | commercial governance | [Commercial executive report](../research/AFTER_FOUR_COMMERCIAL_PROGRAM_EXECUTIVE_REPORT.md), [29-row canonical dependency register](../research/AFTER_FOUR_COMMERCIAL_EXTERNAL_DEPENDENCY_CLOSURE_REGISTER.csv), and validators | A–I internal work is complete while external dependencies remain: 27 current dependency rows and two preserved out-of-scope rows; six operational-control activation gates grant no runtime authority; 0/52 costs are verified or calculable and evidence intake remains empty |

Older workstream records that name Organization, Role Assignment, ordinary-account MFA/WebAuthn, or
Owner POS describe removed architecture. Earlier Owner admission-voting rules are historical evidence;
non-admission governance remains current under amended ADR-0021 and Root admission follows ADR-0027.
