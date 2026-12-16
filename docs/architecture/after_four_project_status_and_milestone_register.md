# AFTER FOUR — Project Status and Milestone Register

**Document status:** CANONICAL

**Snapshot:** 2026-12-06 on `development`; POS 2F starts from verified baseline `3128464923cb850247a65047b941ecf3b80e048a` and has verified implementation checkpoint `48071fd`

**Current architecture snapshot:** 2026-12-16, source branch `refactor/repository-architecture-legacy-cleanup`

**POS Milestone 2B integration:** PR #180 merged as `8a3b75efbca9ff5d17b5b50d4e9b5482e664373e` into `development`

**POS Milestone 2C integration:** PR #183 merged the Catalog foundation as `9d730297698626cd9217377dd2da3cdcd8a70977`; PRs #184 through #187 integrated its security, integrity, audit, DDD and populated-migration remediations, ending with PR #187 merge `e79c839c3f4adce82704b65cb0572f341feafd45`

**POS Milestone 2D roadmap state:** `ORDER_OPERATIONS_IMPLEMENTED_AND_INTEGRATED`

**POS Milestone 2E roadmap state:** `POS_2E_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS — NOT_DEPLOYED_OR_PRODUCTION_AUTHORIZED`

**POS Milestone 2F roadmap state:** `POS_2F_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS — NOT_DEPLOYED_OR_PRODUCTION_AUTHORIZED`

**Commercial campaign integration checkpoint:** The campaign verification recorded synchronized `development` at `2b94f14c297d2670d5e2e27f7919776657fc8075` after PR #178, containing PR #177 merge
`107d7d6097c27580def51dd39d636ed1b975863c`. These identifiers preserve historical integration
provenance; they do not claim that the repository remains at that revision.

**Authority boundary:** Reports repository state only; grants no deployment, production migration,
operational acceptance, legal approval, or Production Authorization.

## Current state

| Area | State |
|---|---|
| Brand-rooted architecture | Implemented in source and schema; final review verification in progress |
| Organization contraction | Removed from active source/schema/API/tests/scripts; historical docs classified |
| Owner relationship | One authoritative `owner_brand_assignments` model |
| Workforce authorization | One authoritative Permission Profile membership model |
| Root security | Isolated singleton PIN/TOTP/recovery and Root-only WebAuthn controls retained |
| Owner Dashboard/Growth/onboarding | Preserved and reconciled with direct Brand/Branch hierarchy |
| POS 2B–2F and Stage A–E software | Implemented source; production/physical acceptance remains external |
| Native mobile | Implemented source and automated tests; device/signing/store acceptance external |
| Catalog Price publication | Policy-gated pending exact Owner decision |
| Commercial validation | Internal A–I documentation complete; the 29-row canonical register contains 27 current dependencies and two historical out-of-scope rows, including six operational-control activation gates; evidence intake, verified costs, external decisions, and runtime activation remain incomplete |

## Current review sources

- [Repository Architecture Audit](after_four_repository_architecture_audit.md)
- [Legacy Cleanup Register](after_four_legacy_cleanup_register.md)
- [Current Capability Inventory](after_four_current_capability_inventory.md)
- [ADR-0026](adr/0026-brand-rooted-repository-architecture.md)

Historical milestone completion reports remain evidence for their recorded commits and commands. They
do not override current architecture or prove the uncommitted modernization diff.

## External and future gates

- Production database migration and deployment rehearsal.
- Production Root credential/bootstrap and recovery custody.
- Physical Branch/device/printer/network acceptance.
- Provider credentials and real bank/email integration activation.
- Qualified privacy/legal review and real customer/employee data acceptance.
- Exact Catalog Price publication policy decision.
