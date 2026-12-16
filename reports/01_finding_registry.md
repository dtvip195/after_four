# AFTER FOUR Modernization Remediation Finding Registry

**Document status:** ACTIVE

**Registry date:** 2026-12-16 (Asia/Tokyo)

**Reviewed source:** `refactor/repository-architecture-legacy-cleanup` at `0bf10fab36d3665858555cb86ed700ea596c20ef` plus its verified unstaged/untracked modernization worktree

**Remediation branch:** `fix/architecture-modernization-review-remediation`

This registry preserves every independent-review finding without merging, downgrading or reclassification. All repository remediations and stated verification have completed. Physical production LAN enforcement remains a separate external limitation and is not represented as verified.

## Baseline evidence

- Reviewed branch and merge base: `0bf10fab36d3665858555cb86ed700ea596c20ef`.
- Worktree state: 533 modified, 181 deleted, 88 untracked; no staged or unmerged paths.
- Tracked diff: 714 files, 6,735 insertions, 45,158 deletions.
- Tracked binary-diff SHA-256: `498584dcf6386e32219458e265dcff6ae482bed73f448ccfdab25361a0fd12da`.
- Untracked-content manifest SHA-256: `a37fa3839e7a434d5af98538735f04124f11329057760e5a8a6ec9abad4c3b36`.
- `git diff --check`: exit 0.
- The isolated remediation worktree reproduced both fingerprints and all counts before this report was added.
- The original `development` worktree was clean at `3607810797edf0dac5e6576c48b1ab628a02e6c1` and is out of scope for modification.

## Complete finding registry

| ID | Original severity | Original description | Affected components | Root cause | Required remediation | Dependencies | Verification method | Current evidence | Final status |
|---|---:|---|---|---|---|---|---|---|---|
| REV-C1 | CRITICAL | Approved `qualified-majority-v2` governance was deleted and Root can directly assign further Owners. | Identity governance Domain/Application/Infrastructure; Platform administration; Owner/Root routes and UI | ADR-0026 and the Owner baseline incorrectly treated an approved policy as obsolete. | Restore the exact policy, lifecycle, server authorization, immutable evidence, concurrency controls, routes and UI; restrict Root-direct assignment to the initial 72-hour process. | Governance schema/history restoration; corrected canonical decisions | Domain policy specs; Application lifecycle specs; request/concurrency specs; E2E; architecture guards | Exact policy class and lifecycle restored; DB decision guards/locking added; 1,226 Rails examples and 75 real E2E pass. See report 02. | CLOSED — VERIFIED |
| REV-C2 | CRITICAL | Root access uses Tailscale/VPN instead of approved same-LAN-only reachability. | Windows Compose, private Nginx, Rails ingress guard, deployment architecture/runbooks/tests | Earlier private-ingress ADR assumed an unauthorized VPN exception. | Replace VPN path with LAN-bound private edge plus host-firewall requirements; keep public Root denial; document production enforcement as NOT VERIFIED without real host evidence. | Corrected ADR/network docs; repository topology tests | Compose render/static topology tests; public/private route probes; application ingress specs; external production checklist | VPN path removed; split private ingress/internal upstream implemented; 28 specs and Docker proof pass. Physical Windows/LAN enforcement remains NOT VERIFIED. See report 03. | CLOSED — REPOSITORY VERIFIED; EXTERNAL PRODUCTION EVIDENCE PENDING |
| REV-C3 | CRITICAL | Irreversible migration drops governance policies, proposals, decisions, invitations and recovery evidence with `CASCADE`. | `20261216120000_contract_brand_rooted_architecture.rb`; structure; upgrade path | Governance was misclassified as obsolete and destructive local cleanup was generalized to all upgrades. | Preserve/transform governance tables and immutable history; remove broad governance drops; support clean install and prior-schema upgrade without fabricated history. | REV-C1 schema/model; representative legacy fixtures | Clean replay; populated governance upgrade; before/after counts; FK/audit checks; structure comparison | Destructive drops removed; policy/proposal/decision/invitation retained; immutable legacy history added; clean/populated/interruption/structure checks pass. | CLOSED — VERIFIED |
| REV-H1 | HIGH | Branch creation, onboarding and audit transaction orchestration resides in Infrastructure. | Brand Management use case, persistence adapter, onboarding and audit ports | The persistence adapter absorbed Application workflow responsibility to obtain atomicity. | Move orchestration/transaction ownership to Application through narrow demonstrated ports while preserving one atomic transaction. | Stable Branch creation interface | Red/green use-case spec; transaction rollback integration spec; architecture guard | Application use case owns orchestration through directory/onboarding/audit/unit-of-work ports; rollback and source guards pass. | CLOSED — VERIFIED |
| REV-H2 | HIGH | Platform Application ports expose Active Record records and Application navigates associations. | Platform target directory, administration workflow/contracts | Adapter returns persistence objects instead of immutable snapshots. | Return context-owned immutable snapshots with adapter-owned querying/ordering; remove persistence constants/associations from Application. | Snapshot contract design | Application tests using fake adapter; architecture source guard; Packwerk | Immutable Root/Owner/session/recovery snapshots added; adapter owns queries/mapping; fake tests, guards and Packwerk pass. | CLOSED — VERIFIED |
| REV-H3 | HIGH | Permission Profile contraction cannot upgrade populated workforce data. | `20261216170000_contract_permission_profile_authority.rb`; legacy role/invitation/security tables; Access Control profiles | Empty-database assertion substituted for deterministic mapping and exception preservation. | Add fail-closed data-preserving mapping, inactive exception records/reconciliation, provenance, no-escalation checks, interruption-safe behavior and clean/populated upgrade coverage. | Canonical role-to-capability mapping; migration fixture design | Empty and populated replay; multi-Brand reconciliation; invalid/conflict cases; permission-subset assertions | Exact legacy profiles/revisions migrate deterministic authority; archives and indexed exceptions preserve ambiguous rows inactive; populated/no-escalation tests pass. | CLOSED — VERIFIED |
| REV-H4 | HIGH | Root/Owner/workforce browser journey is skipped, stale and cannot validate the target. | `frontend/tests/e2e/platform-administration-real-api.spec.ts`; disposable DB harness | Route and Branch-lifecycle changes were not carried into the guarded E2E test; runtime environment was not usable. | Update current routes and activate Branch before Staff assignment; extend Root recovery/session/security coverage; execute only on verified disposable topology. | Governance/API restoration; runnable pinned toolchain; disposable DB | Playwright execution with exit code/log; supporting request specs for non-browser security cases | Current route/lifecycle journey runs on a fresh disposable DB; seed encryption and stale-request defects fixed; full real suite passes 75/75. | CLOSED — VERIFIED |
| REV-M1 | MEDIUM | Identity Application constructs provider configuration and reads environment secret presence. | Owner administration workflow; notification configuration | Infrastructure/runtime configuration leaked into Application. | Introduce one deep integration-status snapshot interface with Infrastructure adapter; inject it. | Existing notification-health seam | Application fake-adapter tests; architecture guard; integration adapter spec | `IntegrationConfigurationSnapshot` port added; Infrastructure/composition reads runtime state; Application fake/guard coverage passes. | CLOSED — VERIFIED |
| REV-M2 | MEDIUM | Canonical and active documentation contradict approved decisions. | Owner baseline, ADR-0021, ADR-0023, ADR-0026, architecture/runbooks/reports | Modernization documents were rewritten as authority for unapproved policy changes. | Restore governance and LAN-only decisions canonically; preserve historical records and correct supersession links/status. | REV-C1/C2/C3 implementation truth | Documentation verifier; active-decision consistency searches; link/anchor checks | Baseline/ADR/data/API/deployment docs synchronized; historical notices retained; final 379-document/50-declaration verifier passes. | CLOSED — VERIFIED |
| REV-L1 | LOW | Owner and Platform workflows have excessive divergent responsibilities. | 648-line Owner workflow; 526-line Platform workflow | Unrelated use-case families accumulated behind broad dispatch modules. | Split cohesive use-case/query families behind existing public interfaces; avoid pass-through modules. | Critical/high behavior stable first | Focused public-interface specs; complexity/source architecture check; full regression | Cohesive Owner branch/integration/workforce and Platform directory/support-access operations extracted; interfaces and regression suite pass. | CLOSED — VERIFIED |
| REV-I1 | INFO | Root PIN/TOTP recovery, reusable Recovery Key, replay prevention, session revocation and Root WebAuthn appear preserved statically. | Root authentication adapter, schema, controllers, docs | Positive observation requires runtime proof. | Preserve behavior and add/execute focused runtime tests; document physical recovery limitation. | Runnable isolated backend/Playwright environment | Focused RSpec/request tests and disposable Root E2E; schema assertions | 56 focused examples plus real browser journey verify stable Recovery Key, purpose separation, replay denial, revocation and WebAuthn protections. | CLOSED — RUNTIME VERIFIED |
| REV-I2 | INFO | Brand/Branch composite integrity and Permission Profile target authority are materially improved. | Migrations 16000/17000; structure; Access Control | Positive observation requires migration and authorization regression proof. | Preserve constraints while repairing upgrade path; prove no duplicate authority or privilege broadening. | REV-H3 | Clean/populated migration replay; FK probes; authorization matrix; architecture search | Composite FK negative probes, clean/populated migration, no-escalation matrix and sole-authority guards pass. | CLOSED — RUNTIME VERIFIED |

## Completed implementation sequence

1. Correct canonical authority and restore governance schema/domain lifecycle without reintroducing Organization.
2. Replace VPN topology with repository-verifiable LAN-only controls.
3. Implement the populated Permission Profile migration and reconciliation seam.
4. Resolve the two hard Layered DDD findings and configuration leak.
5. Repair/extend the Root E2E and runtime harness.
6. Split oversized workflows only after behavior is protected.
7. Run full regression, migration, architecture, security, frontend, mobile, and documentation verification; update this registry with command evidence.

## TDD seams fixed by the Owner specification

- `Identity::Domain::Policies::EqualOwnerGovernancePolicy` — pure policy planning and thresholds.
- Identity governance Application lifecycle — proposal, decision, countersign, notice, expiry, execution, and reconciliation.
- Governance repository and migration reconciliation interfaces — immutable history and upgrade behavior.
- Brand Management Application use case — atomic Branch creation/onboarding/audit behavior.
- Platform Administration Application ports — immutable snapshots only.
- Root authentication/recovery use case and HTTP surface — credential/session behavior.
- Public/private ingress route surface — public denial and LAN private acceptance.
- Playwright Root → Owner → Branch → Permission Profile → workforce journey — current end-to-end behavior on disposable infrastructure.

