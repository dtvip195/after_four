# AFTER FOUR Windows 11 Production first build

**Document status:** ACTIVE
**Applies to:** Windows 11 Production environment construction with `deploy/windows/compose.yml`
**Verification state:** Static repository/macOS validation complete; PENDING WINDOWS 11 VALIDATION
**Last static verification:** 2026-12-16 (Asia/Tokyo)

This is the authoritative Windows 11 first-build guide. It constructs the Production runtime from an approved release bundle and immutable Linux images. It is not a Development setup, deployment authorization, database-migration approval, Platform Root provisioning approval, public-ingress approval, or go-live approval.

Never use the repository-root `compose.yml` on the Production host. Never copy local `.env`, Development credentials, or local Docker volumes to Production.

## 1. Deployment model and hard boundaries

- The MacBook is the source/build machine. The Windows host normally receives the reviewed `deploy/windows` runtime bundle and five approved Linux images; it does not require a source checkout, Ruby, Node, npm, compilers, or test dependencies.
- Windows runs Docker Desktop with WSL2 and Linux containers.
- `C:\AfterFour` is the checked runtime root. WSL sees it as `/mnt/c/AfterFour`.
- PostgreSQL, Redis, Rails origins, and the public edge have no host-published ports. The private Root edge alone maps its TLS listener on the server's explicit static LAN address and configured port.
- The public Cloudflare connector is profile-scoped and remains stopped until separately authorized.
- Platform Root is same-internal-LAN-only; there is no public, VPN, Tailscale or remote-network route or fallback.
- Provider email delivery defaults to `false` and requires its separate overlay and activation runbook.

Environment construction ends before any of the following unless each has separate approval: migration of a live database, live Platform Root provisioning, import of real business/Customer data, external ingress activation, email activation, or public go-live.

## 2. Windows 11 host gate

As of this guide's last review, Docker's official WSL2 backend requirements include Windows 11 64-bit Enterprise, Pro, or Education 23H2/build 22631 or later, WSL 2.1.5 or later, a 64-bit SLAT-capable processor, at least 8 GB system RAM, and firmware virtualization. Recheck the current [Docker Desktop Windows requirements](https://docs.docker.com/desktop/setup/install/windows-install/) and [Microsoft WSL installation guidance](https://learn.microsoft.com/windows/wsl/install) at installation time; vendor requirements and supported Windows releases change.

Use a supported, fully patched Windows 11 release, a named non-shared operator account, Linux container mode, a stable network, and an approved Docker Desktop license. Enable only the required WSL/Virtual Machine Platform features. Do not enable Kubernetes, Windows containers, RDP, SSH, the Docker remote API, or public management listeners for this deployment.

Run this read-only inventory in PowerShell and preserve non-secret output in the acceptance record:

```powershell
Get-ComputerInfo | Select-Object WindowsProductName,WindowsEditionId,WindowsVersion,OsBuildNumber,OsArchitecture
Get-CimInstance Win32_Processor | Select-Object Name,Architecture,NumberOfCores,NumberOfLogicalProcessors,VirtualizationFirmwareEnabled,SecondLevelAddressTranslationExtensions
Get-CimInstance Win32_PhysicalMemory | Measure-Object Capacity -Sum
Get-PhysicalDisk | Select-Object FriendlyName,MediaType,HealthStatus,OperationalStatus,Size
Get-Volume | Select-Object DriveLetter,FileSystem,HealthStatus,Size,SizeRemaining
Get-NetFirewallProfile
wsl.exe --status
wsl.exe --version
wsl.exe --list --verbose
docker version
docker info --format '{{.OSType}}/{{.Architecture}} server={{.ServerVersion}} CPUs={{.NCPU}} memory={{.MemTotal}}'
docker compose version
```

`OSType` must be `linux`, the selected distribution must be WSL version `2`, and the Docker/WSL architecture must match the approved images. Stop if firmware virtualization, SLAT, storage health, supported Windows state, or vendor prerequisites fail.

The repository does not claim a Production workload minimum beyond vendor requirements. Allocate CPU, memory, WSL swap, and disk from measured idle/peak Rails, PostgreSQL, worker, image, log, backup, and growth evidence. Record the initial allocation and alert thresholds; do not exhaust Windows itself. Docker Desktop startup is tied to an interactive user sign-in unless a separately proven service design says otherwise.

## 3. Create and secure the runtime root

The release bundle must contain the contents of `deploy/windows` from the approved release SHA. It is not a source checkout. From a named PowerShell operator session:

```powershell
$RuntimeRoot = 'C:\AfterFour'
New-Item -ItemType Directory -Force $RuntimeRoot, "$RuntimeRoot\secrets", "$RuntimeRoot\state\cloudflared" | Out-Null
Copy-Item '<VERIFIED_RELEASE_BUNDLE>\deploy\windows\*' $RuntimeRoot -Recurse -Force
Copy-Item "$RuntimeRoot\.env.example" "$RuntimeRoot\.env"
Copy-Item "$RuntimeRoot\config\cloudflared.example.yml" "$RuntimeRoot\state\cloudflared\config.yml"
$Operator = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
icacls.exe $RuntimeRoot /inheritance:r /grant:r "${Operator}:(OI)(CI)F" 'SYSTEM:(OI)(CI)F'
Set-Location $RuntimeRoot
```

Verify the release manifest/checksums before copying. Do not broaden the ACL to `Users`, `Authenticated Users`, or a service account that does not require access. The secret generators reapply the same operator/SYSTEM-only ACL to `C:\AfterFour\secrets`; verify it without printing file contents:

```powershell
icacls.exe C:\AfterFour
icacls.exe C:\AfterFour\secrets
Get-ChildItem C:\AfterFour -Force
Get-FileHash C:\AfterFour\compose.yml -Algorithm SHA256
```

The tracked `.gitattributes` keeps `.ps1` and `.sh` files LF-terminated. Preserve line endings and the `backup.sh` content during packaging. Invoke the backup script through `bash` in WSL so NTFS executable-bit behavior is not relied on.

## 4. Production configuration

Edit host-only `C:\AfterFour\.env` and replace every placeholder. Values such as `example.invalid`, `REPLACE`, and `sha256:REPLACE` are deliberately unusable. Do not place passwords, keys, tunnel JSON, or provider credentials in `.env`.

Required groups are:

| Group | Variables and rules |
|---|---|
| Images | `AF_BACKEND_IMAGE`, `AF_FRONTEND_IMAGE`, `AF_POSTGRES_IMAGE`, `AF_REDIS_IMAGE`, `AF_CLOUDFLARED_IMAGE`; use reviewed registry digests, or unique offline release tags whose image IDs match the signed manifest |
| Public plane | `AF_PUBLIC_APPLICATION_HOST`, HTTPS `AF_PUBLIC_APPLICATION_ORIGIN`, matching `AF_BUSINESS_WEBAUTHN_RP_ID` |
| Private Root plane | Static `AF_PRIVATE_ROOT_LAN_BIND_ADDRESS`, exact `AF_PRIVATE_ROOT_LAN_CIDR`, internal-only `AF_PRIVATE_ROOT_HOST`, HTTPS `AF_PRIVATE_ROOT_ORIGIN`, matching `AF_PLATFORM_ROOT_WEBAUTHN_RP_ID`, Root port, and trusted certificate/key file paths; no VPN range |
| Networks | Keep the non-overlapping `AF_*_CIDR` values unless an approved network plan requires different non-overlapping subnets; `private_ingress` is dedicated to the host-bound Root edge and `private_root` remains its internal backend upstream |
| Database | `AF_DATABASE_NAME`, bootstrap user, role prefix, object-owner role; arguments to both generators must match exactly |
| Notifications | `AF_PLATFORM_NOTIFICATION_CURRENT_KEY_ID` must match the key ID passed to `initialize-secrets.ps1`; keep `PLATFORM_EMAIL_DELIVERY_ENABLED=false` initially |
| Operations | Private edge LAN port, Rails threads, bounded log size/count; change only from measured capacity and port evidence |

Validate placeholder removal without displaying secret files:

```powershell
Select-String -Path .env -Pattern 'REPLACE|example\.invalid'
docker compose --env-file .env -f compose.yml config --quiet
docker compose --env-file .env -f compose.yml config --services
```

The `Select-String` command must return no matches. Compose validation renders configuration; it does not prove the images exist, secret values are valid, NTFS ACLs work through Docker Desktop, or services can start.

## 5. Supply every Production image

Every service uses `pull_policy: never`. Compose will not fetch a missing image during `up` or `run`.

### 5.1 Preferred: reviewed registry digests

Build backend/frontend on the MacBook for the verified Windows Linux-engine platform, run release tests/scans, push to the approved private registry, and record the resulting `RepoDigest` values. Resolve reviewed digests for PostgreSQL, Redis, and cloudflared. The exact build and promotion contract is in the [MacBook build and Windows release runbook](../../development/after_four_macbook_build_and_windows_release_runbook.md).

On Windows, pull and inspect each exact `.env` reference before Compose starts:

```powershell
docker pull '<AF_BACKEND_IMAGE>'
docker pull '<AF_FRONTEND_IMAGE>'
docker pull '<AF_POSTGRES_IMAGE>'
docker pull '<AF_REDIS_IMAGE>'
docker pull '<AF_CLOUDFLARED_IMAGE>'
docker image inspect '<AF_BACKEND_IMAGE>' '<AF_FRONTEND_IMAGE>' '<AF_POSTGRES_IMAGE>' '<AF_REDIS_IMAGE>' '<AF_CLOUDFLARED_IMAGE>'
```

Confirm five successful inspections, expected Linux architecture, reviewed content digests, non-root application runtime metadata, and no unexpected tag substitution. Registry credentials stay in Docker's approved credential store, not `.env` or image layers.

### 5.2 Offline: signed/checksummed Docker archive

The MacBook release operator exports all five exact-platform images with unique release tags using `docker save`, plus a manifest of image IDs/platforms and SHA-256 checksums. On Windows:

```powershell
Get-FileHash '<TRANSFER_DIR>\after-four-images-<RELEASE_SHA>.tar' -Algorithm SHA256
Get-FileHash '<TRANSFER_DIR>\after-four-images-<RELEASE_SHA>.manifest' -Algorithm SHA256
docker load --input '<TRANSFER_DIR>\after-four-images-<RELEASE_SHA>.tar'
docker image inspect 'after-four-backend:<RELEASE_SHA>' 'after-four-frontend:<RELEASE_SHA>' 'after-four-postgres:<RELEASE_SHA>' 'after-four-redis:<RELEASE_SHA>' 'after-four-cloudflared:<RELEASE_SHA>'
```

Compare both hashes and every loaded image ID/platform with the approved manifest. Set `.env` to those exact unique tags. A loaded archive may not retain registry `RepoDigest`; never label a local tag as a digest. Direct source builds on the Windows runtime are not the current release model.

## 6. Secrets and ACL contract

All paths below are under `C:\AfterFour\secrets`. Text secrets contain one value plus a trailing newline. Never inspect them with `Get-Content`, print them, add them to the image archive, or commit them. File-backed Compose secrets are not a substitute for host ACLs; access by an unexpected Windows account or container is a failure.

### 6.1 Base and database-role secrets

| File | Created by | Consumer(s) | Recovery rule |
|---|---|---|---|
| `database_bootstrap_password` | `initialize-secrets.ps1` | `database` | Preserve under protected recovery custody; do not regenerate against an existing volume |
| `database_url_provisioning` | `initialize-secrets.ps1` | one-shot `provisioning` | Contains bootstrap access; preserve and tightly restrict; rotation requires a database plan |
| `secret_key_base` | `initialize-secrets.ps1` | backend, authentication, worker, migration | Must survive releases/restores; never regenerate for an existing deployment |
| `active_record_encryption_primary_key` | `initialize-secrets.ps1` | backend, authentication, worker, migration | Required to read protected data; back up under independent secret custody |
| `active_record_encryption_deterministic_key` | `initialize-secrets.ps1` | backend, authentication, worker, migration | Required to read/query protected data; back up |
| `active_record_encryption_key_derivation_salt` | `initialize-secrets.ps1` | backend, authentication, worker, migration | Required with the encryption keys; back up |
| `platform_root_ingress_signing_key` | `initialize-secrets.ps1` | backend and separately approved managed-device signer | Must match at both verifiers; coordinated rotation only; never expose to browsers or devices |
| `platform_root_pin_pepper` | `initialize-secrets.ps1` | backend only | Required for Root PIN verification; do not recreate casually; back up |
| `platform_root_pin_reset_verifier_key` | `initialize-secrets.ps1` | backend only | Required for PIN Reset Key verification; back up separately from the human-held key |
| `platform_root_totp_recovery_verifier_key` | `initialize-secrets.ps1` | backend only | Required for TOTP Recovery Key verification; back up separately |
| `platform_notification_encryption_keys` | `initialize-secrets.ps1` | backend, worker | Key ring must be retained to decrypt evidence; back up and rotate only through a reviewed key plan |
| `platform_notification_digest_key` | `initialize-secrets.ps1` | backend, worker | Required for notification evidence integrity; back up |
| `security_redis_password` | `initialize-secrets.ps1` | `security_rate_limit` | Keep paired with its URL; coordinated rotation only |
| `security_redis_url` | `initialize-secrets.ps1` | backend, authentication, worker, migration | Keep paired with the Redis password; coordinated rotation only |
| `database_url_migration` | `configure-database-role-passwords.ps1` | one-shot `migration` | Distinct role; preserve or rotate through an approved database credential plan |
| `database_url_identity_authentication` | same | authentication | Distinct least-privilege role; preserve/rotate as a unit with PostgreSQL |
| `database_url_runtime` | same | backend, worker | Distinct least-privilege role; preserve/rotate as a unit with PostgreSQL |
| `database_url_backup` | same | one-shot `backup` | Read-only role; preserve for scheduled backup or rotate deliberately |

Both generators use the Windows cryptographic RNG, refuse partial generation/overwrite, URL-encode generated passwords, write UTF-8 without BOM, and do not print raw values. They are initial-install tools, not rotation tools.

### 6.2 Profile/overlay secrets

| File | Creation and consumer | Recovery rule |
|---|---|---|
| `recovery_database_bootstrap_password` | `initialize-recovery-target.ps1`; isolated `recovery_database` only | Temporary to an approved rehearsal/incident; remove after closure; never reuse for live database |
| `database_url_restore` | same; one-shot `restore` only | Bound to `recovery_database`; remove after closure; never replace with a live URL |
| `cloudflared_tunnel_credentials.json` | Cloudflare-issued; `cloudflared` only | Create only at public-ingress activation; protect and rotate/revoke through provider recovery |
| `private_root_tls_certificate.pem` | Approved internal/public CA; private Root edge only | SAN must contain the exact Root hostname; monitor expiry and retain the issuing-chain/renewal record |
| `private_root_tls_private_key.pem` | Generated/issued with the Root certificate; private Root edge only | Operator/SYSTEM-only custody; never commit, print or reuse outside this endpoint; replace through the approved PKI incident/renewal process |
| `resend_api_key` | Provider-issued; email-overlay worker only | Create only at approved email activation; provider rotation/recovery required |
| `resend_webhook_signing_secret` | Provider-issued; email-overlay backend only | Create only at approved email activation; provider rotation/recovery required |

The age private identity, restic password, and repository recovery material remain off-host under separate custody. Only the public age recipient belongs under `C:\AfterFour\state`.

## 7. Empty Production database initialization order

These commands describe the implemented order. Executing migration, provisioning, or Production initialization requires explicit authority and a positively identified empty target. This documentation task did not execute them.

### 7.1 Generate base secrets

Ensure `.env` has matching database identifiers and notification key ID, then run from `C:\AfterFour`:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\scripts\initialize-secrets.ps1 -RuntimeRoot 'C:\AfterFour' -DatabaseName 'after_four_production' -DatabaseBootstrapUser 'after_four_bootstrap' -NotificationKeyId 'production-v1'
icacls.exe C:\AfterFour\secrets
```

Use the actual approved identifiers, not the example values, if they differ. The script must succeed once and print no secret.

### 7.2 Render and start only infrastructure

```powershell
docker compose --env-file .env -f compose.yml config --quiet
docker compose --env-file .env -f compose.yml up -d database security_rate_limit
docker compose --env-file .env -f compose.yml ps database security_rate_limit
```

This creates the default networks and `postgres_data` volume if absent. Wait for both services to become healthy. An existing database volume must be treated as existing data; do not run bootstrap merely because containers were recreated.

### 7.3 Bootstrap least-privilege roles once

For a verified new database only, and under database-security authority:

```powershell
docker compose --env-file .env -f compose.yml --profile operations run --rm provisioning script/postgresql_security_provision bootstrap
.\scripts\configure-database-role-passwords.ps1 -RuntimeRoot 'C:\AfterFour' -DatabaseName 'after_four_production' -DatabaseBootstrapUser 'after_four_bootstrap' -RolePrefix 'after_four'
```

The bootstrap creates the role structure; the PowerShell script assigns distinct generated passwords and creates the four process-specific URL files. Stop on any partial or existing-file warning. Do not reuse the bootstrap URL as a runtime credential.

### 7.4 Migrate, apply grants, and check drift

After an approved recovery point and migration change record:

```powershell
docker compose --env-file .env -f compose.yml --profile operations run --rm migration
docker compose --env-file .env -f compose.yml --profile operations run --rm provisioning script/postgresql_security_provision apply
docker compose --env-file .env -f compose.yml --profile operations run --rm provisioning
```

Application processes stay stopped until migration, privilege `apply`, and final `check` all succeed. `check` alone does not grant privileges on newly migrated objects. Never use `db:prepare`, `db:reset`, or a down migration in this workflow.

### 7.5 Start the private, non-provider application stack

```powershell
docker compose --env-file .env -f compose.yml up -d backend authentication worker public_edge private_root_edge
docker compose --env-file .env -f compose.yml ps
docker compose --env-file .env -f compose.yml logs --no-color --tail 100 backend authentication worker public_edge private_root_edge
```

Do not add `--profile public-ingress`. `public_edge` is internal and unpublished; starting it does not expose the application externally. Keep `PLATFORM_EMAIL_DELIVERY_ENABLED=false` and do not apply `compose.email.yml`.

At this baseline the browser-facing `private_root_edge` strips all device-proof headers and Root
API calls remain 404. Do not treat a healthy container or rendered sign-in shell as Root
activation. Root remains unavailable until the separately approved managed-device mTLS signer
uses `platform_root_ingress_signing_key` on the private upstream path described in the managed-
device runbook.

## 8. Profiles and overlays

| Selection | Adds | Use |
|---|---|---|
| No profile | database, security Redis, backend, authentication, worker, public edge, private Root edge | Base runtime; start explicitly in the order above |
| `--profile operations` | migration, provisioning, backup | One-shot approved database operations; do not leave migration/provisioning running |
| `--profile recovery` | isolated recovery database and restore service | Approved restore rehearsal/incident only; separate volume/network |
| `--profile public-ingress` | cloudflared | Separately authorized public activation after local/private acceptance |
| `-f compose.yml -f compose.email.yml` | provider secrets and worker-only provider egress | Separately authorized email activation only |

Never run all profiles indiscriminately. Profile rendering may include base services; use explicit service names with `run` or `up`.

## 9. Acceptance before external activation

Run on the real Windows host and record sanitized results:

```powershell
docker compose --env-file .env -f compose.yml config --quiet
docker compose --env-file .env -f compose.yml ps
docker compose --env-file .env -f compose.yml images
docker network ls --filter label=com.docker.compose.project=after_four
docker volume ls --filter label=com.docker.compose.project=after_four
docker stats --no-stream
Get-NetTCPConnection -State Listen
```

Then verify:

- every required image reference resolves to the reviewed image ID/platform;
- database, security Redis, backend, authentication, worker, and both edges are healthy/stable;
- the migration head and provisioning check match the approved release;
- PostgreSQL, Redis, Rails, public edge, Docker API, SSH, and RDP are not publicly listening;
- only the private Root TLS edge is published, on the exact static LAN address and configured port;
- the effective Windows Firewall allow is limited to that local address/port, approved internal LAN CIDR and Private profile, with default inbound denial and no broader matching rule;
- the internal Root hostname validates against the trusted certificate, and Docker Desktop preserves an address compatible with the configured Nginx LAN allowlist;
- public/private networks remain separated and Root routes fail on the public plane;
- containers recover under `restart: unless-stopped` after a controlled process restart;
- the named operator sign-in, WSL2/Docker Desktop engine, Compose stack, trusted Root TLS endpoint, internal DNS and approved public tunnel recover after a controlled Windows reboot;
- bounded logs, disk, memory, PostgreSQL, worker queue freshness, and time synchronization are observable;
- one encrypted off-host backup succeeds and an isolated `recovery` profile restore rehearsal passes;
- physical-console Root PIN recovery is witnessed without exposing the reset key, PIN, or TOTP material.

Follow the [public/private ingress runbook](../../development/after_four_public_private_ingress_and_vpn_runbook.md), [backup and DR runbook](../../development/after_four_backup_disaster_recovery_runbook.md), [physical Root recovery runbook](../../development/after_four_platform_root_windows_physical_recovery_runbook.md), and [Production deployment checklist](../../development/after_four_production_deployment_checklist.md) for those separate gates.

## 10. Stop, restart, and data safety

Safe service lifecycle commands preserve named volumes:

```powershell
docker compose --env-file .env -f compose.yml restart backend authentication worker public_edge private_root_edge
docker compose --env-file .env -f compose.yml stop
docker compose --env-file .env -f compose.yml down
```

`down` removes containers and project networks but keeps `postgres_data`. Never use `down --volumes`, `docker volume prune`, `docker system prune -a`, or delete `postgres_data` as troubleshooting. Restoring or disposing `postgres_recovery_data` also requires explicit recovery closure authority.

Docker Desktop does not prove unattended boot merely because containers have restart policies. Perform the controlled Windows reboot/sign-in/engine-ready/Compose recovery test on the intended host.

## 11. Static validation completed on macOS

The 2026-12-15 review completed these non-Windows checks:

- base, `operations`, `recovery`, `public-ingress`, combined profiles, and email overlay all rendered with `docker compose config --quiet` using `.env.example`;
- backend and frontend Production Dockerfiles passed `docker build --check` with no warnings;
- every image is supplied by a required `AF_*_IMAGE` variable and every Production service declares `pull_policy: never`;
- service dependencies, networks, loopback/public port boundaries, profiles, named volumes, secret paths, and one-shot restart policies match this sequence;
- `backup.sh` passed `bash -n`;
- PowerShell scripts were manually inspected for parameters, fail-closed overwrite checks, cryptographic RNG use, URL binding, and ACL commands; `pwsh` was unavailable on the Mac, so no PowerShell runtime/parser result is claimed;
- `.gitattributes` enforces LF for Windows `.ps1` and `.sh` scripts, and the reviewed files contained no CRLF line endings.

## 12. PENDING WINDOWS 11 VALIDATION

The following are not satisfied by macOS/static review and must remain open until executed on the physical Windows 11 host:

- exact Windows edition/build/support/patch level, firmware virtualization, SLAT, CPU architecture, RAM, SSD health/free space, and Docker licensing;
- WSL2 install/update/distribution behavior, Linux-container engine startup, resource limits, NTFS-to-container secret readability, and ACL enforcement;
- PowerShell script parsing and execution under the installed Windows PowerShell/PowerShell version;
- registry pull or offline archive import on the target architecture and exact image identity comparison;
- first empty-volume PostgreSQL initialization, database role bootstrap, password assignment, migration, privilege apply/check, and persistent-volume restart;
- real backend/authentication/worker/edge health, private TLS/SNI/Host behavior, public Root-negative routing, Windows Firewall/listener/source-address state, and service resource use;
- Windows shutdown/reboot, named operator sign-in, Docker Desktop/WSL service lifecycle, and restart behavior;
- Task Scheduler plus WSL `bash` backup, age/restic off-host custody, checksum verification, isolated restore, RPO/RTO measurement, and recovery cleanup;
- physical-console Root recovery, interactive hidden input, operator/service identity separation, audit forwarding, clock synchronization, and witnessed end-to-end recovery;
- Cloudflare/provider activation, internal DNS and trusted Root TLS/WebAuthn origin, same-LAN and off-LAN hostile probes, physical devices, and sustained café workflow.

Status remains **PENDING WINDOWS 11 VALIDATION**. Production LAN enforcement is **NOT VERIFIED**. Passing these items still does not itself authorize public go-live.
