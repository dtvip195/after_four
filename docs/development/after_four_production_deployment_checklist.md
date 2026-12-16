# AFTER FOUR Production Deployment Checklist

**Document status:** ACTIVE  
**Release state:** Ready for authorized release preparation; not deployed  
**Document ID:** `AF-PLATFORM-DEPLOY-001`  
**Date:** 2026-12-06

## Change approval and evidence

- [ ] Explicit Production deployment and migration authorization recorded.
- [x] Owner admission policy recorded: Root-only `platform-root-owner-admission-v1`, 2026-12-16,
  [ADR-0027](../architecture/adr/0027-platform-root-owner-admission-authority.md); non-admission
  lifecycle governance remains under amended [ADR-0021](../architecture/adr/0021-qualified-majority-owner-governance.md), and existing v1/v2 admission evidence retains its recorded policy.
- [ ] Release commit and both backend/frontend image digests are immutable; complete diff and dependency review approved.
- [ ] CI passes backend suite, frontend type/lint/build, migration/structure checks, Packwerk, RuboCop, Brakeman, Bundler Audit and npm audit.
- [ ] Known 57 Price rows and provenance gate documented; no bypass or invented actor exists.
- [ ] Rollback/forward-fix owner, incident commander and maintenance window named.

## Infrastructure and secrets

- [ ] Exact public and internal Root hostnames/origins/RP IDs recorded; public Cloudflare mapping contains no Root route and ends in default `404`.
- [ ] Private Root binds only the server's static LAN address, terminates trusted TLS, and has an exact Windows Firewall allow for the approved internal LAN CIDR/Private profile with default inbound denial and no broader rule.
- [ ] Internal DNS, certificate SAN/chain/expiry, same-LAN positive probe, off-LAN negative probe, router port-forward absence and Docker Desktop source-address behavior verified. No VPN/Tailscale exception exists.
- [ ] Public edge denies Root UI/API/bootstrap/recovery under alternate hosts, encoded paths, dot segments and normalization; private edge denies business surfaces.
- [ ] TLS/HSTS, allowed hosts, forwarding headers, ingress-plane replacement, WAF/rate limits and private service/database networks verified.
- [ ] Runtime, authentication, migration, provisioning, worker and backup credentials are distinct and least privilege.
- [ ] Rails, notification key ring/digest key, Resend API/webhook secrets and database URLs provisioned through audited file-backed secrets; no value appears in image/logs.
- [ ] Dedicated security rate-limit Redis is private, authenticated, isolated from cache/queue roles, monitored, and supplied to every Rails process through its audited URL secret.
- [ ] Database connection budget includes all pools and operator/migration/backup reserve.
- [ ] Structured logs, metrics, dashboards and paging routes tested with redaction.
- [ ] Current backup, WAL continuity and isolated restore evidence meet approved RPO/RTO.
- [ ] Windows build/ESU/support state, WSL2/Docker versions, CPU architecture, SSD health/free space, firewall, UPS and wired network accepted on the actual café PC.

## Pre-deploy

- [ ] Record database engine/version, migration head, row/control counts and backup/PITR point.
- [ ] Run migration impact/locking plan; confirm PostgreSQL 18 client compatibility and sufficient disk/connection capacity.
- [ ] Keep email network delivery disabled for initial schema/application rollout.
- [ ] Verify Root recovery custodians/channels and incident contacts; do not perform destructive recovery on live Root.
- [ ] Provider/DNS activation runbook complete if email is in this release.

## Ordered release

1. [ ] Put release monitoring/change record in active state.
2. [ ] Run one-shot migrations with the migration credential and object-owner role; capture output/timing.
3. [ ] Run database privilege provisioning/check; runtime must not own/alter schema.
4. [ ] Deploy authentication and runtime APIs with external dispatch disabled.
5. [ ] Verify the compiled SPA, deep-link fallback, `/health/live`, `/health/ready`, exact host/TLS/security headers, database identity and a shared security rate-limit counter across runtime/authentication processes.
6. [ ] From a public/off-LAN client prove all Root paths and the private socket fail; from an approved client on the same internal LAN validate trusted TLS and run Root authentication/step-up. Run Owner/Workforce authentication, authorization, CSRF/origin and cross-tenant smoke tests publicly.
7. [ ] Verify Brand/Owner/Workforce/Support/Audit functions without changing Production business data beyond approved canaries.
8. [ ] Start one Solid Queue worker/scheduler; verify queue freshness and no stale leases.
9. [ ] Verify separate notification inboxes and pending exact-recipient deliveries.
10. [ ] If separately authorized, execute provider canary and enable delivery in bounded batches.

## Go/no-go and rollback

No-go on migration error, schema/grant mismatch, Price provenance discrepancy, unknown data loss, authentication/authorization regression, cross-tenant access, recipient mismatch, invalid signature acceptance, missing backup/restore evidence, excessive queue age or absent incident ownership.

Also no-go on any public/off-LAN Root response, public/private Host confusion, direct Rails/database/Redis exposure, untrusted or mismatched Root TLS, a broad firewall rule, unsupported Windows host, unverified image architecture/digest, or missing independent backup.

Prefer forward repair after a committed migration. Do not run an unsafe down migration on Production. Application rollback must remain compatible with the migrated schema; otherwise stop writes and use the reviewed recovery plan. Disabling email dispatch is safe and preserves the outbox. Database restore requires the DR runbook and explicit restore approval.

## Post-deploy

- [ ] Record image/commit, migration head, privilege check, canary IDs and observed metrics.
- [ ] Observe errors, authentication anomalies, DB saturation, queue age, stale leases, email terminal states/webhooks and backup continuity through the agreed window.
- [ ] Reconcile provider/local delivery state without exposing addresses/content.
- [ ] Confirm audit events and no default Root business-data access.
- [ ] Close or escalate the change record; schedule remaining governance-drill/custodian/provider/hosting actions.
