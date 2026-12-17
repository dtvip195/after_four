# AFTER FOUR mobile command recovery

**Document status:** ACTIVE

**Implementation state:** Repository implementation complete; native process-death acceptance remains external

**Last reviewed:** 2026-12-18 (Asia/Tokyo)

## 1. Authority and boundary

Rails remains the authority for every Order, Payment, Cash Session, Preparation, Handoff, Customer, availability and Print Job mutation. The mobile journal proves only that this device prepared or dispatched a command identity. It never proves that a business mutation committed and it is not an offline queue.

Recovery has one purpose: correlate an exact durable mobile command with context-owned, transactionally committed Rails evidence. It never searches by amount, timestamp, list position or similar resource state, and it never automatically resends a mutation.

## 2. Layer responsibilities

| Layer | Responsibility |
|---|---|
| Mobile Application | Closed operation/target model, intent lifecycle, dispatch coordinator, endpoint-specific outcome policy, recovery orchestration and journal port |
| Mobile Presentation | Branch-scoped recovery provider, Vietnamese banner/status screen, manual refresh and safe navigation |
| Mobile Infrastructure | SHA-256 fingerprinting, Expo SQLite journal, HTTP lifecycle callbacks, strict reconciliation decoder and Rails gateway |
| Rails Presentation | Authenticated Branch-scoped batch endpoint and response presenter |
| Rails Application | Exact request/target validation, operation-to-context routing and committed/failed/unknown result contract |
| Rails context Infrastructure | Read-only lookups over each context's existing transactionally written receipt/event evidence |

The Rails recovery use case depends on a `CommittedCommandLookup` port. Context-owned adapters satisfy that explicit call contract without allowing the Platform use case to manipulate another context's Active Record records directly. The composition root provides the adapters.

## 3. Logical command identity

Every new operator intention receives:

- a new local `intent_id`;
- a new opaque `Idempotency-Key`;
- authenticated actor, Brand and Branch scope;
- one member of the closed `CommandOperation` union;
- an exact operation-specific typed target;
- a SHA-256 fingerprint of canonical operation, target and full payload; and
- independent lifecycle timestamps and dispatch-attempt count.

Operation and target are not a reusable logical slot. Two genuine customer Orders at the same Branch may therefore have identical payloads while retaining different intent IDs and keys. Only an explicit retry held by the same mounted user interaction can reuse an unresolved intent, and the coordinator first proves exact scope, operation, target and fingerprint equality. After navigation or process restart, the Application coordinator blocks a new command for the same operation and target while an older intent remains unresolved. The operator must inspect the recovery screen and explicitly acknowledge that a later action is a separate new intention; that one-time acknowledgement permits a new intent and key, never reuse of the old key. Changed input clears the in-mount retry association and requires that same recovery acknowledgement before a separate intention can be created; identity is never silently substituted during error handling.

The journal stores neither the Bearer credential nor raw request/business payload. Raw idempotency keys and technical identifiers are not rendered to staff.

## 4. Durable lifecycle

| State/phase | Meaning | Recovery rule |
|---|---|---|
| `prepared` / `not_started` | Identity committed locally; HTTP dispatch not started | Resolve locally as `not_dispatched` after restart |
| `dispatching` / `request_started` | Transport may reach Rails | Reconcile; never infer failure |
| `dispatching` / `response_received` | Rails/proxy answered but outcome contract is not established | Reconcile |
| `dispatching` / `response_parsed` | JSON parsed; feature decoder or later work may still fail | Reconcile |
| `unknown` | Outcome cannot be established locally | Reconcile and keep visible |
| `reconciling` | A read-only authoritative lookup is in progress | Return to `unknown` if lookup/decoding fails |
| `resolved` / `committed` | Rails receipt proves commit | Retain safe resource reference/version |
| `resolved` / `rejected` | Endpoint-specific error contract proves no commit | Retain rejection code |
| `resolved` / `not_dispatched` | Local execution proves the request never started | A new intention may be created |
| `resolved` / `manual_review` | Automation cannot safely decide | Operator reconciliation required |

SQLite schema version 3 uses `intent_id` as the primary key and a unique `idempotency_key`. It has no operation/target uniqueness constraint because an explicitly acknowledged new business intention must receive an independent identity. Scope/state indexes support production `unresolved()` and recent-history reads. Presentation always unions the complete unresolved set with the bounded recent resolved history, so an old unresolved command cannot age out of the warning banner. Resolved rows are retained as evidence. Version 1 rows migrate conservatively to `unknown/request_started`; the legacy schema lacked enough target dimensions for safe authoritative lookup, so migrated targets are marked `legacy`, remain visible for manual verification and are never sent to the reconciliation API. A same-operation legacy row blocks a new typed command until the operator acknowledges that exact legacy intent; acknowledgement permits one distinct new intent and never an exact-key retry. Migration never assumes the prior `prepared` label proves a command was not sent.

Journal creation and dispatch-phase writes are awaited before transport. If persistence, schema validation or integrity checking fails, dispatch stops. A Rails success followed by a local resolution-write failure remains conservatively recoverable from the durable dispatch row.

## 5. Outcome policy

| Observation | Classification | Identity behavior |
|---|---|---|
| Local credential/configuration/transport construction rejects before `request_started` | Definitely not dispatched | Resolve `not_dispatched` |
| Exact structured endpoint error in that operation's reviewed no-commit allowlist | Definitive rejection | Resolve `rejected` |
| Timeout, abort or connection loss after dispatch | Unknown | Preserve original identity |
| HTTP 408, 425 or 5xx | Unknown | Preserve original identity |
| Malformed/truncated JSON or success-contract decoder failure | Unknown | Preserve original identity |
| Unexpected status/code or untyped exception | Unknown | Preserve original identity |
| Valid operation response and decoded resource contract | Committed | Resolve with safe resource reference |

The allowlist lives beside the closed operation registry. A generic 4xx status is not sufficient. `idempotency_conflict` is deliberately unknown because it proves a key conflict, not the outcome of the locally claimed payload. Authentication, authorization and request-shape rejections are no-commit only when the request reaches the established controller boundary before business mutation. Operation-specific state, concurrency and validation codes are included only where their Rails transaction rolls back or does not begin the mutation.

## 6. Authoritative reconciliation API

`POST /api/v1/branches/:branch_id/mobile-command-reconciliations` accepts one to 50 commands under `data.commands`. Each command contains exactly:

```json
{
  "intent_id": "local-safe-identifier",
  "operation": "order.create",
  "target": { "kind": "branch", "branch_id": "uuid" },
  "idempotency_key": "opaque-existing-key"
}
```

The endpoint:

- validates the Session through the non-renewing authority, so mount, resume and manual reconciliation cannot extend idle evidence;
- authenticates through the existing cookie/Bearer compatibility concern;
- authorizes the exact Branch and derives Organization/actor from the authenticated business context;
- rejects unknown operations, extra/missing fields, wrong target kinds, non-UUID resource targets, out-of-scope Branch targets and oversized batches;
- returns `committed` or `failed` only with a safe resource type/ID/version/time,
  and returns `unknown` without fabricated resource evidence;
- never returns an idempotency key or stored request/response payload; and
- treats a missing receipt as `unknown`, never proof of non-commit.

The endpoint is read-only. It adds no generic receipt table and no migration. Existing context evidence was selected because it commits with the corresponding business transition. A single invalid batch member fails the request; mobile consequently returns all affected local rows to `unknown`.

## 7. Operation coverage

| Mobile operation | Authoritative context evidence | Target |
|---|---|---|
| Order create/add/quantity/remove/reprice/confirm | `order_operation_receipts` | Branch for create; Order Item for quantity/remove; Order otherwise |
| Cancellation request | cancellation case request identity | Order |
| Cash Payment confirm | completed settlement transition context | Order |
| Cash Session open/count | Cash Session open identity / Cash Count identity | Branch / Cash Session |
| Preparation item start/complete and ticket complete | preparation execution receipt | Preparation item/ticket |
| Handoff ready/complete | preparation handoff event | Preparation ticket/handoff |
| Availability change | Branch availability event | Variant |
| Customer register | Customer creation identity | Customer-registration-at-Branch |
| Print create/reprint | Print Job request identity and original-job relationship | Print source |
| Print submit/fail/unknown/interrupted-to-unknown | Print Job event | Print Job |

Cash closing, refunds, inventory movements, Loyalty mutations and privileged cancellation decisions are not mobile journal operations because the current mobile application does not implement those mutation surfaces. Adding one requires an explicit operation, typed target, outcome allowlist, authoritative receipt adapter, UI path and tests in the same change.

## 8. Production recovery and operator UX

Recovery mounts only after Session authentication/reauthentication and authorized Branch selection. The provider scopes every query by actor, Brand and Branch, calls production `unresolved()`, runs once per mount, runs again only from the Session provider's post-lock-decision foreground signal, and exposes manual pull-to-refresh. A long-background transition locks and unmounts recovery before any resume query; a short authenticated resume increments that signal. Per-scope workers coalesce concurrent recovery calls.

Recovery never calls a mutation dispatcher. It submits only receipt lookups, writes the returned resolution locally and leaves `unknown` rows visible. A server-confirmed `failed` outcome is terminal, retains its safe evidence reference and is stored as `rejected` with the stable `authoritative_command_failed` code; it is never collapsed into `unknown`. Reconciliation changes only the current batch to `reconciling`; a transport or contract failure returns those rows to `unknown` without stranding later batches in an in-progress state. Legacy v1 rows and locally invalid/non-UUID targets remain local and visible because their exact authoritative dimensions cannot be reconstructed; they cannot poison valid reconciliation batches. A Branch switch destroys the old provider/navigation scope. A different actor cannot query another actor's local rows through the provider or another actor's Rails receipts through the endpoint.

The global Vietnamese warning banner does not block unrelated POS work. The recovery screen distinguishes reconciling, unresolved, confirmed, server-confirmed failure, rejected, not-dispatched and manual-review states; explains the safe next action; provides the explicit one-time new-intention acknowledgement; and links to the related feature without rendering raw keys or UUIDs. Cards are single-column on phones and two-column on wider tablet layouts. Print recovery remains a separate audited business action: an interrupted `submitted_to_browser` job is changed to `unknown` before reprint, and system-dialog completion never fabricates physical output.

## 9. Session predicate consistency

Mobile hydration uses `identity_validate_session`; browser business activity uses renewing `identity_authenticate_session`. They intentionally differ only in renewal/locking side effects. Explicit database-backed parity tests exercise valid, forged-secret, revoked, idle-expired, absolute-expired, suspended-user and recently-locked-user cases against both paths. The non-renewing path separately proves that `last_seen_at`, idle expiry, lock version and `updated_at` do not change. Function privileges and fixed search paths remain covered by database-security tests.

## 10. Verification and external boundary

Automated evidence is deliberately separated:

- a real file-backed SQLite test closes the production adapter, opens a new adapter against the same file, discovers through production recovery code, records an authoritative fake-gateway result, closes/reopens again and proves the durable resolution plus independent new identity;
- additional file-backed cases cover migration rollback, every v1 operation shape, invalid constrained rows, corrupt/unavailable storage, independent WAL connections and concurrent writes. Deterministic disk-full injection is not available in the repository runner and remains a controlled-device fault-injection item;
- Rails request tests commit Order and Cash operations, ignore the first response, reconcile against context-owned evidence and prove one business record without replay; and
- outcome, target, malformed-response, auth, session-parity and Print Job tests cover the safety policies.

These combined tests model the complete repository contract but are not evidence of an actual iOS/Android process kill. Physical development-build acceptance must terminate the process after server commit, relaunch into the locked state, reauthenticate, re-establish the Branch and observe the same recovery UI. Full-Xcode/iOS, Android device, camera and physical-printer acceptance remain external and are not Production-readiness claims.
