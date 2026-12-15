# AFTER FOUR Playwright setup

**Document status:** ACTIVE
**Applies to:** Chromium browser, frontend contract, and real API acceptance on disposable test infrastructure
**Last verified:** 2026-12-15 (Asia/Tokyo)

Playwright covers frontend contract/decoder behavior, responsive and keyboard behavior, authentication, Catalog, Platform/Owner administration, POS, Cash, Payment, Refund, reconciliation, Preparation, Daily Closing, Inventory, Customer, and Loyalty flows. Real API cases must run through the repository's disposable test launcher; a normal Development database is not a test target.

## Prerequisites

- Ruby 3.4.13 and Bundler 2.6.9 for the backend disposable runner.
- Node 24 and the lockfile-installed frontend packages.
- Docker Desktop for the invocation-owned PostgreSQL 18.7 test container.
- Playwright's supported Chromium revision.

From `frontend/`:

```bash
npm ci
npx playwright install chromium
```

The first command uses `package-lock.json`. The second installs only Chromium, its headless shell, and the required FFmpeg helper in the current user's Playwright cache. Re-run it after a Playwright upgrade when the required browser revision changes.

These host tools are test prerequisites, not prerequisites for the repository-root Docker Development quick start.

## Complete browser/API acceptance

Run from `backend/`. This is the authoritative local command:

```bash
PLATFORM_ADMIN_E2E=1 RBENV_VERSION=3.4.13 \
  rbenv exec ruby script/run_disposable_tests --command -- \
  ruby script/run_pos_frontend_e2e \
  --project=desktop-chromium --retries=0
```

The outer runner creates an invocation-owned PostgreSQL test environment and cleans it up only after verifying its identity. The POS launcher then:

1. seeds the real E2E fixture;
2. creates the approved Branch-scoped test beneficiary configuration required by bank-observation security;
3. starts Rails in the guarded test environment on an ephemeral loopback port;
4. starts Vite on another ephemeral loopback port;
5. runs Chromium against the real frontend/API path; and
6. stops the servers before the disposable database cleanup.

`PLATFORM_ADMIN_E2E=1` enables the otherwise gated Root → Owner → Brand → Branch → Permission Profile journey. Use it only with the disposable runner and a fresh test database. Without it, that single test is reported as skipped.

Do not point Playwright at a preserved/shared database, run test Rails directly, or add beneficiary data to ordinary Development merely to satisfy a bank-reconciliation test. The security precondition is intentional.

## Focused runs

Arguments after `script/run_pos_frontend_e2e` are forwarded to Playwright. For example:

```bash
RBENV_VERSION=3.4.13 \
  rbenv exec ruby script/run_disposable_tests --command -- \
  ruby script/run_pos_frontend_e2e \
  tests/e2e/pos-operations-real-api.spec.ts:30 --retries=0
```

Use a focused run to reproduce one workflow, then run the complete command before acceptance. The disposable runner remains mandatory even for one database-backed test.

Pure contract/component tests can be selected with the same launcher. This keeps one safe execution model and prevents a filename change from accidentally moving a test onto a shared database.

## Interactive debugging

Playwright also supports headed or UI modes by forwarding its flags through the launcher, provided the macOS session can open a browser window:

```bash
RBENV_VERSION=3.4.13 \
  rbenv exec ruby script/run_disposable_tests --command -- \
  ruby script/run_pos_frontend_e2e --headed
```

UI mode is not the acceptance command because it requires an operator and does not provide an unattended final verdict.

## Artifacts, screenshots, and traces

- Test output: `frontend/test-results/`
- HTML report: `frontend/playwright-report/`
- Automatic screenshots: failures only
- Automatic traces: first retry in the default configuration

Both directories are ignored by Git. Open artifacts from `frontend/`:

```bash
npx playwright show-report
npx playwright show-trace test-results/<test-directory>/trace.zip
```

Artifacts may contain request identifiers, fixture identifiers, page state, and authentication evidence. Do not publish them or paste unredacted headers/cookies into tickets. Test fixtures are disposable but still follow evidence-handling rules.

## What the suite proves

The current suite includes:

- strict API error/representation decoding, CSRF, and unknown-outcome behavior;
- real session authentication, revocation, expiry, and authenticated route protection;
- Platform Root bootstrap/recovery presentation and, when enabled, the real Root/Owner/workforce Brand and Permission Profile journey;
- Branch-scoped Catalog/POS access, pagination, revocation, and unassigned-workforce denial;
- Cash Session, exact cash settlement, Preparation execution, Refund approval/execution, bank evidence/reconciliation, and immutable Daily Closing;
- connection-failure/idempotent retry, timeout recovery, stale-write rejection, reload/deep-link recovery, and later-page polling stability;
- authorization denial and redacted financial evidence;
- responsive, keyboard, and touch-target checks across supported operational workspaces; and
- Stage C handoff, Stage D Inventory, and Stage E Customer/Loyalty frontend behavior.

Passing on macOS proves the recorded browser/API behavior against disposable local infrastructure. It does not prove Windows 11 runtime behavior, WebAuthn on physical devices, screen-reader acceptance, touch hardware, Production secrets, real bank/provider integration, Production data, or public go-live readiness.

## Troubleshooting

| Failure | Check |
|---|---|
| Test database safety abort | Start through `script/run_disposable_tests`; never bypass the guard |
| `docker` not found from a fixture helper | Ensure Docker Desktop's CLI directory is on the host `PATH`; do not mount the Docker socket into a test container |
| Rails exits before health | Read the launcher output and disposable runner recovery manifest; do not reuse a shared test database |
| Chromium executable missing | Run `npx playwright install chromium` with the same user/runtime |
| Bank observation says beneficiary configuration is required | Use `script/run_pos_frontend_e2e`; do not weaken the Branch-scoped Production/Development precondition |
| Port conflict | Leave launcher ports unset so it selects ephemeral loopback ports |
| One test fails only in the full run | Re-run its file/line with `--retries=0`, retain the trace/screenshot, then repeat the full suite after the fix |
| Interrupted disposable database | Follow the recovery-manifest command printed by the runner; never delete a container/cluster by guessed name |

See [Testing Standards](../development/after_four_testing_standards.md) for database isolation, backend suites, coverage, and recovery rules.
