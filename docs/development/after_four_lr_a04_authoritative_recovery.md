# LR-A04 authoritative recovery

**Document status:** ACTIVE

## Delivered scope

LR-A04 restores persisted work after a browser or application interruption without treating React state as a source of truth.

- Orders owns authoritative Draft detail through `GET /api/v1/branches/:branch_id/orders/:id`.
- Payments owns the Reconciliation Case and Refund recovery projection through `GET /api/v1/branches/:branch_id/orders/:order_id/payment-recovery`.
- No database migration, new financial state, provider integration, audit producer or deferred POS-2A capability is introduced.

Both reads authenticate the current business session, resolve the effective Branch authority on the server and conceal resources outside that Branch. Ordinary Order reads continue to use the existing Orders read capability without adding blanket Staff MFA. Financial recovery retains the existing `pos.payments.review.read` capability and its approved Owner/Branch Manager MFA requirements.

## Staff workflow

### Draft

Creating a Draft updates the POS URL to `/pos?order=<order-id>`. Reloading or reopening that URL retrieves the full persisted Order version and item lines before allowing another mutation. The Orders page also accepts `/orders?order=<order-id>`, displays authoritative detail, and offers **Tiếp tục trong POS** only for a Draft.

If the detail read fails, the interface shows the server error and does not silently create or substitute another Draft. The operator can retry the read or explicitly discard the invalid link.

### Reconciliation Case and Refund

Opening `/orders?order=<order-id>` for a non-Draft loads payment status, preparation status, redacted financial activity, and a recovery snapshot. Existing Cases and Refunds are selectable records; operators never re-enter a Case or Refund identifier from browser memory.

The snapshot reports each current status, redacted evidence, execution attempts, intervention indicator and actions valid for that persisted state. Actual commands still pass through the existing authorization, idempotency, audit and database enforcement paths.

After every command attempt—including a transport failure—the frontend performs a fresh status read. A timeout is shown as an unknown outcome, not as proof of failure. The operator must inspect the refreshed authoritative state before retrying the same intent; the existing command-intent registry retains the original idempotency key for an unknown outcome.

## Consistency and limits

The Payment recovery query projects existing append-only activity; it does not create a competing financial aggregate. It fails closed when activity is orphaned, contradictory, malformed, or not chronologically compatible with the existing Case/Refund state machines.

The protected activity function returns stable keyset pages ordered by descending occurrence time, then activity type and identifier. Recovery now traverses every page at the existing maximum page size of 100. It validates each page through the existing Payments query contract and retains only Reconciliation and Refund facts between pages, so unrelated Payment Attempt history does not grow recovery memory. There is no arbitrary event-count ceiling and older Cases or Refunds are not silently omitted.

The ledger is append-only and new facts receive server-controlled occurrence times. A concurrent fact created after the first page is therefore newer than the established cursor and is observed by the next authoritative refresh rather than being spliced into an older page. Repeated or inconsistent cursor/evidence input still fails closed.

Evidence digests, external references, idempotency keys and other secrets are not returned by the recovery endpoint.

## Out of scope

LR-A04 does not add Cash Session, paid-order cancellation, a Refund provider engine, bank QR or verification, split tender, offline-first synchronization, or any other launch-readiness workstream. Completion of this recovery slice does not establish first-branch or Production readiness.
