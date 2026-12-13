# AFTER FOUR — First-Branch Launch Readiness Plan

**Document status:** ACTIVE

**Research status:** `RESEARCH COMPLETE — PLANNING ONLY`

**Assessment date:** 2026-12-11 (Asia/Tokyo)

**Authority boundary:** Investigation and planning only. This report does not approve implementation, POS-2A B2, runtime activation, deployment, database mutation, Final Operational Acceptance, First-Branch approval or Production Authorization.

## 1. Baseline verdict

The current `development` working tree contains a real, integrated POS operating core and a much broader Platform Administration/security foundation than the historical early-POS reports describe. Catalog/menu/quote, Draft Order mutations, exact server totals, exact-cash settlement, controlled manual-bank evidence/reconciliation, Refund commands, and Preparation execution are present on the integration branch and consumed by the React frontend. That source integration is **not** First-Branch readiness: exact Price publication remains fail-closed; interrupted Draft/financial work is not fully reconstructable; production business MFA initiation, cash custody, cancellation/remake/closure, daily close, physical printer/device behavior, real backup/recovery rehearsal and legal invoice/tax decisions remain open.

The narrow POS-2A B1 technical scope is not currently in the earlier `INSUFFICIENT_EVIDENCE` state described by the task premise. The current canonical ballot and authorization package record later `APPROVE_WITH_RECORDED_EXCEPTIONS` Owner Control Acceptance for the exact B1-attributable evidence, including reported B1-CA-01 through B1-CA-17 completion and a recorded CA-16 disposable rollback result. This acceptance remains non-operational and non-production, and its recorded exceptions are material. The separate POS-2A B2/Gate C2 state is still gated and must not be inferred from B1 acceptance.

## 2. Status vocabulary

This report uses only the requested planning labels:

- `VERIFIED_COMPLETE`
- `PARTIALLY_COMPLETE`
- `IN_PROGRESS`
- `APPROVED_NOT_IMPLEMENTED`
- `PROPOSED_NOT_APPROVED`
- `NOT_STARTED`
- `BLOCKED`
- `UNVERIFIED`

“Complete” is always bounded to the row's stated source/technical scope. It never implies deployment, Operational Acceptance or Production Authorization.

## 3. Current repository, worktree and service baseline

### 3.1 Integration worktree

| Item | Observed state | Evidence / limitation |
|---|---|---|
| Repository | `/Users/tad/project/after_four` | User-specified repository. |
| Current branch | `development` | `git branch --show-current`, read-only observation. |
| HEAD | `5130354c9e07d94cca306f6bb99888ad651c9bf8` | Merge commit: Platform Administration Admin Page program integration. |
| Working tree | 46 tracked modified paths and 19 pre-existing untracked paths before this report was created | Includes active Platform Root/bootstrap, Owner invitation token-reissue, Platform Administration, Catalog actor provenance, Docker/database safety and documentation work. These changes are not attributed to this assessment and are not treated as integrated-at-HEAD evidence. |
| Competitive assessment | Present as untracked `docs/research/after_four_pos_competitive_feature_gap_assessment_2026_12_11.md` | Preserved; it is research input, not an approved roadmap. |
| Running backend | `backend-backend-1`, image `backend-backend`, bound `127.0.0.1:3000`, running | Observed with `docker compose -f backend/compose.yml ps`; not restarted or probed. |
| Running database | `backend-database-1`, PostgreSQL image `postgres:18.7`, bound `127.0.0.1:55432`, healthy, named volume attached | Observed only; no database command was run. |

### 3.2 Registered worktrees and feature refs

Only the main worktree path exists as a usable worktree. Fifteen additional registered worktree entries point to missing paths and are marked `prunable`; this assessment did not prune or repair them. Their branch refs remain inspectable without checkout.

| Registered branch/worktree family | Recorded tip | Current relationship to `development` | Assessment |
|---|---|---|---|
| `feat/pos-2d-order-operations` | `4407043028e40f5bba48efe3c00040242e677685` | Ancestor | Integrated provenance; stale/missing worktree path is not an active implementation copy. |
| `fix/pos-2d-post-merge-corrections` | `6b4f158bc8ae69db0ebebf420385e7e2cdcc842d` | Ancestor | Integrated. |
| `feat/pos-2e-preparation-execution` | `6d9d2a57c77864b806a3cd8e227fde4f39662dd9` | Ancestor | Integrated. |
| `fix/pos-2e-authority-integrity-completion` | `fc33f5bee70454009751b06954c5bf5d3501bd8e` | Ancestor | Integrated. |
| `fix/pos-2c-populated-price-migration-1050` | `f8fa7fbb6795940a5c26fca40a975eebab3a1a39` | Branch exists; registered worktree path missing | Its branch-specific evidence cannot be promoted beyond the integrated `development` source without a scoped comparison. |
| Security worktrees (`postgresql-security`, `restore-hardening`, `deployment-hardening`) | `3f4ae4a`, `94679ce`, `30fde72` | Relevant source families are ancestors/integrated through later security merges; worktree paths missing | Current status is governed by the Security Program reports and current source, not the stale worktree registrations. |
| Commercial Workstream 03 | `commercial/workstream-03-completion` at `fbed7c0b...` and later campaign branches | Ancestors | Integrated internal documentation/control work; external evidence still absent. |
| Platform Administration Admin Page | `8f299e3d7f8afe2e333e5fed98a32a99c0b4fec1` | Ancestor of HEAD | Integrated. Current uncommitted additions are separate and must not be treated as HEAD. |

Read-only ancestry checks also confirm `feat/pos-2a-2f-delivery` (`8c217654...`), Security Trust (`5b0779cf...`), Audit Evidence (`5384712b...`), Workforce Employee Foundation (`16b269b8...`) and Organization Foundation (`2169b53b...`) are ancestors of `development`.

## 4. POS-2A B1 Control Acceptance reconciliation

### 4.1 Current evidence

| Question | Current evidence-backed answer |
|---|---|
| Was B1 implementation authorized? | Yes, the completed ballot records `APPROVE_B1_WITH_CONDITIONS` for the exact non-activating B1 scope (`docs/architecture/after_four_pos_milestone_2a_gate_b_owner_risk_acceptance_ballot.md:17-33`). |
| Was the exact B1 source implemented? | Yes, attributed to 35 authorized additions plus the narrow `authorize_spec.rb` change in commit `8c217654c99688ad79f6e077e4c410ca0c601b14` (`...owner_risk_acceptance_ballot.md:291-300`). That commit is an ancestor of current `development`. |
| Is B1-CA-12 still outstanding? | No current canonical record says so. The addendum reports B1-CA-01 through B1-CA-17 passing; the delivery evidence records focused fail-closed/Identity evidence. This is repository-recorded internal evidence, not a new test run in this assessment. |
| Is B1-CA-16 still outstanding? | No. `docs/research/pos_2a_b1_r2_rollback_verification.md:32-56` records `PASS`: exact 35 additions removed in a disposable copy, protected hashes matched, 4 restored self-session and 436 full-backend examples passed, and task resources were removed. It does not prove production/database rollback because B1 had no schema/data scope. |
| Was a later Control Acceptance decision recorded? | Yes. The ballot append-only addendum records Owner decision `APPROVE_WITH_RECORDED_EXCEPTIONS` on 2026-11-28, and the authorization package labels the bounded status `OWNER_CONTROL_ACCEPTANCE_GRANTED_WITH_RECORDED_EXCEPTIONS` (`...implementation_authorization_package.md:25-31,772`). |
| What exceptions remain? | No external independent review; static reachability cannot guarantee every runtime behavior; no separate signed artifact or durable final 17/17 matrix was located (`...owner_risk_acceptance_ballot.md:298-302`). |
| Does this authorize B2 or POS runtime? | No. No composition, routes, runtime activation, Operational Acceptance, deployment, production use, B2 or later slice authority follows. |

### 4.2 Reconciled planning status

`POS-2A B1 = VERIFIED_COMPLETE` **only for its exact non-activating source and recorded Owner technical-Control-Acceptance boundary**. It is not a First-Branch capability by itself. The task's warning about earlier `INSUFFICIENT_EVIDENCE` is preserved as historical context but is superseded by the later append-only decision/evidence now in `development`.

`POS-2A B2 / Gate C2 = PARTIALLY_COMPLETE`: the Employee Branch Assignment foundation and disposable proofs exist, but the project status register says the successor is not built and Gate C2 is not executed. No Gate PASS may be claimed (`docs/architecture/after_four_project_status_and_milestone_register.md:39-41`).

## 5. Cross-workstream status and integration matrix

| Workstream | Planning status | Integrated into `development`? | Latest relevant evidence / commit | Approved or implemented scope | Remaining launch conditions | End-to-end staff usable? |
|---|---|---|---|---|---|---|
| POS-2A B1 authorization core | `VERIFIED_COMPLETE` (bounded) | Yes; `8c217654...` ancestor | B1 ballot/addendum; authorization package; CA-16 report | Closed POS capability/role policy core, typed evidence and fail-closed authorization orchestration; recorded Owner Control Acceptance with exceptions | Runtime evidence comes through later Security/POS integrations; acceptance does not grant deployment/FOA/Production | No as a standalone slice; it is a policy foundation consumed by later integrated POS. |
| POS-2A B2 / Gate C2 | `PARTIALLY_COMPLETE` | Employee Branch Assignment foundation integrated; successor Gate C2 not complete | Project register lines 39-41; controlled archive | Bounded schema/read/command and disposable proof | Successor build/Gate C2 remains gated; do not initiate under this task | No independent operator surface. |
| POS-2B trusted reads | `VERIFIED_COMPLETE` (source/integration) | Yes, PR #180 | Merge `8a3b75ef...`; project register line 40 | Five Branch-scoped read routes, live Session/authorization, presenters and cursors | Deployment/Operational Acceptance/Production; cursor rotation/snapshot limitations | Consumed by current frontend, but production use not accepted. |
| POS-2C Catalog/Price | `PARTIALLY_COMPLETE` | Yes, PRs #183–#187 | PR #187 merge `e79c839...`; project register line 33 | Catalog admin, modifiers, assortment/menu publication, Price Draft/submission, commercial menu/quote and real-API frontend | `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY`; production MFA ceremony; actual approved launch data; deployment | Partly: admin/menu/quote UI exists, but an Owner cannot safely complete real Price publication under the unresolved gate. |
| POS-2D Order Operations | `VERIFIED_COMPLETE` (source/integration) | Yes, PR #191 | Current context last change includes `73887b0...`; project register line 34 | Draft/Items, server totals, repricing, sold evidence, idempotency/concurrency, confirmation-time Payment creation | Eligible Published Price/real publication authority; durable Draft recovery; launch/deployment gates | Yes in bounded Development UI; no First-Branch acceptance. |
| POS-2E Preparation | `PARTIALLY_COMPLETE` | Yes, PR #195 at `99e4f76...`; later fixes integrated | ADR-0015/0016; project register lines 35,46 | Settlement-gated dispatch, Ticket/Item queue/detail/commands, audit, recovery classification | Worker deployment identity/cutover barrier, monitoring, station/remake/handoff, backup/restore rehearsal | Yes for bounded Development KDS; physical operations and production barrier open. |
| POS-2F Payments/financial corrections | `PARTIALLY_COMPLETE` | Yes, implementation checkpoint `48071fd...` | ADR-0017; completion report; project register line 36 | Exact cash, manual bank evidence/reconciliation, separate Refund request/approval/execution, redacted activity | Real Owner QR/operational observation, provider reversal if selected, cash Sessions, durable Case/Refund reload, production MFA/deployment | Bounded Development workflow exists; complete cashier/financial operation does not. |
| POS frontend/UX | `PARTIALLY_COMPLETE` | Yes; latest feature commit `903bcee...` ancestor | ADR-0018; frontend integration/completion/readiness reports | Real Identity/CSRF, Branch scope, Catalog, Draft Orders, settlement/reconciliation/Refund, Preparation; responsive and failure states | Draft and financial detail restoration, production step-up initiation, devices/printers, monitoring/rehearsal | Development E2E usable; not First-Branch/Production accepted. |
| Commercial Workstream 03 | `BLOCKED` | Internal control/research artifacts integrated | Manifest last committed via later reconciliations; workstream register line 23 | 28 Products/52 combinations, fail-closed validators and management-reporting semantics | 0/52 verified/calculable; no accepted quotations/purchases/physical packaging/Recipe evidence; external/professional gates | No runtime Inventory/COGS capability. |
| Security & Trust Foundation | `PARTIALLY_COMPLETE` | Yes; bounded programs/branches ancestors | `AFTER_FOUR_SECURITY_PROGRAM_COMPLETION_REPORT.md`; project register lines 43-47 | Devise Session, trusted authorization inputs, Audit, PostgreSQL/restore/deployment local controls | Production factor ceremony/custody, rate limits, credentials, provider exposure, monitoring/incident ownership, real restore exercise | Security contracts support current Development; production operation incomplete. |
| Organization Audit | `PARTIALLY_COMPLETE` | Yes | Audit evidence commit `5384712b...`; project register line 43 | Immutable store; first atomic Workforce Employee creation producer; application read/export/integrity contracts | Dedicated reader adapter/credential/route, more producers, retention/legal hold and Production recovery | No general staff audit console for POS operation. |
| Identity / Workforce | `PARTIALLY_COMPLETE` | Yes | Platform Admin merge `8f299e3...`; Security Program; project register lines 44-45 | User/session, Role Assignment, User–Employee Link, Employee/Branch Assignment evidence; Owner-issued workforce invitation/acceptance/recovery/suspension routes and Owner Admin frontend exist at HEAD | Business production factor/step-up ceremony, launch credential delivery/custody, real target-device rehearsal; assignment administration audit/activation boundaries | Broad Development onboarding UI exists. Production onboarding and action-bound POS MFA remain unaccepted. |
| Platform Administration | `IN_PROGRESS` | Admin Page program integrated at HEAD; additional bootstrap/resume/token-reissue work is uncommitted | HEAD `5130354...`; parent merge contains `8f299e3...` | Root/Owner governance, Brand/Organization/Branch, initial Owner, Workforce lifecycle, notifications, support and real Admin UI | Preserve current dirty changes; Root is not a Brand business user; production custody/notifications/operations remain gated | Platform/Owner control planes exist in Development; not a substitute for POS operational acceptance. |
| Inventory / procurement runtime | `NOT_STARTED` | No | No `inventory` business context/routes/frontend; `platform/database_security/infrastructure/inventory.rb` inventories database security objects only | Domain/commercial foundations and policy directions | Approved physical Recipe/BOM/unit/yield/packaging/supplier evidence; owning context/use cases/schema/UI authorization | No. |
| Cash Session runtime | `APPROVED_NOT_IMPLEMENTED` | No | Owner Decision Baseline cash directions | Shared drawer/float/open-close/handover/variance policy direction | Exact remaining transition/discrepancy decisions and authorized implementation | No. |
| Billing / invoice runtime | `NOT_STARTED` | No | `backend/app/contexts/billing/{.keep,package.yml}` only | Logical boundary only | Qualified Vietnamese legal/tax/invoice determination and explicit provider/product scope | No. |
| Sales context | `NOT_STARTED` as a separate runtime | No separate implementation | `backend/app/contexts/sales/{.keep,package.yml}` only; active Orders/Payments own current sale truth | Logical placeholder only | Do not create duplicate sale truth; demonstrate a concrete use case before adding this context | No separate capability needed for H1. |
| Daily reporting | `APPROVED_NOT_IMPLEMENTED` | Read-only Commercial validators only | Owner Decision Baseline lines 347-367; Commercial Workstream | Management metric semantics, not an application report | Cash Session/reconciliation/cancellation facts; actual datasets; authorized UI/query | No. Current dashboard is a bounded snapshot, not daily close. |

## 6. Source discrepancies that affect planning

1. `docs/architecture/after_four_pos_business_features_status.md:188` says POS 2E is a source candidate not integrated, while its own earlier notices and the later project status register record PR #195 integrated. Current Git ancestry and `after_four_project_status_and_milestone_register.md:35-37` support the integrated state. Treat line 188 as stale status-table drift, not current authority.
2. `docs/architecture/after_four_workstream_register.md:21` still describes Orders/Payments/Preparation as Phase 1 route-inactive. Current routes, source, frontend and the later project register show POS 2B–2F integration. The workstream register's own “last reconciled” date is 2026-12-03, before the latest POS integrations.
3. `docs/architecture/after_four_identity_authorization.md:163-192` retains historical statements that Role Assignment, User–Employee Link, real MFA evidence or business HTTP authority are absent. Later Security Program and POS/Platform Administration source implement bounded evidence paths and HTTP operations. Production ceremony/acceptance remains missing, so the stale text must not be read either as current absence or as Production readiness.
4. Platform Administration token-reissue/bootstrap-resume files and routes are currently uncommitted. They may be valid active work but are not evidence of integration at HEAD.
5. Registered feature worktrees are prunable/missing. Branch refs and commit ancestry are usable provenance; the absent directories cannot be treated as active isolated workspaces.

## 7. Preliminary ownership and reuse map

| Launch concern | Owning context / boundary | Existing reuse | Do not duplicate |
|---|---|---|---|
| Launch menu/price | Catalog Domain/Application; Identity authorization; Organization Audit | Price Version, assortment/menu publication, Commercial Quote, Catalog admin UI | Commercial cost evidence is not Price authority; Orders must not publish Price. |
| Draft/financial recovery | Orders and Payments read models; frontend orchestration | Order detail, Payment activity, idempotency receipts, optimistic versions | Do not create frontend-local financial truth. |
| Cash Session | Cash & Finance owns Cash Session/Transaction; Payments supplies authoritative settlement/refund facts; Workforce/Identity supplies accountable actor/Branch; Reporting consumes reconciled Cash facts | Settlement authorization, audit, Payment method/attempt evidence | Do not put drawer custody in Payments, Orders or frontend; `after_four_business_domain_model.md:105-107,145-148` is explicit that Payments does not own cash counts. |
| Cancellation/refund/remake/closure | Orders owns Order lifecycle; Payments owns Refund/reversal; Preparation owns Ticket/Item/remake execution | Separate use cases, settlement handoff, Refund lifecycle, audit seams | Do not collapse these into one generic status or cross-context transaction via Infrastructure records. |
| Business user onboarding | Platform/Owner administration orchestrates Identity, Workforce and Organization Application contracts | Workforce invitation acceptance, Role Assignment, Employee Branch Assignment, Session revocation, Owner UI | Platform Root is not a Brand Owner and has no default business-data access. Staff ordinary work must not gain blanket MFA. |
| Inventory/recipes | A future explicit Inventory/Procurement owner; Catalog supplies Product/Variant identity; Orders/Preparation supply authoritative consumption/deviation events | Commercial evidence registers and DDD integration contracts | No runtime inventory may use provisional 0/52 inputs or database-security “Inventory”. |
| Invoice/tax | External qualified decision plus a bounded Billing/integration adapter if approved | Payment/Order retained facts | Do not build a general ledger/tax engine or infer law from competitor UI. |

## 8. Evidence source register for this baseline

- `docs/architecture/after_four_owner_decision_baseline.md` — canonical business decisions and implementation boundaries.
- `docs/architecture/adr/0011-project-wide-layered-ddd.md` — accepted layer/ownership/dependency rules.
- `docs/architecture/after_four_project_status_and_milestone_register.md:29-48` — latest integrated cross-workstream state.
- `docs/architecture/after_four_workstream_register.md:14-26` — workstream ownership; some status text predates later POS integration.
- `docs/architecture/after_four_pos_business_features_status.md` — POS integration history and current limitations; contains a stale POS 2E table row noted above.
- `docs/architecture/after_four_pos_milestone_2a_gate_b_owner_risk_acceptance_ballot.md:147-171,291-302` — B1 criteria and later Owner acceptance addendum.
- `docs/architecture/after_four_pos_milestone_2a_gate_b_implementation_authorization_package.md:25-31,772-782` — reconciled B1 acceptance boundary.
- `docs/research/after_four_pos_2a_2f_autonomous_delivery_evidence.md` — original delivery evidence and bounded limitations.
- `docs/research/pos_2a_b1_r2_rollback_verification.md` — recorded CA-16 execution.
- `docs/research/AFTER_FOUR_SECURITY_PROGRAM_COMPLETION_REPORT.md` — bounded Audit/Identity/Workforce/PostgreSQL security state.
- `docs/research/AFTER_FOUR_COMMERCIAL_WORKSTREAM_03_EXECUTION_MANIFEST.md` and `docs/architecture/after_four_project_status_and_milestone_register.md:42` — current 0/52 Commercial evidence boundary.
- `docs/research/after_four_pos_operational_readiness_assessment_update_2026_12_06.md` — frontend/external operational dependency boundary.
- `backend/config/routes.rb`, `backend/app/contexts/`, `frontend/src/App.tsx`, `frontend/src/features/{pos,catalog,owner-admin,platform-admin}/` — current implementation inspected directly.
- Read-only Git branch/worktree/ancestry/log output and `docker compose -f backend/compose.yml ps` on 2026-12-11.

## 9. Safety record

This baseline inspection did not switch branches/worktrees, fetch, pull, merge, stage, commit, clean, reset, prune, stop/restart services, run migrations, query/mutate the database, execute tests or modify application files. Only this new research report was created.

## 10. Executive First-Branch decision

### 10.1 Verdict

**First-Branch readiness: `BLOCKED`.** The integrated POS is a credible transaction core, not yet a complete café operating system. The smallest safe opening scope is not all 26 competitor gaps. It is the eight P0 controls below plus selected P1 operating procedures. The blocking facts are:

1. no authorized launch Price can be published through the fail-closed Catalog gate;
2. Draft Orders and open Reconciliation/Refund work cannot all be reconstructed after browser loss;
3. no Cash Session or drawer-custody ledger exists;
4. no safe Order cancellation/remake/closure coordination exists across Orders, Payments and Preparation;
5. the majority-payment assumption has no fully operational Owner-bank QR and human verification procedure;
6. business onboarding exists, but Manager/Owner POS session MFA and action-bound POS step-up are not operable end to end;
7. the planned 40–60 Orders/hour, restart, outage, retry, alert and restore behaviors have not been accepted in a representative environment; and
8. the applicable Vietnamese invoice/tax operating process has not been determined for the actual legal entity and revenue facts.

An opening can use bounded manual procedures for table labels, ingredient counts, printing fallback and handoff. Manual procedures must be rehearsed, assigned to named roles already approved by policy, and retained as evidence. Manual work must never substitute for authoritative Price publication, Payment truth, cash custody, authorization, or statutory invoice obligations.

### 10.2 Evidence interpretation

The strongest current evidence is source integration and automated tests recorded by the POS milestones. No live target-device, full-shift, cash-drawer, printer, legal-provider, backup/restore or Production rehearsal was performed for this report. Therefore no scenario in §16 is marked `VERIFIED_COMPLETE` unless its complete end-to-end operational boundary is actually evidenced.

The active dirty working tree includes substantial Platform Root/Owner invitation and Catalog Price-provenance work. Those changes may be useful, but they are `IN_PROGRESS` and are excluded from the integration verdict until separately reviewed and integrated. In particular, the 249-addition Price-provenance migration rewrite shown by `git diff --stat` is not launch authority and must not be used to manufacture historical actors.

## 11. P0 gap-by-gap launch assessment

### GAP-01 — Authorized launch Catalog and Price publication

**Status:** `BLOCKED`  
**Opening blocker:** Yes.  
**Manual substitute:** No direct database edit, hidden seed or paper-only Price list is acceptable as system authority.

Current source supports Category/Product/Variant/Modifier administration, immutable Price versions, Draft/update/submit/cancel, Branch assortment, menu publication, commercial menu reads and quotes. The frontend route `/menu` consumes these workflows. However, `Api::V1::CatalogAdministrationController#index` explicitly reports `price_publication: owner_decision_required` and `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY`; `publish_price` remains behind that fail-closed policy (`backend/app/controllers/api/v1/catalog_administration_controller.rb:38-59,122-169`). POS Order confirmation also requires an eligible Published Price (`docs/architecture/after_four_project_status_and_milestone_register.md:33-34`).

The approved commercial inventory is 28 Products and 52 Product/Variant combinations, 48 MAKE and four BUY. Commercial Workstream 03 still records 0/52 verified or calculable costs, no accepted Recipe/BOM, supplier quotation, purchase/receipt, physical packaging validation or accepted practical run (`docs/research/AFTER_FOUR_COMMERCIAL_WORKSTREAM_03_EXECUTION_MANIFEST.md:73-81,154-161`). Exact selling-price inputs reconcile across commercial artifacts but are not themselves Price-publication authority. This plan does not change, invent or reopen those values.

Minimum safe launch process:

1. complete and integrate the Price-creation provenance reconciliation without inventing historical actors; retained unverifiable history remains explicitly unverifiable;
2. Owner reviews one exact launch snapshot: Brand, Branch, 28 Products/52 combinations, variants/modifiers, dine-in/takeaway availability, amount/currency/effective time and the exact Price Version IDs;
3. obtain the bounded Owner decision for `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY`, including tax-inclusion/rounding representation and zero/free-price handling needed by the actual invoice determination;
4. use only the Catalog application workflow to publish Prices, assortment and menu with Identity authorization and immutable Audit evidence;
5. verify the published menu on cashier and kitchen devices and prove correction/rollback through a new immutable Price/menu version, never history edits.

**Manual owner:** Brand Owner validates the snapshot; a qualified accountant determines invoice/tax representation; Catalog remains the software owner.  
**Replacement evidence:** accepted launch rehearsal proves every sellable selection quotes and orders at the reviewed Price Version; source IDs reconcile to audit evidence.

### GAP-02 — Draft, Reconciliation Case and Refund recovery

**Status:** `PARTIALLY_COMPLETE`  
**Opening blocker:** Yes.  
**Manual substitute:** A temporary incident log can coordinate humans, but may not reconstruct authoritative state or authorize a duplicate command.

Write-side controls are strong: idempotency keys, optimistic versions/ETags, exact totals, settlement constraints, Refund caps and append-only activity exist. Preparation has explicit dispatch recovery classification. The read/UI boundary is incomplete:

- `PosPage` holds the active Order only in component state and clears it on Branch change/refresh (`frontend/src/features/pos/pages/pos-page.tsx:34-68`);
- `GET /branches/:branch_id/orders/:id` exists, but `readOrder` decodes only an `OrderSummary`, not items/version, and the Orders screen states that the read model cannot restore Draft items/version (`frontend/src/features/pos/order-api.ts:127-137`; `frontend/src/features/pos/pages/orders-page.tsx:91-93`);
- Payment status and activity are reloadable, but there is no dedicated Reconciliation Case or Refund detail/list read contract; command responses populate the active objects and the UI asks for a Refund ID after loss (`frontend/src/features/pos/payment-api.ts:67-218`; `frontend/src/features/pos/components/payment-refund-card.tsx`);
- Preparation ticket/detail reads already support reopening work (`frontend/src/features/pos/preparation-api.ts:59-113`).

Minimum safe launch capability: authoritative mutable-Order detail with version/items; list/detail of every open Reconciliation Case and Refund; URL- or server-selection hydration; explicit safe-next-action and stale/unknown-outcome handling; one retained command intent per logical action; and recovery tests covering browser reload, process restart and connection loss. Orders and Payments must expose their own Application read contracts. The frontend may orchestrate them but must not create financial truth.

**Manual owner:** Shift lead uses the incident log only to locate stable IDs and pauses further collection until authoritative reads return.  
**Replacement evidence:** the operator can reopen each case on another browser session and continue once without duplicate Order, settlement, dispatch or Refund.

### GAP-03 — Cash Session and drawer custody

**Status:** `APPROVED_NOT_IMPLEMENTED`  
**Opening blocker:** Yes for accepting cash.  
**Manual substitute:** A controlled paper/spreadsheet cash sheet could support a no-software pilot only if the Owner explicitly accepts the residual loss and reconciliation risk; it cannot be represented as AFTER FOUR Cash authority.

Exact cash settlement exists in Payments, but no Cash Session aggregate, movement ledger, API, route or UI exists. Canonical ownership is unambiguous: Cash & Finance owns Cash Session/Transaction; Payments owns settlement truth and explicitly does not own cash counts (`docs/architecture/after_four_business_domain_model.md:105-107,145-148,471-482`). Approved facts include one shared drawer, a 2,000,000 VND Operating-Day float, carry across shifts, no automatic reset/top-up, attributed top-up evidence, per-shift count, handover and discrepancy notification (`docs/architecture/after_four_owner_decision_baseline.md:324-334`).

The smallest H1 aggregate is one Branch-scoped Cash Session for the one physical drawer, with append-only Cash Transactions. It records opening count, authorized float/top-up, successful cash sale, cash Refund payout where applicable, count, handover evidence, close, expected/actual/variance and linked correction. Payment supplies immutable successful cash-settlement/refund facts through an Application contract; Cash must be idempotent on those source IDs. Identity/Workforce supplies the trusted acting User/Employee and Branch eligibility. Reporting consumes only reconciled facts.

Hard Owner decisions remain: exact assignees for Open/Count/Handover/Close capabilities (`CORE-OD-12`); discrepancy classes and resolution (`P2B-CASH-OD-03`/`CORE-OD-15A`); post-close correction authority (`CORE-OD-13`); handover disagreement consequence; report-release authority; permitted top-up fund sources/executor. No generic Staff title, Shift or Branch Assignment may silently answer them (`ODB-CASH-13`–`15`).

**Manual owner:** named drawer custodian and Owner; no invented “cash supervisor” role.  
**Replacement evidence:** a full Operating Day with 2–3 handovers reconciles each source Payment/Refund exactly once, preserves every nonzero variance on hold and closes without editing prior evidence.

### GAP-04 — Cancellation, void, remake and closure

**Status:** `BLOCKED`  
**Opening blocker:** Yes.  
**Manual substitute:** A manual incident/courtesy-remake procedure can cover only bounded service recovery after the software has frozen financial/preparation consequences; it cannot safely replace the atomic cancellation fence.

The Order aggregate lists `cancelled` and `closed`, but no cancel/close use case or route exists. Preparation supports only queued/in-progress/completed; no cancellation, remake or handoff command exists. Refund is deliberately a separate Payment workflow and does not cancel or reopen an Order. Current code therefore cannot enact the approved distinctions (`backend/config/routes.rb:174-213`; `backend/app/contexts/orders/domain/aggregates/order.rb`; `backend/app/contexts/preparation/`; `backend/app/contexts/payments/`).

The H1 workflow must keep five cases separate:

1. **Unpaid Draft abandon/cancel:** Orders-only, reason and actor; no Refund or Preparation.
2. **Confirmed but unpaid/held expiry:** preserve attempts/evidence and explicit disposition; never silently reuse the Order.
3. **Paid before Preparation start:** Orders requests an atomic Preparation-state fence; Staff may cancel with reason/audit under `ODB-OP-12`; Payments creates the applicable Refund obligation; dispatch must not start.
4. **Paid after Preparation start:** preserve work; Owner approval is required under `ODB-OP-13`; Preparation records item cancellation/remake/waste consequence and Payments separately handles Refund.
5. **Completed/handover exception:** never reopen history; create a separate exception/case, with Refund and remake/customer outcome linked but independently authorized. Order closure requires settled Payment, completed Preparation, acceptable handover evidence and no open exception (`CORE-OD-09A`–`10C`).

The complete consequence matrix remains Owner-deferred (`P1A-OD-04`, `P1A-OD-05`, `P1A-OD-07`). That is a business-decision blocker, not a technical detail. A bounded H1 decision may explicitly defer Loyalty/Promotion and automated Inventory postings while requiring a manual waste sheet linked to stable Order/Ticket IDs; it must still decide customer, cash/refund and preparation outcomes.

**Manual owner:** Staff may initiate pre-start cancellation; Brand Owner decides post-start/completed exceptions as already approved.  
**Replacement evidence:** concurrent “start preparation” and “cancel” tests prove exactly one authority path wins; every case retains Order, Payment, Refund, Preparation and audit history.

### GAP-05 — Operational Owner-bank QR and manual verification

**Status:** `PARTIALLY_COMPLETE`  
**Opening blocker:** Yes because bank transfer is the planned majority method.  
**Manual substitute:** Yes—a controlled manual bank-observation process; an automatic bank feed is not required for H1 by current decisions.

Payments already accepts customer claims and bank observations, stores amount/reference/digest/observation time, derives mismatch classifications, supports approve/reject/reopen, rejects duplicate/conflicting evidence and dispatches only from authoritative settlement. The current UI requires manual entry of amount, external reference, 64-character digest and observed time (`frontend/src/features/pos/components/payment-evidence-card.tsx`; `frontend/src/features/pos/payment-api.ts:67-137`). It does not provision the actual Owner-bank QR/account material, explain the evidence artifact/digest procedure, or prove cashier access to an authoritative bank observation.

Minimum no-provider flow:

1. Owner approves the exact receiving account and QR artifact through a secure operational configuration or controlled physical display; do not expose account secrets beyond what customers must see;
2. POS displays the approved amount and a unique Order/reference instruction; staff do not treat a customer screenshot or alert as proof;
3. an authorized operator compares the bank's authoritative record to amount/reference/time and attaches or selects evidence whose digest is computed by the system, not hand-typed from memory;
4. mismatches, duplicate references, delayed/unknown transfers and excess remain held in Reconciliation; only approved exact allocation dispatches once;
5. the shift close reconciles bank settlements to authoritative observations; late success uses the approved late-success/Refund disposition.

A bank feed/gateway becomes necessary when manual verification latency, staffing/custody, volume, provider reversal or error rate breaches an Owner-approved threshold. It is not justified solely by competitor parity.

**Manual owner:** Brand Owner appoints an already-authorized business user to view the bank source; no new role is inferred.  
**Replacement evidence:** two-person operational rehearsal covers exact, under, over, duplicate, conflicting, late and unreachable-bank cases with zero false settlement and exactly-once dispatch.

### GAP-06 — Business-user provisioning and action-bound MFA

**Status:** `PARTIALLY_COMPLETE`  
**Opening blocker:** Yes for Manager/Owner POS use and sensitive commands.  
**Manual substitute:** Staff may perform ordinary approved work with their normal session and Branch eligibility; MFA must not be waived for roles/actions that require it.

The onboarding write path is materially present. An active Owner creates a Branch-scoped Manager/Staff invitation; acceptance transactionally creates Employee, User, User–Employee Link, Role Assignment and primary Employee Branch Assignment, then records immutable audit evidence (`backend/app/composition/brand_owner_administration_repository.rb:137-162`; `backend/app/composition/workforce_access_invitation_acceptance.rb:19-74`). The token is returned once and a notification is published; the Owner UI exposes the one-time token through its command controller. Suspension/deactivation terminates active roles/links/Branch assignments and sessions (`active_record_workforce_identity_administration.rb:36-75`; `active_record_access_administration.rb:109-123`).

The operational security gap is elsewhere:

- normal workforce sign-in is username/password plus Organization ID (`frontend/src/features/auth/pages/sign-in-page.tsx`);
- POS policy correctly allows ordinary Staff at the exact effective Branch without session MFA, but requires Owner and Branch Manager session-bound MFA (`backend/app/contexts/identity/domain/policies/pos_capability_policy.rb:23-63`; `authorize_business_operation.rb:165-213`);
- no normal business-user MFA enrollment/verification route was found; existing WebAuthn routes are Platform Root or Brand Owner control-plane authentication, not workforce POS assurance;
- action-level POS step-up currently returns `NOT_IMPLEMENTED` if requested, and callers currently pass it as false (`pos_capability_policy.rb:38-70`; `authorize_business_operation.rb:264-280`);
- delivery, target-device enrollment, recovery and revocation have not been rehearsed for the launch users.

Minimum launch completion: decide/enumerate which H1 commands require action-bound step-up; add business-session MFA enrollment and assurance for Owner/Manager on supported target devices; keep Staff ordinary work exempt; bind every assurance to session/action/scope/time; prove invitation delivery/acceptance, sign-in, loss recovery, suspension and immediate access denial. Platform Root must never substitute for a Brand business user.

**Manual owner:** Brand Owner provisions and revokes accounts; the invited person performs their own secret/passkey ceremony.  
**Replacement evidence:** target-device rehearsal for Owner, Manager and Staff proves exact Branch access, Staff no-blanket-MFA behavior, Manager/Owner session MFA, action step-up and revocation.

### GAP-07 — Peak, outage, retry and recovery verification

**Status:** `UNVERIFIED`  
**Opening blocker:** Yes as an acceptance gate, not necessarily a new domain build.  
**Manual substitute:** A documented outage procedure can pause sales or use numbered manual tickets; it cannot justify untested recovery or later duplicate replay.

Existing automated evidence covers concurrency, idempotency, optimistic conflicts, settlement dispatch, fail-closed authorization and frontend real-API flows. It does not establish the First-Branch workload. Puma defaults to one process and three threads; Active Record defaults here to five connections unless overridden (`backend/config/puma.rb:5-29`; `backend/config/database.yml:1-30`). Development Compose runs a combined backend plus PostgreSQL, while Production architecture distinguishes authentication/runtime/preparation-worker database roles. Solid Queue is default and Sidekiq is selectable, but provider/worker deployment has not been proven (`backend/lib/platform/background_job_configuration.rb`; `backend/config/routes.rb:1-3`).

Business-based proposed test envelope, explicitly `PROPOSED_NOT_APPROVED` until the Owner accepts it:

- **sustained:** 60 completed Orders/hour for two hours, because 40–60/hour is the current peak planning input;
- **burst:** 20 Orders in ten minutes (120/hour equivalent), a two-times short burst to cover queueing around a rush without claiming enterprise capacity;
- **concurrency:** four authenticated business sessions (cashier, bar/kitchen, Manager and Owner/read-only oversight), reflecting the small team even if only one counter POS creates Orders;
- **latency candidate:** p95 read ≤1 second, p95 mutation ≤2 seconds and p99 mutation ≤5 seconds in the representative environment. The basis is keeping five common POS commands below roughly ten seconds of system wait inside a one-minute average Order interval; the full-shift rehearsal must confirm this is usable;
- **correctness:** zero duplicate Order, settlement, Refund, cash movement or Preparation dispatch; zero lost acknowledged write; zero cross-Branch access; every unknown outcome resolves by authoritative read and same-key retry;
- **recovery candidate:** browser recovery to the correct case ≤60 seconds; application/worker restart to ready and backlog progress ≤5 minutes. Backup RPO/RTO cannot be set here and needs the hosting/provider decision.

Use a disposable representative environment and synthetic launch catalog; never run this against the current Development data or Production without separate authority. Capture resource saturation, connection wait/exhaustion, queue age, error codes, retry count, audit/outbox lag and operator-visible recovery. A failed invariant blocks launch; do not “average out” duplicate or lost financial facts.

### GAP-08 — Vietnamese legal, tax and invoice operating decision

**Status:** `BLOCKED` on qualified external determination  
**Opening blocker:** Yes.  
**Manual substitute:** A compliant external invoice provider/manual statutory process may be the correct H1 solution; AFTER FOUR need not be the invoice issuer.

Verified official-source facts as of 2026-12-11:

- [Law 108/2025/QH15 on Tax Administration](https://vanban.chinhphu.vn/?docid=216541&pageid=27160) took effect on 2026-07-01.
- [Decree 254/2026/NĐ-CP](https://vanban.chinhphu.vn/?classid=1&docid=218689&orggroupid=2&pageid=27160), effective 2026-07-01, implements electronic invoices/electronic documents. The official [General Department of Taxation text](https://web.gdt.gov.vn/wps/wcm/connect/3bf75d42-c2df-4f5f-a8b7-1a4770a06367/254_2026_ND-CP_30062026-signed.pdf?CACHEID=ROOTWORKSPACE3bf75d42-c2df-4f5f-a8b7-1a4770a06367&MOD=AJPERES#page=8) expressly includes food-service/restaurant direct-to-consumer activity in cash-register e-invoice provisions and contains additional rules for business households/individuals above the stated revenue threshold.
- [Decree 68/2026/NĐ-CP](https://vanban.chinhphu.vn/?classid=1&docid=217111&pageid=27160) governs tax policy/administration for business households and individuals; [Decree 141/2026/NĐ-CP](https://vanban.chinhphu.vn/?docid=217960&pageid=27160) amends it; the Ministry of Finance published [consolidated text 25/2026/VBHN-NĐ-BTC](https://vanban.chinhphu.vn/?docid=219194&pageid=27160).

Those texts establish relevant legal subject matter, not AFTER FOUR's conclusion. The repository does not verify the actual legal form, registration, annual revenue, VAT/tax method or selected invoice provider. A qualified Vietnamese accountant/tax adviser must provide a written determination covering: legal entity/household status; registration and revenue facts; applicable tax calculation/declaration; invoice type and issuance timing; required line/tax/rounding content; customer-request fields; correction/cancellation/Refund treatment; data transmission/retention; offline contingency; provider authorization; responsible operator; and the reconciliation/export evidence AFTER FOUR must retain.

Billing is currently only a placeholder (`backend/app/contexts/billing/{.keep,package.yml}`). If an external certified/provider process is selected, implement only the named adapter/export and failure reconciliation. Do not build a general ledger or general-purpose tax engine.

## 12. P1 dependency assessment

| P1 capability | Status | Opening essential? | Safe bounded H1 workaround | P0 dependency | Deferral risk / minimum sufficient capability |
|---|---|---|---|---|---|
| Receipt and kitchen/bar printing | `NOT_STARTED` | Conditional: customer proof depends on §11 GAP-08; kitchen paper depends on physical layout | Customer invoice/receipt from the qualified provider; browser KDS plus numbered manual docket and visible printer/KDS outage log | Legal decision; Orders; Preparation; GAP-07 | Lost/duplicate tickets. Minimum: one destination, stable document ID, duplicate marking, retry/failure visibility and rehearsed paper fallback. Do not build multi-station routing before layout evidence. |
| Tables and areas | `NOT_STARTED` | No; mandatory Table Session is prohibited | Durable optional table label/call number captured on the Order plus a physical floor map | Orders recovery | 50-seat handoff/move confusion. Minimum H1 is optional location/reference and transfer history if moves are frequent; no occupancy engine, merge or bill split. |
| Kitchen exception and handoff | `PARTIALLY_COMPLETE` | Exception/remake subset is essential through GAP-04; stations are not | Named verbal/printed handoff with stable Order/Ticket reference and manual exception log | Cancellation/remake/closure; GAP-07 | Wrong-recipient or lost completed items. Minimum: unavailable/remake/cancel reason, acknowledgement and explicit “ready/pending handoff/handed over”; station routing only after observed bottleneck. |
| Ingredient inventory and recipes | `NOT_STARTED` / Commercial `BLOCKED` | Software no; controlled physical stock process yes | Owner-approved opening count, receiving sheet, daily critical/high-shrinkage count, waste sheet and reorder list | Commercial evidence; later cancellation/remake | No automated COGS, margin or reliable stockout. Minimum H1 evidence is physical custody and critical-item control; no automated consumption until accepted Recipe/BOM/yield/conversion exists. |
| Daily close and management reporting | `APPROVED_NOT_IMPLEMENTED` | A close procedure is essential; full report software follows Cash Session | Owner signs a daily packet reconciling Orders, methods, bank evidence, cash sheet, Refunds and incidents; label COGS/profit unavailable | Cash Session, recovery, cancellation, bank flow | Financial leakage. Minimum software after P0 is Operating-Day summary from authoritative facts with unreconciled items held, not silently netted. |
| Durable Refund execution | `PARTIALLY_COMPLETE` | Yes where a Refund is owed | No off-ledger payout; use current approved Payment workflow plus a linked incident log until reload reads exist | GAP-02, GAP-04, MFA, payment method | Duplicate/unsupported return. Minimum: reopen pending Refund, method-specific evidence, actual fund-movement truth, cumulative cap and customer communication. |
| Rapid stockout control | `PARTIALLY_COMPLETE` | Operationally important, not a prerequisite for every sale | Authorized Owner/Manager changes Branch assortment/menu and verbally freezes sale; record time/reason | Catalog publication and Identity | Slow propagation can oversell. Minimum: bounded Branch availability toggle with reason/expiry and fast POS/KDS invalidation; not a Product lifecycle rewrite. |
| Backup and recovery exercise | `PARTIALLY_COMPLETE` | Yes as an acceptance exercise | None for authoritative history; paper outage procedure only covers new temporary sales | GAP-07; hosting/provider | Unrecoverable sales/financial evidence. Minimum: approved RPO/RTO, encrypted backup custody, successful restore in isolation and reconciliation to audit/outbox facts. |
| Monitoring and alerts | `PARTIALLY_COMPLETE` | Yes, bounded | Named person manually watches health/queue during pilot, with escalation phone tree | GAP-07; deployment architecture | Silent outage/backlog. Minimum: readiness, error rate, database/connection saturation, queue age/failed jobs, reconciliation backlog and alert acknowledgement. |

P1 is deliberately not promoted wholesale. Inventory automation, full table lifecycle and multi-station printing may follow after measured first-branch use. The selected fallback procedures themselves are launch artifacts and require rehearsal/evidence.

## 13. Architecture ownership, layers and reuse

### 13.1 Capability ownership matrix

| Capability | Domain responsibility | Application boundary | Infrastructure/API | Frontend | Authorization/audit | Downstream / reuse |
|---|---|---|---|---|---|---|
| Launch Price/menu | Catalog owns Price/version/lifecycle, availability and menu publication | Create/update/submit/publish/cancel Price; publish assortment/menu | Existing AR records, PostgreSQL constraints, Catalog routes; provenance migration only after independent review | Existing `/menu` admin and POS menu; add exact review snapshot if needed | Identity capability + session assurance; same-transaction Audit | Orders consumes quote/sold Price evidence; Billing consumes immutable sold lines, never live Price |
| Operational recovery | Orders owns Order detail/version; Payments owns Case/Refund reads; Preparation owns Ticket reads | Separate read queries and safe-next-action contracts | Existing persistence; add read presenters/routes, no cross-context table reads | Restore by stable ID/URL and reconcile command intent | Same Branch read capability; sensitive continuations retain command authorization/audit | Daily close consumes authoritative states; frontend holds no financial source of truth |
| Cash custody | Cash & Finance owns Operating Day, Cash Session, Cash Transaction, count/handover/close/correction | Open, post source movement, count, handover, close, reconcile; consume Payment facts idempotently | New bounded persistence/API after authorization; explicit Payment Application integration contract | Drawer/session workspace; cashier view and Owner exception view | New exact capabilities under `ODB-CASH-13`; actor/approval/reason/evidence; immutable audit | Payments publishes settlement/refund facts; Reporting consumes reconciled Cash; Workforce supplies actor eligibility |
| Cancellation/remake/closure | Orders owns request/lifecycle/closure; Preparation owns fence/item work/remake/handoff; Payments owns Refund/reversal | Explicit orchestration/saga using context contracts; no generic status mutation | Context-owned repositories and idempotent endpoints; atomic Preparation fence at authoritative boundary | One case view showing separate consequences and pending actions | Stage-aware role/approval, action MFA where decided, append-only evidence | Inventory later consumes waste/deviation; Reporting reads final case outcome |
| Manual bank verification | Payments owns evidence, Reconciliation and settlement | Record authoritative observation, classify, decide, resume | Secure QR/account configuration adapter; optional future provider port; current evidence repositories | Customer QR/reference; authorized verification/review workspace | Exact capability, Branch, actor and evidence digest; no alert-as-proof | Preparation consumes settlement only; daily close consumes reconciled bank facts |
| Workforce access | Identity owns User/session/roles/MFA; Workforce owns Employee/Branch Assignment; Organization owns hierarchy; Owner administration orchestrates Application ports | Invite/accept/recover/suspend; enroll/assert business MFA; issue action assurance | Existing records/routes plus bounded business MFA ceremony; secure delivery adapter | Existing invitation/sign-in/admin pages plus target-device MFA/step-up UX | Staff ordinary-work exception preserved; Owner/Manager session MFA; exact action step-up; immutable Audit | Every POS context consumes trusted authorization only; Platform Root has no implicit business access |
| Reliability/operations | Each context owns its invariants; Platform operational infrastructure observes without deciding domain truth | Health/readiness, reconciliation scans, safe retry/replay, backup/restore procedures | Puma/DB pool, job adapter/worker, metrics/logs/alerts, deployment credentials | Actionable outage/recovery states | Operational access separated; incident actions audited where state changes | All H1 scenarios; no monitoring system becomes business authority |
| Invoice/tax | Qualified external decision; Billing owns only approved invoice record/provider integration | Issue/retrieve/correct/reconcile through named provider or export | Provider adapter/webhook/outbox only after scope; immutable request/result | Customer/staff status and compliant fallback | Exact authorized issuer/operator; audit and retention | Orders/Payments supply immutable facts; Billing never recomputes sale truth or becomes a general ledger |

### 13.2 Cross-context rules

1. Controllers remain Presentation adapters; they call Application use cases and never coordinate another context's Active Record models.
2. Cash consumes a Payment settlement/refund fact contract; it does not infer receipts by querying Payment tables.
3. Orders requests a Preparation cancellation fence and a Payments Refund obligation through explicit Application contracts. No distributed “set all statuses” transaction is permitted.
4. Inventory later consumes completed sale/deviation events; it does not block H1 until recipes are authoritative, and no provisional 0/52 commercial input becomes runtime stock truth.
5. Billing receives immutable sold lines and settlement references; it does not publish Prices or decide tax law.
6. Platform Root remains the platform control plane. Brand Owners and workforce sessions are the business control plane.

### 13.3 Simplicity and over-engineering guardrails

- Use one shared drawer/Cash Session model for the one physical drawer; do not build till fleets or arbitrary cash accounts.
- Add an optional table/location reference before a full Table Session/floor-plan engine.
- Use one KDS plus a tested paper fallback before printer routing/station optimization.
- Use an external compliant invoice provider/process rather than a statutory accounting engine.
- Keep manual bank verification behind existing evidence/reconciliation; do not add a gateway without a named provider and measured need.
- Do not create a `Sales` duplicate of Orders/Payments. Its current placeholder becomes real only for a demonstrated owning responsibility.
- Do not add generic workflow engines, configurable RBAC designers, event buses or offline ledgers for H1 without a concrete seam.

## 14. Launch dependency graph

### 14.1 Graph

```mermaid
flowchart TD
  L[Qualified VN legal / invoice determination] --> IP[Named invoice provider or compliant manual process]
  PA[Price provenance reconciliation] --> PD[Owner exact Price publication decision]
  L --> PD
  PD --> CM[Published launch Catalog/menu]

  IU[Business user provisioning + target-device assurance] --> CM
  IU --> OR[Order and financial recovery]
  IU --> CS[Cash Session]
  IU --> CX[Cancellation / exception coordination]
  IU --> BV[Manual bank verification]

  CM --> OR
  OR --> BV
  OR --> CX
  PM[Existing Payment/Refund core] --> BV
  PM --> CS
  PM --> CX
  PR[Existing Preparation core] --> CX

  CS --> DC[Daily close]
  BV --> DC
  CX --> DC
  IP --> FOA[Full-shift operational acceptance]
  DC --> FOA
  OR --> RV[Peak/outage/retry/recovery verification]
  CS --> RV
  CX --> RV
  BV --> RV
  CM --> RV
  RV --> FOA

  HW[Target device / QR / printer / KDS / drawer decisions] --> FOA
  BR[Backup/restore + alerts] --> FOA

  CE[Accepted recipes / supplier / packaging evidence] --> INV[Inventory runtime]
  INV --> MR[Automated COGS / margin / stock alerts]
  FOA --> PROD[Separate Production Authorization]
```

### 14.2 Critical path and dependency type

| Dependency | Type | Why it is hard/soft | Consequence if ignored |
|---|---|---|---|
| Legal determination → Price representation and invoice process | External hard gate | Tax inclusion, invoice lines, correction and issuer cannot be guessed | Price/order output may be legally unusable; rework of Catalog/Billing |
| Price provenance → exact Price publication authority → launch menu | Governance/data hard gate | Publication is deliberately fail-closed and historical actors cannot be fabricated | No authoritative sellable menu |
| Business-user assurance → privileged Catalog/financial operations | Security hard gate | Owner/Manager POS policy requires assurance; action step-up is currently missing | Privileged commands fail or security is weakened |
| Authoritative read recovery → bank/Refund/cancellation usability | Technical hard gate | Interrupted operators need current version and safe next action | Duplicate collection/correction or stranded cases |
| Payments facts → Cash Session | Integration hard gate | Drawer expected balance must source successful settlement/refund once | Two cash truths or incorrect close |
| Preparation fence + Payments Refund + Orders case → paid cancellation | Cross-context hard gate | Concurrent preparation and cancellation determine authority/consequence | Unauthorized cancel, waste, duplicate refund or dispatch |
| Cash + bank + Refund/cancellation → daily close | Data hard gate | A close cannot be authoritative while sources are missing/unreconciled | Misstated revenue/cash |
| All H1 flows → peak/recovery rehearsal → FOA | Acceptance hard gate | Unit/source completion does not prove shift operation | Launch relies on assumptions |
| Recipes/physical evidence → Inventory automation | Evidence hard gate, launch-soft | Manual counts can open; automated consumption cannot use provisional recipes | False stock/COGS precision |
| Tables/full printing/stations → opening | Soft/conditional | Bounded manual practices can cover one Branch | Efficiency and handoff risk, not necessarily sale-truth failure |

### 14.3 Parallel work

The following can proceed in parallel once separately authorized:

- qualified legal/accounting determination and invoice-provider evaluation;
- exact Price-provenance review plus preparation of the immutable launch snapshot;
- Orders/Payments recovery read models and frontend hydration;
- Cash policy closure (`CORE-OD-12/13/15`) and H1 aggregate design;
- cancellation consequence decision package and cross-context contract design;
- target-device workforce MFA/step-up ceremony and invitation-delivery rehearsal;
- physical QR/account, drawer, KDS/printer and outage-procedure selection;
- performance/restore test-harness design against disposable data.

Implementation of Cash Session and cancellation can also run in parallel after their shared Payment/Identity contracts are fixed. Daily close must wait for both. Inventory discovery/physical evidence can run in parallel but runtime Inventory must not enter the H1 critical path.

## 15. Recommended staged roadmap

### 15.1 Stage A — Launch truth and access prerequisites

| ID | Problem / proposed outcome | Current status | Owner | Dependencies | Scope boundary | Complexity / risk | Owner decision | Measurable acceptance / sequence |
|---|---|---|---|---|---|---|---|---|
| `LR-A01` | Legal entity/invoice uncertainty → written qualified operating determination and named compliant issuer/process | `BLOCKED` | External qualified adviser; Billing only after decision | Actual registration/revenue/tax facts | No tax engine or legal conclusion by engineering | S/M; critical | Approve adviser/provider engagement and actual facts | Written answers to every §18 question; provider/manual process rehearsed; **sequence 1** |
| `LR-A02` | Historical Price provenance and fail-closed publication → non-fabricated provenance model plus exact launch decision | `IN_PROGRESS` in dirty tree; publication `BLOCKED` | Catalog | `LR-A01`; Commercial snapshot | Preserve all history; no invented actor/approval; no price invention | M; high | Approve exact `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY` and Price snapshot | Every published row has valid or explicitly unverifiable historical provenance; 28/52 snapshot/reversal proof; **sequence 1** |
| `LR-A03` | Privileged business sessions cannot satisfy all policy → real workforce enrollment/session MFA/action step-up on target devices | `PARTIALLY_COMPLETE` | Identity + Workforce + Organization contracts | Supported authenticators, delivery, Owner user roster | Staff ordinary work remains no-session-MFA; no Platform Root substitution | M; high | Enumerate H1 step-up actions and recovery custodians | Owner/Manager/Staff matrix and revoke rehearsal pass; **sequence 1** |
| `LR-A04` | Browser loss strands mutable work → authoritative Draft/Case/Refund reconstruction | `PARTIALLY_COMPLETE` | Orders, Payments; frontend orchestration | Existing read models/idempotency | Reads only plus safe next actions; no frontend truth | M; high | None beyond implementation authorization if contracts preserve decisions | Reload/restart/unknown outcome scenarios recover once; **sequence 1** |
| `LR-A05` | Physical launch inputs absent → approve target POS/KDS device, shared drawer, bank QR, network and fallback materials | `UNVERIFIED` | Owner operational decision | `LR-A01`; physical branch layout | One Branch/one drawer/one counter; no device fleet | S/M; high | Select hardware, custodians, bank artifact, fallback ownership | Asset/config register and target-device smoke rehearsal; **sequence 1** |

**Stage A exit:** an authorized sellable menu can be published; launch users can authenticate at correct scope; interrupted state can be reopened; the invoice and physical operating boundaries are known. No normal sales should begin without this exit.

### 15.2 Stage B — Financial and operational control

| ID | Problem / proposed outcome | Current status | Owner | Dependencies | Scope boundary | Complexity / risk | Owner decision | Measurable acceptance / sequence |
|---|---|---|---|---|---|---|---|---|
| `LR-B01` | Order-level cash lacks drawer custody → one shared-drawer Cash Session and immutable movements | `IMPLEMENTED_TECHNICAL_ACCEPTANCE_PENDING` | Cash & Finance | `LR-A03`, physical drawer/custodian rehearsal | No expenses/general ledger/till fleet | L; critical | Decided by `LR-OD-02/03` delegation | Source/disposable acceptance passes; physical full-day custody rehearsal remains; **sequence 2** |
| `LR-B02` | Paid corrections are disconnected → stage-aware cancellation/remake/Refund/closure case | `IMPLEMENTED_TECHNICAL_ACCEPTANCE_PENDING` | Orders + Preparation + Payments | `LR-A03/A04`; operating rehearsal | No Loyalty/Promotion automation; manual waste sheet allowed | XL; critical | Decided by `LR-OD-04` delegation | Before/after-start, paid/unpaid, remake and closure source acceptance passes; operator rehearsal remains; **sequence 2** |
| `LR-B03` | Bank evidence workflow lacks real operational source → controlled Owner-bank QR and manual observation | `IMPLEMENTED_EXTERNAL_CONFIGURATION_BLOCKED` | Payments | `LR-A03/A04/A05`; real beneficiary/QR and bank SOP | No provider feed unless selected; alert/customer screenshot never proof | M; high | Internal workflow decided by `LR-OD-05`; real account/QR is an external fact | Disposable exact/mismatch/duplicate/late/unavailable cases pass; real destination/rehearsal remains; **sequence 2** |
| `LR-B04` | Refund command exists but cannot reliably resume/prove external movement → durable method-aware Refund completion | `IMPLEMENTED_MANUAL_PATH_ACCEPTANCE_PENDING` | Payments | `LR-A03/A04`, `LR-B02/B03`, physical payout rehearsal | No automatic provider reversal without provider | M; high | Manual cash/bank evidence policy decided under delegation | Pending recovery, cap, maker-checker and evidence acceptance pass; real payout rehearsal remains; **sequence 2** |
| `LR-B05` | No authoritative daily close → reconciled Operating-Day close packet/read model | `IMPLEMENTED_TECHNICAL_ACCEPTANCE_PENDING` | Cash & Finance + Reporting consumer | `LR-B01-B04`, physical operating day and `LR-A03` | No statutory accounting, COGS or profit without inputs | L; high | Final release/disposition decided by `LR-OD-03` delegation | Authoritative source/reload/correction acceptance passes; full-day operational acceptance remains; **sequence 3** |
| `LR-B06` | Capacity/outage/restore remains assumed → representative peak, failure, monitoring, backup/restore and full-shift acceptance | `UNVERIFIED` | Platform operations plus each context's invariant owner | `LR-A01-A05`, `LR-B01-B05`, required Stage C physical flow | Disposable representative environment only; no destructive Development/Production test | M/L; critical | Accept workload/latency/recovery/RPO/RTO/alert targets and failure gate | GAP-07 envelope plus all §16 scenarios pass with source-to-ledger reconciliation; **sequence 4 / FOA prerequisite** |

**Stage B exit:** every payment method and correction has attributed custody, recovery and close evidence. A zero-balance UI is not a substitute for reconciliation.

### 15.3 Stage C — Frontline service operations

| ID | Problem / proposed outcome | Current status | Owner | Dependencies | Scope boundary | Complexity / risk | Owner decision | Measurable acceptance / sequence |
|---|---|---|---|---|---|---|---|---|
| `LR-C01` | Kitchen completion is not customer handoff → bounded ready/pending-handoff/handoff and exception evidence | `PARTIALLY_COMPLETE` | Preparation | `LR-B02`; actual layout | Whole-Ticket handoff; no partial handoff/station optimization | M/L; high | Accept evidence class/recipient-linkage minimum for H1 | Completed item cannot imply handoff/close; missed/refused handoff remains visible; **sequence 3** |
| `LR-C02` | Printer/KDS outage can lose work → one-route Print Job/fallback or validated KDS-only procedure | `NOT_STARTED` | Operations/Assets/Compliance; source contexts supply documents | `LR-A01/A05`, GAP-07 | One receipt/kitchen destination initially; no routing engine | M/L; medium | Select printer requirement based on legal/layout facts | Stable ID, duplicate mark, failure/retry and paper fallback rehearsed; **sequence 3, conditional** |
| `LR-C03` | 50-seat dine-in needs location clarity → optional table/call-number reference | `PROPOSED_NOT_APPROVED` | Operations/Tables with Orders reference | `LR-A04`; observed workflow | Never mandatory; no merge/split/Table Session | S/M; medium | Approve minimal identifier and move evidence | Dine-in and takeaway stay supported; moved table retains history; **sequence 3** |
| `LR-C04` | Slow Catalog administration for a stockout → bounded Branch availability control | `PARTIALLY_COMPLETE` | Catalog | `LR-A02/A03`; later Inventory | Availability only, not Product lifecycle or Price | M; medium | Decide authorized actors/expiry/default restore | Every POS/KDS sees change within accepted propagation window; existing Orders unchanged; **sequence 3** |

**Stage C exit:** the actual counter/bar/customer handoff loop works with the selected hardware and a tested fallback. Full floor-plan and station optimization remain deferred.

### 15.4 Stage D — Inventory and cost visibility

| ID | Problem / proposed outcome | Current status | Owner | Dependencies | Scope boundary | Complexity / risk | Owner decision | Measurable acceptance / sequence |
|---|---|---|---|---|---|---|---|---|
| `LR-D01` | 0/52 accepted Recipe/cost evidence → physical Recipe/BOM, units, yield/waste, BUY and packaging evidence | `BLOCKED` | Commercial program + Catalog/Recipes | Authorized trials/procurement/professional review | Evidence collection first; no runtime mutation | L; high | Separate external-action/procurement/trial authorizations | Required 52-row evidence states close without fabricated values; **post-opening parallel** |
| `LR-D02` | No stock ledger → receiving, immutable movement, stocktake, waste and critical-item view | `NOT_STARTED` | Inventory & Procurement | `LR-D01`; Preparation deviation/cancellation events | Initial Branch warehouse only; no inter-Branch transfer | XL; high | Inventory policy/authority package | Stock never silently negative; every movement source/actor; stocktake adjustment separate; **sequence 4** |
| `LR-D03` | No trustworthy COGS/margin → reporting consumes approved Inventory/Commercial facts | `BLOCKED` | Reporting consumer | `LR-D01/D02`, `LR-B05` | Management reporting only, not statutory accounts | M/L; high | Approve report semantics after actual data | Missing inputs remain unavailable; sample periods reproduce from sources; **sequence 4** |

### 15.5 Stage E — Growth and platform maturity

| ID | Problem / proposed outcome | Current status | Owner | Dependencies | Scope boundary | Complexity / risk | Owner decision | Measurable acceptance / sequence |
|---|---|---|---|---|---|---|---|---|
| `LR-E01` | No Customer history → privacy-governed basic Profile/purchase history | `APPROVED_NOT_IMPLEMENTED` | Customers | Stable anonymous sales, qualified privacy decisions | Anonymous sale remains valid; no implicit phone/payment merge | L; high privacy risk | Approve collection/consent/access/anonymization boundary | Cross-Brand/Branch privacy and anonymous flows pass; H2 after FOA |
| `LR-E02` | No benefit automation → bounded Loyalty/Promotion use case | `PROPOSED_NOT_APPROVED` | Customers/Loyalty/Promotions with Catalog/Orders facts | Stable Price, cancellation/Refund, Customer and reporting | No broad rule engine, stacking or retroactive benefit inference | L/XL; high | Approve exact earning/redemption/stacking/reversal case | Ledger/reversal reconciles to exact Order/Refund facts; H2/H3 |
| `LR-E03` | No multi-Branch operational breadth → add only after real second-Branch demand | `PROPOSED_NOT_APPROVED` | Organization plus each owning operational context | Approved second Branch; Inventory foundation for transfers | Preserve current isolation; no speculative centralized truth | L/XL; medium/high | Approve second-Branch operating model and exact shared/local policies | Cross-Branch isolation plus approved transfer/report cases pass; H3 |
| `LR-E04` | No public integration platform → named provider/consumer adapters only | `PROPOSED_NOT_APPROVED` | Owning provider integration / Platform operations | Named provider/consumer, stable recovery/outbox | One adapter per contract; no generic public API/webhook platform | M per adapter; provider risk | Approve provider, data, credentials, cost and operational owner | Contract replay/signature/reconciliation/failure tests pass; when named need exists |

## 16. First-Branch operational acceptance model

### 16.1 Evidence classes

- **Automated acceptance:** executable tests against a disposable representative database/environment, including concurrency and failure injection. It proves contracts/invariants, not human operation.
- **Manual operational rehearsal:** target devices, staff roles, physical drawer/QR/KDS/printer, one complete Opening-to-Close shift and documented exception drills.
- **External confirmation:** signed/retained qualified tax/accounting determination plus provider acceptance where applicable.

Final Operational Acceptance requires all three applicable evidence classes and a separate Owner decision. Source integration alone does not pass this checklist.

### 16.2 Scenario checklist

| # | Scenario / current state | Preconditions and actor/scope | Steps and expected result | Failure/recovery behavior | Required evidence / acceptance owner |
|---|---|---|---|---|---|
| 1 | Publish approved initial menu/prices — `BLOCKED` | Exact 28/52 snapshot; legal Price representation; active Owner/authorized Catalog actor with required assurance; AFTER FOUR Brand/Hội An Branch | Review immutable IDs/amounts/effective time → publish Price → publish assortment/menu → cashier quote matches reviewed version | Any missing provenance/authority fails closed; correction creates new version, never edits history | Automated Catalog authorization/provenance/quote; manual dual-device review; Audit event; Brand Owner |
| 2 | Open shift/drawer — `NOT_STARTED` | Approved Cash capabilities; named custodian; closed/prior handed-over session; physical drawer/2,000,000 VND daily-float evidence | Count → record opening/float carry → open one Branch Session → expected equals accepted evidence | Short/nonzero difference records reason, alerts Owner and remains held; no auto top-up | Cash aggregate/concurrency tests; witnessed count sheet/session ID; Owner/Cash acceptance |
| 3 | Dine-in Order — `PARTIALLY_COMPLETE` | Published sellable menu; active Staff exact Branch; optional table/call number | Create Draft → add configured item → quote/reprice → confirm; stable sold snapshot and service channel retained | Reload restores Draft/version; unavailable item fails safely; optional location never becomes authority | Orders/Catalog E2E plus manual cashier rehearsal; Staff lead |
| 4 | Send to preparation and hand over — `PARTIALLY_COMPLETE` | Settled Order; worker running; authorized bar Staff | settlement creates one dispatch/ticket → start/complete all items → explicit whole-Ticket completion → handoff evidence → eligible closure only after all guards | worker restart/replay creates no duplicate; incomplete/disputed handoff remains open | Preparation exactly-once/recovery tests; physical KDS/handoff rehearsal; Owner/operations |
| 5 | Takeaway Order — `PARTIALLY_COMPLETE` | Same as #3 without mandatory table | choose takeaway → create/confirm/pay/prepare/handoff; packaging/reference recorded where required | Packaging unavailable or handoff loss becomes explicit exception, not silent close | Automated channel snapshot; manual packaging/handoff rehearsal; operations |
| 6 | Cash payment — `PARTIALLY_COMPLETE` | Open Cash Session; exact confirmed Order; Staff with payment/cash capability | confirm exact cash once → Payment succeeds → Cash movement posts once → Preparation dispatch once | unknown response uses same key/read; closed/no Session blocks or holds per approved policy | Payment/Cash integration and duplicate tests; drawer reconciliation; Owner/Cash |
| 7 | Bank transfer — `PARTIALLY_COMPLETE` | Approved QR/account/reference; authoritative bank source; authorized observer/reviewer | customer scans → reference/amount displayed → operator records bank observation with system-derived digest → exact case approved → settlement/dispatch once | screenshot/alert alone rejected; under/over/duplicate/late/unreachable held with safe next action | Reconciliation matrix tests; manual bank-app drill without secrets in evidence; Owner/Payments |
| 8 | Network interruption retry — `PARTIALLY_COMPLETE` | Stable command intent/idempotency key; simulated response loss | submit command → drop response → reload authoritative state → retry same intent if needed | no new key for same logical action; conflicting replay rejected; exactly one side effect | Failure-injection E2E and ledger counts; technical acceptance owner |
| 9 | Unpaid cancellation — `NOT_STARTED` | Draft or confirmed-unpaid Order; authorized Staff; reason | cancel/abandon through Orders → no Refund/Preparation → retained history and excluded from active queue/close | concurrent confirmation/cancel has one winner; stale command conflicts | Aggregate/concurrency/API/UI tests; manual correction drill; Owner/Orders |
| 10 | Paid cancellation/Refund — `BLOCKED` | Paid Order; known Preparation phase; correct actor/approval/MFA | before start: atomic fence and Staff cancellation; after start: Owner approval plus explicit Preparation/customer/Refund consequence | concurrent start changes required authority; Refund failure leaves case open; no Order history deletion | Cross-context race/failure tests; manual financial reconciliation; Owner |
| 11 | Preparation cancel/remake — `NOT_STARTED` | Active Ticket/item; linked exception; stage-aware authority | record cancel/remake reason/actor → preserve original work → create linked remake/deviation → no implicit Refund/closure | duplicate/remake replay idempotent; unavailable ingredient/failed remake stays visible | Preparation tests + bar drill + manual waste evidence until Inventory; Owner/operations |
| 12 | Shift close/cash reconciliation — `NOT_STARTED` | No unrecorded cash movements; named outgoing/incoming actors; bank/refund cases visible | count → compare expected/actual → handover evidence/ack → separate close → reconcile Operating Day | nonzero/refusal stays held and Owner notified; acknowledgement never auto-closes | Cash state/concurrency tests; signed physical count and close packet; Owner |
| 13 | Owner daily review — `APPROVED_NOT_IMPLEMENTED` | Authoritative Orders/Payments/Refund/Cash/exception facts; reconciled/held classifications | view sales vs cash flow by method → inspect exceptions/unreconciled → approve/hold report release as decided | missing source/COGS is explicit; no fabricated profit or silent netting | Reproducible source-to-report test; Owner sign-off |
| 14 | Stockout/waste discrepancy — `PARTIALLY_COMPLETE` operationally | Critical-item list and manual count; authorized availability actor; stable Order/Ticket IDs | detect shortage → stop sale with reason/expiry → notify POS/KDS → record waste/remake on manual sheet | stale device visibly blocks/refreshes; no automatic COGS/stock claim | Catalog propagation test; manual count/waste sheet; Owner/operations |
| 15 | Provision/scope/revoke business user — `PARTIALLY_COMPLETE` | Active Brand Owner; active Branch; invited person's target device | invite → one-time delivery → accept → Employee/User/role/assignment → sign in correct Branch → suspend/revoke | expired/reused token rejected; wrong Branch 404/deny; revocation terminates sessions/grants | Automated lifecycle/scope tests; Owner/Manager/Staff device rehearsal; Brand Owner |
| 16 | Browser/application restart recovery — `PARTIALLY_COMPLETE` | In-progress Draft, Reconciliation, Refund and Preparation work | refresh browser and restart isolated services/worker → reopen stable IDs/current version → continue safely | readiness blocks premature traffic; backlog resumes; no duplicate dispatch/financial mutation | Failure injection and read-model E2E; operator timed recovery; technical + operations |
| 17 | Backup/restore exercise — `UNVERIFIED` | Approved RPO/RTO; encrypted backup; isolated restore target; runbook and custodians | restore → boot read-only verification → reconcile schema, records, audit/outbox and critical counts → document gaps | failed integrity/RPO/RTO blocks launch; never overwrite source environment | Provider backup evidence, restore transcript/hash/count reconciliation; Owner/security |
| 18 | Invoice/tax operation — `BLOCKED` | Qualified written determination; registered provider/process; trained operator; immutable Order/Payment facts | issue required invoice at required time → deliver/retrieve → correct/refund through approved process → retain/transmit records | provider/offline/error path follows approved contingency; no unsupported “compliant” status | External adviser determination, provider acceptance, manual scenarios and retained audit; Owner + qualified accountant |

### 16.3 Load/reliability acceptance record

The accepted scenario run must record: exact source SHA; environment/config and sanitized dataset; users/devices; workload mix; timestamps; latency/error percentiles; database connections/waits; queue age/failures; retry/idempotency counts; duplicate/lost-write reconciliation; restart/failure injections; alert delivery/acknowledgement; recovery duration; and final source-to-ledger counts. Proposed numeric targets in GAP-07 remain Owner acceptance inputs, not current policy.

## 17. Owner decision register

| ID | Required decision | Current status | Why/when needed | Decision boundary; no implied authority |
|---|---|---|---|---|
| `LR-OD-01` | Approve the exact launch Price Version/menu snapshot under `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY`, after qualified tax representation and provenance review | `BLOCKED` | Before `LR-A02` publication/rehearsal | No historical approval fabrication, supplier/procurement authority, Production deployment or future Price authority |
| [`LR-OD-02`](../architecture/after_four_stage_b_delegated_owner_decisions.md#3-lr-od-02-cash-session-and-drawer-custody) | Assign exact Branch-scoped Cash Open, Count, Handover and Close capabilities, delegation/revocation and emergency behavior (`CORE-OD-12`) | `DELEGATED_OWNER_DECISION_APPROVED_IMPLEMENTED` | Decided 2026-12-12; source/disposable acceptance recorded in the Stage B report | One Drawer/one active Session; Staff routine custody; Manager/Owner ordinary close; Owner exceptional authority; no generic Shift inference |
| [`LR-OD-03`](../architecture/after_four_stage_b_delegated_owner_decisions.md#4-lr-od-03-variance-correction-disagreement-and-release) | Decide Cash discrepancy classes, resolution, linked post-close correction initiator/approver, handover disagreement consequence and authoritative-report release (`CORE-OD-13/15A/15B`) | `DELEGATED_OWNER_DECISION_APPROVED_IMPLEMENTED` | Decided 2026-12-12; source/disposable acceptance recorded; physical close rehearsal remains | Every nonzero discrepancy stays visible; Owner disposition/correction/final release; no tolerance/write-off |
| [`LR-OD-04`](../architecture/after_four_stage_b_delegated_owner_decisions.md#5-lr-od-04-cancellation-preparation-consequence-remake-and-closure) | Approve the bounded H1 cancellation/remake/closure consequence matrix for unpaid, pre-start paid, post-start and completed cases | `DELEGATED_OWNER_DECISION_APPROVED_IMPLEMENTED` | Decided 2026-12-12; source/disposable acceptance recorded | Does not activate Loyalty/Promotion/Inventory automation; Refund remains separate |
| [`LR-OD-05`](../architecture/after_four_stage_b_delegated_owner_decisions.md#6-lr-od-05-manual-bank-transfer-verification) | Approve exact Owner bank account/QR artifact, authorized observer/reviewer, secure display, late/unknown transfer escalation and provider threshold | `DELEGATED_OWNER_DECISION_APPROVED_IMPLEMENTED_WITH_EXTERNAL_CONFIGURATION_GATE` | Internal workflow implemented; real beneficiary/QR still required before operating rehearsal | No customer alert/screenshot as proof; no provider purchase/integration without separate approval |
| `LR-OD-06` | Enumerate H1 action-bound MFA codes and supported business authenticators/recovery custody | `PROPOSED_NOT_APPROVED` | Before `LR-A03` design/implementation | Preserve no blanket Staff Session MFA; Root credentials never become Brand credentials |
| `LR-OD-07` | Accept the representative load envelope, operator latency/recovery tolerances, RPO/RTO, alert owner and launch gate failure policy | `PROPOSED_NOT_APPROVED` | Before `LR-A05`/GAP-07 execution | Does not authorize destructive/Production load tests or Production deployment |
| `LR-OD-08` | Select target POS/KDS/printer/network/shared-drawer hardware and named fallback custodians | `PROPOSED_NOT_APPROVED` | Before physical rehearsal | One-Branch bounded choice; no device-management platform implied |
| `LR-OD-09` | Approve minimal optional table/call-number and customer-handoff evidence for H1 | `PROPOSED_NOT_APPROVED` | Before `LR-C01/C03` | Table Session never mandatory; no merge/split tender; acceptable handoff evidence remains fail-closed until decided |
| `LR-OD-10` | Authorize specific physical recipe trials, supplier/procurement contact, packaging evidence and professional review | `BLOCKED` | Stage D, not required to authorize Stage A/B | No 0/52 result is promoted; no purchase/expense authority inferred |
| `LR-OD-11` | Grant Final Operational Acceptance after §16 evidence and, separately, Production Authorization | `NOT_STARTED` | Last gate only | Implementation/test completion is not FOA; FOA is not Production deployment authority unless explicitly stated |

## 18. External and legal decision register

| ID | Required qualified input | Verified premise | Required written output / launch condition | Status |
|---|---|---|---|---|
| `LR-EXT-01` | Actual business registration | Repository contains plans, not verified legal registration | Legal form, registered entity/household, tax ID, Branch/establishment registration and responsible taxpayer | `UNVERIFIED` |
| `LR-EXT-02` | Revenue/tax method | 2026 law and business-household rules exist; applicability depends on actual facts | Applicable VAT/PIT/CIT or household-business method, thresholds, declaration periods and responsible accountant | `BLOCKED` |
| `LR-EXT-03` | Invoice obligation/type | Decree 254/2026 governs e-invoices and includes direct-to-consumer food/restaurant activity | Whether AFTER FOUR must use cash-register e-invoice or another allowed e-invoice; issuer, issuance time and customer-request fields | `BLOCKED` |
| `LR-EXT-04` | Price/tax/rounding content | Current Price publication authority is unresolved | Whether displayed Price is tax-inclusive, exact rate/content, line/Order rounding and treatment of zero/free/promotional items | `BLOCKED` |
| `LR-EXT-05` | Correction/cancellation/Refund invoice treatment | POS Refund/cancellation are separate domain facts | Required invoice adjustment/replacement/cancellation sequence for each H1 case and link to original invoice | `BLOCKED` |
| `LR-EXT-06` | Provider/process | Billing runtime is absent | Named compliant provider/manual statutory process, registration, credential custody, API/export boundary, test environment and support | `BLOCKED` |
| `LR-EXT-07` | Retention/transmission | Official rules require accurate transaction/invoice data and tax-system handling | Exact records, format, retention period, backup, retrieval, transmission timing and audit owner | `BLOCKED` |
| `LR-EXT-08` | Offline/provider failure | No approved contingency exists | Legally valid outage procedure, later issuance/transmission deadline, customer communication and reconciliation | `BLOCKED` |
| `LR-EXT-09` | Physical food/operating compliance outside POS | Not assessed in this software task | Separate checklist for licenses, food safety, labor, payment-account and signage obligations as applicable | `UNVERIFIED` |

Legal sources were checked only to identify relevant law, not to give legal advice. `LR-EXT-01` through `LR-EXT-08` require the actual facts and a qualified Vietnamese professional. Provider marketing or a competitor's “e-invoice” button is not evidence of compliance.

## 19. Explicit deferrals and rejected H1 scope

| Capability | Recommendation | Reason / exception trigger |
|---|---|---|
| Split/partial tender | Keep `PROPOSED_NOT_APPROVED` / deferred | Owner already deferred it; exact-balance cash/bank is sufficient. Reconsider only with measured customer loss and complete allocation/rounding/cancel/Refund/report policy. |
| General ledger | Reject from AFTER FOUR H1 | Use accountant/provider exports. Add only a named integration; management reports are not statutory books. |
| General tax engine | Reject from AFTER FOUR H1 | Qualified external process/provider is safer. Implement only exact decided tax representation/provider contract. |
| Full payroll | Defer | Four-person team can use a qualified external/manual payroll process; current POS facts do not establish legal payroll. |
| Broad promotion automation | Defer | Requires stable Price, cancellation/Refund and benefit-reversal semantics. No H1 discount engine is justified. |
| Public API/webhook platform | Defer | No named consumer. Add a narrow provider adapter/outbox only where §18 selects one. |
| Full offline-first synchronization | Defer | High consistency/security cost for one counter; use pause/manual numbered docket plus tested recovery. Reconsider after measured outages. |
| Forecasting/AI alerts | Reject now | No trusted Inventory/history baseline; output would be false precision. |
| Broad delivery marketplaces | Defer | Core cancellation, reconciliation, handoff and Inventory are not stable; no named channel requirement. |
| Multi-Branch operational breadth | Defer | Current exact-Branch isolation is valuable, but first opening has one Branch. Reconsider with an approved second Branch. |
| Full Table Session/floor engine | Defer | Optional table/call-number is enough for H1; mandatory Table Session is explicitly prohibited. |
| Multi-station/printer routing | Defer unless physical layout proves need | One KDS/one print destination and fallback first; station optimization follows observed bottlenecks. |
| Customer/Loyalty depth | H2 | Anonymous Orders are valid; privacy and benefit-reversal policy must precede automation. |
| Automatic bank feed/gateway | Defer conditionally | Manual authoritative observation is approved direction. Trigger only on measured verification delay/error/custody risk or provider requirement. |

## 20. Risks, uncertainties and evidence gaps

| Risk / evidence gap | Status | Impact and treatment |
|---|---|---|
| Dirty working tree contains unintegrated Price/Platform changes | `IN_PROGRESS` | Preserve and independently review. Do not use it as launch evidence or overwrite it. |
| B1 acceptance lacks external independent review and a separate signed 17/17 matrix | `UNVERIFIED` | Current Owner acceptance with recorded exceptions is valid in its bounded repository record; runtime/Production still needs independent operational evidence. |
| Several architecture/status documents are stale relative to Git | `PARTIALLY_COMPLETE` | Use current implementation plus later canonical register; reconcile documentation only under separate authority. |
| Development services were observed but not queried/tested | `UNVERIFIED` | No runtime data/config/credential or migration conclusion is made here. Use disposable/representative acceptance later. |
| Production topology, secrets, MFA ceremony, providers and alert delivery absent | `BLOCKED` | Must be selected and rehearsed before FOA; no implicit reuse of Development Root policy. |
| Physical target devices, network, drawer, QR, printer, kitchen layout unknown | `UNVERIFIED` | `LR-A05` collects decisions and drives bounded hardware acceptance. |
| Commercial Recipe/cost/packaging evidence remains 0/52 | `BLOCKED` | Use manual physical stock controls; do not claim automated COGS/margin or activate Inventory. |
| Handoff evidence sufficiency and recipient linkage unresolved | `BLOCKED` | Keep pending handoff fail-closed; do not let Ticket completion close Order. |
| Cash capability/discrepancy/correction/release rules unresolved | `BLOCKED` | Blocks Cash runtime and authoritative daily close. |
| Cancellation consequences remain deferred | `BLOCKED` | Blocks safe paid-order cancellation/remake/closure. |
| Legal entity/tax/invoice facts absent | `BLOCKED` | External written determination is a launch gate. |
| Performance targets in this report are proposed, not approved | `PROPOSED_NOT_APPROVED` | Owner accepts or adjusts them before tests; correctness invariants remain non-negotiable. |

## 21. Concise recommended next action

Authorize a bounded **Stage A Launch-Prerequisite Closure package**, not Stage B implementation yet:

1. commission `LR-EXT-01`–`08` qualified legal/accounting answers and prepare the exact immutable launch Price/menu snapshot;
2. separately review and reconcile the existing uncommitted Price-provenance work, preserving unverifiable history;
3. make `LR-A04` (Draft/Reconciliation/Refund recovery reads and frontend hydration) the first new implementation workstream because it is decision-light, reuses current invariants and unlocks bank, Refund, cancellation and reliability work without deciding Cash or tax policy;
4. in parallel, prepare Owner decision packets for `LR-OD-02`–`07` and target-device MFA/hardware evidence;
5. authorize Cash Session and cancellation implementations only after those exact decisions are recorded.

This order reduces rework: it does not build daily close before Cash, invoice code before legal selection, cancellation before consequence policy, or Inventory before accepted recipes.

## 22. Research conclusion and safety confirmation

The current platform has the hard parts of a reliable POS transaction core—authoritative prices by version, server totals, idempotent commands, exact settlement, reconciliation, Refund controls, Branch isolation, audit and settlement-gated Preparation. First-Branch readiness now depends less on competitor feature count than on closing the operational loops around that core. The recommended roadmap adds only the controls needed for one 50-seat, dine-in/takeaway, owner-operated Branch and explicitly defers enterprise breadth.

During this assessment, no application source, migration, schema, dependency, test, ADR, ballot, authorization package, manifest, existing roadmap, database, Docker volume, running service, branch, worktree or Git index/history state was modified. No service was started, stopped or restarted. The only created/edited path is this new report.
