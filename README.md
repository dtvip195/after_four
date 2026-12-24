# AFTER FOUR

**Document status:** ACTIVE

AFTER FOUR is an internal, chain-first cafe point-of-sale and management system. The website combines a Rails 8.1 API modular monolith, React 19/Vite frontend, Solid Queue worker, and PostgreSQL 18. The repository also contains a native Expo/React Native POS, shared TypeScript contracts, canonical architecture records, and a separately hardened Windows Production container bundle.

Repository presence and successful Development startup do not authorize Production deployment, migration, public ingress, or go-live.

## Repository map

```text
backend/         Rails API, jobs, PostgreSQL migrations, and bounded contexts
frontend/        React/Vite web application and Playwright acceptance tests
apps/mobile/     Expo/React Native POS
packages/        Shared framework-independent TypeScript contracts
deploy/windows/  Windows 11 Production runtime bundle
docs/            Architecture, decisions, testing standards, and runbooks
script/          Repository-level verification tools
tools/           Reviewed test and verification tooling
```

## Environment separation

| Environment | Machine | Configuration |
|---|---|---|
| Local Development | macOS / MacBook | Root `compose.yml` |
| Production | Windows 11 | `deploy/windows/compose.yml` |

The two Compose files are not interchangeable. Development uses loopback ports and Development credentials. Production uses immutable prebuilt images, file-backed secrets, least-privilege database roles, isolated networks, and explicit operations/recovery/ingress profiles.

## Quick start — Local Development

Prerequisites are Git, Docker Desktop with the Linux engine running, Docker Compose v2, dependency-network access for the first build, and free loopback ports `5173`, `3000`, and `55432` (or alternatives in `.env`). Host Ruby, Node, npm, and PostgreSQL are not required.

From the repository root:

```bash
cp .env.example .env
docker compose -f compose.yml config --quiet
docker compose -f compose.yml build
docker compose -f compose.yml up -d database
docker compose -f compose.yml exec -T database pg_isready -U postgres -d after_four_development
docker compose -f compose.yml run --rm backend bin/rails db:migrate
docker compose -f compose.yml up -d backend worker frontend
docker compose -f compose.yml ps
```

Open <http://localhost:5173>. Backend liveness and readiness are available at <http://localhost:3000/health/live> and <http://localhost:3000/health/ready>.

There are no committed default credentials. Follow the applicable invitation flow or the [Platform Root bootstrap and recovery runbook](docs/development/after_four_platform_root_bootstrap_and_recovery.md); never invent or commit credentials.

The named PostgreSQL volume survives image/container rebuilds and `docker compose down`. Never use `down --volumes`, `db:reset`, a volume prune, or a system prune as normal setup or troubleshooting.

The authoritative workflow, acceptance checks, persistent-volume behavior, safe lifecycle commands, explicit reset boundary, and troubleshooting are in [Local Docker first build — macOS](docs/development/after_four_local_docker_first_build.md).

## Production environment — Windows 11

Production is assembled from the reviewed `deploy/windows` release bundle and five approved Linux image references. Every service uses `pull_policy: never`; all images must already exist at the exact references in the host-only `.env`. Do not use the root Development Compose file, local credentials, or a source checkout as the Windows runtime.

Production construction is ordered and gated: verify Windows/WSL2/Docker, secure `C:\AfterFour`, load or pull images, generate file-backed secrets, start infrastructure, bootstrap an explicitly empty database only with approval, run the dedicated migration and privilege workflows, and start the non-public base application. Public Cloudflare ingress, email delivery, real data import, Platform Root provisioning, recovery actions, and go-live are separate approvals.

Start with [Windows 11 Production first build](docs/deployment/windows/after_four_windows_production_first_build.md). Image creation/transfer details live in [MacBook build and Windows release](docs/development/after_four_macbook_build_and_windows_release_runbook.md).

Windows 11 runtime acceptance, reboot recovery, NTFS ACL behavior, physical-console recovery, backup/restore, and external ingress remain pending until performed on the actual Windows host. macOS/static validation is not Windows runtime proof.

## Development checks

With the local Compose topology running, backend loading and frontend checks can reuse the containers:

```bash
docker compose -f compose.yml exec -T backend bin/rails zeitwerk:check
docker compose -f compose.yml run --rm --no-deps frontend npm run typecheck
docker compose -f compose.yml run --rm --no-deps frontend npm run lint
docker compose -f compose.yml run --rm --no-deps -e NODE_ENV=production frontend npm run build
```

Backend database tests must use the invocation-owned disposable PostgreSQL runner described in [Testing Standards](docs/development/after_four_testing_standards.md); do not point the test suite at a shared database. Browser setup and commands are in [Playwright Setup](docs/testing/playwright-setup.md).

The native POS has its own toolchain and commands in the [mobile README](apps/mobile/README.md). Native builds, physical hardware, signing, publishing, and store submission retain their separate gates.

## Useful documentation

- Manual recurring updates: [Manual deployment runbook](DEPLOY.md)
- Project documentation entry: [Documentation index](docs/README.md)
- Owner decisions: [Owner Decision Baseline](docs/architecture/after_four_owner_decision_baseline.md)
- Architecture: [Architecture and ADR index](docs/architecture/after_four_architecture_and_adr_index.md), [DDD Foundation](docs/architecture/after_four_ddd_foundation.md), and [ADRs](docs/architecture/adr/)
- UI design system: [Compact Ocean design system](DESIGN.md)
- Local Development: [Local Docker first build](docs/development/after_four_local_docker_first_build.md)
- Windows Production: [Windows 11 Production first build](docs/deployment/windows/after_four_windows_production_first_build.md)
- Authentication and recovery: [Platform Root bootstrap/recovery](docs/development/after_four_platform_root_bootstrap_and_recovery.md) and [Windows physical Root recovery](docs/development/after_four_platform_root_windows_physical_recovery_runbook.md)
- Backup/restore: [Backup and Disaster Recovery](docs/development/after_four_backup_disaster_recovery_runbook.md)
- Ingress/security: [Public and LAN-only Root ingress](docs/development/after_four_public_private_ingress_and_vpn_runbook.md) and [Production Deployment Checklist](docs/development/after_four_production_deployment_checklist.md)
- Troubleshooting: [Local guide troubleshooting](docs/development/after_four_local_docker_first_build.md#9-troubleshooting) and [Windows acceptance/open items](docs/deployment/windows/after_four_windows_production_first_build.md#12-pending-windows-11-validation)
- Testing: [Testing Standards](docs/development/after_four_testing_standards.md) and [Playwright Setup](docs/testing/playwright-setup.md)
- Contribution/development workflow: [Repository agent guide](AGENTS.md)

## Security and contribution boundaries

- Never commit `.env`, credentials, tokens, payment details, Customer PII, provider configuration, or recovery material.
- Preserve opaque sessions, authorization/Branch boundaries, append-only financial/audit evidence, database safety guards, and the public/private ingress separation.
- New and modified source follows [ADR-0011 Layered DDD](docs/architecture/adr/0011-project-wide-layered-ddd.md).
- `development` is the integration branch. Work in an isolated branch/worktree and obtain separate authorization before commit, push, merge, Production operation, or deployment.
