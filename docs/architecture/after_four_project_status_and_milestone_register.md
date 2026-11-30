# AFTER FOUR — Project status and milestone register

**Document status:** CANONICAL

**Governance state:** Canonical project-state register

**Owner:** AFTER FOUR repository maintainers

**Snapshot:** 2026-11-30 after POS-2A PR #144 integration baseline `073bedc2231c24db4dac438d11378618132a3a36`

**Authority boundary:** Reports verified state; does not grant a gate, runtime, database, deployment, or production authorization

## Current state

| Area | Verified state | Controlling detail | Next authority boundary |
|---|---|---|---|
| Repository integration | `development` is the integration branch. PR #141 merged documentation quality governance; PR #142 merged the Security & Trust Foundation; PR #143 reconciled its documentation; PR #144 integrated the POS-2A B1/B2 completion branch at `073bedc2231c24db4dac438d11378618132a3a36`. Local `development` and `origin/development` matched that commit at closure start. | [Documentation index](../README.md) | Review and merge later changes through a PR targeting `development`; no automatic merge. |
| Project-wide architecture | Layered DDD is `ACCEPTED` for new or modified source from 2026-11-15. Existing code is not automatically authorized for wholesale migration. | [ADR-0011](adr/0011-project-wide-layered-ddd.md) | Apply only within an explicitly authorized source-change scope. |
| POS Milestone 2A | B1 Policy Core and the B2 Workforce Employee Branch Assignment read/schema foundation are implemented, integrated and freshly verified. Identity composition connects the real Organization and Workforce query adapters, while Role Assignment, User–Employee Link and MFA evidence remain deferred fail-closed inputs. The order-dependent Payment false-concurrency/stall defect was traced to B2 proof-spec lifecycle gating and corrected without changing Payment production code. No business endpoint, mutation workflow, deployment or production use is active. | [POS status](after_four_pos_business_features_status.md), [completion report](../research/after_four_pos_2a_autonomous_completion_report.md) | Keep Milestone 2B and production activation separately gated. |
| POS-2A B2 disposable proof | The final focused closure suite passed 63 examples on disposable PostgreSQL 18.7, and two full randomized backend runs passed 560 examples each at seeds `24707` and `4653`. Successor runner/host preparation now remediates the three historical incompatibilities and defines strict build/execution authorization, database inventory, C01–C15, transfer and cleanup contracts. The successor is not built and Gate C2 is not executed. | [successor execution specification](after_four_pos_2a_gate_c2_successor_execution_specification.md), [B2 authorization chain](../archive/pos-2a-b2/2026-11-30-runner-build-authorization-chain.md) | Supply exact Authorization B for the bound one-build request; after actual immutable outputs and review, supply separate successor-bound Authorization C. No Gate PASS is currently possible. |
| Commercial foundation | Phase 1 acceptance is recorded. CE-02/CE-03 governance, BUY discovery preparation and fail-closed validation remain bounded planning/evidence work; they do not establish verified actual costs or menu publication authority. | [Phase 1 Owner acceptance](../research/AFTER_FOUR_COMMERCIAL_PHASE_1_OWNER_ACCEPTANCE_DECISION.md), [Commercial executive report](../research/AFTER_FOUR_COMMERCIAL_PROGRAM_EXECUTIVE_REPORT.md) | Follow the CE-03 ballots and exact implementation manifests; unresolved evidence remains unresolved. |
| Organization audit foundation | `IMPLEMENTED_EMPTY_FOUNDATION_WITH_LOCAL_ACCEPTANCE`: PR #142 implemented the empty-by-default `Platform::AuditEvidence` Organization-level store and Application/transaction boundary, PostgreSQL privilege and Rails runtime-pool acceptance harnesses, and a separately stored Restore Control ledger with a locally accepted unified orchestrator. The migration-managed event catalog is empty by default; no business or system producer, reader, runtime route/job, deployment mechanism, Compose exposure gate, or Production recovery capability is activated. | [Security & Trust checkpoint](../research/AFTER_FOUR_SECURITY_TRUST_FOUNDATION_COMPLETION_REPORT.md), [PostgreSQL privilege acceptance](../research/AFTER_FOUR_POSTGRESQL_PRIVILEGE_BOUNDARY_ACCEPTANCE_REPORT.md), [Rails runtime-pool acceptance](../research/AFTER_FOUR_RAILS_RUNTIME_CREDENTIAL_CONNECTION_POOL_ACCEPTANCE_REPORT.md), [Restore Control acceptance](../research/AFTER_FOUR_RESTORE_RECOVERY_TRUST_CONTROL_PLANE_ACCEPTANCE_REPORT.md), [Unified orchestrator acceptance](../research/AFTER_FOUR_UNIFIED_RESTORE_ORCHESTRATOR_ACCEPTANCE_REPORT.md) | Registration, producer/reader wiring, runtime activation, deployment, operational acceptance and Production Authorization each remain separately gated. Local disposable acceptance is not Production readiness or Owner authorization for a later producer. |
| Workforce employee foundation | The Employee identity foundation and the read-only Employee Branch Assignment B2 foundation are implemented. PostgreSQL independently enforces scope, temporal overlap and immutable-history controls. No production writer, backfill or assignment-administration workflow exists. | [Implementation record](../research/workforce_employee_foundation_implementation.md), [POS completion report](../research/after_four_pos_2a_autonomous_completion_report.md) | Assignment mutation and operational activation require separate Audit-backed authorization. |
| Identity security and authorization foundation | A bounded Devise-backed User/session slice and deny-by-default trusted authorization foundation are implemented. `/api/v1/auth/session` supports sign-in, own-session read, and CSRF-protected sign-out. This is not Milestone 2B approval, production security acceptance, or business-operation authorization. | [Identity and Branch Authorization](after_four_identity_authorization.md), [Identity review checklist](after_four_identity_security_review_checklist.md) | Keep ADR-0006 Proposed; resolve the recorded security, deployment, audit, recovery, MFA, rate-limit, legal/privacy, and business-assignment prerequisites before any broader activation. |
| Frontend | React/TypeScript/Vite foundation and historical design phases are present. No new UI behavior is introduced by consolidation. | [`frontend/`](../../frontend/), [`design/`](../design/) | Feature work requires a separately scoped implementation task. |

## Global constraints

1. The [Owner Decision Baseline](after_four_owner_decision_baseline.md) controls Owner-confirmed business decisions.
2. Documentation acceptance is not operational approval.
3. No dormant capability, database change, infrastructure action, or production operation is authorized by this register.
4. Candidate artifacts stay candidates until their exact approval protocol is satisfied.
5. Historical test results are evidence of the recorded snapshot only and are not represented as current test execution.

## Register maintenance

Update a row only when the controlling detail or new verified evidence changes state. Record the exact source and boundary; do not summarize a proposed decision as approved or a successful narrower action as authority for a later gate.
