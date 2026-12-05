# AFTER FOUR — POS Business Features Workstream Status

**Document status:** ACTIVE

**Updated:** 2026-12-06

**Current process revision:** `POS-2F-PAYMENT-SETTLEMENT-COMPLETION-2026-12-06-R2`

**Historical preparation baseline:** `POS-2A-B1-EXTERNAL-REVIEW-2026-11-27-R1`

**Current milestone:** Milestone 2F — Payment & Settlement; engineering complete with recorded limitations

**Current integration:** POS 2B through POS 2E remain integrated; POS 2F source is implemented directly on `development` from baseline `3128464923cb850247a65047b941ecf3b80e048a` through verified implementation checkpoint `48071fd`

**Current verdict:** `POS_2F_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS — NOT_DEPLOYED_OR_PRODUCTION_AUTHORIZED`

> **2026-12-06 POS 2F engineering completion.** Accepted [ADR-0017](adr/0017-pos-2f-payment-settlement-and-financial-corrections.md) is implemented and verified on `development`: authenticated exact cash settlement; canonical Organization Audit; controlled manual bank evidence with server-derived reconciliation; separate partial/full Refunds with explicit Owner approval; and a protected, redacted Payment-activity history. Only unique exact bank-origin evidence may settle and trigger the existing POS 2E handoff. Customer claims, under/over/duplicate/conflicting evidence and unlinked transfers fail closed. The full 1,034-example backend run, 493-example cross-milestone focus, disposable database proofs, architecture/static/security checks, documentation verification and frontend build gates passed. Provider execution, automated bank intake, cash-drawer accountability, partial/split tender, frontend integration, deployment and Production operations remain absent. The [completion report](../research/after_four_pos_2f_engineering_completion_report.md) owns exact evidence and limitations.

> **2026-12-05 POS 2E post-merge engineering verification.** The exact PR #195 merge baseline passed actual runtime/worker login checks, forward migration and schema-equivalence checks, separate-connection concurrency, two full 1,009-example randomized backend runs including former failure seed `9230`, focused POS 2B/2C/2D/2E and Identity/Workforce regressions, architecture/static/security gates, and frontend typecheck/lint/build. DOC-01 and DOC-02 are reconciled. The engineering outcome is `POS_2E_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS`; shared worker-login identity, cash-only runtime settlement, the coordinated deployment barrier and every operational/Production gate remain explicit limitations.

> **2026-12-05 POS 2E authority-completion integration.** PR #195 merged the [ADR-0016](adr/0016-pos-2e-settlement-and-worker-authority.md) implementation into `development` as `99e4f76b8127f6374f13bf5a3040373f13cf06ce`. The integrated source removes generic runtime Payment/Attempt DML, requires an exact transaction-bound cash settlement transition before Preparation handoff, stores evidence-backed Preparation failures, removes worker Attempt-table reads and lease-token projections, and records a fail-closed deployment barrier. Integration is not deployment, Operational Acceptance, First Branch readiness, or Production Authorization.

> **Historical 2026-12-05 POS 2E corrective hardening candidate.** Before integration, the corrective candidate closed the independent review's database-bypass, abandoned-attempt, lock/snapshot, poison-event, replay, ETag/Audit/invocation, Application-policy, migration-preflight and readiness-pagination findings in source. Protected transitions require transaction-bound private contexts and exact Audit/receipt completion under actual runtime roles. Intake uses fenced leases, an eight-attempt budget, bounded backoff and immutable quarantine. Readiness is keyset-paginated to a stable observation horizon rather than limited to the oldest 100 rows. Migrations `1040`–`1060` fail closed with bounded lock/statement timeouts and no fabricated history. PRs #194 and #195 later integrated this source; integration remains distinct from deployment and operational qualification.

> **Historical 2026-12-05 POS 2E source implementation candidate.** The feature branch implemented eligible Dispatch intake, immutable Ticket/Item evidence, Branch queue/detail reads, Item/Ticket commands, atomic system/human Audit, PostgreSQL integrity and concurrency, bounded recovery classification/readiness, and a dedicated least-privilege worker database identity. PRs #192–#195 later integrated and hardened that source. Integration grants no deployment, Operational Acceptance, First Branch launch, Production migration/data mutation or Production Authorization. Manual dispatch-retry mutation remains a later proposal and is not activated.

> **2026-12-05 POS 2E rebaseline and Phase 0 closure.** POS 2E now means Preparation & Kitchen Execution; the historical labels “2E Payment Operations” and “2F Preparation Operations” are superseded. Payment/Settlement changes remain outside POS 2E. [ADR-0015](adr/0015-pos-2e-preparation-execution.md) resolves `OPP-ARCH-16`, first-release Item applicability, work capabilities, and the canonical system Audit producer. The [POS 2E design](after_four_pos_2e_preparation_execution_design.md) fixes the Ticket/Item lifecycle, Orders snapshot seam, Dispatch acceptance, database invariants, APIs, migration/security work and Phase 1–4 manifest. Phase 0 changes documentation only.

> **2026-12-04 POS 2D delivery.** POS 2B and POS 2C remain completed and are not reopened. POS 2D now implements Draft-as-Cart, Order Items, exact server totals, quote acceptance/repricing, immutable sold evidence, trusted Branch commands, and confirmation-time Payment creation under ADR-0014. `OPP-ARCH-15` is resolved. Real-price operation remains fail-closed without an actually eligible Published Price and publication authority; `ODB-CAT-39` remains a Product-lifecycle exclusion.

> **2026-12-03 Milestone 2C pre-integration notice — superseded for current status by the 2026-12-04 notice above.** The Owner separately authorized the full autonomous implementation of the authoritative Catalog commercial-management slice on `feat/pos-2c-authoritative-catalog`. The candidate added Layered-DDD Catalog administration, modifiers, Branch assortment and menu publication, immutable effective Price versions, server-authoritative Branch menu/quotes, exact Identity capabilities with action-bound MFA, atomic Organization Audit, PostgreSQL integrity, and real-API React/Playwright workflows. The exact boundary remains recorded in [API Contract §2.10](after_four_api_contract.md#210-pos-milestone-2c-authoritative-catalog-candidate). The five Milestone 2B routes remained unchanged. `ODB-CAT-39_PRODUCT_LIFECYCLE_POLICY` was and remains an explicit scope exclusion; published Price publication/cancellation was and remains fail-closed pending `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY`. This historical notice grants no deployment or Production authority.

> **2C frontend/evidence boundary.** `/menu` is an authenticated Catalog administration workspace and `/pos` consumes the real Branch commercial menu and quote API. They expose loading, empty, forbidden, stale, unavailable and policy-gated states. Fixture-only browser specifications for unrelated ordering, payment, table and delivery demos were removed so they cannot be mistaken for 2C acceptance evidence. The replacement browser suite signs in through real Identity, proves missing MFA fails closed, and exercises real Catalog/Branch/POS API data. Deterministic MFA issuance exists only in the non-production E2E harness; production enrollment/issuance remains an external security prerequisite.

> **2026-12-03 Milestone 2B superseding current-state notice.** The Owner separately authorized the exact trusted read-only API milestone after the historical 2A closure below. The dedicated `feat/pos-2b-trusted-read-api` branch started at `3aedb6f6a4ff0c9d5e3cf38cb457855378ceea67`; PR #180 subsequently merged its reviewed head `7c153483b9a3d71ce45e97a277119865e4b1bae6` into `development` as `8a3b75efbca9ff5d17b5b50d4e9b5482e664373e`. The integrated implementation contains only the five allowlisted `GET` routes recorded in [API Contract §2.9](after_four_api_contract.md#29-implemented-pos-milestone-2b-read-only-surface). They use the existing live cookie Session, Identity business authorization, server-verified Branch/resource scope, explicit presenters, canonical envelopes and encrypted keyset cursors. No command, commercial price truth, frontend integration, schema/migration, infrastructure or production activation is included. The 2A evidence, Gate C2 history and limitations below remain historical provenance and are not rewritten by this later bounded implementation.

> **2026-12-03 post-merge evidence closure.** The exact merge tree passed GitHub Quality run `47013087227` (all five jobs). Direct request proofs added after that merge now cover idle expiry, the absolute-lifetime boundary and denied-Staff client-claim injection: expired Sessions return canonical `401 authentication_required` before business authorization, while a Staff principal with no effective Role Assignment remains concealed by canonical `404 resource_not_found`. These tests close the two accepted LOW evidence gaps without changing production behavior or authorization policy.

> **2026-11-30 implementation update.** Owner mandate `POS-2A AUTONOMOUS COMPLETION MANDATE` authorized the bounded B1/B2 application, database, test, documentation and PR work described in the [completion report](../research/after_four_pos_2a_autonomous_completion_report.md). It did not authorize Milestone 2B, production deployment, production data, assignment mutation workflows, Role Assignment/User–Employee Link persistence, real MFA, Audit producer activation or business HTTP activation. The older preparation and authorization history below is retained for provenance; where it says B2 implementation is absent or unauthorized, this update records the later state.

> **2026-11-30 closure verification.** PR #144 integrated the implementation at development merge `073bedc2231c24db4dac438d11378618132a3a36`. The later `POS-2A FULL AUTONOMOUS COMPLETION & CLOSURE MANDATE` authorized the integrated audit and defect investigation. It corrected B2 proof-spec lifecycle gating, established the Payment failure as false concurrency caused by pinned transactional fixtures, and completed the previously failing/hanging full-suite seeds. Gate C2 remains blocked because the historical candidate requires exact strict JSON that the closure mandate does not supply; no normalization or Gate PASS is claimed.

> **2026-11-30 successor preparation.** Development baseline `6029c5196f112dd10c05407e08ff6ca63fd52867` includes PR #146's remediation assessment. The successor source now implements the supported schema path, bounded proof flag, expiring one-use database pool, strict Authorization B/C validators, restricted host orchestration, verified transfer and independent cleanup. This is preparation only: no successor image, SBOM, final candidate/manifest or runtime evidence exists; Authorization B and later Authorization C remain missing.

**Owner decision provenance:** The Owner supplied `APPROVE_WITH_RECORDED_EXCEPTIONS` on 2026-11-28 for the exact authorized B1 technical-evidence scope. No external independent review occurred, and static reachability evidence cannot guarantee every runtime behavior.

## Repository baseline

| Item | Value |
|---|---|
| B1 implementation commit | `8c217654c99688ad79f6e077e4c410ca0c601b14` |
| POS-2A completion implementation commit | `206d523d1dec59dff67fd848d9f5441b7307d8ec` |
| POS-2A integration merge | PR #144, `073bedc2231c24db4dac438d11378618132a3a36` |
| POS-2B starting baseline | `origin/development` `3aedb6f6a4ff0c9d5e3cf38cb457855378ceea67` on 2026-12-03 |
| POS-2B implementation provenance | `feat/pos-2b-trusted-read-api` at reviewed head `7c153483b9a3d71ce45e97a277119865e4b1bae6` |
| POS-2B integration merge | PR #180, `8a3b75efbca9ff5d17b5b50d4e9b5482e664373e` |
| POS-2C starting baseline | `origin/development` `d093b99ebc3096db6852fc369d016aaa45332dd7` on 2026-12-03 |
| POS-2C implementation provenance | PR #183 integrated the Catalog foundation as `9d730297698626cd9217377dd2da3cdcd8a70977`; remediation PRs #184–#187 are integrated through `e79c839c3f4adce82704b65cb0572f341feafd45` |
| POS-2D Order Operations | Implemented and integrated through PR #191; `OPP-ARCH-15` resolved; exact Price publication evidence remains an external real-operation dependency |
| POS-2E starting baseline | Synchronized `development` `9d3f6cca71bfef4d882330284278c9dfe87cbad6` on 2026-12-05 |
| POS-2E integration | `OPP-ARCH-16` and the four Owner-authorized decisions recorded in ADR-0015 are implemented; PR #195 integrated the authority completion at `99e4f76b8127f6374f13bf5a3040373f13cf06ce`; deployment remains pending and unauthorized |
| Closure baseline | Local `development` and `origin/development` matched the integration merge with a clean worktree before closure work began |
| Accepted evidence inventory | B1 gap-closure `SHA256SUMS` SHA-256 `46a8d925de7bb704ab709b83a0cd2164cc4fd95c45a3db6b16e15e9098836b90` |
| Runtime/production state | POS 2B reads, POS 2C Catalog, POS 2D Order operations, POS 2E Preparation, and POS 2F protected exact cash/controlled manual-bank/Refund source are implemented on `development` but not deployed, operationally accepted, or Production authorized. Product lifecycle and Price publication remain fail-closed. No bank/provider integration or real financial operation exists. |

## Scope completed

- Phase 0 capability audit and Phase 1 exposure design completed in [POS Capability Audit](after_four_pos_capability_audit.md).
- Master execution readiness evidence prepared in [POS Master Execution Readiness Report](after_four_pos_master_execution_readiness_report.md).
- Milestones 2A–2K dependency and sequencing reviewed.
- Milestone 2A technical design prepared in [POS Milestone 2A Authorization Foundation Design](after_four_pos_milestone_2a_authorization_foundation_design.md).
- The Project Owner approved all eleven recommended Gate A options with their binding conditions in [`POS-2A-GATE-A-OWNER-DECISION-001`](after_four_pos_milestone_2a_gate_a_owner_decision.md).
- The [POS Milestone 2A Owner Decision Ballot](after_four_pos_milestone_2a_owner_decision_ballot.md) records every item as `OWNER_DECIDED`; no item remains pending.
- The [Gate B Bounded Implementation Authorization Package](after_four_pos_milestone_2a_gate_b_implementation_authorization_package.md) defines the exact 37-entry B1 controlled manifest authorized under the signed ballot conditions.
- A primary-source [Gate B Repository Evidence Appendix](../research/pos_milestone_2a_gate_b_repository_evidence.md) records the implementation baseline and gaps.
- The [B1 Owner Risk Acceptance Ballot](after_four_pos_milestone_2a_gate_b_owner_risk_acceptance_ballot.md) records Thanh Dat's completed `APPROVE_B1_WITH_CONDITIONS` decision dated 2026-11-27 in `Asia/Ho_Chi_Minh (UTC+7)`, together with the risks, non-negotiable boundaries, internal Control Acceptance checklist, rollback approach, and unresolved decisions.
- The ballot's append-only 2026-11-28 addendum records the later `APPROVE_WITH_RECORDED_EXCEPTIONS` Owner Control Acceptance decision for the exact B1-attributable technical evidence.
- The three R1 external-review assignments remain preserved as optional future instructions. Their integrity gate applies only to historical R1 bytes; using them against revised R2 documents must stop on hash mismatch and requires a new review bundle revision.
- Existing DDD contexts, use cases, composition roots, Packwerk direction, and Audit workstream boundaries preserved.
- Milestone 2B exposes only Brand-active Catalog, Order list/detail, Payment status and Preparation Dispatch status through exact read capabilities and server-derived scope. Order and Catalog collections use scope/filter-bound opaque keyset cursors; no offset fallback exists.
- Milestone 2C preserves that 2B surface and now integrates the separately bounded Catalog commercial foundation: master-data create/edit, approved Category/Variant and modifier lifecycle operations, modifier applicability, Draft/Submitted Price preparation, Branch assortment/menu publication, Branch commercial menu, and server-authoritative quote evaluation.
- Every successful 2C Catalog mutation is registered and appended to Organization Audit in the same PostgreSQL transaction. Audit append failure rolls back the business change; optimistic concurrency and database constraints reject stale, cross-scope, overlapping-published-Price, invalid-cardinality, and purge attempts.
- Price intervals use UTC half-open semantics `[effective_from, effective_until)`, integer VND minor units, and no fallback. Browser input/display is explicitly UTC. The Branch timezone is returned as operational context but does not redefine interval boundaries.
- Administration snapshots are explicitly bounded and report truncation. Branch menu pagination uses an opaque authenticated `(position, id)` cursor with a maximum page size of 50. Quotes accept Variant and modifier IDs only; they never accept client-authored prices or totals.
- The post-merge request evidence directly proves that idle-expired and absolute-expired Sessions disclose no protected resource and never reach business authorization, and that client actor/user/role/Organization/Branch/resource-Branch/capability claims cannot elevate a Staff principal missing a Role Assignment.
- No external independent review has yet occurred; no external reviewer, declaration, finding, disposition or approval is represented as complete.
- The Workforce-owned `EmployeeBranchAssignment` Domain model, closed Application query, read-only persistence adapter, PostgreSQL 18.7 migration pair and exact database/concurrency/lifecycle evidence are implemented.
- Identity Infrastructure now translates the Workforce Application result into the existing B1 `EmployeeBranchScope` port, and `IdentityComposition` constructs the real Organization and Workforce read paths. Deferred Role Assignment, User–Employee Link and MFA ports remain required injections and fail closed; no endpoint or business command is activated.

All eleven Gate A decisions are `OWNER_DECIDED` under [`POS-2A-GATE-A-OWNER-DECISION-001`](after_four_pos_milestone_2a_gate_a_owner_decision.md). Seven additional Gate B design decisions remain unresolved as listed in Gate B package §16; they do not reopen or downgrade the eleven Gate A decisions. Gate A approval alone does not authorize Gate B; the signed B1 ballot supplies the bounded implementation authorization, and its append-only addendum records the later Owner Control Acceptance. Owner acceptance is not independent external verification. B1 remains runtime-inactive.

## Current architecture decisions

- Identity owns User, Sessions, Role Assignment, trusted context, and authorization resolution.
- Workforce owns Employee and Employee Branch Assignment.
- Organization owns Organization, Brand, and Branch.
- Owner may operate at Organization scope without an Employee record.
- Non-Owner Branch authorization requires exact capability, effective Role Assignment, and effective Employee Branch Assignment; uncertainty fails closed.
- The Milestone 2B Presentation authorization concern remains a thin adapter over Identity Application business authorization; it does not reproduce role, MFA or Workforce policy in controllers. Pundit remains limited to the earlier own-session seam.
- Existing Orders, Payments, and Preparation Application use cases and composition roots remain the required command path.
- POS 2C registers nine exact Catalog producer operations against the independent Organization Audit foundation and consumes its existing atomic append contract; it does not activate a general Audit reader or expand unrelated producer authority.

## Files changed in the Gate B package-preparation task

- `docs/architecture/after_four_pos_milestone_2a_gate_b_implementation_authorization_package.md`
- `docs/architecture/after_four_pos_business_features_status.md`
- `docs/architecture/after_four_pos_milestone_2a_gate_b_owner_risk_acceptance_ballot.md`

The repository evidence appendix and three external-review assignment documents remain unchanged historical/preparation evidence for this R2 process revision.

## Verification

| Check | Result |
|---|---|
| Repository/Git inspection | Executed; initial task status recorded on `development` at the HEAD above; the status document was already modified and both POS Gate B documents were already untracked |
| Concurrent-work inspection | One unrelated Audit document appeared after initial inspection; no overlapping file was modified |
| Audit-workstream dependency inspection | Executed; external review and producer authorization remain incomplete, so POS mutations stay disabled |
| Gate A and capability traceability | Passed; all 11 Gate A IDs and the exact 11-entry initial POS catalog are represented |
| Exact B1 manifest validation | Passed; all 37 individually named source/test rows agree with current existing/new path state; pre-remediation `KEEP=30`, `REVISE=7`, current post-remediation `KEEP=37`, `REVISE=0`, with `REMOVE=0`, `BLOCKED=0` |
| Markdown links/anchors and whitespace | Passed across the R2 package, ballot, status, evidence, and preserved optional reviewer assignments; 125 local links including two fragment anchors resolved, no trailing whitespace, final newlines present |
| Backend tests / Packwerk / database commands | Not executed; documentation-only scope |
| Frontend checks | Not executed; no frontend change |
| POS-2A focused B1/B2/Payment suite | `63 examples, 0 failures`, seed `34924`, on Ruby 3.4.13 / Rails 8.1.4.1 / PostgreSQL 18.7 in a disposable Docker resource set |
| Full randomized backend suite | `560 examples, 0 failures` at seeds `24707`, former-stall `4653`, and closure confirmation `34924` |
| Payment concurrency lifecycle regression | Minimized order-dependent reproduction failed `10/10` before correction and passed `10/10` afterward; the isolated Payment control passed `20/20` before correction |
| Transaction cleanup | Zero idle-in-transaction sessions after the completed suites |
| RuboCop | 441 files inspected; no offenses detected |
| Packwerk | 437 files inspected; no offenses and no stale violations |
| Brakeman / Bundler Audit | 0 security warnings; no vulnerable dependencies found |
| Documentation verifier | Passed: 204 Markdown documents and 30 canonical declarations |
| PR #180 post-merge GitHub Quality | Run `47013087227` passed all 5 jobs on exact merge `8a3b75efbca9ff5d17b5b50d4e9b5482e664373e` |
| POS request evidence closure | Passed locally: 25 examples, 0 failures, seed `21356`; includes both expired-Session cases and denied-principal claim injection |
| POS integration-status validator tests | Passed locally: 4 runs, 5 assertions, 0 failures; explicitly historical pending-integration text remains accepted |
| Post-merge reconciliation full backend suite | Passed locally: 713 examples, 0 failures, seed `14697`; line coverage 95.07%, branch coverage 73.58% |
| POS 2C focused Catalog/authorization/audit/concurrency suite | Passed locally: 82 examples, 0 failures. |
| POS 2C final full backend suite | Passed locally with PostgreSQL 18 client/server: 795 examples, 0 failures, seed `10588`; line coverage 92.73%, branch coverage 69.54%. |
| Authorized disposable B2 database proofs after 2C | Passed locally: 23 examples, 0 failures, seed `1367`; the rollback proof is explicitly bounded before dependent POS 2C foreign keys. |
| Migration/schema/security/restore compatibility | Migration-vs-`structure.sql` semantic equivalence passed; affected 45-example database/security/restore/concurrency set passed after the schema/security manifests and cleanup inventory were reconciled. |
| POS 2C static backend gates | RuboCop: 655 files, no offenses. Packwerk: 646 files, no offenses or stale violations; validation successful. Zeitwerk: eager load successful. Brakeman 8.1.1: 0 errors, 0 warnings. Bundler Audit advisory commit `f77eb446ec31d7d1d1a56a1b06f76372d56f628f`: no vulnerabilities. |
| POS 2C frontend gates | Node 24 direct TypeScript build, Oxlint, and Vite production build passed. No frontend unit/component test command is configured. Playwright real-API suite passed 4/4 Chromium journeys, including authentication/MFA failure, Catalog/Price/assortment workflow, real POS consumption, and mobile/desktop overflow checks. |
| POS 2C documentation/commercial gates | Documentation verifier passed 245 Markdown documents and 31 canonical declarations; POS 2B status validator, CI workflow pin validator, commercial scope validator, and all four commercial model/audit test commands passed. |
| POS 2C integration | PR #183 and remediation PRs #184–#187 are ancestors of current `development`; PR #187 merged as `e79c839c3f4adce82704b65cb0572f341feafd45`. These integration facts do not claim deployment, Operational Acceptance or Production Authorization. |

Historical evidence only: `backend/spec/examples.txt` records 389 passing examples at 2026-11-26 11:34:44 +0900. This task does not represent them as newly executed.

## Outstanding risks and approval dependencies

- The initial capability catalog and role matrix are approved as design only; activation remains Gate B-gated per capability.
- User–Employee link ownership, cardinality, and history policy are approved design requirements; their implementation and exceptional workflow remain unauthorized.
- Role Assignment and User–Employee Link persistence remain outside B1/B2. Employee Branch Assignment read persistence and its migration are implemented; mutation commands, backfill, production DML and Audit-backed assignment administration remain outside scope.
- Branch Manager MFA, step-up, POS-device enrollment, PIN controls, and assurance invalidation remain security-gated; the Owner cannot waive the B1 Session-MFA and fail-closed boundaries through risk acceptance.
- Assignment mutations require future approved Audit integration; the active Audit workstream grants no producer authority.
- Milestone 2C authoritative Catalog pricing/menu/quote preparation remains integrated. POS 2D now consumes that Application contract to implement Order Items, sold evidence, totals, repricing, and confirmation without treating a browser quote as authority.
- `ODB-CAT-39_PRODUCT_LIFECYCLE_POLICY` is an `OWNER_CONFIRMED` initial-scope exclusion. Product creation/editing is available within the bounded 2C scope, but no Product lifecycle command/use case/route exists; future lifecycle transitions and authority require separate Owner approval.
- `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY` remains Owner-undecided. Draft creation/edit/submission and unpublished cancellation are available, but publication and published cancellation fail closed; the repository contains no invented launch prices.
- `OPP-ARCH-15` is resolved by ADR-0014. `OPP-ARCH-16` is resolved by ADR-0015: one Preparation Ticket aggregate contains one Preparation Item per supported immutable source Order Item.
- A production MFA enrollment/issuance/recovery ceremony is not implemented. Test-only action-bound assurance generation is limited to the E2E harness and cannot establish production assurance.
- Order and Catalog cursors provide authenticated scope/filter-bound continuation, but there is no multi-key/key-identifier rotation compatibility: rotating the application key can invalidate outstanding cursors. Collections also make no snapshot-isolation or immutable-collection guarantee, so concurrent changes may move entries between pages.
- The later autonomous-completion mandate authorized the bounded B2 implementation and disposable proof. It did not authorize production runtime activation or any downstream Milestone 2B capability.
- The immutable historical Gate C2 runner was not executed. Its exact candidate still requires strict bound Owner attestation JSON. Closure verification validated every historical build-evidence checksum and both local image identities, then reconfirmed three successor-remediation needs: unavailable Rails 8 `db:structure:dump`, absent `B2_DATABASE_PROOF_AUTHORIZED=1`, and disposable-database specs invoked through a `NOCREATEDB` migration role. Static validation is not Gate execution or PASS.

## Next milestone action

Review the uncommitted post-merge reconciliation and closure report. Worker deployment, readiness monitoring, frontend integration, Operational Acceptance, First Branch launch, Production migration/data mutation, and Production Authorization remain separate gates.

## Gate and acceptance status

| Area | Status |
|---|---|
| POS Milestone 2A Gate A | `APPROVED` |
| Gate B — B1 implementation authorization | `AUTHORIZED_WITH_CONDITIONS` |
| B1 implementation | `COMPLETED_WITHIN_EXACT_MANIFEST` |
| B1 technical evidence | `17_OF_17_PASS_REPORTED` |
| B1 technical-evidence acceptance | `ACCEPTED_BY_OWNER_WITH_RECORDED_EXCEPTIONS` |
| B1 Owner Control Acceptance | `APPROVE_WITH_RECORDED_EXCEPTIONS` |
| External independent review | `NOT_PERFORMED` |
| Integration | PR #144 integrated POS 2A as `073bedc2231c24db4dac438d11378618132a3a36`; PR #180 integrated POS 2B as `8a3b75efbca9ff5d17b5b50d4e9b5482e664373e`; PRs #183–#187 integrated POS 2C through `e79c839c3f4adce82704b65cb0572f341feafd45`; PRs #189 and #191 integrated POS 2D; PR #195 integrated POS 2E authority completion as `99e4f76b8127f6374f13bf5a3040373f13cf06ce`; Owner-authorized POS 2F source is implemented and verified directly on `development` from baseline `3128464923cb850247a65047b941ecf3b80e048a` through implementation checkpoint `48071fd` |
| Runtime activation | `NOT_AUTHORIZED` |
| Operational Acceptance | `NOT_GRANTED` |
| Deployment | `NOT_AUTHORIZED` |
| Production Authorization | `NOT_GRANTED` |
| B2 exact specification | `OWNER_APPROVED_WITH_RECORDED_LIMITATIONS` |
| B2 read/schema implementation | `IMPLEMENTED_AND_DISPOSABLY_VERIFIED` |
| B2 mutation/runtime activation | `NOT_AUTHORIZED_NOT_IMPLEMENTED` |
| POS Milestone 2B trusted read API | `INTEGRATED_IN_DEVELOPMENT — POST_MERGE_VERIFIED — PRODUCTION_ACTIVATION_NOT_AUTHORIZED` |
| POS Milestone 2C authoritative Catalog | `INTEGRATED_IN_DEVELOPMENT — PRODUCTION_ACTIVATION_NOT_AUTHORIZED` |
| POS Milestone 2D Order Operations | `IMPLEMENTED_AND_INTEGRATED — REAL_PRICE_AUTHORITY_EXTERNAL` |
| POS Milestone 2E Preparation Execution | `SOURCE_IMPLEMENTED — PR_CANDIDATE_NOT_INTEGRATED — PRODUCTION_ACTIVATION_NOT_AUTHORIZED` |
| Product lifecycle policy | `OWNER_CONFIRMED_SCOPE_EXCLUSION — ODB-CAT-39_PRODUCT_LIFECYCLE_POLICY` |
| Exact Price publication/cancellation authority | `BLOCKED_OWNER_DECISION — CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY` |
| Production MFA issuance ceremony | `NOT_IMPLEMENTED — TEST_ONLY_EVIDENCE_IS_NON_PRODUCTION` |
| Topology C Gate C2 exact runner execution | `SUCCESSOR_PREPARED — BUILD_AUTHORIZATION_MISSING — NOT_BUILT — EXECUTION_AUTHORIZATION_MISSING — NOT_EXECUTED — NO_PASS` |

Terminal authorization statuses:

`GATE_A_APPROVED`

`GATE_B_B1_AUTHORIZED_WITH_CONDITIONS`

`B1_IMPLEMENTATION_COMPLETED_WITHIN_EXACT_MANIFEST`

`OWNER_CONTROL_ACCEPTANCE_GRANTED_WITH_RECORDED_EXCEPTIONS`

`RUNTIME_ACTIVATION_NOT_AUTHORIZED`

`OPERATIONAL_ACCEPTANCE_NOT_GRANTED`

`DEPLOYMENT_NOT_AUTHORIZED`

`PRODUCTION_AUTHORIZATION_NOT_GRANTED`

`POS_2C_INTEGRATED_PRODUCTION_ACTIVATION_NOT_AUTHORIZED`

`POS_2D_ROADMAP_REBASELINED_WITH_RECORDED_LIMITATIONS`

`POS_2D_IMPLEMENTED_AND_INTEGRATED`

`POS_2E_SOURCE_IMPLEMENTED_PR_CANDIDATE_NOT_INTEGRATED`

`PRODUCT_LIFECYCLE_CONFIRMED_SCOPE_EXCLUSION`

`EXACT_PRICE_PUBLICATION_AUTHORITY_OWNER_DECISION_REQUIRED`
