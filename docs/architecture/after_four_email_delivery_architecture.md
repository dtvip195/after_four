# AFTER FOUR Email Delivery Architecture

**Document status:** ACTIVE  
**Implementation state:** Implemented and locally verified; external activation pending  
**Document ID:** `AF-PLATFORM-NOTIFY-ARCH-001`  
**Date:** 2026-12-06  
**Owner:** Platform Notifications Bounded Context

## 1. Decision

AFTER FOUR uses a PostgreSQL-backed notification and email outbox, Solid Queue for execution, Rails Action Mailer for multipart rendering, and Resend's HTTP API behind an outbound provider port. The application records an authorized notification before any network call. Provider acceptance is `submitted`, not proof of delivery.

The fixed Platform Root destination is `dat.tlt.1208@gmail.com`. Owner and Workforce destinations come only from the exact server-side identity or invitation selected by the owning workflow. A missing ordinary-user address produces in-app-only delivery or a fail-closed workflow result; it never falls back to Root or another account.

## 2. Layered ownership

| Layer | Responsibility |
|---|---|
| Domain | immutable recipient, notification intent and email-message value objects; Root destination invariant |
| Application | publish, inbox, read state, due-delivery scheduling, dispatch classification and webhook processing |
| Infrastructure | Active Record persistence, AES-256-GCM payload encryption, HMAC address digest, Action Mailer rendering, Resend adapter and signed-webhook verifier |
| Presentation | identity-specific inbox endpoints, authenticated read mutations, provider webhook endpoint and React notification center |
| Composition | converts already-authorized Root, Owner and Workforce lifecycle events into notification intents |

The context does not decide whether an Owner may be removed, a recovery may proceed, or support access may activate. Those decisions remain in their owning Identity/Administration workflows.

## 3. Durable data model

Migration `20261206153000` creates:

- `platform_notifications`: recipient-scoped in-app history with one logical row per source event and recipient;
- `platform_notification_email_deliveries`: one encrypted email payload and exact encrypted recipient per notification;
- `platform_notification_delivery_attempts`: immutable attempt number, lease, outcome and provider reference history;
- `platform_notification_provider_events`: signed-webhook replay ledger keyed by provider event ID; and
- `platform_notification_suppressions`: bounce, complaint and manual suppressions keyed by an HMAC address digest.

PostgreSQL constraints bound recipient kinds, severities, action paths, delivery/attempt states, leases and attempt counts. Foreign keys use `ON DELETE RESTRICT`. Unique source-recipient and idempotency keys make publisher, worker and provider replay safe.

Notification publication occurs inside the business transaction for invitation, recovery, governance and support workflows. Authentication events that originate in existing security adapters first commit immutable audit evidence; idempotent reconciliation jobs then materialize the corresponding notification. The audit event is therefore the durable relay source, not process memory.

## 4. Confidentiality and content

Email addresses and rendered email payloads are encrypted at rest with AES-256-GCM. The persisted envelope includes a versioned key ID so old ciphertext remains decryptable during rotation. Address matching and suppression use a separately keyed HMAC-SHA256 digest, not a reversible plain hash. Production requires an explicit key ring and digest key; repository-derived local keys are limited to non-production.

In-app bodies contain no invitation/recovery tokens. Their action paths are relative, must start with `/`, and cannot contain a query string. Email links may include an existing purpose-bound, expiring, single-use token. Passwords, session credentials, Root offline recovery codes and private business data are prohibited. Provider tags contain category/event identifiers only.

English (`en`) is the currently implemented content locale. Event copy is centralized at composition/publisher boundaries and templates are separate HTML/text views, so additional approved locales can be added without changing delivery state or recipient authority. Locale expansion remains product content work; automatic translation is not used for security messages.

## 5. Delivery state machine

```text
pending ──claim/lease──> processing ──provider ID──> submitted
   ^                         │                          │
   │                         ├── retryable ────────────┤ email.delayed
   │                         ├── uncertain ────────────┤ email.delivered
   │                         └── permanent_failure     ├ email.bounced ─> suppression
   └──── available_at retry                             └ email.complained ─> suppression
```

Claims use a five-minute lease. Failed sends retry after 1 minute, 5 minutes, 15 minutes and 1 hour; the fifth failed attempt becomes terminal (the table permits up to ten for future controlled policy changes, but the application maximum is five). A timeout after an ambiguous provider submission is `uncertain`; it reuses the same local and provider idempotency key rather than generating new content or tokens.

The scheduler runs every minute, enqueues only delivery UUIDs, and is disabled from network delivery unless `PLATFORM_EMAIL_DELIVERY_ENABLED=true`. The outbox and in-app notification are retained while delivery is disabled.

## 6. Provider events

`POST /api/v1/webhooks/resend` consumes the raw body and `svix-id`, `svix-timestamp`, and `svix-signature` headers. The official SDK validates HMAC signatures and the five-minute timestamp window before JSON is trusted. The endpoint is rate-limited, uncached and unauthenticated only in the session sense; the provider signature is mandatory.

Known events update delivery state with monotonic precedence. Duplicate event IDs are no-ops; the same ID with a different payload digest is rejected. Authentic events with no local provider message ID are retained as `orphaned`. Bounce and complaint events create an address-specific suppression. They never redirect delivery or alter identity ownership.

## 7. API and UI isolation

Separate Root, Owner and Workforce controllers issue inbox calls with a trusted recipient kind/reference. Read and read-all mutations require their normal authenticated context, same-origin/CSRF controls and no-cache responses. The client cannot select a recipient reference. Pagination, unread count, status, category, severity and safe application links are rendered in the shared responsive Notification Center.

## 8. Configuration and observability

Required production configuration is documented in [AF-PLATFORM-EMAIL-ACTIVATE-001](../development/after_four_production_email_activation_runbook.md). Operators must monitor:

- due deliveries older than two scheduler intervals;
- `uncertain`, `retryable_failure`, `permanent_failure`, `bounced`, `complained` and `suppressed` counts;
- stale `processing` leases;
- orphaned or invalid provider events;
- Solid Queue worker/scheduler freshness; and
- notification reconciliation lag from audit events.

No recipient address, encrypted payload, token or provider secret may appear in logs or alert labels.

## 9. Verification boundary

Local PostgreSQL tests prove exact routing, ciphertext storage, recipient isolation, idempotent publication, bounded retry, uncertain-outage recovery, webhook replay handling, bounce suppression and multipart rendering. Frontend type, lint and production-build checks cover the notification UI. Actual domain authentication, delivery, inbox placement, provider bounce/complaint behavior and operational alerts require external activation evidence and remain unverified.
