# AFTER FOUR — Architecture and ADR index

**Document status:** CANONICAL

**Governance state:** Canonical architecture navigation

**Owner:** AFTER FOUR architecture maintainers

**Last reconciled:** 2026-12-16

**Scope:** Accepted architecture routing; does not authorize unrelated migration or feature work

## Architectural baseline

The system is a Rails API modular monolith with PostgreSQL and a React/TypeScript/Vite frontend. Backend Bounded Contexts live below `backend/app/contexts/` while retaining top-level Ruby namespaces. [ADR-0011](adr/0011-project-wide-layered-ddd.md) controls Layered DDD responsibility and dependency direction for new or modified source within an authorized task.

| Concern | Canonical source |
|---|---|
| Brand-rooted target architecture | [ADR-0026](adr/0026-brand-rooted-repository-architecture.md), [Business Domain Model](after_four_business_domain_model.md) |
| Repository audit, cleanup, and capabilities | [Repository Architecture Audit](after_four_repository_architecture_audit.md), [Legacy Cleanup Register](after_four_legacy_cleanup_register.md), [Current Capability Inventory](after_four_current_capability_inventory.md) |
| Owner-confirmed architecture decisions | [Owner Decision Baseline](after_four_owner_decision_baseline.md) |
| Domain ownership and terminology | [Business Domain Model](after_four_business_domain_model.md) |
| Layer responsibilities and application guidance | [DDD Foundation](after_four_ddd_foundation.md) |
| API contracts and errors | [API Contract](after_four_api_contract.md), [API Error Catalog](after_four_api_error_catalog.md) |
| Data definitions and integrity | [Data Dictionary](after_four_data_dictionary.md), [Data Integrity Rules](after_four_data_integrity_rules.md), [ERD](after_four_erd.md) |
| Security boundaries | [Security Threat Model](after_four_security_threat_model.md) plus context-specific accepted reviews |
| Core platform dependencies and integration conventions | [Core platform dependencies](after_four_core_platform_dependencies.md) |
| Internal frontend visual and interaction system | [Design System](after_four_design_system.md), [Design Decision Register](after_four_design_decision_register.md) |
| Platform Administration and Owner admission | [ADR-0027](adr/0027-platform-root-owner-admission-authority.md), [ADR-0026](adr/0026-brand-rooted-repository-architecture.md), [ADR-0021](adr/0021-qualified-majority-owner-governance.md), [Root operational recovery](after_four_platform_root_operational_recovery.md), [notification delivery](after_four_email_delivery_architecture.md), [Production infrastructure](after_four_production_infrastructure_architecture.md), [Production security assessment](after_four_production_security_assessment.md), [ADR-0023](adr/0023-public-private-ingress-and-cafe-server-runtime.md) |
| Public/LAN-only ingress and café runtime | [ADR-0023](adr/0023-public-private-ingress-and-cafe-server-runtime.md), [Windows 11 first-build runbook](../deployment/windows/after_four_windows_production_first_build.md), [public/LAN-only ingress runbook](../development/after_four_public_private_ingress_and_vpn_runbook.md), [reliability/monitoring](../development/after_four_cafe_server_reliability_monitoring_runbook.md) |
| Native mobile application | [Architecture](after_four_mobile_architecture.md), [API/security](after_four_mobile_api_and_security.md), [feature parity](after_four_mobile_feature_parity.md), [hardware/offline](after_four_mobile_hardware_and_offline.md), [ADR-0024](adr/0024-native-mobile-session-adapter.md), [development/release](../development/after_four_mobile_development_release_and_acceptance.md) |
| Stage A–C launch and operational controls | [Project status](after_four_project_status_and_milestone_register.md), [Stage A completion](../development/after_four_stage_a_completion_report.md), [Stage B decisions](after_four_stage_b_delegated_owner_decisions.md), [Stage B completion](../development/after_four_stage_b_completion_report.md), [Stage C decisions](after_four_stage_c_delegated_owner_decisions.md), [Stage C completion](../development/after_four_stage_c_completion_report.md) |
| Inventory and cost visibility | [ADR-0022](adr/0022-stage-d-inventory-context-and-ledger.md), [Stage D delegated decisions](after_four_stage_d_delegated_owner_decisions.md), [completion report](../development/after_four_stage_d_completion_report.md) |
| Stage E growth and platform maturity | [Delegated decisions](after_four_stage_e_delegated_owner_decisions.md), [Vietnam privacy/legal research](../research/after_four_stage_e_vietnam_privacy_legal_research_2026_12_13.md), [completion report](../development/after_four_stage_e_completion_report.md) |

## ADR register

| ADR | Decision |
|---|---|
| [0001](adr/0001-rails-modular-monolith.md) | Rails modular monolith |
| [0002](adr/0002-ruby-rails-version-baseline.md) | Ruby and Rails version baseline |
| [0003](adr/0003-postgresql-version-baseline.md) | PostgreSQL version baseline |
| [0004](adr/0004-uuid-primary-keys.md) | UUID primary keys |
| [0005](adr/0005-backend-repository-structure.md) | Backend repository structure |
| [0006](adr/0006-authentication-session-topology.md) | Authentication and session topology |
| [0007](adr/0007-background-jobs-and-outbox.md) | Background jobs and outbox |
| [0008](adr/0008-deployment-environments.md) | Deployment environments |
| [0009](adr/0009-api-conventions-versioning.md) | API conventions and versioning |
| [0010](adr/0010-database-migrations-and-schema.md) | Database migrations and schema |
| [0011](adr/0011-project-wide-layered-ddd.md) | Project-wide Layered DDD |
| [0012](adr/0012-ordering-payment-preparation-ddd-boundaries.md) | Ordering, Payment and Preparation boundaries |
| [0013](adr/0013-integrated-security-program-architecture.md) | Integrated security program architecture and authorization |
| [0014](adr/0014-pos-2d-order-operations-and-payment-lifecycle.md) | POS 2D Order operations and lifecycle-dependent Payment targets |
| [0015](adr/0015-pos-2e-preparation-execution.md) | POS 2E Preparation and Kitchen Execution |
| [0016](adr/0016-pos-2e-settlement-and-worker-authority.md) | POS 2E settlement, recovery evidence and worker authority |
| [0017](adr/0017-pos-2f-payment-settlement-and-financial-corrections.md) | POS 2F settlement, reconciliation, and financial corrections |
| [0018](adr/0018-pos-frontend-ux-integration.md) | POS 2B–2F frontend and UX integration |
| [0019](adr/0019-pos-frontend-design-system-and-operational-ux.md) | POS frontend Design System and operational UX safeguards |
| [0020](adr/0020-platform-administration-identity-and-governance.md) | **Superseded** Organization hierarchy and prior governance coordination |
| [0021](adr/0021-qualified-majority-owner-governance.md) | Qualified-majority non-admission Owner lifecycle governance; admission amended by ADR-0027 |
| [0022](adr/0022-stage-d-inventory-context-and-ledger.md) | Stage D Inventory context and append-only stock ledger |
| [0023](adr/0023-public-private-ingress-and-cafe-server-runtime.md) | Public/LAN-only ingress separation and Windows 11 café-server runtime |
| [0024](adr/0024-native-mobile-session-adapter.md) | Native mobile opaque Session transport and secure-storage boundary |
| [0025](adr/0025-brand-authentication-and-permission-profiles.md) | Brand authentication and Permission Profiles; transitional bridge contracted |
| [0026](adr/0026-brand-rooted-repository-architecture.md) | Brand-rooted repository architecture and legacy contraction |
| [0027](adr/0027-platform-root-owner-admission-authority.md) | Root-exclusive Owner creation and Brand assignment authority |

The status declared inside each ADR controls. This index does not upgrade proposed or superseded decisions.

## Source-change checklist

1. Confirm task authorization and the owning Bounded Context.
2. Apply only responsibilities that exist: Domain rules, Application orchestration, Infrastructure mechanisms and Presentation adaptation.
3. Preserve inward dependency direction and explicit cross-context contracts.
4. Add abstractions only for demonstrated seams.
5. Report encountered legacy violations without expanding scope into wholesale migration.
