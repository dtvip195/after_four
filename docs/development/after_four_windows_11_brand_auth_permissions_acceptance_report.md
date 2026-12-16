# AFTER FOUR Windows 11 Brand/Auth/Permissions acceptance report

**Document status:** SUPERSEDED
**Acceptance status:** STATIC REVIEW COMPLETE; RUNTIME ACCEPTANCE NOT COMPLETE
**Reviewed:** 2026-12-15 JST
**Runtime host available:** No

> This report preserves the 2026-12-15 static result. Its loopback/Tailscale/PROXY-protocol assumptions are superseded by the Owner's same-internal-LAN-only Root policy and direct TLS termination in [ADR-0023](../architecture/adr/0023-public-private-ingress-and-cafe-server-runtime.md). No physical Windows/LAN acceptance has since been performed.

No Windows result was simulated. Nothing in this report claims that Windows 11,
PowerShell, WSL2, NTFS, or Docker Desktop behavior has been runtime-verified.
The static checks below were rerun after the final macOS-discovered fixes.

## Completed static verification

### Docker Compose rendering

All four Windows deployment combinations rendered successfully on macOS:

```bash
docker compose --env-file deploy/windows/.env.example \
  -f deploy/windows/compose.yml config --quiet
docker compose --env-file deploy/windows/.env.example \
  -f deploy/windows/compose.yml \
  --profile operations --profile recovery --profile public-ingress config --quiet
docker compose --env-file deploy/windows/.env.example \
  -f deploy/windows/compose.yml -f deploy/windows/compose.email.yml config --quiet
docker compose --env-file deploy/windows/.env.example \
  -f deploy/windows/compose.yml -f deploy/windows/compose.email.yml \
  --profile operations --profile recovery --profile public-ingress config --quiet
```

Static inspection confirmed:

- PostgreSQL, Redis, Rails, and the public edge publish no host port;
- the private Root edge is loopback-bound only;
- data and private Root networks are internal;
- the public tunnel has no route to the private Root edge;
- application services run as non-root with read-only roots, dropped
  capabilities, and `no-new-privileges`;
- operations, recovery, and public-ingress services remain profile-scoped;
- restart policies and health dependencies are declared;
- database credentials remain process-specific;
- Active Record encryption secrets reach application processes but not the
  provisioning process; and
- Root PIN/recovery verifier secrets reach only the private Root-capable backend,
  not the public authentication process, migration, worker, database, or Redis.

### Scripts, paths, line endings, and file modes

Completed checks:

```bash
bash -n deploy/windows/scripts/backup.sh
git ls-files --eol .gitattributes deploy/windows/compose.yml \
  deploy/windows/compose.email.yml deploy/windows/.env.example \
  deploy/windows/scripts/*
stat -f '%Sp %N' deploy/windows/scripts/backup.sh deploy/windows/scripts/*.ps1
git diff --check
```

Results:

- all reviewed deployment files currently contain LF line endings;
- `.gitattributes` now forces LF for Windows deployment `.sh` and `.ps1`
  scripts, preventing CRLF damage during Windows checkout;
- `backup.sh` passes Bash parsing and its worktree mode is executable
  (`100644 => 100755` in the Git diff), matching the runbook's direct
  `./scripts/backup.sh` invocation;
- PowerShell scripts use `C:\AfterFour`; the WSL backup default
  `/mnt/c/AfterFour` resolves to the same host directory;
- Compose secret and state paths are relative to `deploy/windows`, while POSIX
  paths in the Compose file are intentionally inside Linux containers; and
- no worktree-specific macOS absolute path is embedded in deployment artifacts.

### Secret and permission hardening

Static regression specs and manual inspection confirmed that the PowerShell
generators:

- use a cryptographic random-number generator;
- write UTF-8 without a BOM and include one trailing newline;
- refuse partial generation and overwrite;
- validate database names, database users, and role prefixes as lowercase
  PostgreSQL identifiers before SQL interpolation;
- validate the notification key ID;
- URL-escape database and Redis passwords;
- generate Active Record encryption and Platform Root PIN/recovery keys;
- run `icacls.exe` before secret material is written; and
- inspect `$LASTEXITCODE` and abort if ACL hardening fails.

The focused deployment/secret regression suite passed as part of the final
backend run, and the standalone deployment group passed with no failures.

### Static-tool limitations recorded

`pwsh`, Windows PowerShell, `wsl.exe`, and ShellCheck are not installed on this
Mac. Therefore, PowerShell parsing/execution, Windows command resolution, WSL
translation, and NTFS ACL behavior were not executed. Docker Compose rendering,
Ruby static regressions, Bash parsing, line-ending inspection, and mode checks
are the completed static evidence.

The general café server runbook is still named for Windows 10. It is useful
static evidence but is not Windows 11 runtime proof. The dedicated physical
Platform Root recovery runbook explicitly targets Windows 11.

## Outstanding physical and Windows-specific acceptance

- **PENDING WINDOWS 11 VALIDATION** — Run all three PowerShell initialization
  scripts in native PowerShell and confirm parameter parsing, path quoting,
  `icacls.exe` success/failure handling, UTF-8 output, overwrite refusal, and
  no secret disclosure.
- **PENDING WINDOWS 11 VALIDATION** — Inspect the resulting NTFS ACLs as the
  dedicated operator, another local user, Administrators, and SYSTEM; confirm
  inheritance is removed and unauthorized users cannot read the secret files.
- **PENDING WINDOWS 11 VALIDATION** — Run Docker Desktop with the intended WSL2
  Linux engine and validate all Compose profiles with the approved immutable
  images on the physical host architecture.
- **PENDING WINDOWS 11 VALIDATION** — Confirm Docker Compose file-backed secrets
  sourced from NTFS are readable by the declared Linux UIDs/GIDs and are not
  exposed to services outside each declared secret list. Compose `uid`, `gid`,
  and `mode` behavior for host-file secrets must be observed, not inferred.
- **PENDING WINDOWS 11 VALIDATION** — Exercise first start, health convergence,
  graceful stop, restart, Docker Desktop restart, Windows reboot, operator login,
  automatic service recovery, and named-volume persistence.
- **PENDING WINDOWS 11 VALIDATION** — Verify loopback binding, Windows Defender
  Firewall, Docker Desktop networking, Tailscale PROXY protocol behavior,
  Cloudflare public ingress, DNS/TLS, and the inability of the public tunnel to
  reach the private Root plane.
- **PENDING WINDOWS 11 VALIDATION** — Execute `backup.sh` in the target WSL
  distribution against the NTFS-mounted runtime directory with real `age` and
  `restic` binaries; then rehearse restore into the isolated recovery profile
  and verify custody, permissions, hashes, and cleanup.
- **PENDING WINDOWS 11 VALIDATION** — Execute the physical Platform Root PIN
  recovery task from an attached interactive Windows console. Validate Ruby
  `IO#noecho`, hidden input, the real PIN Reset Key ceremony, confirmation,
  session revocation, audit/outbox evidence, and failure on redirected or remote
  noninteractive input.
- **PENDING WINDOWS 11 VALIDATION** — Confirm Windows terminal behavior for
  Ctrl+C, exit-code propagation, Docker log access, service teardown, and
  recovery commands documented in the runbooks.
- **PENDING WINDOWS 11 VALIDATION** — Perform Windows browser smoke acceptance
  for private Root and public POS origins, including PIN/TOTP and Owner password
  input, keyboard/focus behavior, downloads/printing, and browser restart. Core
  browser/API semantics are macOS-verified, but Windows integration is not.
- **PENDING WINDOWS 11 VALIDATION** — Validate any café peripherals and external
  clients that depend on the Windows host: receipt printer, tablet/mobile access,
  LAN/VPN routing, sleep/power recovery, and Defender/endpoint-security impact.

## Acceptance boundary

Windows 11 compatibility is statically reviewed but not runtime accepted. Final
Windows acceptance requires a physical Windows 11 host and cannot be replaced by
macOS Docker, mocked command output, or documentation inspection.
