# AFTER FOUR

**Document status:** ACTIVE

AFTER FOUR is an internal, chain-first cafe point-of-sale and management system. The repository contains a Rails 8.1 API modular monolith, a React 19/Vite frontend, PostgreSQL 18 persistence, and production-oriented container proofs.

## Repository map

```text
backend/   Rails API, jobs, migrations, security and bounded contexts
frontend/  React/Vite application and Playwright acceptance tests
apps/      Native applications; `apps/mobile` is the Expo/React Native POS
packages/  Framework-independent shared TypeScript contracts
docs/      Canonical architecture, decisions, runbooks and evidence
script/    Repository-level documentation and CI validators
tools/     Reviewed test and verification tooling
```

Start architecture work with the [documentation index](docs/README.md), [Owner Decision Baseline](docs/architecture/after_four_owner_decision_baseline.md), [Architecture and ADR Index](docs/architecture/after_four_architecture_and_adr_index.md), and [DDD Foundation](docs/architecture/after_four_ddd_foundation.md). Repository presence does not authorize Production operation or deferred product scope.

## Run locally with Docker

### Prerequisites

- Docker Desktop or Docker Engine with Compose v2.
- Git.
- Ports `5173`, `3000`, and `55432` available on loopback, or alternate values in `.env`.

No host Ruby, Node, PostgreSQL, or global package installation is required to run the website.

### First start

From the repository root:

```bash
cp .env.example .env
docker compose build
docker compose up -d database
docker compose run --rm backend bin/rails db:migrate
docker compose up -d backend worker frontend
docker compose ps
```

Open <http://localhost:5173>. Useful entry routes are:

- normal workforce sign-in: <http://localhost:5173/sign-in>
- Brand Owner sign-in: <http://localhost:5173/owner/sign-in>
- Platform Root sign-in: <http://localhost:5173/platform/sign-in>
- authenticated operations dashboard: <http://localhost:5173/dashboard>
- POS: <http://localhost:5173/pos>
- Platform Administration: <http://localhost:5173/platform/administration/overview>

There are no committed default credentials. Follow the applicable invitation or [Platform Root bootstrap and recovery runbook](docs/development/after_four_platform_root_bootstrap_and_recovery.md); never invent or commit credentials.

The Compose project is scoped by the checkout directory. PostgreSQL data and frontend packages persist in project-owned named volumes. Backend gems are installed into the backend image during `docker compose build`; after changing `Gemfile.lock`, rebuild the backend instead of running `bundle install` in an ephemeral container. The frontend entrypoint refreshes its dependency volume only when `package-lock.json` changes.

### Development operations

```bash
# Rebuild dependencies or images after lockfile/Dockerfile changes.
docker compose build backend frontend

# Apply pending Development migrations. This does not reset or seed the database.
docker compose run --rm backend bin/rails db:migrate

# Follow all logs or one service.
docker compose logs -f
docker compose logs -f backend

# Restart application processes without deleting data.
docker compose restart backend worker frontend

# Stop containers while preserving named volumes.
docker compose down
```

Do not use `docker compose down --volumes`, `db:drop`, `db:reset`, or `db:prepare` against an existing shared database without explicit authority and a verified target. The local Docker workflow uses `db:migrate` deliberately: Rails development `db:prepare` also iterates the test configuration, while this repository requires all test databases to be created by its invocation-owned disposable runner.

### Checks

Backend database tests must use the invocation-owned disposable PostgreSQL runner; direct test-database commands fail closed:

```bash
cd backend
rbenv shell 3.4.13
bundle _2.6.9_ install
script/run_disposable_tests
bin/rubocop
script/run_disposable_tests --command -- bin/packwerk validate
script/run_disposable_tests --command -- bin/packwerk check
bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error
bin/bundler-audit check --update

# With the local Docker topology running from the repository root:
cd ..
docker compose exec -T backend bin/rails zeitwerk:check
```

Frontend checks can reuse the Docker-installed dependency volume:

```bash
docker compose run --rm --no-deps frontend npm run typecheck
docker compose run --rm --no-deps frontend npm run lint
docker compose run --rm --no-deps -e NODE_ENV=production frontend npm run build
```

See [Backend Testing Standards](docs/development/after_four_testing_standards.md) and [Playwright Setup](docs/testing/playwright-setup.md) for focused and browser test workflows.

The native POS has its own verified Node toolchain and development build workflow:

```bash
cd apps/mobile
npm install
npm run typecheck
npm run lint
npm test
```

Start with the [mobile README](apps/mobile/README.md) and [mobile architecture](docs/architecture/after_four_mobile_architecture.md). Native builds, physical hardware, signing, EAS publishing and store submission require the separate gates recorded there.

## Production-oriented containers

The repository provides separate immutable build/runtime images:

```bash
docker build --file backend/Dockerfile.production --tag after-four-backend:production backend
docker build --file frontend/Dockerfile.production --tag after-four-frontend:production .
```

The backend runtime is non-root and contains only the production bundle and selected Rails source. The frontend runtime is unprivileged Nginx containing only compiled static assets; Node and npm remain in its build stage.

Run the disposable production-topology proof to build both images, create temporary secrets, provision an isolated PostgreSQL/Redis topology, apply the migration chain, start web/authentication/worker/edge processes, probe the website and health endpoints, and remove the proof volumes afterward:

```bash
cd backend
COMPOSE_PROJECT_NAME=after_four_security_f_local \
AF_PROOF_PORT=55443 AF_PROOF_PRIVATE_ROOT_PORT=55444 \
  script/verify_deployment_topology
```

The production-oriented topology has two independent planes: Cloudflare Tunnel may reach only the public business edge, while Platform Root (including bootstrap/recovery) is reachable only through the private VPN edge. PostgreSQL, Redis, Rails origins and management interfaces stay internal; no router forwarding is required. Business and Root WebAuthn use separate exact origins/RP IDs.

This proof is not a Production deployment. The prepared Windows 10 Education/WSL2/Docker Desktop bundle is under [`deploy/windows/`](deploy/windows/); the real PC, OS support state, domain, Cloudflare/Tailscale accounts, secrets, firewall, backups and physical devices remain unverified. Start with [ADR-0023](docs/architecture/adr/0023-public-private-ingress-and-cafe-server-runtime.md), the [Windows server runbook](docs/development/after_four_windows_10_cafe_server_runbook.md), [MacBook build/Windows release runbook](docs/development/after_four_macbook_build_and_windows_release_runbook.md), and [Production Deployment Checklist](docs/development/after_four_production_deployment_checklist.md).

## Security and contribution boundaries

- Never commit `.env`, credentials, tokens, payment details, Customer PII, or real provider configuration.
- Preserve opaque sessions, WebAuthn step-up, Branch/Organization scope, append-only financial/audit evidence, and database safety guards.
- New and modified source follows [ADR-0011 Layered DDD](docs/architecture/adr/0011-project-wide-layered-ddd.md) and the repository [agent guide](AGENTS.md).
- `development` is the integration branch. Use an isolated feature branch/worktree and obtain separate authorization before merge or deployment.
