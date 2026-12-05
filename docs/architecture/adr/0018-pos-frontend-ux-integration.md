---
status: accepted
date: 2026-12-06
---

# ADR-0018: POS frontend and UX integration

**Document status:** CANONICAL

**Decision status:** Accepted

**Implementation status:** Engineering complete with recorded limitations; not deployed or Production authorized

**Owner classification:** `OWNER_DELEGATED_POS_FRONTEND_UX_DECISION`

**Decision date:** 2026-12-06

**Provenance:** The Owner authorized autonomous research, design, implementation, testing,
documentation, pull-request delivery, and safe merge of the bounded POS Frontend & UX
Integration workstream. This decision does not authorize deployment, Production data or
transactions, provider onboarding, or Production Authorization.

**Related decision:** [ADR-0019](0019-pos-frontend-design-system-and-operational-ux.md)
establishes the delegated Design System baseline and later operational UX safeguards. It does
not change the backend authority boundaries in this ADR.

## Context

POS 2B through POS 2F provide authenticated Branch-scoped reads, commercial Catalog and
quotes, Order commands, Payment settlement and financial correction commands, and
Preparation execution. Before this decision, the browser application represented Catalog
administration but retained an isolated demonstration POS and did not expose the supported
Order, Payment, Refund, reconciliation, or Preparation workflows.

The backend remains the authority for identity, Branch scope, capabilities, commercial
terms, totals, transitions, concurrency, idempotency, settlement, Refunds, and Preparation.
The current API does not provide full Order item/version recovery after browser reload, a
production MFA initiation ceremony, or read endpoints for Reconciliation Case and Refund
detail. Provider settlement, split tender, Cash Management, cancellation, remake, station
capacity, and handover are also absent.

## Decision

### Frontend boundary

The React application exposes five supported authenticated workspaces:

- Operations dashboard (`/dashboard`);
- counter POS (`/pos`);
- Orders and financial operations (`/orders`);
- Preparation execution (`/kitchen`); and
- existing Catalog administration (`/menu`).

Unsupported table, delivery, and simulated payment workflows are not presented as working
navigation. Their unrelated historical source is not authority for a route or business
outcome. Feature-specific state, contracts, components, and API calls remain in
`frontend/src/features/pos/`; reusable UI primitives remain business-agnostic.

### Trust and state ownership

The opaque Identity Session cookie remains server-managed and inaccessible to application
code. The CSRF token issued at sign-in is held in session storage only for the current browser
session. A restored authenticated cookie without its CSRF evidence is read-only; the UI does
not manufacture command readiness. Logout is reported as complete only after the server has
destroyed the Session.

The selected Branch is a navigation target, never authority. It is chosen only from the
server-filtered POS context directory, revalidated when that directory reloads, and sent on
Branch-nested requests. The backend still resolves Organization ancestry, effective Role and
Employee assignments, capability, action-bound MFA, and resource ownership for every call.

Every response entering operational state is decoded from `unknown`. A malformed success
representation is an explicit retryable representation error and does not become business
state. Server error code, retryability, field errors, request ID, and `Retry-After` remain
available to the UI. A transport failure is an unknown outcome, not a failure result.

The browser never recalculates an authoritative price or total. Menu and quote data come from
Catalog; Draft Order representations and repricing come from Orders; settlement, evidence,
reconciliation, Refund, and redacted activity representations come from Payments; tickets and
versions come from Preparation. The absence of a complete Order-detail recovery contract is
shown honestly: a Draft being edited is not claimed to survive reload or Branch change.

### Commands, retry, and concurrency

One idempotency key belongs to one visible command intent. A retry of an unknown transport
outcome retains that key; a changed intent rotates it; an authoritative response or definitive
server rejection releases it. Versioned commands use the last decoded server version in a
quoted `If-Match` token. The UI asks the operator to refresh authoritative state after a
conflict and never performs last-write-wins recovery.

Cash success and approved bank evidence use the existing settlement boundaries. Refund
request, Owner approval, and execution use separate backend commands. Preparation appears
only after the supported settlement handoff and the browser never receives worker-database
authority. The UI renders redacted financial activity and does not log or display raw evidence
digests, external references, credentials, or database authority.

The financial activity route is a safe `GET`. Session authentication, exact review capability,
MFA, Branch/resource scope, cursor validation, redaction, and protected database access still
apply. Mutation-only Origin and CSRF filters do not apply to that safe read because ordinary
same-origin browser GET requests do not carry an `Origin` header.

### Dependencies and presentation

No runtime dependency is added. React, React Router, the existing shadcn/Radix primitives,
Lucide icons, Tailwind tokens, `fetch`, and the existing Playwright installation satisfy the
demonstrated requirements. A new global state library, query cache, schema package, payment
SDK, or UI library would add operational surface without closing a current seam.

The existing neutral visual foundation is retained. Workspaces provide semantic headings,
landmarks, labelled controls, keyboard focus, visible command/recovery feedback, and layouts
verified at supported desktop and tablet widths. Responsive presence does not imply support
for a backend capability that is absent.

## Consequences

The browser now exercises the integrated POS 2B–2F contracts without a parallel business
model or mock success path. Server denials remain visible and are verified against real
Branch Staff and Owner sessions. Unknown outcomes, stale versions, expired Sessions, missing
CSRF evidence, empty queues, unsellable Catalog entries, and unavailable reads remain explicit
states.

The following remain limitations rather than simulated features:

- no browser-accessible production MFA/step-up initiation ceremony;
- no full Order item/version read model for Draft recovery after reload;
- no Reconciliation Case or Refund detail query after reload;
- no provider automation, QR/card gateway, split/partial tender, or provider Refund execution;
- no Cash Session/drawer, cancellation, remake, station, capacity, printing, or handover UI;
- no Production deployment configuration, monitoring acceptance, real Catalog publication
  authority, Operational Acceptance, or Production Authorization.

Frontend engineering completion does not change any of those authority boundaries.

## Verification contract

The workstream is verified by frontend type checking, lint, production build, pure critical
invariant and transport/component tests, real-API authentication and Catalog regressions, real
Owner settlement / Preparation / Refund / reconciliation flows, offline retry, duplicate
replay, stale-version rejection, loading/empty/failure states, Branch Staff denial and
cross-Branch concealment, later-page Preparation polling preservation, responsive viewport
checks, focused Payment request tests, and the repository's backend, architecture, static,
and security gates. Database-backed tests use disposable PostgreSQL and must not mutate a
shared or Production database.
