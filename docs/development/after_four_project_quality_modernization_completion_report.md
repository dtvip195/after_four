# AFTER FOUR — Project Quality Modernization Completion Report

**Document status:** ACTIVE
**Report date:** 2026-12-14 (Asia/Tokyo)
**Initiative:** Project-wide Architecture, Code Quality, Documentation & Docker Modernization
**Base branch:** `development`
**Starting integration SHA:** `8129d1ce1592c9e9b2915ce8a830088cee1104ea`
**Feature branch:** `chore/project-quality-modernization`
**Local engineering verdict:** `COMPLETE`
**Operational verdict:** `EXTERNAL_PRODUCTION_AND_PHYSICAL_ACCEPTANCE_REQUIRED`

## 1. Executive result

The authorized repository-wide modernization is implemented and locally verified. The work reconciles the
current 16-package modular-monolith architecture, removes confirmed frontend prototype/dead source,
replaces Reporting-to-provider Infrastructure access with provider-owned Application queries, strengthens
authentication rate limiting and database scope integrity, makes Owner/Branch onboarding internally
consistent, adds a complete containerized Development workflow, and extends the disposable
production-topology proof to the compiled frontend edge.

No Production or shared Development database was used. No real secret, credential, provider operation,
email, financial transaction, DNS change, deployment, or PR merge occurred. All database mutation used
project-owned local volumes or invocation-owned disposable PostgreSQL clusters.

The source initiative is complete. Production hosting, TLS, managed secrets/database/backups, alerting,
real provider credentials, legal review, and physical first-Branch operational acceptance remain external
gates rather than unfinished repository implementation.

## 2. Baseline and repository inventory

- The initiative started from merged Stage E PR #207 at `8129d1c`, with a clean `development` worktree.
- Implementation was isolated in `/Users/tad/project/after_four-quality-modernization` on the feature
  branch above.
- The repository contained 2,193 files, 1,411 Ruby files, 182 TypeScript/TSX files, 331 Markdown documents,
  16 Packwerk context packages, backend Development Compose, and a backend-oriented production proof.
- The root had no README or complete website-level Compose workflow. The frontend had no Development or
  production Dockerfile.
- Baseline documentation, RuboCop, Zeitwerk, Brakeman, Bundler Audit, and existing architecture checks were
  clean. Direct test-database commands correctly failed closed; subsequent stateful checks used the
  official disposable runner.

## 3. Architecture and documentation

The current package map and responsibility matrix are canonical in the
[DDD Foundation](../architecture/after_four_ddd_foundation.md) and
[Business Domain Model](../architecture/after_four_business_domain_model.md). The architecture now records:

- implemented Organization, Identity, Workforce, Platform, Catalog, Orders, Payments, Preparation,
  Operations, Cash Management, Reporting, Inventory, Customers, and Loyalty responsibilities;
- exact Packwerk dependency edges and the distinction between package declarations and Layered DDD
  contracts;
- provider-owned Orders, Payments, Customers, and Loyalty growth-metric Application queries consumed by
  Reporting composition, rather than Reporting reaching into provider Infrastructure;
- Sales and Billing as intentionally empty historical vocabulary markers retained for accepted ADR-0001
  and ADR-0005 history; Orders, Payments, Cash Management, and Reporting own the actual runtime behavior;
- unresolved/deferred capabilities remain explicitly deferred and are not presented as approvals.

The documentation index, ADR index, milestone register, workstream register, deployment guidance and
database-readiness history were reconciled. Three implementation-state reports are explicitly
`SUPERSEDED` with named current sources. The removed Upstairs Delivery fixture prototype is retained only
as a clearly labelled historical design record. No decision evidence or historical audit artifact was
deleted or rewritten as a new approval.

The new root [README](../../README.md) is the developer entry point. It separates Development and
production-oriented Docker workflows, documents verified commands and URLs, explains why local
initialization uses `db:migrate` rather than `db:prepare`, and routes readers to canonical architecture,
testing and deployment sources.

## 4. Backend, security and reliability

- Password sign-in limiting now counts failed attempts only: 10 failures per IP plus normalized
  Organization/username digest per five minutes, and 30 aggregate failures per IP per five minutes.
  Successful sign-ins do not consume the failure budget. Store failure remains fail-closed.
- Platform Root step-up adds bounded per-session option/verification limits plus an aggregate IP limit.
- Test isolation explicitly clears only test-environment limiter namespaces.
- Identity Domain policies no longer depend on Active Support duration helpers; an architecture guard keeps
  Domain code framework-independent.
- Reporting growth projection uses bounded provider-owned queries and 1,000-row batches while preserving
  the public contract.
- Owner onboarding permits beneficiary setup, existing-Owner business access and Manager invitation for an
  exact suspended Branch only where the authorized onboarding record exists. Staff invitation delegation
  still requires an active Branch and an active scoped Manager assignment; suspended, closed and
  out-of-scope Branches fail closed.
- The production proof runner now waits for the edge and application separately, emits bounded diagnostic
  logs on readiness failure, verifies root and deep-link SPA delivery, and prevents regression of the
  explicit Nginx document root.

No gem or frontend runtime dependency was added or removed. Existing Rails, Ruby, PostgreSQL, React,
shadcn/Radix and platform capabilities were sufficient.

## 5. Database integrity

Forward migration `20261214001000_enforce_stage_e_scope_integrity` adds 33 composite foreign keys and five
uniqueness indexes for Stage E scope/identity invariants. It is additive, atomic, preserves historical
records, and is intentionally irreversible rather than pretending that integrity evidence can be safely
discarded.

The migration was exercised through the complete empty migration chain and focused populated-fixture
tests. The generated `structure.sql` change is limited to the migration version, five indexes and 33
constraints. The isolated Development topology reports every migration through `20261214001000` as `UP`.
No migration ran against the user's shared `after_four_development` or any Production database.

## 6. Frontend cleanup and quality

- Owner Administration form orchestration is split into focused organization, delegation and governance
  components; selection state is independent by workflow and semantic form/label behavior is restored.
- Owner sign-in uses semantic submit behavior and visible accessible labels.
- Inventory, Cash, Frontline and Operational Recovery share a fail-closed discriminated-union decoder.
- Application routes are lazy loaded; the final main bundle is 308.05 kB minified / 94.69 kB gzip.
- Removed 15 confirmed dead files: the fixture-only Upstairs Delivery feature, unused floor selector/options,
  placeholder page, and an unused Catalog context hook. Repository search, route/navigation inspection and
  browser regression established that none was an authoritative workflow or live entry point.
- Playwright no longer hardcodes a Homebrew Node path.

## 7. Docker and onboarding

The root `compose.yml` supplies loopback-only PostgreSQL 18.7, Rails web, Solid Queue worker and Vite
frontend services with health-based ordering and project-owned persistent volumes. Backend gems are image
dependencies. The frontend Development entrypoint refreshes its named dependency volume only when the
lockfile digest changes.

Verified Development commands:

```bash
cp .env.example .env
docker compose build
docker compose up -d database
docker compose run --rm backend bin/rails db:migrate
docker compose up -d backend worker frontend
docker compose ps
docker compose logs -f
docker compose restart backend worker frontend
docker compose down
```

The production frontend uses a Node 24 build stage and unprivileged Nginx runtime with compiled assets
only. The existing backend production image remains non-root, read-only and secret-file driven. The exact
disposable full-topology proof is:

```bash
cd backend
COMPOSE_PROJECT_NAME=after_four_security_f_local AF_PROOF_PORT=55443 \
  script/verify_deployment_topology
```

The proof builds both images, validates Nginx, provisions separated PostgreSQL identities, applies all
migrations, starts backend/authentication/worker/edge plus private Redis, checks shared limiter behavior,
serves `/` and `/platform/administration/overview`, verifies no Node/npm in the frontend runtime, and
removes its containers, networks, secrets directory and volume.

## 8. Verification evidence

| Gate | Final local result |
|---|---|
| Full backend suite | 1,394 examples, 0 failures; seed `29373`; 6m35s |
| Backend coverage | 88.68% lines; 64.95% branches |
| Owner/workforce lifecycle | 44 examples, 0 failures |
| Platform Administration real-API E2E | 1 passed; Root/equal-Owner/Manager onboarding lifecycle and suspended-Branch Staff/delegation prevention |
| General Playwright | 59 passed, 1 intentionally conditional skip |
| RuboCop | 1,438 files, no offenses |
| Packwerk | validate PASS; 1,420 files, no offenses or stale violations |
| Zeitwerk | eager load PASS |
| Brakeman 8.1.1 | 0 errors; 0 security warnings |
| Bundler Audit | 1,465-advisory snapshot; no vulnerabilities |
| Frontend | typecheck PASS; oxlint PASS; production build PASS |
| npm audit | 0 vulnerabilities |
| Documentation validator | 333 Markdown documents; 44 canonical declarations; PASS |
| Migration/integrity | full chain UP; focused migration specs PASS; 33 FKs + 5 indexes |
| Development topology | database/backend/worker/frontend healthy; SPA deep link and readiness PASS |
| Production topology | both images built; migration/roles/secrets/Redis/SPA/health PASS; cleanup PASS |

The full backend run also passed backup/restore hash/count reconciliation, a 60-operation concurrency/load
probe with zero errors, timeouts, deadlocks or duplicate successes, and price-provenance migration evidence.
Performance figures remain test-environment evidence; this report makes no Production capacity claim.

## 9. Remaining external gates and risks

- Production requires an approved TLS/edge platform, secret manager, managed PostgreSQL/Redis, resource
  limits, monitoring/alert ownership, backup/restore operations, migration procedure and rollback plan.
- Resend and any later external integration require real account/domain/credential/provider activation and
  separate authorization. No provider delivery was attempted.
- Vietnamese legal/privacy/tax review and real first-Branch/second-Branch physical rehearsals remain
  external acceptance work.
- Empty Sales/Billing marker removal or namespace vocabulary change remains governed by the existing
  proposed ADR amendment.
- The production topology is a local security proof, not a claim that Docker Compose alone is a complete
  secure Production platform.

These blockers prevent a Production-readiness or operational-acceptance claim, but do not leave an
authorized repository implementation item incomplete.

## 10. Final repository verdict

`PROJECT_QUALITY_INITIATIVE_COMPLETE_WITH_EXTERNAL_BLOCKERS`

All safe and authorized architecture, documentation, code, database, Docker and verification work is
complete locally. The remaining gates require external infrastructure, credentials, legal/operational
review, physical evidence, or separate Production authority.
