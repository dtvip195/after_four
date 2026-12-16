# AFTER FOUR manual deployment runbook

**Document status:** ACTIVE

**Applies to:** recurring manual updates of local Development on macOS and the Windows 11 Production runtime

**Last repository verification:** 2026-12-16 (Asia/Tokyo)

This runbook is for the Owner who manually updates AFTER FOUR. It does not authorize a Production deployment, migration, public-ingress change, secret rotation, or data recovery. Obtain the required approval before performing those operations.

> **Critical rule:** pulling Git code does not update a Docker image or an existing container. Code baked into an image changes only when the image is rebuilt or the exact replacement image is pulled or loaded. A container then has to be recreated from that image. `docker compose restart` only restarts the existing container; it does not rebuild, pull, or select a newer image.

CI/CD, GitHub Actions deployment workflows, self-hosted runners, and automatic Production deployment are intentionally outside this runbook.

## Verified deployment model and current gap

| Environment | Runtime configuration | Application image source | Persistent data |
|---|---|---|---|
| Development MacBook | Repository-root `compose.yml` | Local `backend/Dockerfile.development` and `frontend/Dockerfile.development` builds | `after_four_postgres` and `frontend_node_modules` named volumes |
| Production Windows 11 | `C:\AfterFour\compose.yml`, released from `deploy/windows/compose.yml` | Five prebuilt Linux image references already pulled or loaded; every service has `pull_policy: never` | `postgres_data` and, only during approved recovery, `postgres_recovery_data` |

The verified Production model is a reviewed runtime bundle, not a Git checkout. The MacBook builds the application images for the verified target platform, currently `linux/amd64`; Windows pulls immutable registry references or loads an approved checksummed archive. Production Compose contains no `build:` section, and direct source builds on Windows are not supported.

The requested operating policy names a `production` Git branch, but this repository currently has no local or remote `production` branch. The existing contribution policy defines `development` as the integration target, while the Production documentation requires an independently approved release SHA. Do not create an ad hoc `production` branch, deploy `development` directly, or turn `C:\AfterFour` into a source checkout. Until the Owner establishes the promotion branch/process, select and record the approved release SHA outside this runbook, then release the exact `deploy/windows` bundle and images from that SHA. This is an unresolved release-governance gap, not a reason to bypass review.

Production `compose.yml` also has no top-level Compose project `name:`. Its project name is derived from the runtime directory or an operator-supplied `COMPOSE_PROJECT_NAME`; the root Development file, by contrast, explicitly uses `after_four`. Some older Production documentation filters Docker resources by the fixed label `after_four`, which may miss the real Windows project. This runbook resolves the active project with `docker compose ls` and service-scoped commands instead of assuming that label.

## Development on the MacBook

Run all Development commands in macOS Terminal from the repository root, except where a command explicitly identifies another directory.

### Recurring Development checklist

1. Confirm the repository path, Docker context, current branch, worktree state, and remote.
2. Preserve local changes; switch to `development` only from a clean worktree.
3. Fetch and fast-forward from `origin/development`; record the resulting SHA.
4. Validate Compose and rebuild the application images.
5. Start PostgreSQL, inspect migration status, run pending migrations, and verify all migrations are `up`.
6. Force-recreate `backend`, `worker`, and `frontend` from the rebuilt images.
7. Check container health, logs, PostgreSQL, worker heartbeats, HTTP endpoints, and the unauthenticated `401` response.
8. Record the Git SHA and image/container IDs used for the update.

### 1. Pre-check and safe Git update

The following read-only commands confirm location, branch, changes, upstream, and Docker availability.

**Environment:** macOS Terminal
**Working directory:** intended AFTER FOUR repository root
**Effect:** read-only

```bash
pwd
git rev-parse --show-toplevel
git status --short --branch
git branch --show-current
git remote -v
git log -1 --oneline --decorate
docker context show
docker version
docker compose version
```

Stop if the repository path or Docker context is unexpected. If `git status --short` lists changes, preserve them on their current branch by committing them when appropriate, or create a separate worktree. Do not use `git reset --hard`, forced checkout, `git clean`, or an automatic stash whose later application may be forgotten.

When the current worktree is clean, switch and update with a fast-forward-only pull.

**Environment:** macOS Terminal
**Working directory:** repository root
**Effect:** updates Git references and the `development` working tree; does not affect Docker

```bash
git switch development
git fetch origin development
git status --short --branch
git pull --ff-only origin development
git rev-parse HEAD
git rev-parse origin/development
git log -1 --oneline --decorate
```

The two SHAs must match. If `git switch` refuses because of local changes, preserve those changes before continuing. If `--ff-only` reports divergence, stop and inspect `git log --graph --oneline --decorate --all`; do not rewrite or discard commits. Resolve the branch history through the normal reviewed Git workflow.

### 2. Know what must be rebuilt

Development Compose has four services:

| Service | Image behavior | Source behavior after a Git pull | Normal update action |
|---|---|---|---|
| `database` | Prebuilt `postgres:18.7` | No application source | Keep running; do not rebuild or recreate routinely |
| `backend` | Locally builds `after-four-backend:development` | `./backend` is bind-mounted at `/app` | Rebuild for Dockerfile, Ruby/base packages, `Gemfile`, or `Gemfile.lock`; recreate/restart after backend changes |
| `worker` | Uses the same backend build and source mount | Same Rails source and gems as `backend` | Rebuild whenever `backend` needs rebuilding; recreate/restart after backend or job changes |
| `frontend` | Locally builds `after-four-frontend:development` | `./frontend` is bind-mounted; `./packages` is mounted read-only | Rebuild for its Dockerfile, Node/base image, `package.json`, or `package-lock.json`; recreate after dependency changes |

The frontend entrypoint runs `npm ci` when the mounted `package-lock.json` digest differs from the preserved `frontend_node_modules` volume. Shared `packages/` changes are visible through the mount, but frontend code still needs to be reloaded/rebuilt by Vite as applicable. Production differs: the frontend production image bakes both `frontend/` and `packages/contracts/` from the repository-root build context.

The safest recurring procedure is to rebuild both local application images after every accepted pull. This avoids having to decide whether a Dockerfile, gem, npm dependency, or base-image input changed. It does not rebuild PostgreSQL and does not delete volumes.

**Environment:** macOS Terminal
**Working directory:** repository root
**Effect:** validates configuration and rebuilds application images; preserves containers and volumes

```bash
docker compose -f compose.yml config --quiet
docker compose -f compose.yml build backend frontend
docker compose -f compose.yml images
```

For a known source-only change, a targeted build is sufficient: backend/worker dependency changes require `build backend`; frontend dependency changes require `build frontend`. A worker-only Ruby source change still uses the backend image and must recreate `worker`.

These Compose commands are not interchangeable:

| Command | What it does | What it does not do |
|---|---|---|
| `docker compose build` | Builds images declared with `build:` | Does not start or recreate containers |
| `docker compose up -d --build` | Builds first, then starts and recreates services whose image/config changed | Does not guarantee recreation when Compose sees no change |
| `docker compose up -d --force-recreate` | Recreates selected containers even when Compose sees no change | Reuses the existing image unless it was built/pulled first |
| `docker compose restart` | Stops and starts existing containers | Does not rebuild, pull, or replace baked code |
| `docker compose down` | Removes project containers and networks | Keeps named volumes unless `--volumes`/`-v` is added |
| `docker compose down -v` | Removes project containers, networks, and named volumes | **Destructive:** can permanently delete the Development database and npm dependency volume |

Recreating a container from an old image still runs old baked code. Never use `down -v`, `docker volume prune`, `docker system prune -a`, `db:drop`, or `db:reset` for a routine update or ordinary troubleshooting.

### 3. Database migration

Development startup does not automatically run migrations. Start PostgreSQL, inspect status, apply pending migrations, then inspect status again.

**Environment:** macOS Terminal
**Working directory:** repository root
**Effect:** starts the existing Development database and may apply forward schema migrations; preserves existing data

```bash
docker compose -f compose.yml up -d database
docker compose -f compose.yml ps database
docker compose -f compose.yml exec -T database pg_isready -U postgres -d after_four_development
docker compose -f compose.yml run --rm backend bin/rails db:migrate:status
docker compose -f compose.yml run --rm backend bin/rails db:migrate
docker compose -f compose.yml run --rm backend bin/rails db:migrate:status
```

`db:migrate` applies only pending migrations; it does not seed or reset the database. Every status row must be `up`. A nonzero exit, exception, `down` row after the run, or database log error is a migration failure. Stop the application update, preserve output and data, and diagnose the specific migration. Never assume that a down migration or data deletion is safe.

### 4. Recreate application services

After the images and migrations are current, recreate only the application containers. PostgreSQL is deliberately excluded.

**Environment:** macOS Terminal
**Working directory:** repository root
**Effect:** replaces `backend`, `worker`, and `frontend`; preserves both named volumes

```bash
docker compose -f compose.yml up -d --force-recreate backend worker frontend
docker compose -f compose.yml ps
```

### 5. Acceptance and release verification

Check status, bounded logs, database identity, and worker heartbeats.

**Environment:** macOS Terminal
**Working directory:** repository root
**Effect:** read-only diagnostics

```bash
docker compose -f compose.yml ps
docker compose -f compose.yml images
docker compose -f compose.yml logs --no-color --tail 100 database backend worker frontend
docker compose -f compose.yml exec -T database pg_isready -U postgres -d after_four_development
docker compose -f compose.yml exec -T database psql -U postgres -d after_four_development -P pager=off -c 'SELECT current_database(), current_user, version();'
docker compose -f compose.yml exec -T database psql -U postgres -d after_four_development -P pager=off -c 'SELECT kind, name, last_heartbeat_at FROM public.solid_queue_processes ORDER BY kind, name;'
```

`database`, `backend`, and `frontend` must become healthy. Development `worker` has no Compose health check; current `Dispatcher`, `Scheduler`, `Supervisor(fork)`, and `Worker` heartbeats are its runtime evidence.

Check application connectivity using configured ports if `.env` overrides the defaults.

**Environment:** macOS Terminal
**Working directory:** repository root
**Effect:** read-only HTTP probes

```bash
curl --fail --silent --show-error http://127.0.0.1:3000/health/live
curl --fail --silent --show-error http://127.0.0.1:3000/health/ready
curl --fail --silent --show-error --output /dev/null --write-out 'status=%{http_code} content_type=%{content_type}\n' http://127.0.0.1:5173/
curl --silent --show-error --write-out '\nstatus=%{http_code} content_type=%{content_type}\n' http://127.0.0.1:5173/api/v1/auth/session
```

The health endpoints and frontend root must return `200`. The signed-out session request should return JSON with `401`; that is expected authentication enforcement, not a failed deployment. An HTML `403 Blocked hosts`, connection failure, or non-JSON proxy response indicates a configuration or routing problem.

Record the source SHA and image IDs. The Development images do not embed a Git commit label, so the auditable association is the SHA recorded immediately before the build plus the resulting image IDs.

**Environment:** macOS Terminal
**Working directory:** repository root
**Effect:** read-only release evidence

```bash
git rev-parse HEAD
docker image inspect after-four-backend:development after-four-frontend:development --format '{{.Id}} created={{.Created}} tags={{json .RepoTags}}'
docker compose -f compose.yml ps -q backend
docker compose -f compose.yml ps -q worker
docker compose -f compose.yml ps -q frontend
docker compose -f compose.yml images
```

### 6. Development troubleshooting

| Symptom | Safe diagnostics and response |
|---|---|
| Build failure | Run `docker compose -f compose.yml build --progress=plain backend` or `frontend`; inspect the first error, network/proxy access, and `docker system df`. Do not add credentials to a Dockerfile. |
| Container startup failure | Use `docker compose -f compose.yml ps -a` and `docker compose -f compose.yml logs --no-color --tail 200 <service>`; correct the cause, rebuild if needed, and recreate only the affected application service. |
| Migration failure | Preserve migration output and database logs; re-run `db:migrate:status` after correcting the reviewed cause. Do not reset the database or fabricate/delete rows. |
| Stale frontend assets | Confirm the SHA, rebuild `frontend`, then force-recreate `frontend`; inspect its entrypoint/npm output. A browser hard refresh may clear client cache but cannot repair an old container image. |
| Old backend/worker code | Confirm the SHA, rebuild `backend`, and force-recreate both `backend` and `worker`; `restart` alone cannot update baked gems or OS packages. |
| Docker unavailable | Check Docker Desktop, `docker context show`, `docker version`, and available disk. Do not factory-reset Docker because the daemon is temporarily unavailable. |
| Port conflict | Run `lsof -nP -iTCP:5173 -sTCP:LISTEN`, and repeat for `3000` and `55432`; stop the known conflicting process or choose unused loopback ports in `.env`. |
| PostgreSQL unhealthy | Inspect `ps database`, database logs, disk space, and the labeled volume. Preserve `after_four_postgres`; plan an explicit dump/restore or version repair if needed. |

## Production on Windows 11

Production uses Windows 11 Education, Docker Desktop with WSL2, an Intel Core i5-10400, and approved `linux/amd64` images. Verify the actual Docker/WSL architecture every release; hardware naming alone is not proof. Run Compose only from `C:\AfterFour` with its released `compose.yml`, never the repository-root Development file.

Platform Root is reachable only over HTTPS from an approved computer on the same internal LAN as the Production server. No public, VPN, Tailscale, remote-network, or fallback Root route is authorized. The private edge binds the exact static LAN address and enforces the exact approved client LAN CIDR; it must never bind every interface or a routed remote-access range.

### Recurring Production checklist

1. Confirm deployment authorization, approved release SHA, recovery owner, maintenance window, and the current release record.
2. Verify Windows, WSL2, Docker, disk, runtime root, clean release bundle, secrets, volumes, networks, and current service health.
3. On the MacBook, verify the approved source SHA and manually build the application images for `linux/amd64`; complete review/scanning and produce immutable references or a checksummed archive.
4. Copy the reviewed `deploy/windows` bundle without overwriting `.env`, `secrets/`, or `state/`; verify its release manifest/checksums.
5. Pull or load every changed exact image reference manually and compare image IDs/platforms with release evidence.
6. Validate Compose with the required profiles/overlay only.
7. Create and verify the encrypted off-host backup. Stop if it fails.
8. Inspect migration status; run the one-shot migration, privilege `apply`, and final privilege `check` when the release contains migrations.
9. Force-recreate only services whose approved image changed.
10. Verify containers, image IDs, database/Redis, worker, both ingress planes, authentication, critical POS workflows, logs, and the release record.
11. Keep the previous application image references and recovery record until the observation window closes.

### 1. Distinguish an update from first installation

This section assumes `C:\AfterFour`, `.env`, protected secret files, initialized `postgres_data`, database roles, and the base stack already exist. Do not rerun `initialize-secrets.ps1`, database role `bootstrap`, or `configure-database-role-passwords.ps1` during a recurring release. Those are one-time installation operations and refuse overwrites for good reason. Use the [Windows first-build guide](docs/deployment/windows/after_four_windows_production_first_build.md) for a new host or empty database.

### 2. Host and runtime pre-check

**Environment:** Windows PowerShell, named Production operator
**Working directory:** `C:\AfterFour`
**Effect:** read-only host/runtime inventory

```powershell
Set-Location C:\AfterFour
Get-ComputerInfo | Select-Object WindowsProductName,WindowsEditionId,WindowsVersion,OsBuildNumber,OsArchitecture
Get-CimInstance Win32_Processor | Select-Object Name,Architecture,NumberOfCores,NumberOfLogicalProcessors,VirtualizationFirmwareEnabled,SecondLevelAddressTranslationExtensions
Get-Volume | Select-Object DriveLetter,FileSystem,HealthStatus,Size,SizeRemaining
wsl.exe --status
wsl.exe --version
wsl.exe --list --verbose
docker version
docker info --format '{{.OSType}}/{{.Architecture}} server={{.ServerVersion}} CPUs={{.NCPU}} memory={{.MemTotal}}'
docker compose version
docker compose --env-file .env -f compose.yml ps
docker compose --env-file .env -f compose.yml images
docker compose ls
docker volume ls --filter label=com.docker.compose.volume=postgres_data
docker system df
```

Docker must report a Linux engine on the approved architecture. Stop on unhealthy storage, insufficient free space, an unexpected Compose project, or an unavailable database. Confirm `postgres_data` exists before any operation that assumes existing Production data.

The Windows runtime is not a Git checkout, so there is no safe Production-host `git pull` step. In the MacBook source worktree used to create the release, record the approved SHA and require a clean tree.

**Environment:** macOS Terminal
**Working directory:** isolated release source worktree
**Effect:** read-only release-source verification

```bash
git status --short --branch
git rev-parse HEAD
git log -1 --oneline --decorate
git branch --contains HEAD
```

The SHA must equal the separately approved release SHA. Because `origin/production` does not currently exist, stop if the release process requires branch verification; do not substitute `development` on the Production server.

After verifying the external release manifest and checksums, update only the runtime-bundle files. Preserve host-owned `.env`, `secrets/`, `state/`, backups, and live Cloudflare configuration.

**Environment:** Windows PowerShell
**Working directory:** `C:\AfterFour`
**Effect:** replaces reviewed runtime configuration/templates/scripts; deliberately does not touch live configuration, secrets, or state

```powershell
$BundleRoot = '<VERIFIED_RELEASE_BUNDLE>\deploy\windows'
Copy-Item "$BundleRoot\compose.yml" 'C:\AfterFour\compose.yml' -Force
Copy-Item "$BundleRoot\compose.email.yml" 'C:\AfterFour\compose.email.yml' -Force
Copy-Item "$BundleRoot\.env.example" 'C:\AfterFour\.env.example' -Force
Copy-Item "$BundleRoot\config\cloudflared.example.yml" 'C:\AfterFour\config\cloudflared.example.yml' -Force
Copy-Item "$BundleRoot\scripts\*" 'C:\AfterFour\scripts' -Force
Copy-Item "$BundleRoot\secrets\README.md" 'C:\AfterFour\secrets\README.md' -Force
Get-FileHash C:\AfterFour\compose.yml -Algorithm SHA256
```

Compare the resulting tracked-file hashes with the approved release manifest. Stop if the bundle contains unexpected paths or a hash differs. Do not use a broad mirror/delete operation against `C:\AfterFour`.

### 3. Configuration and secret preflight

Do not display secret contents. `.env` holds configuration and image references; sensitive values are file-backed under `C:\AfterFour\secrets`. Root PIN and human recovery material must follow their existing separate offline custody rules. In particular, the PIN Reset Key and TOTP Recovery Key are not copied into `.env`, Git, GitHub, the MacBook, command history, or a combined host vault; only their verifier keys are mounted from the Windows secret directory.

**Environment:** Windows PowerShell
**Working directory:** `C:\AfterFour`
**Effect:** read-only placeholder, ACL, file-presence, and Compose validation

```powershell
Select-String -Path .env -Pattern 'REPLACE|example\.invalid'
icacls.exe C:\AfterFour
icacls.exe C:\AfterFour\secrets
Get-ChildItem C:\AfterFour\secrets -File | Select-Object Name,Length,LastWriteTime
docker compose --env-file .env -f compose.yml config --quiet
docker compose --env-file .env -f compose.yml config --services
```

`Select-String` must return no matches. Confirm all secret filenames declared in `compose.yml` for the selected services/profile exist, are non-empty, and are accessible only to the named operator and SYSTEM. Do not use `Get-Content` on secret files. Add `-f compose.email.yml` only when email delivery has separate activation approval. Add `--profile public-ingress` only when public ingress is already authorized. Never render all profiles indiscriminately.

### 4. Build and supply the approved images

Production Compose cannot build images. The currently supported manual application build runs on the MacBook using the Production Dockerfiles and repository-root frontend context.

**Environment:** macOS Terminal
**Working directory:** clean source worktree at the approved release SHA
**Effect:** builds and loads local `linux/amd64` application images on the MacBook; does not deploy

```bash
docker buildx build --platform linux/amd64 --file backend/Dockerfile.production --tag after-four-backend:<RELEASE_SHA> --load backend
docker buildx build --platform linux/amd64 --file frontend/Dockerfile.production --tag after-four-frontend:<RELEASE_SHA> --load .
docker image inspect after-four-backend:<RELEASE_SHA> after-four-frontend:<RELEASE_SHA>
```

Replace `<RELEASE_SHA>` with the exact approved SHA; it is a placeholder, not a proposed tag. Complete the repository release checks, current vulnerability scan, SBOM/provenance review, and image approval before distribution. GHCR automation is not implemented. If using a registry, manually push through the separately approved registry process and record the resulting immutable `RepoDigest` references. If using the offline path, follow the checksummed `docker save` procedure in the [MacBook build and Windows release runbook](docs/development/after_four_macbook_build_and_windows_release_runbook.md).

With registry distribution, explicitly pull the exact five `.env` references that changed. `docker compose pull`/`up` will not do this because `pull_policy: never` is set.

**Environment:** Windows PowerShell
**Working directory:** `C:\AfterFour`
**Effect:** downloads approved immutable images; does not recreate containers

```powershell
docker pull '<AF_BACKEND_IMAGE>'
docker pull '<AF_FRONTEND_IMAGE>'
docker pull '<AF_POSTGRES_IMAGE>'
docker pull '<AF_REDIS_IMAGE>'
docker pull '<AF_CLOUDFLARED_IMAGE>'
docker image inspect '<AF_BACKEND_IMAGE>' '<AF_FRONTEND_IMAGE>' '<AF_POSTGRES_IMAGE>' '<AF_REDIS_IMAGE>' '<AF_CLOUDFLARED_IMAGE>'
```

Replace each placeholder with the exact non-secret reference already approved for `.env`; do not invent or reuse a mutable tag. Pull unchanged infrastructure images only when their approved reference changes. Compare OS/architecture, image ID, and digest to the release record.

For offline distribution, verify the approved checksums before loading, then inspect every exact loaded tag.

**Environment:** Windows PowerShell
**Working directory:** `C:\AfterFour`
**Effect:** imports approved images; does not recreate containers

```powershell
Get-FileHash '<TRANSFER_DIR>\after-four-images-<RELEASE_SHA>.tar' -Algorithm SHA256
Get-FileHash '<TRANSFER_DIR>\after-four-images-<RELEASE_SHA>.manifest' -Algorithm SHA256
docker load --input '<TRANSFER_DIR>\after-four-images-<RELEASE_SHA>.tar'
docker image inspect 'after-four-backend:<RELEASE_SHA>' 'after-four-frontend:<RELEASE_SHA>' 'after-four-postgres:<RELEASE_SHA>' 'after-four-redis:<RELEASE_SHA>' 'after-four-cloudflared:<RELEASE_SHA>'
```

Compare both hashes and all five image IDs/platforms with the signed manifest, then set `.env` to those exact unique tags. A loaded archive may not have registry digests; do not claim that a local tag is a digest.

### 5. Mandatory backup

Create a backup immediately before an approved migration or application release. The implemented script streams a custom-format dump through `age`, records checksums and a redacted manifest under `C:\AfterFour\state\backups`, copies the encrypted artifacts to the approved off-host restic repository, records snapshot JSON, and runs a sampled `restic check`. It never retains a plaintext dump.

First enter the named WSL2 distribution and set only the approved repository and protected password-file path; do not put the password itself in a command.

**Environment:** WSL2 Bash on the Windows Production host
**Working directory:** `/mnt/c/AfterFour`
**Effect:** creates an encrypted local artifact and off-host restic snapshot; reads Production through the dedicated backup role

```bash
cd /mnt/c/AfterFour
export AF_RUNTIME_ROOT=/mnt/c/AfterFour
export RESTIC_REPOSITORY='<approved-off-host-restic-repository>'
export RESTIC_PASSWORD_FILE='<protected-restic-password-file>'
bash ./scripts/backup.sh
```

Success requires exit status zero and printed paths for a non-empty `.dump.age`, `.sha256`, `.manifest`, manifest checksum, and `.restic-snapshot.json`. Verify the exact paths printed by the script.

**Environment:** WSL2 Bash on the Windows Production host
**Working directory:** `/mnt/c/AfterFour`
**Effect:** read-only integrity/evidence verification

```bash
sha256sum --check state/backups/<BACKUP_FILE>.dump.age.sha256
sha256sum --check state/backups/<BACKUP_FILE>.dump.age.manifest.sha256
test -s state/backups/<BACKUP_FILE>.dump.age.restic-snapshot.json
restic snapshots --latest 1 --tag after-four-postgresql
```

Use the actual timestamped basename from script output. If the script, encryption, checksum, upload, snapshot evidence, or sampled repository check fails, stop the deployment. Preserve the failure evidence and follow the [Backup and Disaster Recovery runbook](docs/development/after_four_backup_disaster_recovery_runbook.md). A successful upload alone is not restore proof.

### 6. Migration and privilege reconciliation

Normal Production startup never runs migrations. Before changing schema, confirm the approved migration plan, maintenance/write-drain requirement, current backup, sufficient disk/connections, and application compatibility. Inspect status using the candidate backend image already referenced by `.env`.

**Environment:** Windows PowerShell
**Working directory:** `C:\AfterFour`
**Effect:** the first command is read-only; subsequent commands apply forward migrations and database grants

```powershell
docker compose --env-file .env -f compose.yml --profile operations run --rm migration bin/rails db:migrate:status
docker compose --env-file .env -f compose.yml --profile operations run --rm migration
docker compose --env-file .env -f compose.yml --profile operations run --rm provisioning script/postgresql_security_provision apply
docker compose --env-file .env -f compose.yml --profile operations run --rm provisioning
docker compose --env-file .env -f compose.yml --profile operations run --rm migration bin/rails db:migrate:status
```

Run the mutating commands only when migrations are included and authorized. `migration` uses the dedicated migration credential and object-owner role. The provisioning `apply` grants new objects to the least-privilege roles; the final default `check` must succeed. Stop on any nonzero exit, exception, remaining unexpected `down` row, grant mismatch, lock timeout, or database error. Do not run `db:prepare`, `db:reset`, a down migration, or role `bootstrap` during an update. Database rollback is not assumed safe; prefer reviewed forward repair or the explicit DR decision process.

### 7. Recreate only changed services

The backend image is shared by `backend`, `authentication`, `worker`, `migration`, and `provisioning`. A changed backend release therefore requires all three long-running Rails services to be recreated. The frontend image is shared by `public_edge` and `private_root_edge`, so a changed frontend release requires both edges to be recreated.

For the normal full application release, recreate the five application services while leaving PostgreSQL and security Redis running.

**Environment:** Windows PowerShell
**Working directory:** `C:\AfterFour`
**Effect:** replaces application containers from the exact `.env` images; preserves Production volumes

```powershell
docker compose --env-file .env -f compose.yml up -d --force-recreate backend authentication worker public_edge private_root_edge
docker compose --env-file .env -f compose.yml ps
```

For a verified backend-only release, select `backend authentication worker`. For a verified frontend-only release, select `public_edge private_root_edge`. If an approved PostgreSQL, Redis, or cloudflared reference changes, treat it as a separate infrastructure change with its own compatibility and recovery plan; do not fold it into an application update casually. If public ingress is already active and cloudflared itself is unchanged, it does not need recreation.

### 8. Production acceptance

Container startup is only the first check. A successful deployment also requires correct image identity, health, data access, ingress isolation, authentication, worker progress, and critical workflows.

**Environment:** Windows PowerShell
**Working directory:** `C:\AfterFour`
**Effect:** read-only runtime evidence

```powershell
docker compose --env-file .env -f compose.yml config --quiet
docker compose --env-file .env -f compose.yml ps
docker compose --env-file .env -f compose.yml images
docker compose --env-file .env -f compose.yml logs --no-color --tail 100 backend authentication worker public_edge private_root_edge database security_rate_limit
docker compose --env-file .env -f compose.yml exec -T database sh -ec 'pg_isready -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
docker compose --env-file .env -f compose.yml exec -T security_rate_limit sh -ec 'REDISCLI_AUTH="$(cat /run/secrets/security_redis_password)" redis-cli ping'
docker compose --env-file .env -f compose.yml exec -T worker bin/container-entrypoint bin/rails runner script/solid_queue_healthcheck
docker stats --no-stream
Get-NetTCPConnection -State Listen
```

Confirm in order:

1. `database`, `security_rate_limit`, `backend`, `authentication`, `worker`, `public_edge`, and `private_root_edge` are healthy or stable. One-shot operations have exited successfully rather than remaining active.
2. `docker compose images` matches the approved release image IDs/references. Record the approved release SHA beside those immutable references; images do not provide a repository checkout on Windows.
3. Final migration status and provisioning check match the release. PostgreSQL and Redis remain internal; Rails and `public_edge` have no host-published port; only `private_root_edge` maps `${AF_PRIVATE_ROOT_LAN_BIND_ADDRESS}:8443` (or the approved `AF_PRIVATE_ROOT_EDGE_PORT`) on the server's exact static LAN address.
4. Backend readiness succeeds through the configured public edge path. The private edge's `/health/private-edge` endpoint listens on container port `8081` only and is checked by Docker health status. The user-facing Root endpoint is the separately configured HTTPS private hostname on the exact static LAN address. Public `/health/edge`, `/health/live`, and `/health/ready` are checked through the authorized public tunnel when active.
5. A signed-out session request returns the expected JSON `401`. That proves the route reached the application and authentication is required; it is not a deployment error.
6. Business sign-in and a separately authorized test account work; Platform Root sign-in works only from an approved computer on the same internal LAN. Public Root paths, off-LAN Root access, and private business paths remain `404`/unreachable as designed.
7. Solid Queue worker health remains current and no stale leases or unexpected retry storm appears.
8. PostgreSQL and security Redis health checks pass, with no authentication, connection-pool, grant, or disk error in logs.
9. Exercise the approved critical POS smoke path without inventing Production data: authentication, Branch scope, menu/quote, approved Order flow, Preparation visibility, and the release-specific workflows named in the change record.
10. Review logs for new exceptions, authorization regressions, failed jobs, migration errors, repeated restarts, and secret leakage. Keep email/provider delivery disabled unless separately approved.
11. Preserve the release SHA, bundle checksum, image references/IDs, migration head, privilege-check result, backup ID, acceptance results, and observation-window owner.

When public ingress is active, run these probes from an allowed client. They read only the non-secret origin values from `.env`.

**Environment:** Windows PowerShell on an allowed Production operator client
**Working directory:** `C:\AfterFour`
**Effect:** read-only public/private HTTP acceptance probes

```powershell
$PublicOrigin = ((Select-String -Path .env -Pattern '^AF_PUBLIC_APPLICATION_ORIGIN=').Line -split '=', 2)[1].Trim()
$PrivateRootOrigin = ((Select-String -Path .env -Pattern '^AF_PRIVATE_ROOT_ORIGIN=').Line -split '=', 2)[1].Trim()
curl.exe --fail --silent --show-error "$PublicOrigin/health/edge"
curl.exe --fail --silent --show-error "$PublicOrigin/health/live"
curl.exe --fail --silent --show-error "$PublicOrigin/health/ready"
curl.exe --silent --show-error --output NUL --write-out "public_session=%{http_code}`n" "$PublicOrigin/api/v1/auth/session"
curl.exe --silent --show-error --output NUL --write-out "public_root=%{http_code}`n" "$PublicOrigin/api/v1/platform/root/session"
curl.exe --silent --show-error --output NUL --write-out "private_root_session=%{http_code}`n" "$PrivateRootOrigin/api/v1/platform/root/session"
curl.exe --silent --show-error --output NUL --write-out "private_business_session=%{http_code}`n" "$PrivateRootOrigin/api/v1/auth/session"
```

Expected signed-out results are public business session `401`, public Root `404`, private Root session `401`, and private business session `404`. A `401` is successful routing plus required authentication, not a failed deployment. Run the private probes from an approved computer on the same internal LAN. Also run the documented off-LAN negative probe; off-LAN failure is required.

If public ingress is already authorized, verify it without changing its configuration.

**Environment:** Windows PowerShell
**Working directory:** `C:\AfterFour`
**Effect:** read-only profile status

```powershell
docker compose --env-file .env -f compose.yml --profile public-ingress ps
docker compose --env-file .env -f compose.yml --profile public-ingress logs --no-color --tail 100 public_edge cloudflared
```

### 9. Production failure and recovery

| Failure | Required response |
|---|---|
| Compose validation fails | Do not start or recreate anything. Restore the reviewed runtime bundle/configuration; never remove required-variable guards. |
| Image build, pull, load, digest, or architecture check fails | Keep current containers running. Correct the release artifact or registry access; never retag an unverified image as the approved release. |
| Backup fails | Stop the deployment. Preserve error/evidence and restore backup capability before migration or recreation. |
| Migration or provisioning fails | Stop application rollout and writes as required by the incident plan. Preserve logs and the database. Use reviewed forward repair or explicit DR; do not assume a down migration or restore is safe. |
| Container cannot start | Inspect `ps -a` and bounded service logs. Confirm secrets, exact image platform, health dependencies, and read-only filesystem/tmpfs requirements; recreate only after correcting the cause. |
| Health or application checks fail | Do not declare success because containers are running. Keep public/provider activation disabled, inspect the failing plane/service, and decide compatible application rollback versus forward repair. |
| Application unavailable after deployment | Activate the incident/change owner, preserve logs and current data, and compare old/new image references. An application-image rollback is allowed only when the current schema is compatible. |
| Database restoration considered | Follow the DR runbook with explicit restore approval. Restore into the isolated `recovery` profile first; never automatically overwrite or delete live Production data. |

Application rollback means recreating application containers from the previously recorded immutable image references after proving schema compatibility. Database restoration is a separate, destructive recovery decision involving recovery-point loss, isolated verification, and approval. Never combine the two casually.

Do not use `docker compose down -v`, `docker volume prune`, `docker system prune -a`, or delete `postgres_data`. Ordinary `down` preserves named volumes, but routine application updates do not require it.

## Related authoritative procedures

- [Local Docker first build](docs/development/after_four_local_docker_first_build.md)
- [Windows 11 Production first build](docs/deployment/windows/after_four_windows_production_first_build.md)
- [MacBook build and Windows release](docs/development/after_four_macbook_build_and_windows_release_runbook.md)
- [Backup and Disaster Recovery](docs/development/after_four_backup_disaster_recovery_runbook.md)
- [Same-LAN public/private ingress (stable historical filename)](docs/development/after_four_public_private_ingress_and_vpn_runbook.md)
- [Production Deployment Checklist](docs/development/after_four_production_deployment_checklist.md)
- [Platform Root Windows physical recovery](docs/development/after_four_platform_root_windows_physical_recovery_runbook.md)

## Verification boundary

This runbook was reconciled against the repository configuration and existing operational documentation. Its Windows commands have not been executed on the Windows 11 Production host. The repository still records Windows runtime, ACL, backup/restore, reboot recovery, ingress, and physical recovery as pending real-host validation. Do not represent static review as a successful Production deployment test.
