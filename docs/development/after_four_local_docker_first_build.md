# AFTER FOUR local Docker first build — macOS

**Document status:** ACTIVE
**Applies to:** local Development on macOS with the repository-root `compose.yml`
**Last runtime verification:** 2026-12-15 (Asia/Tokyo)

This is the authoritative local first-build guide. It builds and runs the Development stack only. Never substitute `deploy/windows/compose.yml`, Production secrets, or Production credentials.

## 1. What this workflow preserves

The root Compose project runs PostgreSQL, Rails, Solid Queue, and Vite. Its two named volumes have different purposes:

| Volume | Contents | Normal rebuild behavior |
|---|---|---|
| `after_four_postgres` | PostgreSQL Development data | Preserved when images or containers are rebuilt |
| `frontend_node_modules` | npm dependencies keyed by `package-lock.json` | Preserved; the frontend entrypoint refreshes it when the lockfile digest changes |

The Compose project name normally comes from the checkout directory, so Docker's fully qualified volume names vary between checkouts. `docker compose build`, `up`, `restart`, `stop`, and `down` do not remove these volumes. A new empty PostgreSQL volume is a true database initialization; recreating containers while an existing volume is attached is not.

## 2. Prerequisites

- A supported, updated macOS release and Docker Desktop running the Linux container engine.
- Git and a repository checkout.
- Docker Compose v2, invoked as `docker compose`.
- Loopback ports `5173`, `3000`, and `55432`, or unused alternatives configured in `.env`.
- Network access on the first uncached build to retrieve Docker base images and Ruby, Debian, and npm dependencies.

The container workflow does not require host Ruby, Bundler, Node, npm, or PostgreSQL. The 2026-12-15 clean-volume verification succeeded with Docker Desktop Engine 29.8.0, 6 CPUs, and about 8.3 GB assigned to Docker. These are observations, not repository-enforced minimums. Size Docker Desktop from measured build and runtime use; investigate memory pressure or disk exhaustion instead of assuming a smaller allocation is sufficient.

From the repository root, verify the host before creating anything:

```bash
git status --short
docker context show
docker version
docker compose version
docker info --format '{{.OSType}}/{{.Architecture}} CPUs={{.NCPU}} Memory={{.MemTotal}}'
docker compose ls
```

The Docker server must respond, and `OSType` must be `linux`. If the active context is unexpected, stop and select the intended local Docker Desktop context before continuing.

## 3. Local configuration

Create the ignored local environment file once:

```bash
cp .env.example .env
```

The template contains only variables supported by the root Compose file:

```dotenv
FRONTEND_PORT=5173
BACKEND_PORT=3000
POSTGRES_PORT=55432
PLATFORM_ROOT_DEV_SINGLE_FACTOR_ENABLED=false
# AFTER_FOUR_BANK_BENEFICIARY_ENCRYPTION_KEY=<base64-32-byte-key>
```

- Change a port only to an unused loopback port.
- Keep `PLATFORM_ROOT_DEV_SINGLE_FACTOR_ENABLED=false` unless following the [Platform Root Development policy](after_four_platform_root_development_single_factor_policy.md).
- Set the beneficiary encryption key only when exercising Owner-managed bank configuration in Development.
- Do not put Production database URLs, application keys, API keys, recovery keys, or provider credentials in this file.
- `.env` is ignored by Git; confirm with `git check-ignore .env`. Never force-add it.

Development PostgreSQL credentials are the fixed container-only values in `compose.yml`. They are not Production credentials and must never be reused outside this local stack. There are no committed default application accounts or passwords.

## 4. First build and start

Run every command in this section from the repository root. All commands are host commands that invoke containers.

### 4.1 Validate and build images

```bash
docker compose -f compose.yml config --quiet
docker compose -f compose.yml build
```

Success creates `after-four-backend:development` and `after-four-frontend:development`. The build may reuse BuildKit cache even when those tagged images were deleted. A first uncached build takes longer and requires dependency-network access.

### 4.2 Start and verify PostgreSQL

```bash
docker compose -f compose.yml up -d database
docker compose -f compose.yml ps database
docker compose -f compose.yml exec -T database \
  pg_isready -U postgres -d after_four_development
```

Wait until Compose reports `database` as `healthy` and `pg_isready` reports that it accepts connections. On an empty named volume, the official PostgreSQL image initializes `after_four_development`. On an existing compatible volume, it reuses the existing database and data.

### 4.3 Apply migrations

```bash
docker compose -f compose.yml run --rm backend bin/rails db:migrate
docker compose -f compose.yml run --rm backend bin/rails db:migrate:status
```

`db:migrate` is repeatable: it applies only pending Development migrations. It does not reset or seed the database. Every row in `db:migrate:status` must be `up` before application acceptance.

Do not replace it with `db:prepare`; this repository isolates test-database creation through its disposable test runner.

### 4.4 Start the application

```bash
docker compose -f compose.yml up -d backend worker frontend
docker compose -f compose.yml ps
```

Expected services are `database`, `backend`, `worker`, and `frontend`. Database, backend, and frontend have Compose health checks. The Development worker has no Compose health check, so verify its Solid Queue heartbeat separately.

## 5. Acceptance checks

### 5.1 HTTP and frontend-to-backend connectivity

Use the configured ports if `.env` differs from the defaults:

```bash
curl --fail --silent --show-error http://127.0.0.1:3000/health/live
curl --fail --silent --show-error http://127.0.0.1:3000/health/ready
curl --fail --silent --show-error --output /dev/null \
  --write-out 'status=%{http_code} content_type=%{content_type}\n' \
  http://127.0.0.1:5173/
curl --silent --show-error \
  --write-out '\nstatus=%{http_code} content_type=%{content_type}\n' \
  http://127.0.0.1:5173/api/v1/auth/session
```

The two health endpoints and frontend root must return HTTP `200`. The final unauthenticated session request must reach Rails through Vite and return JSON with HTTP `401`; an HTML `403 Blocked hosts` response or connection failure means the proxy is not working.

Open <http://localhost:5173> in a browser. Useful routes include `/sign-in`, `/owner/sign-in`, `/platform/sign-in`, `/dashboard`, and `/pos`. No default credentials are created by this workflow.

### 5.2 Database, migrations, and worker

```bash
docker compose -f compose.yml exec -T database \
  psql -U postgres -d after_four_development -P pager=off \
  -c 'SELECT current_database(), current_user, version();'

docker compose -f compose.yml run --rm backend bin/rails db:migrate:status

docker compose -f compose.yml exec -T database \
  psql -U postgres -d after_four_development -P pager=off \
  -c 'SELECT kind, name, last_heartbeat_at FROM public.solid_queue_processes ORDER BY kind, name;'
```

A running Development worker normally records current `Dispatcher`, `Scheduler`, `Supervisor(fork)`, and `Worker` heartbeats. Re-run the query after several seconds if startup is still settling.

### 5.3 Logs, ports, and framework loading

```bash
docker compose -f compose.yml ps
docker compose -f compose.yml port database 5432
docker compose -f compose.yml port backend 3000
docker compose -f compose.yml port frontend 5173
docker compose -f compose.yml logs --no-color --tail 100 database backend worker frontend
docker compose -f compose.yml exec -T backend bin/rails zeitwerk:check
```

The default bindings are `127.0.0.1:55432`, `127.0.0.1:3000`, and `127.0.0.1:5173`. Look for current unhandled exceptions, restart loops, migration errors, or failed dependency installation. Expected unauthenticated `401` responses and the normal PostgreSQL init/start sequence are not application failures.

## 6. Normal Development operations

Start an already built stack and wait on its dependency health:

```bash
docker compose -f compose.yml up -d
```

Rebuild after Dockerfile, `Gemfile.lock`, or `package-lock.json` changes:

```bash
docker compose -f compose.yml build backend frontend
docker compose -f compose.yml up -d backend worker frontend
```

Restart processes without rebuilding images or deleting data:

```bash
docker compose -f compose.yml restart backend worker frontend
```

Stop containers but keep them:

```bash
docker compose -f compose.yml stop
```

Remove the project's containers and network while preserving both named volumes:

```bash
docker compose -f compose.yml down
```

Re-run `db:migrate` after pulling migrations. None of these commands initializes accounts, provisions Production roles, or enables public ingress.

## 7. Database state and failure handling

| Situation | Expected behavior | Safe action |
|---|---|---|
| Existing compatible PostgreSQL volume | Existing data is reused | Start database, run `db:migrate`, inspect health |
| New empty volume | PostgreSQL creates the Development database | Run the first-build sequence and all migrations |
| Pending migrations | Backend readiness or requests may fail | Stop writers if needed; run `db:migrate`, then verify status |
| Container/image recreated | Named database volume remains attached | Verify with `docker volume inspect`; do not initialize again |
| Initialization or migration fails | Volume and logs remain evidence | Capture `ps`, logs, migration status, disk state; fix the cause and retry |
| Old volume is engine-incompatible | PostgreSQL may refuse startup | Preserve it; do not delete it. Plan an explicit dump/restore or approved upgrade |

Before diagnosing a volume, resolve it by Compose labels instead of guessing its generated name:

```bash
docker volume ls --filter label=com.docker.compose.project \
  --filter label=com.docker.compose.volume=after_four_postgres
docker compose -f compose.yml logs --no-color --tail 200 database
docker system df
```

## 8. Intentional local data reset — destructive

This operation is never part of first start, normal shutdown, rebuild, or troubleshooting. It permanently removes the selected Development database volume. It is appropriate only when the Owner explicitly wants to discard all local data and the exact Compose project/volume has been verified.

1. Export anything that must survive.
2. Record `docker compose ls`, `docker compose ps -a`, and the labeled volume from the command above.
3. Stop the project with `docker compose -f compose.yml down`.
4. Run `docker volume inspect <verified-project>_after_four_postgres` and verify its Compose project and volume labels.
5. Obtain confirmation naming that exact volume.
6. Remove only that exact volume with `docker volume rm <verified-project>_after_four_postgres`.
7. Repeat sections 4 and 5 to initialize and migrate the empty database.

Do not use `docker compose down -v`, `docker volume prune`, `docker system prune -a`, `db:drop`, or `db:reset` as a shortcut.

## 9. Troubleshooting

| Symptom | Diagnostics | Resolution boundary |
|---|---|---|
| Docker daemon unavailable | `docker context show`; `docker version`; Docker Desktop status | Start Docker Desktop or select the intended context; do not reinstall or reset data blindly |
| Port already allocated | `lsof -nP -iTCP:5173 -sTCP:LISTEN` and repeat for `3000`, `55432` | Stop the known conflicting process or set unused ports in `.env` |
| Build/dependency download fails | `docker compose build --progress=plain <service>`; check DNS/proxy/free disk | Restore network/registry access; do not add secrets to Dockerfiles |
| PostgreSQL not healthy | `docker compose ps database`; database logs; `docker system df` | Preserve the volume; correct disk, permissions, or version problem |
| Migration fails | migration output; `db:migrate:status`; database logs | Fix the specific migration/environment failure; never fabricate or delete rows to force success |
| Backend/frontend unhealthy | `docker compose ps`; bounded service logs; direct health curls | Rebuild the affected image if its dependencies changed, then recreate only that service |
| Frontend cannot reach backend | direct backend health; Vite `/api/v1/auth/session`; backend log | Expect JSON `401` when signed out; HTML `403` indicates host authorization or proxy configuration regression |
| Worker appears idle | `docker compose ps worker`; worker logs; Solid Queue query | Confirm fresh heartbeats before assuming a silent worker is stopped |
| Environment error | `docker compose config`; compare `.env` with `.env.example` | Use only supported variables and non-Production local values |
| Stale container/image | `docker compose images`; `docker compose ps -a` | `docker compose build <service>` then `docker compose up -d <service>`; keep volumes |
| Suspected volume incompatibility | database logs; image/volume inspection; backup availability | Preserve and migrate/restore deliberately; do not delete the only copy |

For test commands after the runtime is healthy, use [Testing Standards](after_four_testing_standards.md) and [Playwright Setup](../testing/playwright-setup.md).
