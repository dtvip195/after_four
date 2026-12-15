# AFTER FOUR macOS Brand/Auth/Permissions acceptance report

**Document status:** ACTIVE
**Acceptance status:** PASS for all feasible macOS acceptance
**Executed:** 2026-12-15 JST
**Worktree:** `/private/tmp/after_four-platform-root-brand-auth-permissions`
**Branch:** `feature/platform-root-brand-auth-permissions`
**Baseline HEAD:** `28cb7f57b480fbed7df99dc15b94a497059151a2`

This report contains executed macOS evidence only. It does not claim Windows or
production validation. No production provisioning, deployment, migration, or
credential change was performed.

## Final acceptance results

### Full backend, database, security, recovery, and cross-Branch suite

Executed with Ruby 3.4.13 and a fresh disposable PostgreSQL 18.7 cluster:

```bash
PATH="/opt/homebrew/opt/postgresql@18/bin:$HOME/.rbenv/bin:$PATH" \
  RBENV_VERSION=3.4.13 \
  rbenv exec ruby script/run_disposable_tests -- --seed 61215
```

Result:

- `1505 examples, 0 failures` in 9 minutes 35 seconds;
- line coverage: 26,687/30,065 (88.76%);
- branch coverage: 5,756/8,922 (64.51%);
- application restart recovery passed;
- database interruption recovery passed;
- encrypted logical backup/isolated restore rehearsal passed with matching
  table counts, hashes, financial totals, foreign-key checks, and orphan checks;
- peak-load proof passed 60/60 operations with zero errors, timeouts, deadlocks,
  duplicate successful attempts, or duplicate preparation events; and
- authorization, session revocation/expiry, recovery, migration lifecycle,
  database-role security, and cross-Branch isolation examples passed.

The explicitly gated B2 PostgreSQL proof files were also executed:

```bash
B2_DATABASE_PROOF_AUTHORIZED=1 \
  rbenv exec ruby script/run_disposable_tests \
  spec/integration/pos_authorization_migration_lifecycle_spec.rb \
  spec/integration/pos_authorization_schema_equivalence_spec.rb \
  spec/integration/pos_authorization_schema_spec.rb \
  spec/domains/workforce/infrastructure/persistence/employee_branch_assignment_concurrency_spec.rb \
  spec/domains/workforce/infrastructure/persistence/employee_branch_assignment_persistence_spec.rb
```

Result: `22 examples, 0 failures`. The companion B2 architecture assertions are
included in the 1,491-example full suite.

### Actual Playwright browser/API acceptance

Executed against fresh disposable PostgreSQL, Rails, Vite, and Chromium
processes with Node 24.22.1:

```bash
PATH="/opt/homebrew/opt/postgresql@18/bin:/opt/homebrew/opt/node@24/bin:$HOME/.rbenv/bin:$PATH" \
  PLATFORM_ADMIN_E2E=1 RBENV_VERSION=3.4.13 \
  rbenv exec ruby script/run_disposable_tests --command -- \
  ruby script/run_pos_frontend_e2e \
  --project=desktop-chromium --retries=0
```

Result: `61 passed (3.7m)`.

The executed cases included real session revocation and expiry, Root/Owner/
workforce Brand and Permission Profile flows, independent Owner credentials,
cross-Branch access and revocation, cash and bank settlement, preparation,
refunds, immutable Daily Closing, idempotent retry/recovery after timeouts,
stale-write rejection, pagination/polling stability, and responsive/keyboard
coverage.

The host's default Homebrew Node 25.6.0 binary could not start because its
`libsimdjson.29.dylib` dependency is missing. No Playwright test ran in that
failed launch. Selecting the installed project-supported Node 24 binary produced
the complete passing run above; this is a host toolchain issue, not a test
failure.

### Disposable production-topology proof

Executed locally through Docker Desktop only:

```bash
COMPOSE_PROJECT_NAME=after_four_security_f_authaccept \
  AF_PROOF_PORT=55443 \
  AF_PROOF_PRIVATE_ROOT_PORT=55444 \
  backend/script/verify_deployment_topology
```

Result: PASS. The proof built both frontend planes and the production Rails
image, validated both Nginx configurations, migrated and provisioned a
disposable database, and verified:

- database, Redis, runtime, authentication, migration, and object-owner role
  separation;
- file-backed secrets readable by only the intended non-root identities;
- Platform Root secrets mounted only into the private Root-capable backend;
- read-only roots, dropped capabilities, and `no-new-privileges`;
- no published PostgreSQL or Redis port;
- private/public ingress and frontend artifact isolation;
- shared Redis rate limiting;
- process-specific route ownership; and
- public denial of Platform Root routes.

The proof's cleanup trap removed its containers, networks, temporary secrets,
and disposable proof volume.

### Full local development stack

The isolated Compose project `after-four-auth-acceptance` was started with
loopback ports `3100` (Rails), `5174` (Vite), and `55435` (PostgreSQL). The two
new local migrations were applied only to this isolated acceptance database:

```bash
docker compose -p after-four-auth-acceptance -f compose.yml exec backend bin/rails db:migrate
docker compose -p after-four-auth-acceptance -f compose.yml ps
```

PostgreSQL, Rails, and Vite reported healthy; the worker was running. Host
requests to `/health/live`, `/health/ready`, and the frontend root returned HTTP
200. Backend, worker, and frontend were restarted and returned to their healthy
state, proving local service lifecycle recovery.

The stack was closed without deleting its volumes:

```bash
docker compose -p after-four-auth-acceptance -f compose.yml down
```

No acceptance containers remain. The recoverable development volumes
`after-four-auth-acceptance_after_four_postgres` and
`after-four-auth-acceptance_frontend_node_modules` remain.

### Frontend, mobile, architecture, and security tooling

Executed results:

- frontend Node 24 `npm run typecheck`: PASS;
- frontend Node 24 `npm run lint`: PASS;
- frontend Node 24 `npm run build`: PASS (2,410 modules in the standalone
  build; both public and private production planes also built in the topology
  proof);
- mobile Node 24 lint and typecheck: PASS;
- mobile Jest with `--no-watchman`: 19 suites and 79 tests passed;
- RuboCop: 1,536 files, no offenses;
- Packwerk validation: successful;
- Packwerk check: 1,518 files, no offenses and no stale violations;
- Brakeman 8.1.1 against Rails 8.1.4.1: 0 errors and 0 security warnings; and
- `bundler-audit check --update`: advisory database refreshed and no vulnerable
  dependency found.

The mobile Jest run used `--no-watchman` because the macOS sandbox could not
access Watchman; the actual 79 tests executed and passed in the fallback run.

### Physical recovery guard

The Platform Root physical recovery task was invoked without an attached
interactive console. It exited nonzero with the expected fail-closed message:

```text
Physical recovery requires an attached interactive console.
```

No PIN, recovery credential, or production credential was changed.

## Failures found and fixed during macOS verification

- Added Root PIN and PIN-confirmation parameter filtering so Rails request logs
  cannot retain PIN values.
- Added explicit, audited bootstrap and authenticated migration restart flows.
  They revoke only incomplete staged material and generate fresh PIN/TOTP and
  recovery enrollment material after a lost one-time response.
- Moved the ambiguous multi-Brand Owner guard to the start of the first Brand
  authentication/permission migration, before any schema mutation.
- Removed ordinary Root/Owner Organization directory and mutation routes;
  retained compatibility operations are explicitly namespaced
  `migration/organization`, and active Owner UI uses the direct Brand Branch
  API.
- Made Permission assignment, direct Branch/account creation and transition,
  Root bootstrap issuance, and physical PIN reset success evidence atomic with
  their required audit writes.
- Permanently invalidated existing workforce Sessions when an account changes
  status, preventing suspension followed by reactivation from restoring an old
  Session.
- Fixed two full-suite isolation defects: a colliding top-level migration-spec
  constant and a payment test that selected a nondeterministic timestamp-tied
  row instead of its inserted UUID.
- Added fail-closed Permission Profile PostgreSQL authority for guarded payment
  and Daily Closing operations, including exact session, user, Brand, Branch,
  membership, revision, capability, and report-dimension checks.
- Added a bounded five-second application/database clock-skew allowance while
  retaining the five-minute authorization freshness limit. A six-second-future
  timestamp is explicitly rejected.
- Fixed target Brand creation when no legacy Organization anchor exists.
- Removed retired business WebAuthn step-up from ordinary target-account POS
  actions while preserving Root TOTP and Owner password reauthentication.
- Wired Active Record encryption keys and Root PIN/recovery verifier secrets
  into production containers; Root secrets are isolated from authentication,
  migration, and worker processes.
- Updated stale production proof assertions from retired WebAuthn option routes
  to the target PIN/password verification routes.
- Corrected request specs that selected global session residue instead of the
  session for the current user and Brand.
- Added the missing full-stack frontend `/packages` read-only mount.

## Repository safeguards

- Verification ran only in the isolated worktree on
  `feature/platform-root-brand-auth-permissions`.
- `/Users/tad/project/after_four` remains on `development` at the original HEAD
  with a clean status.
- No worktree deletion, production deployment, production migration, production
  provisioning, or production credential mutation was performed. Git commit,
  pull-request, CI, and merge actions are a separate post-verification step
  explicitly authorized by the Owner and are reported outside this execution
  report.
