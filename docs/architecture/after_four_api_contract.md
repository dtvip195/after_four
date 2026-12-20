# AFTER FOUR — API Contract

**Document status:** CANONICAL

**Last reconciled:** 2026-12-17

**Authority:** `backend/config/routes.rb`, controllers, presenters, and request specs are executable
truth. This document records stable conventions and route families; it does not duplicate every route.

## Conventions

- JSON API prefix: `/api/v1`.
- Health endpoints: `/health/live` and `/health/ready`.
- Protected browser mutations require the session cookie, accepted `Origin`, CSRF token, and exact
  authorization.
- Command endpoints require `Idempotency-Key` where the use case is retryable.
- IDs are UUID strings unless a contract explicitly says otherwise.
- Money is serialized as decimal string amount plus ISO currency; clients do not author totals.
- Collection cursors are opaque, authenticated, scope/filter-bound tokens. Invalid or cross-scope
  cursors fail closed.
- Errors use the API error envelope and stable error codes from the API Error Catalog.

## Authentication surfaces

| Actor/category | Main surface | Scope rule |
|---|---|---|
| Manager/Staff browser — Brand Operational Session | `POST /api/v1/auth/session` and `/api/v1/auth/session*` | Brand login plus server-selected Branch membership |
| Workforce mobile | `/api/v1/mobile/session` | Same authority with native transport adapter |
| Owner — Brand Operational Session | `/api/v1/owner/authentication/verification`, `/api/v1/owner/session`, `/api/v1/owner/step-up/*` | Brand derived from active assignment; shared ordinary browser cookie category |
| Platform Root | `/api/v1/platform/root/*` | Isolated singleton Root policy |

`GET /api/v1/auth/session-availability` is an anonymous-safe discovery hint for ordinary
browser sessions. It returns `204` when no valid operational session is available, or
`200` with only `{ "kind": "owner" }` or `{ "kind": "workforce" }` after server-side
session validation. Responses are `no-store` and vary by cookie. The hint provides no
identity, capabilities, CSRF token, or resource authority; clients must use the protected
session read and each operation remains independently authorized. Protected session reads
continue to return `401` when unauthenticated. This surface does not discover Root sessions.

Root PIN reset and TOTP recovery use separate `/platform/root/recovery/pin-reset*` and
`/platform/root/recovery/totp*` families. Root-only WebAuthn routes are explicitly under
`/platform/root/migration/webauthn/*`.

There is no Organization API and no ordinary-account WebAuthn/MFA API.

## Administration surfaces

- Platform Root: `/api/v1/platform/administration/brands*`, `/owners*`, `/security`, `/audit-events`,
  `/owner-invitations*`, `/governance-proposals*`, `/support-access`, `/settings`, and `/operations`.
- Owner Dashboard: `GET /api/v1/owner/dashboard`.
- Owner Brand/workforce/onboarding: `/api/v1/owner/brand/*` and
  `/api/v1/owner/administration/*`.
- Owner Permission Profiles: `/api/v1/owner/settings/permissions/*`.
- Owner Growth: `GET /api/v1/owner/administration/growth-overview`.
- Owner assignment acceptance: `POST /api/v1/owner/invitations/acceptance`.
- Owner lifecycle governance: `/api/v1/owner/administration/governance-proposals*`.

All Owner Brand context is server-derived. A resource identifier in a path never expands the active
assignment.

Only the isolated Root channel may create an Owner identity or issue/revoke an Owner assignment
invitation. Existing Owners do not approve admission. Owner governance proposal action `add` is
rejected; lifecycle proposal actions remain available under their separate policy.

## Catalog surfaces

- Brand administration: `/api/v1/brands/:brand_id/catalog/*`.
- Branch commercial administration:
  `/api/v1/brands/:brand_id/branches/:branch_id/catalog/*`.
- Workforce reads/quotes/availability:
  `/api/v1/branches/:branch_id/catalog*` and `/catalog-quotes`.

Catalog commands require exact effective capability authority from a pinned role/profile revision or
current ownership. Price publication remains fail-closed until its Owner policy is decided.

## Branch operational surfaces

Every route below is nested under `/api/v1/branches/:branch_id` and revalidates either the authenticated
Owner's current ownership and selected active same-Brand Branch or the workforce actor's selected
active membership and exact effective capability:

- Orders: `/orders`, item mutations, repricing, confirmation, table reference, cancellation, remakes.
- Payments: payment state, cash confirmation, bank evidence/reconciliation, refunds, recovery.
- Preparation: tickets/items, dispatch, handoff, execution, recovery.
- Cash: cash session, counts, close/forced close, discrepancy, handover, movements.
- Daily Closing: `/daily-closing`, `/provisional`, `/finalization`.
- Catalog/menu/availability and authoritative quotes.
- Inventory, Customers, Loyalty, Print Jobs, and mobile command reconciliation.

Every Order-derived response requires an Orders-owned trusted read scope. Workforce authority without
`pos.orders.history.read` is limited to the selected Branch's current calendar day in its configured
business timezone; that limit also applies to direct detail, customer purchase history, Print Job
listing/source validation, receipts, search, export, reports, and Staff-reachable internal adapters.
Current ownership and workforce authority with `pos.orders.history.read` may read selected-Branch
history. A raw Branch or source identifier never creates a broader scope.

`GET /api/v1/branches/:branch_id/orders/:order_id/cancellation` returns a stable object with
`cancellation_case` (nullable) and `eligibility`. Eligibility contains `cancellable` and a nullable
public blocker code: `refund_required`, `financial_outcome_unknown`,
`preparation_recovery_required`, or `order_not_cancellable`. The server derives it from locked-domain
Order, Payment, and Preparation rules for commands; the UI never recreates those rules.

## Resource and authority rules

1. Path IDs locate a candidate resource.
2. The server derives the authenticated actor and Brand.
3. Brand Management proves Branch ancestry.
4. Access Control proves current ownership or membership and exact effective capability.
5. The owning use case proves resource state and business invariants.
6. PostgreSQL enforces cross-scope and lifecycle constraints.

A request body cannot override actor, Brand, Branch, role/classification, capability, Price, total,
approval identity, or final lifecycle state.

## Compatibility policy

Removed Organization, legacy Role Assignment, and business WebAuthn/MFA endpoints return no
compatibility response. Legacy Owner/workforce cookie names are read-only transition inputs; new
browser logins issue the Brand Operational Session cookie. ADR-0028 approved Owner POS entry through
current active ownership and a server-selected active same-Brand Branch; no workforce membership or
synthetic Owner role is created.

## Historical link map

<a id="18-stage-e-customer-loyalty-and-growth-contract-amendment"></a>
<a id="210-pos-milestone-2c-authoritative-catalog-candidate"></a>
<a id="27-authentication-and-session-behavior"></a>
<a id="29-implemented-pos-milestone-2b-read-only-surface"></a>
<a id="5-product-and-menu-contracts"></a>
<a id="6-pos-and-sales-contracts"></a>
<a id="61-order-commands"></a>
<a id="62-payment-commands"></a>
<a id="gaps-carried-forward-not-silently-solved"></a>

