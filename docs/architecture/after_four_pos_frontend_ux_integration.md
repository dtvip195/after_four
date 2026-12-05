# AFTER FOUR — POS Frontend & UX Integration

**Document status:** CANONICAL

**Governance state:** Implemented source architecture with recorded limitations

**Owner:** AFTER FOUR repository maintainers

**Last reconciled:** 2026-12-06

**Verified baseline:** `679ba99935e962556f00aeeaf241c62954df23b2` plus the bounded 2026-12-06 program changes

**Authority boundary:** Describes source integration. It does not authorize deployment,
Production data, real financial transactions, Operational Acceptance, or Production use.

## 1. Scope and ownership

This integration is a browser Presentation layer over the existing Bounded Contexts. It does
not create a frontend domain model or a second transaction authority.

| Experience | Owning backend context | Browser responsibility |
|---|---|---|
| Session and command readiness | Identity | Sign in/out, retain sign-in-issued CSRF evidence, redirect on `401`; never infer capability |
| Branch selection | Organization + Identity | Select only from the trusted POS directory; submit target IDs without treating them as authority |
| Menu and sellability | Catalog | Render published commercial data, request a quote, submit selected evidence to Orders |
| Draft and confirmation | Orders | Orchestrate user intent, render returned items/totals/version, send idempotency and concurrency headers |
| Settlement and corrections | Payments | Render authoritative funding, evidence/reconciliation/Refund results and redacted activity |
| Kitchen execution | Preparation | Render queue/Ticket state and issue versioned Item/Ticket commands |

All business rules and transition decisions remain in Domain/Application layers on the
server. HTTP/request adaptation remains in Rails controllers and the React API boundary.
PostgreSQL protection remains Infrastructure and cannot be reached directly from the browser.

## 2. Active routes

| Route | Purpose | Important boundaries |
|---|---|---|
| `/dashboard` | Bounded first-page counts and links to operational workspaces | Snapshot, not realtime analytics or a complete count |
| `/pos` | Branch menu, Draft creation, quote validation, item changes, repricing, confirmation, exact cash settlement | No client totals; Draft is cleared on Branch change/reload because no complete recovery read exists |
| `/orders` | Branch Order list and financial workspace | Summary read cannot reconstruct Order items; financial details are loaded from their owning routes |
| `/kitchen` | Preparation queue/detail and start/complete commands | 15-second visible-tab polling; no worker database identity or lease data |
| `/menu` | Existing Catalog administration | Existing Catalog authority and fail-closed publication boundaries are preserved |
| `/design-system` | Authenticated internal token/component showcase | Internal evidence surface; not a public product or business workflow |

Routes that previously exposed tables, upstairs delivery, demo payment, or fixture cart
success are not part of the active router or navigation. This does not delete unrelated domain
possibilities or authorize replacements.

## 3. Module design

The POS feature is intentionally small and cohesive:

- `pos-api.ts` owns HTTP contract adaptation and resource decoding;
- `types/operations.ts` contains decoded frontend representations;
- `lib/contract-decoder.ts` narrows untrusted JSON primitives and envelopes;
- `lib/command-intent.ts` owns command-intent/idempotency-key lifetime;
- `pos-branch-scope-provider.tsx` owns the trusted directory and selected request target;
- `pages/` owns route orchestration; and
- `components/` owns bounded reusable POS presentation such as financial operations and
  command feedback.

No repository/query abstraction was added because the demonstrated frontend seam is the HTTP
API itself. No global client cache was added because authoritative mutation responses and
explicit refresh are more important than speculative caching for the current operational
surface.

## 4. Transport and representation policy

Every request accepts JSON and uses cookie credentials. Unsafe calls require the locally
available CSRF token. The transport distinguishes:

1. an authoritative success response;
2. an authoritative API error with status, stable code, retryability, request ID, details,
   field errors, and optional retry delay;
3. a representation error when a successful response is malformed; and
4. a transport error where command outcome may be unknown.

Contract decoders accept `unknown` and reject incompatible values before state update. Money
amounts stay decimal strings to avoid JavaScript precision loss. The observed E2E fixture
deliberately exercises an amount above `Number.MAX_SAFE_INTEGER`.

A `401` broadcasts Session expiry to the auth provider. Logout does not erase the local
Session until the server confirms destruction. A restored cookie Session without its
sign-in-issued CSRF token can read but cannot send commands.

## 5. Branch scope and authorization

`GET /api/v1/pos/catalog-contexts` supplies only backend-authorized Branch candidates. The
provider discards a persisted selection that is no longer present and falls back only to the
first returned authorized candidate. The selected ID is stored in session storage for user
convenience.

This persistence does not confer authority. Every resource request remains Branch nested,
and the backend recalculates the live Session, Role Assignment, User–Employee relationship,
Employee Branch Assignment, exact capability, action-bound MFA, ancestry, and resource scope.
Cross-Branch lookup concealment and explicit server denial are preserved and tested.

## 6. Command integrity and recovery

The command-intent registry keys one stable user intent. The key is retained only while a
transport error leaves the result unknown. It is released after an authoritative success or
definitive server error and rotated when the payload fingerprint changes. This prevents both
duplicate intent and accidental reuse across changed commands.

Order and Preparation mutation calls send the last decoded aggregate version. A conflict is
rendered with the server request ID and requires an authoritative refresh; the UI does not
merge or overwrite.

| Situation | UX response |
|---|---|
| Network loss during command | Mark outcome unknown; retry the same intent with the same key or refresh authoritative state |
| Definitive server rejection | Show safe server message/request ID; release the intent key |
| `401` | Clear local authenticated state and return to sign-in |
| `403` | Show explicit server authority denial; never translate hidden UI into permission |
| `404` scoped resource | Preserve concealment; do not probe another Branch automatically |
| `409` version/idempotency conflict | Require refresh or changed intent; no last-write-wins behavior |
| Malformed 2xx representation | Keep prior state and show retryable invalid-response feedback |
| Server field validation or throttling | Show field path/message, retryability, retry delay and request ID without inventing recovery |

## 7. Workflow integration

### Counter sale

The operator chooses an authorized Branch, creates an empty Draft, selects a published menu
entry, satisfies modifier cardinality, and requests a Catalog quote. Orders independently
validates commercial evidence while adding the item. Quantity/removal/repricing commands use
server versions and return authoritative totals. Confirmation freezes sold evidence and
creates the Payment target. Exact cash confirmation reads the server target and initiates the
existing protected Preparation handoff.

### Financial operations

The financial workspace reads Payment independently from the Order list. Cash confirmation
has no client amount. Customer claims never settle. Bank observations require the accepted
amount/currency/reference/digest/time shape and create a Reconciliation Case; only the
backend-authorized decision command can settle it. Refund request, Owner approval, and manual
execution remain distinct commands. Evidence digests are structurally validated as SHA-256
lowercase hex before submission but are never proof or authority by themselves.

Cash receipt, reconciliation approval/rejection, Refund approval/execution/failure, Order
confirmation, and final Ticket completion require an explicit operator-intent confirmation.
This Presentation safeguard does not grant capability or replace backend transition checks.
Operational statuses use visible Vietnamese labels plus semantic color and retain the machine
value for traceability.

The activity view uses the backend's redacted, newest-first history and exposes its existing
cursor continuation beyond the first 50 entries. The safe read is exempt
from mutation-only Origin/CSRF filters while retaining authenticated review capability, MFA,
Branch scope, protected database access, and response redaction.

### Preparation

The browser reads the Branch queue and exact Ticket representation, then sends Item start,
Item completion, and explicit Ticket completion using the current Ticket version. Polling is
bounded to 15 seconds and only while the document is visible; manual refresh remains
available. Order and Preparation lists preserve server keyset continuation through explicit
load-more controls and deduplicate appended identities. The settlement Outbox/worker boundary
remains server-owned. Preparation polling refetches the operator's currently loaded cursor
window instead of collapsing it to the first page, and retains a selected later-page Ticket
while that Ticket remains in the refreshed window. Test drainage uses the normal Application/
consumer path and is forbidden in Production.

## 8. Verification strategy

| Layer | Evidence |
|---|---|
| Static | TypeScript project build, Oxlint, Vite production build |
| Pure browser-runner invariants | Unknown-outcome key retention, definitive-result key release, API/CSRF/representation decoding, authorization feedback, and payment input rules |
| Existing real API regression | Identity failure/expiry/revocation, Catalog administration, pagination, Branch scope |
| New real API workflow | Owner cash settlement → Preparation → Refund; bank observation → reconciliation → activity; offline retry; duplicate replay; stale-version rejection; loading/empty/failure states; 51-Ticket cursor-window polling preservation |
| Authorization | Branch Staff Refund denial and cross-Branch `404` |
| Responsive | No horizontal overflow and no unnamed visible-button heuristic failures across active operational routes at 390×844, 768×1024 and 1440×900 |
| Backend | Focused Payment request contract plus full RSpec/architecture/static/security checks |

Database-backed verification uses a separate Compose project, ports, database, and volume.
The populated local development database is not migrated because its historical actor
provenance gate correctly fails closed.

The visual and interaction baseline is governed by the canonical
[Design System](after_four_design_system.md),
[Design Decision Register](after_four_design_decision_register.md), and
[ADR-0019](adr/0019-pos-frontend-design-system-and-operational-ux.md).

## 9. Compatibility and limitations

No schema, migration, gem, npm package, or backend business transition was added. Existing
POS 2B–2F API representations remain compatible. The Payment activity controller change only
makes its existing safe GET usable by ordinary same-origin browsers; unsafe financial actions
retain Origin and CSRF verification.

Current limitations are deliberate and visible:

- no production MFA/step-up initiation endpoint or enrollment ceremony;
- no complete mutable Draft read, so a cart cannot be truthfully restored after reload;
- no standalone Reconciliation Case or Refund detail read after reload;
- no provider, QR/card, partial/split tender, or automated bank integration;
- no Cash Session/drawer or Inventory/Recipe integration;
- no cancellation, remake, station/capacity, printing, handover, or Order closure workflow;
- no deployment, monitoring ownership, Operational Acceptance, commercial publication
  decision, First Branch approval, or Production Authorization.

The next backend/API improvement should be a reviewed, Branch-scoped complete Order operation
read projection and durable Reconciliation/Refund detail reads. Production MFA ceremony and
deployment/operational gates remain separate authority decisions.
