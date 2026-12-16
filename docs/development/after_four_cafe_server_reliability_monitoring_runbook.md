# AFTER FOUR Café Server Reliability and Monitoring Runbook

**Document status:** ACTIVE
**Operational state:** Design prepared; real checks, alerts and backup destination unconfigured
**Last reviewed:** 2026-12-14 (Asia/Tokyo)

## 1. Service-level reality

One café PC, one SSD, one router and one ISP are single points of failure. Docker restart policies improve process recovery but do not create high availability. A UPS, tested shutdown procedure and encrypted independent backup destination are operational requirements. A future VPS/managed-host move reuses the same images, externalized secrets, PostgreSQL data and ingress contracts without moving business logic into infrastructure.

Proposed targets remain **RPO ≤ 15 minutes** and **RTO ≤ 4 hours** for authoritative data, subject to Owner cost/risk approval and measured restore evidence. They are not achieved guarantees.

## 2. Backup plan

- Continuous PostgreSQL WAL/PITR or an equivalently frequent encrypted off-host stream is required to meet the proposed RPO. If the café-hosted design cannot provide it reliably, revise the target or use managed PostgreSQL.
- Take an encrypted daily custom-format logical backup and a pre-migration backup. Copy it to a different device/account/failure domain; the same PC/SSD is not a backup.
- Retain the proposed 35 daily and 12 monthly points only after privacy/tax/cost approval. Protect deletion/retention override with a separate role.
- Back up secrets/keys through an independent secret-recovery process; never embed them in the database archive.
- Record database identity/version, migration head, WAL/recovery position, checksum, size, encryption/key ID, start/end, destination object version and retention.
- Alert on missed/late backup, abnormal size, checksum failure, WAL gap, destination failure or expiring key/certificate.
- Restore a recent point into an isolated access-controlled environment quarterly and before engine/storage/key changes. Never copy Production data into ordinary disposable development tests.

The exact restore sequence and evidence controls remain in the [Backup and Disaster Recovery Runbook](after_four_backup_disaster_recovery_runbook.md).

## 3. Private monitoring

No metrics, Docker socket, database console or dashboard is public. Send redacted health/events outbound to an approved monitor, or access dashboards only through the private operator network.

| Signal | Minimum check | Escalation |
|---|---|---|
| PC/Windows | heartbeat, uptime, unexpected reboot/update | page on sustained loss |
| WSL2/Docker | engine/container availability, restart loop | page; capture Windows/Docker events |
| Rails | public and private edge process health; backend readiness | page on consecutive failure |
| PostgreSQL | readiness, connections, locks, storage, backup/WAL freshness | page before saturation/data risk |
| Redis security store | availability, memory, latency, restart | page because protected requests fail closed |
| Disk/SSD | free space trend, volume/physical health | warn at approved runway, page on critical/health change |
| CPU/memory/thermal | sustained pressure and OOM/restart | investigate capacity/thermal cause |
| Cloudflare tunnel | connector health and public synthetic transaction | page on outage or unexpected route |
| LAN-only private Root | trusted TLS/DNS reachability from an approved same-LAN probe; firewall rule drift | alert on-site; never add public or remote fallback |
| Security | repeated auth failure, Root/Owner recovery, privilege/support change, unknown Host/path probes | security review with redacted metadata |
| Domain/certificates | public domain/Cloudflare and internal Root TLS expiry/renewal | alert well before expiry |
| Queues/email | oldest due job, stale lease, terminal delivery/provider error | bounded operational escalation |

Logs must be structured and redacted. Exclude cookies, authorization headers, tokens, credentials, WebAuthn payloads, recovery material, recipient content, connection URLs and provider secrets. The checked Windows Compose applies Docker `json-file` rotation to every long-running service, defaulting to five 10 MiB files per container (`AF_LOG_MAX_SIZE` and `AF_LOG_MAX_FILES`). Treat this as a local disk-safety ceiling, not durable audit retention: monitor Docker disk use, export only approved redacted security evidence, and define external retention/access before collection. Validate rendered `logging.options` and rehearse rotation before launch; never disable the bound merely to preserve incident logs.

## 4. Recovery modes

- **Power/PC/SSD loss:** preserve failed media, restore images/secrets/database onto a clean verified host, validate offline, then cut over.
- **ISP/router/tunnel loss:** public application is unavailable; restore outbound connectivity. Never expose inbound router ports.
- **LAN/DNS/Root TLS loss:** Root is unavailable by design; recover on-site without creating a VPN, Tailscale or public fallback.
- **Windows/WSL/Docker failure:** capture versions/events/storage, controlled restart, then verify every service and database ledger.
- **Bad release/migration:** stop writers, preserve recovery point and evidence; prefer compatible rollback/forward repair. Irreversible schema change requires the DR/change process.
- **Compromise:** isolate public/private connectors, revoke identities/keys, retain logs/storage, determine recovery point and rotate secrets before restoration.

Every recovery ends with data control totals, migration/privilege checks, auth/scope probes, public/private negative tests, worker/idempotency verification and Owner sign-off.
