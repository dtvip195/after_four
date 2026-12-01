# AFTER FOUR — Autonomous Gap-Closure Campaign Report

**Document status:** ACTIVE

**Assessment and execution date:** 2026-12-02

**Campaign branch:** `campaign/autonomous-gap-closure`

**Campaign base:** `4516f3d2ce6cdd1d1bdadaa21fbf2aeb440b6465`

**Candidate state:** `INTERNAL_GAP_CLOSURE_COMPLETE — INDEPENDENT_REVIEW_AND_INTEGRATION_PENDING`

**Milestone A:** `NOT_COMPLETE`

This report records repository and disposable-environment evidence only. It is not
Production readiness, Final Operational Acceptance, Production Authorization,
compliance certification, a qualified professional conclusion, accepted commercial
evidence, or authorization for external activity.

## 1. Verified starting state

The campaign began from clean local `development` and `origin/development` at
`4516f3d2ce6cdd1d1bdadaa21fbf2aeb440b6465`, the reported PR #171 integration
checkpoint. `main` and `origin/main` were both
`9d43642a14358cb2cef07c96efd14d1b51196c31`. Work moved to the feature branch named
above; neither protected branch was directly modified.

The starting commercial facts were reproduced from the canonical artifacts:

- 28 Products and 52 Product/Variant combinations: 48 MAKE and four BUY;
- zero verified and zero calculable unit costs;
- zero evidence-intake records;
- 22 external dependency rows;
- five Owner-decision rows: `BUY-CRO`, `BUY-CHE`, `BUY-BRO`, `BUY-MUF`, and
  `PKG-ACQUISITION`; and
- every CE-03 control unauthorized and pending, with Milestone A not complete.

## 2. Repository-wide findings and disposition

The severity below reflects the affected invariant. “Activation gate” means the current
repository keeps the relevant route or process inactive; it must not be activated until
the named missing contract, policy, evidence, or external control exists.

| ID | Severity | Finding and evidence | Disposition |
|---|---|---|---|
| SEC-01 | Critical | The Restore controller LOGIN could write Restore ledger tables directly, so application state-machine checks were not the sole write path. | `CLOSED_LOCAL`: controller tables are SELECT-only; six restore-owner `SECURITY DEFINER` operations enforce identity, transition, replay, fencing, evidence completeness, and atomic promotion. Exact EXECUTE rights are provisioned and verified. |
| SEC-02 | Critical | The ordinary runtime role retained DELETE on business and identity ledgers. | `CLOSED_LOCAL`: DELETE is denied on retained Session, Employee, Order, Payment, Preparation, and Outbox relations; only Solid Queue lifecycle tables remain purgeable. |
| DATA-01 | High | An Order could reference a nonexistent Branch. | `CLOSED_LOCAL`: a preflighted, validated, restrictive `orders.branch_id -> branches.id` foreign key is migration- and structure-backed. |
| DATA-02 | High | Payment commercial identity could drift from its Order after creation. | `CLOSED_LOCAL`: a PostgreSQL trigger requires exact amount/currency on insertion and makes Payment order/target/currency and Order amount/currency immutable. The persistence mapper no longer rewrites those fields. |
| AUD-01 | High | Audit reads could be composed against the ordinary Active Record pool. | `CLOSED_LOCAL`: read/export/manifest composition now requires an explicit EventReader port implementation. No ordinary-pool default or reader route is activated. A dedicated Production reader credential/connection remains an activation gate. |
| ID-01 | High | Unknown, locked, and suspended credential paths did not all perform the same adaptive password work. | `CLOSED_LOCAL`: every path performs exactly one adaptive comparison using the persisted or dummy digest before status evaluation. |
| ID-02 | Medium | Session endpoints lacked an explicit shared-cache prohibition. | `CLOSED_LOCAL`: all Session success, failure, read, logout, and unauthorized responses set `Cache-Control: no-store`. |
| ORD-01 | Medium | A late successful settlement expired the Order without an Orders-owned audit event. | `CLOSED_LOCAL`: the Orders settlement gateway saves expiration and emits `order.payment_window_expired` in the same transaction. |
| RES-01 | High | A timed-out restore subprocess could leave descendants or output pipes alive. | `CLOSED_LOCAL`: restore commands run in their own process group with a monotonic deadline, group TERM/KILL escalation, bounded reader joins, timeout evidence, and exit status 124. |
| AUTH-01 | High if activated | The future Order/Payment/Preparation path still lacks the exact approved capability/resource adapters and previously accepted raw actor/Branch inputs. | `PARTIAL_INTERNAL_CLOSURE / ACTIVATION_BLOCKED`: `BusinessAuthorization` is sealed and only its trusted result can cross the boundary. No business route is activated. Completing exact capabilities without the missing Owner-approved policy would invent authority. |
| PREP-01 | High if activated | Preparation persists durable outbox intent but has no approved publisher/consumer, retry/SLO, or dead-letter contract. | `ACTIVATION_BLOCKED`: no active business route relies on delivery. The missing operational/consumer contract is not safely inferable; durable intent must not be represented as delivered. |
| AUD-02 | Medium if activated | Identity authentication and Audit-read access do not yet have approved Audit registrations/producers. | `ACTIVATION_BLOCKED`: authentication needs privacy/retention/correlation policy; Audit-read access has no route. No fabricated event registration or Organization attribution was added. |
| RES-02 | Medium | Restore source bytes are hashed before/after, but a generic command may reopen a replaceable source path. | `DEFERRED_ACTIVATION_LIMITATION`: an immutable materialization/file-descriptor contract needs a concrete consumer interface; no Production consumer exists. |
| TEST-01 | Medium | New Branch fixtures leaked from non-transactional concurrency specs, making an empty-schema assertion order-dependent. | `CLOSED_LOCAL`: shared fixture teardown removes the unique Branch ancestry after dependent rows; the reproducing seed passes and the full randomized suite is green. |
| CI-01 | Medium | CI omitted browser coverage and kept authorized B2 proofs outside its quality graph. | `CLOSED_REPOSITORY`: CI now runs B2 proofs with the exact opt-in, a Chromium Playwright job, and the deployment proof; checkout/setup-node move to current v7 major tags. Mutable tags remain a Low supply-chain limitation. |
| DOC-01 | Medium | Canonical status documents and R04/R05 checklist counts were stale after integration. | `CLOSED_REPOSITORY`: status registers reflect the PR #171 baseline and current activation gates; protocol/plan/report/inventory/manifest reconcile to 52 checks (25 R04, 27 R05), enforced by the read-only commercial audit. |

No current route was activated to conceal a missing authorization or delivery contract.
No already-merged business contract was silently changed. The deferred items above are
explicit gates, not claims that the absent external or Owner-reserved facts were solved.

### Deferred Low items

- GitHub Actions use mutable major tags rather than immutable commit SHAs; there is no
  approved update/custody process for pinned action commits.
- Legacy idempotency inputs have inconsistent whitespace/practical length bounds.
  Changing them would alter accepted replay compatibility, so it remains a versioned
  contract decision rather than incidental cleanup.
- Audit and Restore controls do not resist their PostgreSQL owners, a superuser, the
  Docker/provider host administrator, filesystem administrator, or a compromised
  controller process. Those actors remain outside the local threat model.

## 3. Architecture and security changes

### Identity, authorization, and Audit

- Adaptive password verification now has uniform work across account-existence and
  account-status failures.
- Business authorization is code-issued, sealed, immutable, and rejected when
  fabricated.
- Session HTTP responses are explicitly non-cacheable.
- Audit Evidence read composition fails closed without an explicit reader port; local
  integration proof injects the PostgreSQL reader deliberately.
- Orders owns the late-settlement expiration audit transition.

### PostgreSQL and data integrity

- Runtime ACLs distinguish retained application/identity ledgers from purgeable queue
  internals.
- Restore controller mutation is limited to a reviewed SQL operation interface owned by
  the Restore role; raw DML and sequence rights are denied.
- Order Branch existence and Order/Payment commercial identity are database invariants,
  not mapper conventions.
- Both migrations preflight inconsistent existing rows and are represented in
  `structure.sql` and the disposable migration matrix.

### Restore and deployment

- Local process restore execution has bounded duration, process-tree termination, and
  evidence for timeout/escalation.
- The disposable production-topology proof still verifies non-root/read-only runtime,
  loopback-only backend publication, no database host port, and distinct
  provisioning/migration/runtime identities.
- Physical restore acceptance reproduces the exact marker on PostgreSQL 18.7 and proves
  a copy missing `global/pg_control` cannot start.

## 4. Seven commercial workstreams

| Workstream | Internal result | Remaining factual or authority boundary |
|---|---|---|
| R04/R05 trials | Checklist expanded to 52 exact controls: 25 R04 and 27 R05. It now includes track-specific measurement-capability and nuisance/design-control records, while retaining six immutable planned run IDs, deviations, failed runs, review, and handoff. | No physical inventory, measurement, calibration/uncertainty evidence, run, result, or trial authority exists. |
| MAKE Recipe/BOM | All 48 exact Product/Variant keys still reconcile. Quantity/unit/yield/waste/shared-component controls remain fail-closed; no cross-Variant reuse is inferred. | Accepted Recipe/BOM, physical measurements, conversions, purchase, packaging, and approval evidence are absent. |
| BUY procurement | Four independent decision/procurement chains retain dormant specification, RFQ, comparison, price-validity, landed-cost, receiving, and traceability fields. | No specification decision, contact authority, supplier quote, purchase, receipt, or acceptance evidence exists. |
| Packaging | All 104 Product/Variant/channel requirements remain exact. Evidence design now binds sample, method/version, analyte, simulant, conditions, uncertainty, decision rule, issuing site, and exact accredited scope. | Exact material/SKU/use facts, acquisition authority, fit tests, declarations, laboratory evidence, and commercial evidence are absent. |
| Qualified conclusions | Nine terms of reference retain exact competence, entitlement, scope, assumptions, independence, evidence handover, limitation, and acceptance boundaries. | No provider is selected, verified, contacted, appointed, funded, or accepted; no professional opinion exists. |
| Independent reviews | The 20-item E03/E04 index continues to separate evidence completeness, reviewer independence/conflicts, findings, remediation, and sign-off from internal self-review. | Upstream baselines are incomplete and no independent reviewer or signed verdict exists. |
| CORE-OD-04 / unit economics | Primary-source research distinguishes exact decimal mechanics from Owner/legal/accounting policy and adds replay/refund/correction adversarial requirements. The 52-row readiness matrix remains fail-closed. | Qualified entity/tax/invoice conclusions, Owner rounding/aggregation/publication policy, and accepted real cost inputs remain absent. |

The primary technical research is recorded in
[Full Gap-Closure Primary Technical Research](AFTER_FOUR_FULL_GAP_CLOSURE_PRIMARY_TECHNICAL_RESEARCH_2026_12_02.md).
It records source dates, jurisdiction/applicability limits, and explicitly does not turn
public research into accepted business evidence.

## 5. Owner decisions and external dependencies

None of the five Owner decisions became obsolete or resolved. Each still lacks the
exact factual commercial choice and remains in the consolidated response packet:

| Decision | Current result | Smallest missing Owner input | Separate CE-03 authority still required? |
|---|---|---|---|
| `BUY-CRO` | Reserved | Approve or defer the exact Croissant specification and conditions. | Yes, for every later contact, quotation, purchase, receipt, acceptance, and recording step. |
| `BUY-CHE` | Reserved | Approve or defer the exact Cheesecake specification and conditions. | Yes. |
| `BUY-BRO` | Reserved | Approve or defer the exact Brownie specification and conditions. | Yes. |
| `BUY-MUF` | Reserved | Approve or defer the exact Muffin specification and conditions. | Yes. |
| `PKG-ACQUISITION` | Reserved | Define or defer the first exact Product/Variant/channel packaging requirement and bounded acquisition intent. | Yes; the decision alone grants no acquisition, test, acceptance, cost, or recording authority. |

The 22 dependency rows remain exactly classified: eight blocked by external evidence,
five by Owner decision, and nine by qualified professional review. Internal preparation
does not upgrade any row to execution-ready. No supplier contact, procurement,
expenditure, physical work, professional engagement, independent review, evidence
intake, or canonical evidence recording occurred.

## 6. Automation and validation capabilities

- Exact database provisioning/verifier checks cover table, sequence, function, owner,
  grant, default-grant, runtime DELETE, and Restore operation boundaries.
- Disposable migration tests cover preflight failures, fresh migration, dump/restore,
  and schema equivalence.
- `CommercialProgramAudit` validates 52 costing identities, 52 trial controls, 104
  packaging rows, 48 shared-component rows, 22 dependencies, 20 review-index rows, 21
  tasks, five Owner-decision dependencies, 32 gaps, and 75 CE-03 controls. It now also
  rejects stale trial-count prose across the protocol, plan, report, inventory, and
  manifest.
- CI contains ordinary RSpec, explicitly authorized B2 database proof, Packwerk,
  RuboCop, Brakeman, Bundler Audit, frontend build/lint/typecheck, browser E2E, and the
  disposable deployment proof.

## 7. Reproducible validation evidence

All database and infrastructure commands targeted disposable local environments.

| Verification | Exact result |
|---|---|
| Complete ordinary RSpec | 647 examples, 0 failures; seed `32289`; 95.13% line / 73.46% branch coverage |
| Reproducing non-transactional isolation set | 49 examples, 0 failures; seed `13462` |
| Authorized B2 database proofs | 23 examples, 0 failures; seed `26695` |
| Focused security/data-integrity set | 36 examples, 0 failures |
| Architecture + deployment contract specs | 59 examples, 0 failures; seed `36928` |
| Commercial audit tests | 40 runs, 164 assertions, 0 failures/errors/skips |
| Commercial canonical validator | PASS; 28 Products; 52 combinations; 48 MAKE/4 BUY; 0 verified/0 calculable; 0 intake; 22 dependencies; 52 trial controls; 104 packaging rows; five Owner decisions |
| Fresh schema reconstruction | Fresh named disposable database generated a byte-identical `structure.sql` (`cmp` exit 0) |
| Deployment topology | PASS; no database published port; loopback backend; distinct migration/runtime identities; exact database-security verifier reported zero violations |
| Physical restore acceptance | PASS on PostgreSQL 18.7/UTF8; exact marker restored; missing `pg_control` target rejected |
| RuboCop | 530 files, no offenses |
| Packwerk validate/check | PASS; 523 inspected files; no offenses or stale violations |
| Zeitwerk | PASS |
| Brakeman 8.1.1 | 0 errors, 0 warnings |
| Bundler Audit | No vulnerabilities; 1,414 advisories; database commit `c31890ba65ef0ee6d07c6606fba3ffe83a676cf3` |
| Frontend | Typecheck PASS; lint PASS; production build PASS; Playwright 112 passed |
| Syntax/configuration | 603 Ruby files compiled; four shell files passed `sh -n`; workflow YAML parsed |
| Documentation verifier | PASS; 235 Markdown documents and 31 canonical declarations |
| Repository integrity | `git diff --check` PASS |

CI evidence and independent review must still be attached to the exact final PR HEAD
before merge.

## 8. Files and change groups

- Identity/Audit composition and contracts:
  `backend/app/contexts/identity/`, `backend/app/composition/audit_evidence_composition.rb`,
  and `backend/app/controllers/api/v1/auth/sessions_controller.rb`.
- Orders/Payments integrity and audit integration:
  `backend/app/contexts/orders/`, `backend/app/contexts/payments/`, migrations
  `20261202120000_add_order_branch_integrity.rb` and
  `20261202121000_enforce_order_payment_contract.rb`, and `backend/db/structure.sql`.
- PostgreSQL/Restore security:
  `backend/app/contexts/platform/database_security/` and
  `backend/app/contexts/platform/restore_control/`.
- Regression and proof coverage: affected Domain, integration, request, architecture,
  service, and support specs under `backend/spec/`.
- CI: `.github/workflows/quality.yml`.
- Commercial/status/research: the active commercial plan, report, inventory, manifest,
  trial checklist/protocol, commercial audit, canonical project/workstream registers,
  primary technical research, and this report.

The exact file list and final commit/PR identities are supplied by the campaign PR diff
and final integration evidence; this report does not predict a merge SHA.

## 9. Non-guarantees and remaining risk

This campaign establishes no Production credential, IAM, KMS/HSM, secret rotation,
provider TLS/edge policy, monitoring, availability, backup custody, provider restore,
traffic switch, legal retention, privacy, payroll, tax, invoice, accounting, packaging
compliance, laboratory competence, professional conclusion, supplier fact, physical
result, unit cost, margin, or independent assurance. It does not resist privileged
database/provider administrators and does not authorize Milestone 2B work outside the
explicitly delegated Security Program scope.

## 10. Overall verdict and next action

The repository candidate is `PASS_WITH_EXTERNAL_AND_ACTIVATION_LIMITATIONS` for the
internally authorized scope, pending exact-head independent review, CI, and integration.
All internally achievable Critical/High/Medium findings identified by this campaign are
closed or bounded by an explicit inactive route and a missing Owner/external contract
that cannot be legitimately invented. Milestone A remains `NOT_COMPLETE`; verified and
calculable costing counts remain `0/52` and `0/52`.

The single highest-value next factual action is for the Owner to provide the combined
entity/tax/invoice and worked-example fact pack described in the consolidated packet.
That can make the QPI-01/QPI-02 review package presentable and governs all 52 future
calculation/publication paths; it is not itself a professional conclusion, policy
decision, or execution authorization.
