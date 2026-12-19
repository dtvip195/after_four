# AFTER FOUR documentation index

**Document status:** CANONICAL

**Governance state:** Canonical documentation entry point

**Owner:** AFTER FOUR repository maintainers

**Last reconciled:** 2026-12-16 after Brand-rooted repository modernization

**Scope:** Navigation and source-of-truth routing; this index grants no implementation or operational authority

Start here. Detailed documents remain authoritative only for the responsibility assigned below. A proposal, ballot, candidate, research report, or evidence artifact does not become an Owner decision merely because it is linked from this index.

## Canonical control plane

| Need | Authoritative source |
|---|---|
| Owner-confirmed business and architecture decisions | [Owner Decision Baseline](architecture/after_four_owner_decision_baseline.md) |
| Current target architecture | [ADR-0026](architecture/adr/0026-brand-rooted-repository-architecture.md) and [Business Domain Model](architecture/after_four_business_domain_model.md) |
| Repository modernization audit and removals | [Repository Architecture Audit](architecture/after_four_repository_architecture_audit.md) and [Legacy Cleanup Register](architecture/after_four_legacy_cleanup_register.md) |
| Implemented capability summary | [Current Capability Inventory](architecture/after_four_current_capability_inventory.md) |
| Current project and milestone state | [Project status and milestone register](architecture/after_four_project_status_and_milestone_register.md) |
| Workstream ownership, active source and next gate | [Workstream register](architecture/after_four_workstream_register.md) |
| Evidence location, provenance and verification boundary | [Evidence provenance index](architecture/after_four_evidence_provenance_index.md) |
| Accepted architecture, ADR state and dependency direction | [Architecture and ADR index](architecture/after_four_architecture_and_adr_index.md) |
| Canonical data, schemas, commercial inputs and original source artifacts | [Canonical data and artifact register](architecture/after_four_canonical_data_and_artifact_register.md) |
| Superseded and noncanonical historical material | [Controlled historical archive](archive/README.md) |
| Removed-document provenance and canonical replacements | [Documentation disposition manifest](archive/document-disposition-2026-11-30.csv) |

The registers route readers to detail instead of restating it. If a register conflicts with the Owner Decision Baseline, the baseline controls Owner-confirmed decisions. ADR-0026 controls the current hierarchy and authority model. Organization, Role Assignment, ordinary-account MFA/WebAuthn, Owner POS, and prior Owner-governance wording in older documents is classified historical and grants no current authority.

## Product and engineering detail

- Domain ownership and vocabulary: [Business Domain Model](architecture/after_four_business_domain_model.md).
- Project-wide source-code responsibilities: [DDD Foundation](architecture/after_four_ddd_foundation.md) and [ADR-0011](architecture/adr/0011-project-wide-layered-ddd.md).
- Core platform dependency decisions and integration conventions: [Core platform dependencies](architecture/after_four_core_platform_dependencies.md).
- API surface: [API Contract](architecture/after_four_api_contract.md) and [API Error Catalog](architecture/after_four_api_error_catalog.md).
- Data model: [Data Dictionary](architecture/after_four_data_dictionary.md), [Data Integrity Rules](architecture/after_four_data_integrity_rules.md), and [ERD](architecture/after_four_erd.md).
- Frontend design history: [`design/`](design/).
- Owner Catalog/Menu UI scope and policy boundary: [Owner Catalog/Menu UI](development/after_four_owner_catalog_menu.md).
- Testing standards: [Testing Standards](development/after_four_testing_standards.md).
- Recurring manual Development and Production updates: [Manual deployment runbook](../DEPLOY.md).
- Local macOS container setup: [Local Docker first build](development/after_four_local_docker_first_build.md).
- Windows 11 Production environment construction: [Windows 11 Production first build](deployment/windows/after_four_windows_production_first_build.md).
- POS-2A Gate C2 successor technical contract and current authorization boundary: [Gate C2 successor execution specification](architecture/after_four_pos_2a_gate_c2_successor_execution_specification.md).
- POS 2E Preparation architecture and sequential implementation manifest: [ADR-0015](architecture/adr/0015-pos-2e-preparation-execution.md) and [POS 2E Preparation Execution Design](architecture/after_four_pos_2e_preparation_execution_design.md).
- POS 2F Payment settlement, reconciliation and financial corrections: [ADR-0017](architecture/adr/0017-pos-2f-payment-settlement-and-financial-corrections.md) and [POS 2F engineering completion report](research/after_four_pos_2f_engineering_completion_report.md).
- POS 2B–2F browser integration: [ADR-0018](architecture/adr/0018-pos-frontend-ux-integration.md), [POS Frontend & UX Integration](architecture/after_four_pos_frontend_ux_integration.md), and [completion report](research/after_four_pos_frontend_ux_integration_completion_report.md).
- Stage A–E implementation evidence: [Stage A](development/after_four_stage_a_completion_report.md), [Stage B](development/after_four_stage_b_completion_report.md), [Stage C](development/after_four_stage_c_completion_report.md), [Stage D](development/after_four_stage_d_completion_report.md), and [Stage E](development/after_four_stage_e_completion_report.md). Completion reports prove their recorded source/test snapshots; they do not grant deployment, shared-database migration, legal acceptance, provider activation, or Production authority.
- Inventory ownership and append-only stock ledger: [ADR-0022](architecture/adr/0022-stage-d-inventory-context-and-ledger.md).
- Development verification conventions: [Testing Standards](development/after_four_testing_standards.md). Production preparation remains governed by the [Production deployment checklist](development/after_four_production_deployment_checklist.md) and its explicit external gates.
- Repository-wide architecture, code-quality, documentation and Docker modernization evidence: [Project Quality Modernization Completion Report](development/after_four_project_quality_modernization_completion_report.md).
- Public/LAN-only deployment and café operations: [ADR-0023](architecture/adr/0023-public-private-ingress-and-cafe-server-runtime.md), [Windows 11 Production first build](deployment/windows/after_four_windows_production_first_build.md), [MacBook build/Windows release](development/after_four_macbook_build_and_windows_release_runbook.md), [Cloudflare public and LAN-only Root ingress](development/after_four_public_private_ingress_and_vpn_runbook.md), [reliability/monitoring](development/after_four_cafe_server_reliability_monitoring_runbook.md), [Owner acceptance](development/after_four_first_branch_operational_acceptance_package.md), and [initiative completion evidence](development/after_four_post_merge_operational_readiness_completion_report.md).
- Native tablet/mobile: [Architecture](architecture/after_four_mobile_architecture.md), [API/security](architecture/after_four_mobile_api_and_security.md), [feature parity](architecture/after_four_mobile_feature_parity.md), [hardware/offline](architecture/after_four_mobile_hardware_and_offline.md), [ADR-0024](architecture/adr/0024-native-mobile-session-adapter.md), and [development/release/acceptance](development/after_four_mobile_development_release_and_acceptance.md). Repository implementation is authorized and present; physical devices, passkeys, exact printers, signing and publication remain external gates.
- Research and gated preparation: [`research/`](research/). Research is evidence or preparation, not authority unless an authoritative decision source explicitly accepts it.

## Status language

Every maintained Markdown document except the repository's `AGENTS.md` instruction file declares exactly one lifecycle value in `Document status`:

- `CANONICAL`: controls the responsibility expressly assigned to the document.
- `ACTIVE`: current supporting guidance, evidence, implementation record, or work package; it is authoritative only where a canonical source explicitly assigns that responsibility.
- `PROPOSED`: candidate design, decision, or authorization that has not received its required approval.
- `SUPERSEDED`: retained in place for historical context but replaced by a named or registered current source.
- `ARCHIVED`: retained under the controlled archive for provenance or recovery, never as current authority.

Lifecycle status is separate from a document's decision, implementation, review, or workstream state. Values such as `Accepted`, `OWNER_CONFIRMED`, `IMPLEMENTED`, or `NOT_AUTHORIZED` keep their narrower meaning in `Decision status`, `Governance state`, or the relevant body text; they are not document lifecycle values. `EXTERNAL_EVIDENCE` describes evidence custody, not a document status.

## Maintenance rule

Update the narrow authoritative register and link to detailed evidence. Do not create another project-wide summary. Preserve historical decision wording and evidence hashes; classify superseded records in the controlled archive rather than silently rewriting them.

Historical working documents removed during consolidation remain reproducible from the Git object named in the disposition manifest. Restore one only when its unique detail becomes operationally necessary; do not reintroduce superseded status chains as active navigation.

## Inherited ownership and status

Explicit authority metadata inside a document takes precedence. The lifecycle value classifies the document but never grants an implementation gate, Owner approval, or broader authority:

| Location or registration | Inherited owner | Inherited status and relationship |
|---|---|---|
| Documents named in the canonical control-plane table | Owner named by the linked register, otherwise repository maintainers | `CANONICAL` only for the responsibility assigned by that register. |
| Accepted ADRs under `architecture/adr/` | AFTER FOUR architecture maintainers | The status declared inside the ADR; related architecture documents are supporting guidance. |
| Other `architecture/` documents | AFTER FOUR architecture maintainers | Usually `ACTIVE` or `PROPOSED`; authoritative only where a canonical register or accepted ADR expressly assigns responsibility. |
| `research/` | Accountable workstream in the [workstream register](architecture/after_four_workstream_register.md) | `ACTIVE` evidence or `PROPOSED` preparation; never an Owner decision or implementation authorization by location alone. |
| `design/`, `planning/`, `development/`, and `testing/` | AFTER FOUR repository maintainers | Current standards may be `CANONICAL` or `ACTIVE`; replaced design phases are `SUPERSEDED`. |
| `archive/` | AFTER FOUR repository maintainers | The archive index is `CANONICAL` for historical routing; archived records are `ARCHIVED` and never active implementation authority. |

Only the control-plane documents, accepted ADRs, executable repository artifacts, and sources explicitly assigned by those records are active authorities. Every other retained document is supporting or historical and must be interpreted through the applicable register.
