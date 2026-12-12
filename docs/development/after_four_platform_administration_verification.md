# AFTER FOUR Platform Administration Verification Report

> **2026-12-06 remediation addendum:** The Architecture Debt and Governance Edge-Case campaign added context-owned Application contracts, exact final-Owner behavior, invitation-expiry reconciliation, threshold/replay/legacy tests, frontend controller hooks and the shared WebAuthn verifier. Current evidence and the later normal-test schema-maintenance incident supersede the historical database-state assertions below and are recorded in [the remediation completion report](after_four_platform_administration_architecture_debt_remediation_completion_report.md) and [known limitations](after_four_platform_administration_known_limitations.md). The original evidence below remains the Production Readiness Program record at the time it was executed.

**Document status:** ACTIVE  
**Record state:** Execution evidence  
**Document ID:** `AF-PLATFORM-ADMIN-VERIFY-001`  
**Date:** 2026-12-06  
**Scope:** Local isolated implementation verification; no deployment or production operation

## Current remediation evidence

This section supersedes the earlier-run counts and database-state assertions in the historical record below.

| Check | 2026-12-06 remediation result |
|---|---|
| Architecture/policy/lifecycle/reconciliation/concurrency/migration/schema/request focus | 81 examples, 0 failures; seed `22762` |
| Full Rails suite on `after_four_platform_remediation_final_20261206` | 1,138 examples, 0 failures; seed `15229`; 5m54s |
| Coverage | 89.62% line (17,757/19,813); 66.32% branch (3,636/5,482) |
| Real Rails/Vite/Chromium lifecycle on fresh disposable database | 1 passed; 21.7s total / 20.8s scenario; retries disabled |
| Owner stale-response and Platform Brand/Organization browser regressions | 2 passed; 5.5s |
| RuboCop / Packwerk / Zeitwerk | 1,107 files clean / 1,093 files clean with no stale violations / eager load passed |
| Brakeman / Bundler Audit / npm audit | 0 warnings / no vulnerable gems / 0 vulnerabilities |
| Frontend | typecheck, lint and build passed; 2,384 modules; main 455.52 kB / 134.89 kB gzip |
| Documentation verifier | 308 Markdown documents and 43 canonical declarations passed |

Disposable migration/schema tests reached `20261206156000` and 68 migration versions. The migration lifecycle includes semantic round-trip checks for the first four Platform migrations, atomic irreversibility of governance activation, round-trips for both corrective migrations on an empty schema, and a real pre-activation `provisional-v1` fixture resolved after activation without rewriting its original evidence.

Rails automatic test schema maintenance during an earlier remediation run advanced the normal local `after_four_test` database to `20261206154000`. This violates the campaign's no-normal-database-migration guardrail even though no explicit normal migration command was issued. Corrective migrations `20261206155000` and `20261206156000` were not applied there. All results in this current section used explicitly named disposable databases; see the [completion report](after_four_platform_administration_architecture_debt_remediation_completion_report.md) and [known limitations](after_four_platform_administration_known_limitations.md).

One clean randomized full-suite diagnostic at seed `44799` exposed an order-sensitive failure in the pre-existing PostgreSQL security-provisioning example. Its exact isolated rerun passed on a fresh per-example database, and the final clean full suite passed at seed `15229`; this is recorded as test-harness debt, not omitted from the evidence.

### Current command ledger

The final remediation commands use the repository's Ruby 3.4.13 shims, PostgreSQL 18 client and Node 24. Long `PATH` prefixes are abbreviated below as `$AF_RUBY_PATH` and `$AF_NODE_PATH`; the executed values were `/opt/homebrew/opt/postgresql@18/bin:/Users/tad/.rbenv/shims:/opt/homebrew/bin:/usr/bin:/bin` and `/opt/homebrew/opt/node@24/bin:/opt/homebrew/bin:/usr/bin:/bin` respectively.

```bash
# Focused architecture, policy, lifecycle, failure-isolation, concurrency,
# retained-v1 migration, schema and request boundary proof
RAILS_ENV=test \
POSTGRES_TEST_DATABASE=after_four_platform_remediation_final_20261206 \
PATH="$AF_RUBY_PATH" bundle exec rspec \
  spec/architecture/i1_dependency_spec.rb \
  spec/domains/identity/application/owner_governance_reconciliation_spec.rb \
  spec/domains/identity/domain/platform_administration_policies_spec.rb \
  spec/domains/identity/infrastructure/owner_and_workforce_lifecycle_spec.rb \
  spec/integration/platform_administration_governance_concurrency_spec.rb \
  spec/integration/platform_administration_migration_lifecycle_spec.rb \
  spec/integration/platform_administration_schema_spec.rb \
  spec/requests/platform_administration_authentication_spec.rb

# Full Rails suite
RAILS_ENV=test \
POSTGRES_TEST_DATABASE=after_four_platform_remediation_final_20261206 \
PATH="$AF_RUBY_PATH" bundle exec rspec

# Static/loading/security gates
PATH="$AF_RUBY_PATH" bundle exec rubocop
PATH="$AF_RUBY_PATH" bundle exec packwerk check
RAILS_ENV=test \
POSTGRES_TEST_DATABASE=after_four_platform_remediation_final_20261206 \
PATH="$AF_RUBY_PATH" bundle exec rails zeitwerk:check
PATH="$AF_RUBY_PATH" bundle exec brakeman --no-pager
PATH="$AF_RUBY_PATH" bundle exec bundle-audit check --update

# Frontend and mock browser regressions
PATH="$AF_NODE_PATH" npm run typecheck
PATH="$AF_NODE_PATH" npm run lint
PATH="$AF_NODE_PATH" npm run build
PATH="$AF_NODE_PATH" npm audit
PLAYWRIGHT_EXTERNAL_BACKEND_URL=http://127.0.0.1:9 \
PLAYWRIGHT_FRONTEND_PORT=5174 PATH="$AF_NODE_PATH" npx playwright test \
  tests/e2e/owner-administration-brand-switch.spec.ts \
  tests/e2e/platform-administration-brand-organization.spec.ts \
  --project=desktop-chromium --retries=0

# Fresh disposable real Rails/Vite/Chromium lifecycle
PLATFORM_ADMIN_E2E=1 \
PLAYWRIGHT_EXTERNAL_BACKEND_URL=http://127.0.0.1:3100 \
VITE_BACKEND_ORIGIN=http://127.0.0.1:3100 \
PLAYWRIGHT_FRONTEND_PORT=5174 BROWSER_ORIGIN=http://localhost:5174 \
PLATFORM_WEBAUTHN_ORIGINS=http://localhost:5174 \
PLATFORM_WEBAUTHN_RP_ID=localhost RAILS_ENV=test \
POSTGRES_TEST_DATABASE=after_four_platform_remediation_e2e_final_20261206 \
PATH="/opt/homebrew/opt/node@24/bin:$AF_RUBY_PATH" npx playwright test \
  tests/e2e/platform-administration-real-api.spec.ts \
  --project=desktop-chromium --retries=0

# Documentation governance
PATH=/Users/tad/.rbenv/shims:/opt/homebrew/bin:/usr/bin:/bin \
  ruby script/verify_documentation.rb
```

The focused migration file creates its own disposable databases and covers forward/down/forward correction checks plus the retained-v1 fixture. The concurrency spec invokes `script/verify_owner_governance_concurrency.rb` with actual threads. The real-browser database is created and migrated separately, then dropped after the server stops.

## 1. Test environment

- Repository: `/Users/tad/project/after_four`; branch `development`; baseline HEAD `8078afaa6dc244d655d04e5bb0e6018b45aa5489`.
- Ruby `3.4.13` through rbenv; Rails `8.1.4.1`.
- PostgreSQL `18.7` on `127.0.0.1:55432`; PostgreSQL 18 client tools were placed first on `PATH` so disposable migration tests did not select Homebrew PostgreSQL 14's incompatible `pg_dump`.
- Isolated databases: `after_four_owner_governance_test_20261206` for the final Rails/static checks and `after_four_owner_governance_e2e_20261206` for the fresh real-browser lifecycle.
- Node 24 for TypeScript, Vite, and Playwright.
- WebAuthn browser proof: Chromium virtual internal and USB authenticators; no physical device.

## 2. Database isolation and migration evidence

The normal development database was inspected at `20261204104000`. The normal test database retains the earlier local Platform-readiness head `20261206153000` (65 migrations); the governance activation migration `20261206154000` was not applied to it. The known Price-provenance migration gate was not modified or bypassed. The Platform foundation migrations were applied, rolled down and reapplied during their earlier isolated verification, and the final governance schema was exercised from both a migration-built database and checked-in `structure.sql`.

An early foundation-phase command set `DATABASE_URL` expecting it to select the isolated test database. This repository intentionally rejects/ignores that generic selector in favor of `POSTGRES_TEST_DATABASE`, so the first three Platform migrations briefly reached `after_four_test`. They were immediately rolled down before campaign test data was created. Later local Platform-readiness phases advanced that test database through Notifications. Final governance verification confirmed:

- `after_four_development`: none of `20261206150000` through `20261206154000` present;
- `after_four_test`: `20261206153000` / 65 migrations, with `20261206154000` absent;
- the original `after_four_test` Brand foreign-key actions were restored before later local Platform migrations were intentionally exercised; and
- no generated `structure.sql` from that mistaken operation was retained.

All subsequent migration, RSpec, and browser work used explicit disposable PostgreSQL databases. The final structure dump includes the Platform Administration and Notifications migrations plus `20261206154000`, both lifecycle tables, production privilege classification, the retired `provisional-v1` record and approved `qualified-majority-v2` rules so structure restore matches migration behavior.

## 3. Completed checks

| Check | Result |
|---|---|
| Root recovery/factor, Owner/workforce lifecycle, request boundary | 27 examples, 0 failures; seed 19982 |
| Targeted security provisioning, restore, migration lifecycle, schema equivalence, structure load | 21 examples, 0 failures; seed 28594 |
| Governance-policy restore/order regression | 11 examples, 0 failures; seed 12043 |
| Security rate-limit Redis failure behavior | 3 examples, 0 failures; seed 151 |
| Migration forward/down/forward | Passed in isolated database; populated destructive rollback remains guarded |
| Full backend `bundle exec rspec` | 1,099 examples, 0 failures; seed 56953; 5m25s |
| Real-backend Playwright | 1 passed in 22.2s; scenario duration 21.2s; retries disabled |
| `rubocop` | 1,066 files, no offenses |
| `packwerk check` | 1,054 files; no offenses or stale violations |
| `rails zeitwerk:check` | Passed: “All is good!” |
| `brakeman --no-pager` | 0 warnings, 0 errors; 80 checks |
| `bundle-audit check --update` | 1,427 advisories loaded; no vulnerabilities found |
| Frontend `npm run typecheck` | Passed |
| Frontend `npm run lint` | Passed |
| Frontend `npm run build` | Passed; 2,382 modules transformed; main chunk 454.53 kB / 134.50 kB gzip |
| Production-topology proof | Passed with isolated Docker services, split database identities, exact secret mounts, private PostgreSQL/Redis, shared security counter, non-root/read-only runtime and loopback-only edge |
| Documentation verifier | 304 Markdown documents and 43 canonical declarations passed |

The final full suite reported 89.88% line coverage (16,957/18,865) and 65.46% branch coverage (3,476/5,310). It emitted the repository's existing non-failing PostgreSQL `WARNING: there is no transaction in progress` from non-transactional cleanup.

## 4. Commands executed

The relevant command forms were:

```bash
# Isolated database verification
POSTGRES_TEST_DATABASE=after_four_owner_governance_test_20261206 \
RAILS_ENV=test RBENV_VERSION=3.4.13 \
PATH=/opt/homebrew/opt/postgresql@18/bin:$PATH \
rbenv exec bundle exec rspec

RBENV_VERSION=3.4.13 rbenv exec bundle exec rubocop
RBENV_VERSION=3.4.13 rbenv exec bundle exec packwerk check
RAILS_ENV=test POSTGRES_TEST_DATABASE=after_four_owner_governance_test_20261206 \
RBENV_VERSION=3.4.13 rbenv exec bundle exec rails zeitwerk:check
RBENV_VERSION=3.4.13 rbenv exec bundle exec brakeman --no-pager
RBENV_VERSION=3.4.13 rbenv exec bundle exec bundle-audit check --update

# Frontend
PATH=/opt/homebrew/opt/node@24/bin:$PATH npm run typecheck
PATH=/opt/homebrew/opt/node@24/bin:$PATH npm run lint
PATH=/opt/homebrew/opt/node@24/bin:$PATH npm run build

# Real backend/browser
PLATFORM_ADMIN_E2E=1 \
PLAYWRIGHT_EXTERNAL_BACKEND_URL=http://127.0.0.1:3100 \
VITE_BACKEND_ORIGIN=http://127.0.0.1:3100 \
PLAYWRIGHT_FRONTEND_PORT=5174 \
BROWSER_ORIGIN=http://localhost:5174 \
PLATFORM_WEBAUTHN_ORIGINS=http://localhost:5174 \
PLATFORM_WEBAUTHN_RP_ID=localhost \
POSTGRES_TEST_DATABASE=after_four_owner_governance_e2e_20261206 \
npx playwright test tests/e2e/platform-administration-real-api.spec.ts \
  --project=desktop-chromium --retries=0
```

Focused RSpec files were also run directly during diagnosis. PostgreSQL structure was regenerated only from the isolated database with PostgreSQL 18 tools. Normal database migrations, application commands, and resets were not used after the isolation correction.

## 5. Browser scenario coverage

The passing scenario used the real Vite UI, Rails endpoints, PostgreSQL records, cookies, CSRF, step-up, and Chromium WebAuthn implementation. It covered:

- two-factor Root bootstrap, recovery-code capture, sign-in, and command step-up;
- Brand creation and first Organization;
- initial Owner invitation/activation and second equal Owner appointment/activation;
- pending Owner invitation token reissue on the same invitation and membership, with exact-target Root step-up, generation rotation, old-token rejection, terminal superseding of the unsubmitted email, one-time UI delivery and redacted immutable audit metadata;
- equal access from the second Owner;
- Owner-created Organization and Branch;
- Manager invitation, activation, and workforce sign-in;
- Owner-issued exact-Branch Manager delegation;
- Manager-issued Staff invitation, activation, and workforce sign-in;
- Staff suspension with session invalidation;
- voluntary Owner signed self-departure after the other equal Owner was active, with no other Owner vote or Root decision, followed by replacement equal-Owner appointment and activation;
- a separate equal-Owner removal proposal and Root countersign;
- support request, Owner approval, Root activation, and audit visibility;
- Root factor add and revoke with session invalidation;
- dual-custodian Root recovery authorization, two replacement factors, rotated offline codes, and replacement-factor sign-in;
- explicit Root session expiry; and
- tablet-width horizontal-overflow check.

The E2E helper advances an already valid, independently approved recovery request past its delay only in `RAILS_ENV=test`; unit/integration recovery specs separately prove that early authorization is denied and the positive delay is required.

## 6. Security and failure evidence

Root recovery specs cover normal factor lifecycle, one/all-factor loss, expired evidence, replay, unauthorized and same-code attempts, an attacker-controlled existing session, post-recovery session denial, secret-free audit completeness, and cancellation/restoration. Owner/workforce specs cover recovery, factor lifecycle, voluntary departure, membership suspension, metadata/status, workforce suspension, invitation cancellation/expiry, exact-scope Manager delegation, recovery, and session/access termination.

The security Redis adapter was injected with `Redis::CannotConnectError`: it reported only bounded component/exception metadata and returned `Float::INFINITY`, which Rails' limiter treats as over limit. The isolated Docker topology additionally proved a real private Redis service and one shared counter across the runtime and authentication processes. A managed-service outage, Production network and monitoring-page drill remain external.

## 7. Explicit exclusions

- No production or shared staging deployment/database action.
- No physical WebAuthn authenticator, attestation/model verification, firmware/PIN exercise, or human custody drill.
- No approved email/SMS provider, credentials, delivery monitoring, or paid service activation.
- No real Redis process outage or monitoring-page exercise.
- Specs tagged `b2_database` remained excluded by the repository's normal RSpec configuration.

These exclusions are the recorded external limitations supporting `COMPLETE_WITH_RECORDED_LIMITATIONS`; no executable in-repository lifecycle remains represented as complete without tests.

## 8. Handoff state

The disposable E2E/test databases were removed after the final suite. The normal development database remains at its pre-campaign head; the normal test database remains at its pre-governance Platform-readiness head and was not advanced to `20261206154000`. No commit, push, merge, pull, reset, clean, staging action, or branch switch was performed.

- Branch: `development`.
- HEAD: `8078afaa6dc244d655d04e5bb0e6018b45aa5489` (unchanged from the campaign baseline).
- Final porcelain status: 67 unstaged tracked modifications, 187 individual untracked files, and 0 staged entries.
- Tracked diff summary: 67 files changed, 3,802 insertions, and 551 deletions.
- The baseline's 52 tracked modifications and 91 untracked files remain present; campaign work was added without discarding or staging them.
