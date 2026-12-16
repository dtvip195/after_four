# AFTER FOUR Windows 10 Education Café Server Runbook

**Document status:** SUPERSEDED
**Target:** Windows 10 Education + WSL2 + Docker Desktop
**Verification state:** Repository bundle prepared on macOS; physical Windows host untested
**Last verified:** 2026-12-14 (Asia/Tokyo)

> Superseded for current installation by the [Windows 11 Production first-build guide](../deployment/windows/after_four_windows_production_first_build.md). Its Tailscale/VPN, loopback/PROXY-v2 and Windows 10 instructions are historical and conflict with the Owner's current same-internal-LAN-only policy in [ADR-0023](../architecture/adr/0023-public-private-ingress-and-cafe-server-runtime.md). This document is retained as evidence and must not be used as Production authority.

## 1. Safety and support gate

Windows 10 standard support ended on 2025-10-14. Before Production authorization, verify the exact edition/build, current security patch/ESU state and current Docker Desktop support. Do not upgrade, reinstall or reformat under this runbook. If the host is not supported, record a Production blocker; repository preparation may continue.

Known facts are only Intel Core i5 (model unknown), 32 GB RAM and SSD larger than 500 GB. Do not infer CPU generation, cores, free space, SSD health or architecture.

## 2. Read-only hardware discovery

Run PowerShell as the named Owner/operator and save non-secret output to the acceptance record:

```powershell
Get-ComputerInfo | Select-Object WindowsProductName,WindowsEditionId,WindowsVersion,OsBuildNumber,OsArchitecture
Get-CimInstance Win32_Processor | Select-Object Name,Manufacturer,NumberOfCores,NumberOfLogicalProcessors,VirtualizationFirmwareEnabled,SecondLevelAddressTranslationExtensions
Get-CimInstance Win32_PhysicalMemory | Measure-Object Capacity -Sum
Get-PhysicalDisk | Select-Object FriendlyName,MediaType,HealthStatus,OperationalStatus,Size
Get-Volume | Select-Object DriveLetter,FileSystem,HealthStatus,Size,SizeRemaining
Get-NetAdapter | Select-Object Name,InterfaceDescription,Status,LinkSpeed,MacAddress
systeminfo.exe
wsl.exe --status
wsl.exe --version
```

Confirm UEFI virtualization is enabled without changing firmware. Prefer stable wired Ethernet, a DHCP reservation and a UPS; record router, thermal and physical-access ownership.

## 3. First installation

1. Confirm the support gate and current Windows updates. Create a named non-shared operator account; preserve recovery authority separately. Follow the current [Microsoft WSL install procedure](https://learn.microsoft.com/windows/wsl/install), not a cached installer. In an elevated PowerShell window run, review, and reboot only in an approved window:

    ```powershell
    wsl.exe --install -d Ubuntu
    wsl.exe --set-default-version 2
    wsl.exe --update
    wsl.exe --status
    wsl.exe --version
    ```

    Stop if WSL2, virtualization, SLAT, the Windows build, or the vendor support gate fails. Version ≥ 2.1.5 is the current repository minimum, not proof of Windows 10 support.

2. Follow Docker's current [Windows installation and WSL2 requirements](https://docs.docker.com/desktop/setup/install/windows-install/). After downloading the vendor-signed installer through the approved channel, an operator may run it interactively or use its documented command; select WSL2/Linux containers and leave Kubernetes disabled. Then verify:

    ```powershell
    docker version
    docker info --format '{{.OSType}} {{.Architecture}} {{.ServerVersion}}'
    docker compose version
    wsl.exe --list --verbose
    ```

    `OSType` must be `linux`. Do not enable start-on-boot until the controlled reboot test passes.

3. Allocate CPU/memory/disk only from measured workload. With 32 GB RAM, preserve capacity for Windows and do not invent hard limits before observing idle/peak memory, PostgreSQL cache, worker load and disk growth.

4. Place only the signed release bundle under an operator-controlled directory. No source checkout is required. From elevated PowerShell:

    ```powershell
    $RuntimeRoot = 'C:\AfterFour'
    New-Item -ItemType Directory -Force $RuntimeRoot, "$RuntimeRoot\secrets", "$RuntimeRoot\state\cloudflared" | Out-Null
    Copy-Item '<TRANSFER_DIR>\deploy\windows\*' $RuntimeRoot -Recurse -Force
    Copy-Item "$RuntimeRoot\.env.example" "$RuntimeRoot\.env"
    Copy-Item "$RuntimeRoot\config\cloudflared.example.yml" "$RuntimeRoot\state\cloudflared\config.yml"
    $Operator = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
    icacls.exe $RuntimeRoot /inheritance:r /grant:r "${Operator}:(OI)(CI)F" 'SYSTEM:(OI)(CI)F'
    Set-Location $RuntimeRoot
    ```

    Replace every placeholder in `.env` and `state\cloudflared\config.yml`; do not put secrets in either file. Review Windows Firewall profiles with `Get-NetFirewallProfile` and listeners with `Get-NetTCPConnection -State Listen`. Apply inbound-deny/allow rules only through the approved host change; do not open router ports, Docker API, PostgreSQL, Redis, Rails, RDP, SSH, or metrics publicly.

5. Pull the five approved registry references explicitly because runtime services use `pull_policy: never`, or load the complete verified offline archive from the release runbook:

    ```powershell
    docker pull '<AF_BACKEND_IMAGE_REFERENCE>'
    docker pull '<AF_FRONTEND_IMAGE_REFERENCE>'
    docker pull '<AF_POSTGRES_IMAGE_REFERENCE>'
    docker pull '<AF_REDIS_IMAGE_REFERENCE>'
    docker pull '<AF_CLOUDFLARED_IMAGE_REFERENCE>'
    docker image inspect '<AF_BACKEND_IMAGE_REFERENCE>' '<AF_FRONTEND_IMAGE_REFERENCE>' '<AF_POSTGRES_IMAGE_REFERENCE>' '<AF_REDIS_IMAGE_REFERENCE>' '<AF_CLOUDFLARED_IMAGE_REFERENCE>'
    ```

6. Create the pre-bootstrap secrets with the checked generator. It uses the Windows cryptographic RNG, emits the required Base64/JSON/URL-encoded formats, refuses to overwrite files and prints no raw value. Make `.env` values for database name/bootstrap user and `AF_PLATFORM_NOTIFICATION_CURRENT_KEY_ID=production-v1` match these arguments:

    ```powershell
    Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
    .\scripts\initialize-secrets.ps1 -RuntimeRoot $RuntimeRoot -DatabaseName 'after_four_production' -DatabaseBootstrapUser 'after_four_bootstrap' -NotificationKeyId 'production-v1'
    ```

    Review the script hash/signature before execution. Provider delivery remains disabled and the base stack needs no Resend files. Create `resend_api_key` and `resend_webhook_signing_secret` only during separately authorized email activation.

7. Render the base Compose and confirm email delivery is false, the public edge has no host port, and only the private edge maps loopback `8443`:

    ```powershell
    docker compose --env-file .env -f compose.yml config --quiet
    docker compose --env-file .env -f compose.yml up -d database security_rate_limit
    docker compose --env-file .env -f compose.yml ps
    ```

8. For a new, explicitly identified database only, bootstrap roles once under separate database authority. Bootstrap deliberately creates login roles without passwords; it does not issue credentials. Immediately run the checked password/URL generator, which sends four random passwords to `psql` over stdin, URL-encodes the same values, writes migration/authentication/runtime/backup URLs and prints no raw value. Never run either command against an existing/restored database by assumption:

    ```powershell
    docker compose --env-file .env -f compose.yml --profile operations run --rm provisioning script/postgresql_security_provision bootstrap
    .\scripts\configure-database-role-passwords.ps1 -RuntimeRoot $RuntimeRoot -DatabaseName 'after_four_production' -DatabaseBootstrapUser 'after_four_bootstrap' -RolePrefix 'after_four'
    ```

    For an existing deployment, restore through the DR runbook instead. Capture a recovery point, then run the separately approved one-shot migration. Because migrations create new tables, sequences and functions, the same approved database-security change must re-apply the exact privilege manifest before its final drift check; `check` alone must not be treated as a grant operation:

    ```powershell
    docker compose --env-file .env -f compose.yml --profile operations run --rm migration
    docker compose --env-file .env -f compose.yml --profile operations run --rm provisioning script/postgresql_security_provision apply
    docker compose --env-file .env -f compose.yml --profile operations run --rm provisioning
    ```

    Keep application processes stopped until both `apply` and `check` succeed. A failed `apply` rolls back its own transaction; do not improvise grants or start runtime with drift.

9. Start the application without provider/tunnel activation and verify container health:

    ```powershell
    docker compose --env-file .env -f compose.yml up -d backend authentication worker public_edge private_root_edge
    docker compose --env-file .env -f compose.yml ps
    docker compose --env-file .env -f compose.yml exec public_edge wget --quiet --output-document=- --header='Host: <PUBLIC_HOST>' http://127.0.0.1:8080/health/edge
    curl.exe --help all | Select-String -- '--haproxy-protocol'
    curl.exe --haproxy-protocol -H 'Host: <PRIVATE_TAILSCALE_HOST>' http://127.0.0.1:8443/platform/sign-in
    curl.exe --haproxy-protocol -o NUL -s -w '%{http_code}' -H 'Host: <PRIVATE_TAILSCALE_HOST>' http://127.0.0.1:8443/sign-in
    ```

    Stop if the installed `curl.exe` lacks `--haproxy-protocol`; do not replace the private listener with ordinary HTTP. The last status must be `404`. Also run the public Root-negative probes through the Cloudflare hostname after tunnel activation; there is deliberately no host-published public edge to bypass the connector.

10. Configure Cloudflare Tunnel and Tailscale TLS-terminated TCP/PROXY-v2 Serve using the public/private runbook. Start the public connector only after local health and private negative probes pass.

11. Email activation is separate and follows the canonical [Production Email Activation Runbook](after_four_production_email_activation_runbook.md). After provider/DNS/canary authorization, create the protected files `secrets\resend_api_key` and `secrets\resend_webhook_signing_secret`, keep `PLATFORM_EMAIL_DELIVERY_ENABLED=false` for the preflight render, and confirm the two-file configuration gives the API key only to `worker`, the webhook secret only to `backend`, and provider egress only to `worker`. Then set the flag to `true` in the host-only `.env` and recreate exactly these two services with both Compose files:

    ```powershell
    docker compose --env-file .env -f compose.yml -f compose.email.yml config --quiet
    docker compose --env-file .env -f compose.yml -f compose.email.yml up -d backend worker
    docker compose --env-file .env -f compose.yml -f compose.email.yml ps backend worker
    ```

    Follow the canonical bounded canary and provider/webhook checks immediately. Roll back by setting `PLATFORM_EMAIL_DELIVERY_ENABLED=false` and running the same two-file `up -d backend worker` command. Never start an email-enabled backend/worker with `compose.yml` alone: that intentionally lacks provider secrets and worker egress and must fail closed.

12. Configure the encrypted logical backup only after the backup role exists. Install reviewed `age` and `restic` binaries in the named WSL distribution, initialize the approved off-host repository, store only the public age recipient on this PC, and run the exact manual backup/Task Scheduler procedure in the DR runbook. Verify a new off-host snapshot and perform the profile-scoped `recovery_database` restore rehearsal before Production authorization. Create the recovery secrets only with `initialize-recovery-target.ps1` under explicit restore/rehearsal authority.

13. Verify private monitoring, reboot recovery and Owner acceptance before Production authorization. Initial server administration is on-site console only: do not enable RDP, SSH, Docker remote API or metrics listeners. A later remote-administration change requires a separate Tailscale group/policy from Platform Root access, named managed devices, host-firewall restriction and explicit authorization.

Docker Desktop's supported Windows option starts on user sign-in, not necessarily unattended machine boot. Before launch, choose and document the named operator/sign-in control and rehearse: controlled shutdown; Windows boot; named operator sign-in; Docker Desktop engine ready; `docker compose up -d`; tunnel/Serve restart; `docker compose ps`; public/private health and negative-route probes. Until this real sequence succeeds, reboot recovery is an external blocker and the runbook does not claim unattended service.

## 4. Routine update

Follow the MacBook release runbook. Never edit source on the server. Pull/import a digest-pinned candidate, back up, apply only approved forward migrations, recreate services, run public/private/auth smoke tests, observe through the release window, and retain the prior compatible image until closure.

## 5. Failure actions

| Event | Immediate action | Recovery boundary |
|---|---|---|
| Application failure | Keep DB/volume intact; capture `docker compose ps` and bounded logs; restart only affected service | Do not reset/seed or expose direct Rails ports |
| Database failure | Stop writers/worker, preserve volume/logs, invoke DR owner | Never recreate the only copy |
| PC reboot/update | Controlled shutdown, reboot, verify WSL/Docker/services/tunnels and ledger | Do not assume auto-start succeeded |
| Power interruption | UPS shutdown if possible; after power, inspect disk/DB before writers | Treat repeated unclean shutdown as incident |
| Router/ISP/tunnel outage | Public app unavailable; keep router ports closed | Restore outbound path; no public Root fallback |
| VPN outage | Root unavailable by design | Repair/revoke/re-enroll private path only |
| Disk warning | Stop growth sources, preserve evidence, expand/replace through change plan | Never delete DB/audit/backups ad hoc |
| SSD failure | Isolate PC and restore onto replacement from independent verified backup | Same-PC backup is not recovery |
| Full replacement | Verify supported OS/hardware, install clean runtime, import images/secrets, restore, validate, cut over | Preserve failed host read-only |
| Rollback | Roll back app only if schema-compatible | Otherwise forward repair or approved restore |

Docker/WSL hangs require capturing versions, events, free space and container state before a controlled Docker/WSL restart. Thermal or physical tamper evidence requires shutdown/isolation and security review.

## 6. Acceptance checklist

- Exact Windows/CPU/architecture/SSD/WSL/Docker facts recorded.
- Docker uses Linux containers; no application has Docker socket or privileged mode.
- PostgreSQL/Redis/Rails and the public edge have no host-published ports; only the private Root edge is loopback-published for Tailscale Serve.
- Public tunnel reaches business surfaces and cannot reach any Root route/host.
- VPN Root works only on an authorized device; removing VPN access fails closed.
- Migration ledger, role separation, backups, restore test, monitoring and reboot recovery pass.
- Printer/tablet/mobile physical tests and sustained café workflow are signed by the Owner.

Until this checklist is performed on the real PC, Windows operational acceptance is blocked, not assumed.
