# AFTER FOUR — Canonical data and artifact register

**Document status:** CANONICAL

**Governance state:** Canonical data/artifact routing register

**Owner:** AFTER FOUR repository maintainers

**Last reconciled:** 2026-12-16

**Scope:** Identifies authoritative artifacts and source originals; does not accept evidence or authorize data publication

| Artifact family | Canonical or original source | Classification and boundary |
|---|---|---|
| Repository target architecture | [ADR-0026](adr/0026-brand-rooted-repository-architecture.md), [Business Domain Model](after_four_business_domain_model.md) | Current Brand-rooted architecture. Supersedes Organization and duplicate-authorization designs. |
| Repository modernization audit | [Repository Architecture Audit](after_four_repository_architecture_audit.md), [Legacy Cleanup Register](after_four_legacy_cleanup_register.md), [Current Capability Inventory](after_four_current_capability_inventory.md) | Canonical review routing for the 2026-12-16 modernization. |
| Domain data definitions | [Data Dictionary](after_four_data_dictionary.md), [Data Integrity Rules](after_four_data_integrity_rules.md), [ERD](after_four_erd.md) | Canonical design detail subject to accepted ADRs and actual schema evidence. |
| PostgreSQL schema | `backend/db/structure.sql` and migrations under `backend/db/migrate/` | Executable repository state. Historical or detached B2 migrations are not active schema. |
| API payloads | [API Contract](after_four_api_contract.md) and [API Error Catalog](after_four_api_error_catalog.md) | Canonical documented interface, reconciled against implementation when changed. |
| Internal frontend Design System | [Design System](after_four_design_system.md), [Design Decision Register](after_four_design_decision_register.md), and accepted [ADR-0019](adr/0019-pos-frontend-design-system-and-operational-ux.md) | Canonical delegated baseline for the internal POS frontend. Does not approve official marketing artwork, dark theme, Production use, or business capabilities absent from backend authority. |
| Commercial planning inputs | `docs/architecture/after_four_commercial_v1_*.csv` | Planning inputs with the status encoded by their governing commercial documents; not verified actual cost by presence alone. |
| Commercial evidence register | `docs/research/AFTER_FOUR_COMMERCIAL_EVIDENCE_INTAKE_REGISTER.csv` | Evidence-intake register. A populated cell is not automatic acceptance or publication authority. |
| Commercial validation code | `docs/research/commercial_validation/` | Read-only, fail-closed validation and scenario analysis; it writes no canonical commercial artifact. |
| Original commercial Keynote A | Recovery checkpoint `sources/Phương án Kinh doanh Quán Cafe AFTER FOUR.key` | Original, SHA-256 `9bd17738617216a058a9423d545f7f9532064c7f4f97b6661aa18c0af7ff7796`. Distinct from Keynote B. |
| Original commercial Keynote B | Recovery checkpoint `sources/Phương án Kinh doanh Quán Cafe AFTER FOUR 2.key` | Original, SHA-256 `383c9d7827e195d09530cf9be4fb6bf2a9c6b2fa069e4e644fa7cb9e8bb0d5ae`. Distinct from Keynote A. |
| Original commercial PDF export | Recovery checkpoint `sources/Báo cáo Tổng hợp Phương án Kinh doanh AFTER FOUR.pdf` | Original export, SHA-256 `a67799eb936298a301b2cfb483de1d9c855dce21b12b0b5f3338a6d2a4490b1e`. |
| Full pre-consolidation repository source | Recovery checkpoint Git bundle, Git metadata archive and per-worktree snapshots | Reconstruction source; see the [recovery manifest](../archive/consolidation/2026-11-30-recovery-manifest.md). |

## Conflict rule

When two artifacts disagree, do not choose by recency alone. Use the Owner Decision Baseline for Owner decisions, accepted ADRs for architecture, executable migrations/`structure.sql` for repository schema state, and explicit evidence classifications for commercial facts. Preserve the conflicting original and record the unresolved conflict.
