# AFTER FOUR MacBook Build and Windows Release Runbook

**Document status:** ACTIVE
**Operational state:** Commands prepared; registry/import and Windows execution unverified
**Last verified:** 2026-12-14 (Asia/Tokyo)

## 1. Build contract

The MacBook is the build machine. The Windows café PC runs reviewed Linux images through Docker Desktop/WSL2 and does not clone the source or install Ruby, Node, compilers or test dependencies.

Before building, record the release SHA, clean worktree, Docker/Buildx versions, Windows CPU architecture from the hardware preflight, all five base/release image references and target platform. Do not assume Intel/AMD64 from the phrase “Intel Core i5”; verify `Architecture`/`Name` on the actual PC. The one frontend image contains two independently compiled document roots (`public` and `private-root`); it does not serve one combined application graph in Production.

Read-only architecture discovery:

```bash
# MacBook host and Docker build capability
uname -m
docker version
docker info --format '{{.OSType}}/{{.Architecture}}'
docker buildx ls
docker buildx inspect --bootstrap
```

```powershell
# Windows host, Docker Linux engine and the exact WSL distribution
Get-CimInstance Win32_OperatingSystem | Select-Object OSArchitecture,Version,BuildNumber
Get-CimInstance Win32_Processor | Select-Object Name,Architecture
docker info --format '{{.OSType}}/{{.Architecture}}'
wsl.exe --list --verbose
wsl.exe -d <WSL_DISTRO> -- uname -m
```

Record the actual outputs in the release evidence; these commands have not been run on the café PC. `linux/amd64` is allowed only when the Windows Docker engine/WSL evidence and builder platform list support it.

For an AMD64 Windows host, the release operator may use:

```bash
docker buildx build --platform linux/amd64 --file backend/Dockerfile.production \
  --tag after-four-backend:<RELEASE_SHA> --load backend
docker buildx build --platform linux/amd64 --file frontend/Dockerfile.production \
  --tag after-four-frontend:<RELEASE_SHA> --load .
docker image inspect after-four-backend:<RELEASE_SHA> after-four-frontend:<RELEASE_SHA>
```

Use the actual verified platform if different. Run the repository test/topology proof, scan the images with the approved current scanner database, generate SBOM/provenance evidence, and sign/promote only after review.

## 2. Distribution

Preferred: push the backend/frontend release images to an approved private registry and record their registry `RepoDigest` values. Also resolve the reviewed PostgreSQL, Redis and cloudflared registry digests. Pin all five `AF_*_IMAGE` values by digest, grant the Windows runtime pull-only access, and never put registry credentials in `.env` or image layers. Pull and inspect every exact digest on Windows before Compose starts.

Offline fallback: after approval, export exact platform images and transfer them over an authenticated, checksummed channel:

```bash
release_sha='<RELEASE_SHA>'
postgres_ref='<REVIEWED_POSTGRES_REFERENCE>'
redis_ref='<REVIEWED_REDIS_REFERENCE>'
cloudflared_ref='<REVIEWED_CLOUDFLARED_REFERENCE>'
docker tag "$postgres_ref" "after-four-postgres:${release_sha}"
docker tag "$redis_ref" "after-four-redis:${release_sha}"
docker tag "$cloudflared_ref" "after-four-cloudflared:${release_sha}"
docker save --output after-four-images-<RELEASE_SHA>.tar \
  after-four-backend:<RELEASE_SHA> after-four-frontend:<RELEASE_SHA> \
  after-four-postgres:<RELEASE_SHA> after-four-redis:<RELEASE_SHA> \
  after-four-cloudflared:<RELEASE_SHA>
docker image inspect --format '{{.Id}} {{.Os}}/{{.Architecture}} {{join .RepoTags ","}}' \
  after-four-backend:<RELEASE_SHA> after-four-frontend:<RELEASE_SHA> \
  after-four-postgres:<RELEASE_SHA> after-four-redis:<RELEASE_SHA> \
  after-four-cloudflared:<RELEASE_SHA> > after-four-images-<RELEASE_SHA>.manifest
shasum -a 256 after-four-images-<RELEASE_SHA>.tar
shasum -a 256 after-four-images-<RELEASE_SHA>.manifest
```

On Windows, verify both checksums before `docker load --input ...`, inspect all five loaded image IDs/platforms and compare them exactly with the signed/reviewed manifest. A Docker archive preserves tags and content IDs but does not necessarily preserve a registry `RepoDigest`; therefore the offline `.env` uses the unique five release tags only after the image IDs match the manifest. Do not mislabel an offline tag as a registry digest. Archive release evidence separately and delete unneeded plaintext transfer media under the approved retention process.

## 3. Deliberate release order

1. Capture health, migration ledger, control totals, backup/PITR point and current image digests.
2. Pull/import candidate images without stopping current containers.
3. Validate `docker compose config`, signatures/digests and secret file permissions.
4. Drain writes/workers for migrations requiring it. Run `migration` once with explicit approval; never use `db:prepare`, reset or down migration.
5. Run the pre-change provisioning `check`. After a schema migration, run provisioning `apply` only under the separately reviewed database-security authority, then require a clean final `check`; new objects do not receive the complete runtime/authentication/backup manifest from `check` alone.
6. Recreate runtime/authentication/worker/edges, leaving email/provider activation disabled unless separately approved.
7. Verify health, public/private routing, authentication/authorization, queue freshness and database identities.
8. Roll the application image back only when schema compatibility is proven. After an incompatible committed migration, stop writes and use forward repair or the approved DR process.

Migration `20261214001000` is irreversible, adds five supporting unique indexes and 33 composite foreign keys, and uses bounded lock/statement timeouts in one transaction. Before applying to populated data, run the dirty-data queries from its migration test/design evidence on an isolated restored copy, capture a recovery point, plan a maintenance window, and abort on any mismatch. Never fabricate or delete rows to pass the constraints.
