# AFTER FOUR Production Security Assessment

**Document status:** ACTIVE  
**Assessment state:** Local application/configuration assessment complete; external controls unverified  
**Document ID:** `AF-PLATFORM-SEC-ASSESS-001`  
**Assessment date:** 2026-12-06  
**Scope:** whole Rails/React repository with emphasis on Platform Administration, identity, notifications, deployment and PostgreSQL

## 1. Executive result

The local implementation preserves the fail-closed identity model and adds production-oriented notification confidentiality, exact-recipient routing, provider replay controls, host/security headers, least-privilege file-backed secrets, operational delivery metrics and a verified logical restore. Static architecture/security/dependency gates currently pass. Production cloud, edge, database, backup encryption/PITR, provider/DNS, alert routing, custodian assignment and incident exercise remain unverified external controls.

## 2. Control assessment

| Area | Implemented local evidence | Remaining risk / activation |
|---|---|---|
| Authentication | separate Root/Owner/Workforce identities; WebAuthn Root/Owner; opaque server sessions; target-bound step-up; shared dedicated Redis rate limits that fail closed; session/factor revocation | physical authenticator/attestation policy, real RP/origin/TLS ceremony and deployed Redis outage/alert drill require external validation |
| Root recovery | delayed two-custodian codes, distinct authorization, replay/cancel/expiry, session/factor invalidation, healthy-Root material rotation | named custodians, independent channels, physical custody and drill; Root-email-loss plan must be practiced |
| Authorization/tenancy | trusted contexts, server-side policy, Brand/Organization/Branch scope, fail-closed IDs, separate database executor, no Root business-data bypass | external penetration test and Production database grant evidence pending |
| CSRF/origin/CORS | exact-origin checks plus per-session CSRF on mutations; secure `__Host-` cookies; no broad CORS middleware | deployed reverse proxy/same-site frontend route must be validated; do not add wildcard credentialed CORS |
| API/browser | bounded inputs/pagination, no-cache privileged responses, explicit host authorization, SSL/HSTS, frame/content/referrer/permissions headers | WAF/body/time limits and real header/TLS scan pending |
| Audit integrity | append-only Platform evidence and PostgreSQL controls; notification attempts/provider events retained | external log immutability/SIEM custody and clock-source monitoring pending |
| Notifications | AES-256-GCM payload/address encryption, independent HMAC digest, exact fixed Root/identity recipient, signed raw-body webhooks, replay ledger, bounded retry/idempotency/suppression | real provider/DNS/deliverability/privacy review and key-manager rotation drill pending |
| Secrets | production runtime fail-closed; file-backed DB/Rails/notification/provider secrets; process mount isolation | managed secret store, access reviews and rotation evidence pending |
| Dependencies | Bundler Audit and npm audit clean after lockfile remediation; Brakeman clean | automated recurring review/SBOM/image scan and supplier policy pending |
| Database | PostgreSQL constraints, migration role/object owner/runtime separation, UTF-8 readiness, disposable migration tests | Production engine/parameter/TLS/HA/PITR and connection budget pending |
| Queue | PostgreSQL Solid Queue, durable notification outbox, leases/idempotency/health counts; Redis is limited to ephemeral distributed security throttling | worker freshness alert and Production capacity/outage drill pending |
| Backups/DR | local custom-format backup/restore matched migration/table/constraint/Price counts | managed encrypted backup, immutable off-site retention, WAL/PITR and failover test pending |
| Files/uploads | Active Storage and public upload capability are not enabled in this repository | reassess before adding any upload/parser feature |
| Logging/privacy | structured JSON, request IDs, parameter filtering, safe webhook/delivery logs, no recipient in operational metrics | external collector redaction/retention/access and privacy/legal approval pending |

## 3. Verification results

- RuboCop: **1,063 files, 0 offenses**.
- Packwerk: validation successful; **1,051 files, 0 offenses and 0 stale violations**.
- Brakeman 8.1.1 against Rails 8.1.4.1: **0 errors, 0 warnings**.
- Bundler Audit 0.9.3 with advisory DB commit `254155b0…`: **0 vulnerable gems**.
- npm audit initially identified vulnerable development transitive versions of `cross-spawn` and `minimatch`; `npm audit fix` updated the lockfile within declared ranges and the repeat result is **0 vulnerabilities**.
- Zeitwerk eager-load check: **pass**.
- Local backup/restore: **pass**, including all 57 Price rows and the latest notification schema/control totals.

These tools do not prove absence of vulnerabilities. Full regression/browser and production-topology results are recorded in the final integration report after execution.

## 4. High-priority external gates

1. Approve and provision Production hosting/network/database/KMS/backup/monitoring ownership.
2. Complete real TLS/header/WAF and PostgreSQL TLS/grant/HA/PITR validation.
3. Complete Resend account, sender DNS, exact-recipient canary, signed webhook, bounce/complaint and outage exercises.
4. Assign Root recovery custodians/independent channels and execute a controlled physical drill.
5. Exercise Root admission under `platform-root-owner-admission-v1` and the non-admission
   `qualified-majority-v2` lifecycle actions in an authorized staging operating drill; verify
   notification/reconciliation monitoring and retained historical evidence.
6. Run an independent penetration/privacy review before Production activation.
