# Runtime and E2E Verification

**Document status:** ACTIVE

**Verification state:** PASS, subject to the external physical-LAN limitation

## Verified runtime

- Ruby `3.4.13`, Bundler `2.6.9`, Rails `8.1.4.1`.
- PostgreSQL client/server toolchain `18.7` for disposable database suites.
- Node `v24.22.1`, npm `11.19.1` for repository scripts.
- Vite `8.3.8` / Playwright project configuration from the lockfile.
- Docker `29.8.0`, Docker Compose `v5.5.1`.

All database and one-time bootstrap journeys used generated disposable PostgreSQL clusters or disposable Compose projects. No persistent user/development database was targeted.

## Final successful commands

| Area | Command (working directory abbreviated) | Exit/result |
|---|---|---|
| Rails full | `ruby script/run_disposable_tests --command -- bundle exec rspec --format progress --out /private/tmp/after-four-full-rspec-final.log` | 0; 1,226 examples, 0 failures; seed 28512 |
| Real browser/API | `PLATFORM_ADMIN_E2E=1 PLAYWRIGHT_FRONTEND_PORT=5190 ... ruby script/run_disposable_tests --command -- ruby script/run_pos_frontend_e2e --project=desktop-chromium --retries=0` | 0; 75 passed |
| Mock browser | isolated Vite port 5187, Playwright mock project | 0; 7 passed |
| Root focused | disposable RSpec Root authentication/recovery/request selection | 0; 56 examples |
| Deployment focused | deployment topology/public-private ingress spec selection | 0; 28 examples |
| Production topology proof | `script/verify_deployment_topology` | 0; proof passed |
| Frontend | `npm run typecheck`; `npm run lint`; `npm run build` | all 0 |
| Mobile | `npm run typecheck`; `npm run lint`; `npm test -- --watchman=false --runInBand` | all 0; 22 suites / 87 tests |
| Static/backend | `bundle exec rubocop`; `bundle exec brakeman --exit-on-warn --exit-on-error` | 0; 0 offenses/warnings |
| Architecture boot | disposable `packwerk check`, `packwerk validate`, `zeitwerk:check` | all 0 |
| Dependency audit | `bundle exec bundle-audit check --update`; frontend `npm audit --audit-level=moderate` | 0; no vulnerabilities |
| Localization/docs | `ruby backend/script/message_catalogues verify`; `ruby script/verify_documentation.rb` | 0; 552 messages / 379 docs |
| Git whitespace | `git diff --check` | 0 |

Rails coverage was 23,666/28,350 lines (83.47%) and 4,375/8,206 branches (53.31%). The disposable runner printed identical before/after structure fingerprints.

## Root E2E journey

The formerly stale guarded journey now follows current routes and lifecycle rules: singleton bootstrap, Root PIN/TOTP authentication, initial Brand Owner 72-hour invitation/acceptance, second-Owner governance, Branch onboarding then activation before Staff assignment, Permission Profile authority, ordinary-account Root denial, Root session revocation, TOTP recovery, stable Recovery Key, replay denial and PIN Reset separation. Seed and Playwright processes share the same beneficiary-encryption key. The daily-closing UI aborts superseded requests, eliminating a real reopen race rather than weakening assertions.

## Failed and corrected verification attempts

Failures are retained here as evidence:

1. A broad real Playwright attempt produced 51 passed / 24 failed. Investigation exposed stale harness state and contract/setup defects; they were fixed, not skipped.
2. A targeted run produced 19 passed / 2 failed: beneficiary encryption configuration differed between seed/backend/Playwright processes, and daily-closing allowed a stale request to overwrite reopened state. A focused rerun passed 2/2, then the complete run passed 75/75.
3. The first mock run reused a stale Vite server on port 5173 and was invalid. An isolated port 5187 rerun passed 7/7.
4. Four production-proof iterations failed respectively on an owner-dependent schema comment, newly unclassified governance/archive tables, newly unclassified security functions and an internal-only network that could not publish the private TLS edge. Each cause was corrected; the final proof passed.
5. The first final Rails invocation was blocked before tests by sandbox denial of PostgreSQL System V shared memory. The identical host-permitted disposable command passed 1,226/1,226.
6. Direct Packwerk commands were rejected by the repository test-database safety guard (exit 78), and direct Zeitwerk lacked mandatory auth configuration. Disposable-runner reruns passed.
7. Initial audits were denied DNS/cache access. Network-permitted reruns completed. Mobile audit still exits 1 for the documented 22 moderate transitive advisories.
8. Mobile Jest's first invocation could not use Watchman and did not provide an acceptable suite summary. `--watchman=false` passed 22/22 suites.

## Not verified

Actual Windows Firewall enforcement, physical LAN reachability, router configuration, trusted LAN certificate deployment and off-LAN denial were not executable in this macOS/container environment. They remain **NOT VERIFIED**, with exact production evidence steps in the deployment runbooks.
