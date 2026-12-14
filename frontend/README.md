# AFTER FOUR Frontend

**Document status:** ACTIVE

React and TypeScript frontend for the AFTER FOUR cafe POS and management system. The active
application integrates the server-authoritative POS Catalog, Order, Payment, financial
activity, and Preparation contracts; browser state is not business authority.

## Requirements

- Node.js 24
- npm
- the Rails API on `http://127.0.0.1:3000`, or `VITE_BACKEND_ORIGIN` set to another local API
- PostgreSQL-backed Rails data when running real API browser tests

## Commands

```bash
npm ci
npm run dev
npm run typecheck
npm run lint
npm run build
cd ../backend && script/run_disposable_tests --command -- ruby script/run_pos_frontend_e2e
```

Run these commands from the `frontend/` directory.

Vite proxies `/api` to `VITE_BACKEND_ORIGIN` and defaults to
`http://127.0.0.1:3000`. The browser origin must match the backend `BROWSER_ORIGIN` setting.
Do not put database credentials, provider credentials, or privileged tokens in `VITE_*`
variables; those variables are public browser configuration.

## Supported workspaces

- `/dashboard` — bounded operational snapshot
- `/pos` — commercial menu, quote validation, authoritative Draft recovery, confirmation, and exact cash settlement
- `/orders` — authoritative Order detail, Payment state, Branch-scoped bank instructions,
  recoverable two-step Refund execution, reconciliation workflows, and redacted activity
- `/kitchen` — Preparation queue and versioned Item/Ticket execution
- `/service` — readiness, handoff, receipt/preparation printing, reprint, and issue evidence
- `/availability` — Branch-local stockout and restoration controls
- `/inventory` — Material, Recipe, receiving, stocktake, waste, ledger, and management-cost visibility
- `/customers` — Customer Profile, consent, privacy cases, purchase history, and Loyalty ledger
- `/cash` — Cash Session custody, count, handover, discrepancy, and controlled movement workflows
- `/daily-closing` — provisional/final Daily Closing and correction evidence
- `/notifications` — identity-scoped operational and security notifications
- `/security` — workforce passkey registration and session/action assurance
- `/menu` — Catalog administration
- `/owner/administration` and `/owner/growth` — separate Brand Owner control planes
- `/platform/administration/*` — separate Platform Root control plane

The frontend uses the opaque server Session cookie, a sign-in-issued CSRF token for unsafe
requests, server-filtered Branch targets, exact idempotency keys, and server versions. A
restored Session without CSRF evidence is read-only. Do not treat hidden controls or the
selected Branch as authorization.

## Browser tests

The Playwright suite uses real Rails endpoints and disposable test data. The repository runner
starts Rails and Vite on invocation-specific loopback ports and refuses to run outside the
authorized disposable test environment:

```bash
cd ../backend
script/run_disposable_tests --command -- ruby script/run_pos_frontend_e2e
```

Test-only assurance and Preparation drain scripts reject Production. They exist to exercise
the normal authorization and application boundaries; they do not bypass backend capability,
Role, Branch, state-transition, or database checks.

## Recorded limitations

- Financial recovery traverses the protected activity ledger in stable 100-event keyset pages and retains only Reconciliation/Refund facts between pages; it does not silently truncate an older Case or Refund.
- Real bank beneficiary values and any QR artifact remain inactive until separately approved and
  supplied to the backend. A customer claim never settles a Payment.
- WebAuthn ceremonies require a compatible browser/authenticator and the backend's approved origin configuration; browser UI cannot bypass server policy or action-bound assurance.
- Resend remains the only named external provider. SMS marketing, electronic invoice, and accounting export stay visibly gated until a provider and required legal/operational authority exist.
- Split tender, general-ledger accounting, tax calculation, external delivery-channel adapters,
  deployment, and Production activation remain outside this frontend.

See [ADR-0018](../docs/architecture/adr/0018-pos-frontend-ux-integration.md) and the
[integration architecture](../docs/architecture/after_four_pos_frontend_ux_integration.md).
