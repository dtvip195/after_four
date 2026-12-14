# AFTER FOUR Production Infrastructure Architecture

**Document status:** ACTIVE  
**Implementation state:** Configuration baseline implemented; hosting activation pending  
**Document ID:** `AF-PLATFORM-INFRA-001`  
**Date:** 2026-12-06

## 1. Deployment shape

```text
Internet
  → managed TLS / WAF / load balancer
  → same-site static web origin and private reverse proxy
      ├→ compiled React assets (unprivileged Nginx runtime)
      ├→ runtime Rails API (runtime PostgreSQL role)
      └→ authentication Rails API (authentication executor role)

private worker network
  → Solid Queue worker/scheduler (runtime PostgreSQL role)
  → Resend HTTPS API

private data network
  → PostgreSQL primary + managed backups/PITR
  → dedicated security rate-limit Redis (ephemeral counters only)
  → migration job (migration role, SET ROLE object owner)
  → one-shot provisioning job (provisioning authority; no Rails secret)
```

The checked Rails production image is multi-stage, runs as UID/GID 10001, has a read-only root, drops all Linux capabilities, enables `no-new-privileges`, and uses bounded `noexec,nosuid` tmpfs mounts. The separate frontend image builds with Node and runs only compiled assets in Nginx as UID/GID 101; Node/npm are absent from that runtime. PostgreSQL is unpublished. Only the edge joins the public network. The local proof topology separates runtime, authentication, migration, provisioning and database credentials.

The reverse proxy must terminate or receive trusted managed TLS, preserve the exact `Host`, set `X-Forwarded-Proto=https`, replace rather than trust client forwarding headers, impose request/header/body/time limits, and route credential submission only to the authentication process. Production Rails forces SSL/HSTS, authorizes explicit hosts, uses `__Host-` secure cookies, returns defensive frame/content/referrer/permissions headers, and keeps privileged responses uncached.

## 2. Network and administrative boundaries

- Publish only TCP 443 at the edge. Redirect 80 to 443 outside the application.
- Require TLS 1.2 or newer and prefer TLS 1.3; automate certificate renewal and expiry alerts.
- Keep Rails, workers and PostgreSQL on private subnets/security groups. PostgreSQL accepts only named application/migration/backup sources.
- Do not expose Rails consoles, database consoles, Solid Queue administration or provider dashboards publicly.
- Administrative access uses named SSO identities, phishing-resistant MFA, short-lived elevation, device controls and audit logs. No shared SSH/database accounts.
- Runtime roles cannot create/alter/drop schema, bypass RLS-style scope rules, own tables or grant privileges. Migration and provisioning credentials are one-shot release secrets, not mounted into runtime.
- Controlled Support Access remains application-mediated, Brand-approved, scoped, time-limited, read-only and auditable; infrastructure access does not create a hidden business-data bypass.

## 3. Service choices

PostgreSQL remains authoritative for business data, notifications and Solid Queue. No Redis dependency is introduced for notification reliability. A dedicated Redis service is required only to share security rate-limit counters across Rails processes; rate-limit store failure denies the protected request, and the counters are deliberately non-authoritative and non-persistent. The checked proof pins the Docker Official Image `redis:8.10.4-alpine3.23` from the supported GA 8.10 line, keeps it unpublished on the private data network, runs it as UID/GID 999/1000 with a read-only root and no capabilities, and supplies a separate password/URL secret pair. The existing optional Redis cache remains non-authoritative; Sidekiq is staged but not activated. See the [official image tags](https://hub.docker.com/_/redis/tags?name=alpine) and [Redis Open Source version policy](https://redis.io/docs/latest/operate/oss_and_stack/install/version-mgmt/).

Resend is the selected outbound email provider, but email delivery remains disabled until the external activation runbook passes. Provider credentials and notification encryption/digest keys are file-backed secrets mounted only into runtime/worker services. Authentication, migration, provisioning and database services do not receive provider keys.

## 4. Secrets and environment separation

Use distinct accounts/projects, databases, credentials, encryption keys, provider keys, webhook secrets and sender domains for development, staging and Production. Store Production values in a managed secret manager that supports access audit, versioning and rotation. Never place secrets in images, compose files, CI logs, shell history, frontend builds or provider tags.

Production runtime boot fails closed without:

- its process-specific database URL and Rails secret;
- explicit Browser origin and allowed host configuration;
- a versioned 32-byte notification encryption key ring;
- an independent 32-byte notification address-digest key; and
- an explicit sender address.
- a dedicated security Redis URL for every Rails process that eager-loads the protected controllers.

Provider API/webhook secrets become mandatory when network delivery is enabled. Prior encryption keys must remain available while any retained ciphertext names their key ID.

## 5. Capacity and connection budget

Before deployment, calculate the PostgreSQL connection cap as the sum of every runtime/authentication/worker process pool plus migration/backup/operator reserve. `RAILS_MAX_THREADS` bounds each process pool. Start with one web process per service and one worker/scheduler process, measure transaction latency and queue age, then scale without consuming the reserve. Define provider API rate limits and scheduler batch throughput against real volume; never increase retry concurrency in response to a provider outage.

## 6. Health and observability

- `/health/live` proves process liveness only.
- `/health/ready` proves database connectivity/UTF-8 invariants; invalid Production notification configuration prevents runtime boot.
- Root-only Platform Operations reports delivery state counts, overdue rows, stale leases, orphaned webhooks, suppressions and oldest due time without recipient/content data.
- Structured JSON logs include timestamps, severity, service and request ID. Parameter filtering covers credentials, addresses, cookies, CSRF, tokens, cryptographic material and provider signatures/payloads.
- Alert on 5xx/error rate, authentication denials/anomalies, privilege changes, Root recovery, Support Access, migration/provisioning activity, database saturation/replica lag, backup/PITR failure, queue age, stale leases, terminal email failure/bounce/complaint and webhook rejection spikes.
- Alert on security Redis availability, connection saturation, latency, memory pressure, restarts and fail-closed rate-limit store errors; a Redis loss must never fall back to process memory.

External log, metrics, tracing, dashboard and paging products are not selected by repository code. The hosting decision must support encrypted transport/storage, least-privilege ingestion, retention controls, redaction and named on-call ownership.

## 7. Unverified external controls

No Production cloud account, TLS endpoint, firewall, secret manager, managed PostgreSQL, WAF, SIEM, alert receiver, provider account or DNS record was accessed. The architecture is locally testable configuration, not evidence that those external controls exist.
