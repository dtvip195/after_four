# AFTER FOUR Production Infrastructure Architecture

**Document status:** ACTIVE  
**Implementation state:** Public/LAN-only container baseline implemented; physical-host activation pending
**Document ID:** `AF-PLATFORM-INFRA-001`  
**Date:** 2026-12-06

## 1. Deployment shape

```text
Internet → Cloudflare Tunnel (outbound, no router forwarding)
  → public_edge (exact public host; Root UI/API denied)
      ├→ compiled React assets
      ├→ runtime Rails API
      └→ authentication Rails API

authorized computer on the same internal LAN → trusted HTTPS on static server LAN address
  → private_root_edge (exact internal host; Root surfaces only; TLS terminated here)
      ├→ Platform Root SPA
      ├→ Root runtime API
      └→ Root authentication/bootstrap/recovery API

private worker network
  → Solid Queue worker/scheduler (runtime PostgreSQL role)
  → Resend HTTPS API

private data network
  → PostgreSQL primary
  → least-privilege logical backup stream → age encryption → off-host restic repository
  → dedicated security rate-limit Redis (ephemeral counters only)
  → migration job (migration role, SET ROLE object owner)
  → one-shot provisioning job (provisioning authority; no Rails secret)
```

The checked Rails production image is multi-stage, runs as UID/GID 10001, has a read-only root, drops all Linux capabilities, enables `no-new-privileges`, and uses bounded `noexec,nosuid` tmpfs mounts. The separate frontend image builds with Node and runs only compiled assets in Nginx as UID/GID 101; Node/npm are absent from that runtime. PostgreSQL is unpublished. Only `public_edge` joins the public-tunnel network; the cloudflared connector has no route to `private_root_edge`. Public edge/authentication share `public_application`. Private Root edge alone joins its non-internal `private_ingress` network for the explicitly bound LAN TLS listener and separately shares the internal `private_root` network with backend runtime. Authentication has no private-edge route. The local proof topology separates those networks and runtime, authentication, migration, provisioning and database credentials.

The initial runtime target is Windows 11 with WSL2 and Docker Desktop. Images are built on the MacBook and pulled/imported by immutable reference; the runtime host does not contain application source or build toolchains. Exact edition/build support, architecture, resource allocation and hardware acceptance remain external gates.

The public proxy receives trusted managed TLS from Cloudflare. The private Root edge terminates TLS directly from file-backed certificate/key secrets, permits only TLS 1.2/1.3, preserves the exact `Host`, sets `X-Forwarded-Proto=https`, replaces rather than trusts client forwarding headers, and imposes request/header/body/time limits. Password and business WebAuthn credential operations route only to the authentication process. Platform Root, Owner and Workforce credential workflows use their existing direct persistence adapters and therefore remain on the least-privilege runtime process; they do not grant the authentication database principal direct table access. Production Rails forces SSL/HSTS, authorizes explicit hosts, uses `__Host-` secure cookies, returns defensive frame/content/referrer/permissions headers, and keeps privileged responses uncached.

## 2. Network and administrative boundaries

- Publish no router port. Cloudflare Tunnel supplies public HTTPS outbound through a dedicated Docker network and an unpublished public edge. Private Root HTTPS binds only the server's static LAN address; Windows Firewall permits the exact internal LAN CIDR on the Private profile and denies other inbound sources by default.
- Require TLS 1.2 or newer and prefer TLS 1.3; automate certificate renewal and expiry alerts.
- Keep Rails, workers and PostgreSQL on private subnets/security groups. PostgreSQL accepts only named application/migration/backup sources.
- Do not expose Rails consoles, database consoles, Solid Queue administration or provider dashboards publicly.
- Host administration remains on-site console only. No VPN, Tailscale, shared SSH/RDP/database account, or remote Root exception is authorized.
- Public Nginx denies normalized `/platform` and `/api/v1/platform` routes and unknown hosts. Private Nginx denies all non-Root application routes. Rails independently requires the private Root origin, ingress-plane marker and raw immediate TCP peer inside the exact private proxy CIDR in Production; a public proxy cannot forge the marker into Root access.
- Business and Root WebAuthn use independent exact origins/RP IDs so the internal LAN hostname does not widen public credential authority.
- Runtime roles cannot create/alter/drop schema, bypass RLS-style scope rules, own tables or grant privileges. Migration and provisioning credentials are one-shot release secrets, not mounted into runtime.
- Controlled Support Access remains application-mediated, Brand-approved, scoped, time-limited, read-only and auditable; infrastructure access does not create a hidden business-data bypass.

## 3. Service choices

PostgreSQL remains authoritative for business data, notifications and Solid Queue. No Redis dependency is introduced for notification reliability. A dedicated Redis service is required only to share security rate-limit counters across Rails processes; rate-limit store failure denies the protected request, and the counters are deliberately non-authoritative and non-persistent. The checked proof pins the Docker Official Image `redis:8.10.4-alpine3.23` from the supported GA 8.10 line, keeps it unpublished on the private data network, runs it as UID/GID 999/1000 with a read-only root and no capabilities, and supplies a separate password/URL secret pair. The existing optional Redis cache remains non-authoritative; Sidekiq is staged but not activated. See the [official image tags](https://hub.docker.com/_/redis/tags?name=alpine) and [Redis Open Source version policy](https://redis.io/docs/latest/operate/oss_and_stack/install/version-mgmt/).

Resend is the selected outbound email provider, but email delivery remains disabled until the external activation runbook passes. Notification encryption/digest keys are file-backed secrets mounted only into runtime/worker services. The activation override mounts only the webhook signing secret into the HTTP runtime and only the Resend API key into the worker with provider egress. Authentication, migration, provisioning and database services receive neither provider secret.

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

No Production cloud account, café server, trusted Root TLS endpoint, effective Windows Firewall policy, secret manager, WAF, SIEM, alert receiver, provider account, internal DNS record or router/WLAN configuration was accessed. Production LAN enforcement is **NOT VERIFIED**. The architecture is locally testable configuration, not evidence that those external controls exist. See [ADR-0023](adr/0023-public-private-ingress-and-cafe-server-runtime.md).
