# AFTER FOUR API Contract v1.0

**Document status:** CANONICAL

**Governance state:** Canonical logical HTTP contract; authentication and POS Milestones 2B–2F are implemented on `development` within their recorded boundaries. No source milestone is thereby deployed or Production authorized.
**Date:** 2026-12-14
**Sources:** [Owner Decision Baseline](after_four_owner_decision_baseline.md) · [DDD Foundation](after_four_ddd_foundation.md) · [Business Domain Model](after_four_business_domain_model.md) · [ERD](after_four_erd.md) · [Data Dictionary](after_four_data_dictionary.md) · [Integrity Rules](after_four_data_integrity_rules.md) · [State Machines](after_four_state_machines.md) · [Error Catalog](after_four_api_error_catalog.md) · [Payment Model](after_four_payment_model.md) · [API ADR](adr/0009-api-conventions-versioning.md)

## 1. Contract stance and provenance

The interface is a versioned REST/JSON seam over one logical modular monolith. Named command resources hide authorization, validation, pricing, transaction, audit, concurrency, and idempotency behavior behind a small interface. Generic `PATCH status`, GraphQL, microservices, and client-authored totals are excluded.

Labels retain canonical meaning: `OWNER_CONFIRMED`, `WORKSHOP_AGREED`, `TECHNICAL_PROPOSAL`, `OPEN_DECISION`, and `LEGAL_VALIDATION`. Unlabeled HTTP mechanics are `TECHNICAL_PROPOSAL`.

The React application consumes the live Identity Session and integrated POS 2B–2F APIs under [ADR-0018](adr/0018-pos-frontend-ux-integration.md). Catalog administration, Branch menu and quote, Order commands, Payment settlement and financial corrections, redacted financial activity, and Preparation execution are represented within their implemented boundaries. Table, delivery, Cash Management, cancellation, remake, provider, and other absent workflows are not inferred from removed demos or historical source.

**Implementation activation note:** a bounded Identity foundation exposes session authentication with server-derived identity. POS Milestone 2B reads remain unchanged. POS Milestone 2C supplies Branch commercial menu and server-authoritative quote evidence. POS 2D adds empty Draft creation, Draft-only Order Item mutation, explicit repricing, server totals, immutable sold evidence, and atomic Draft confirmation/Payment-target creation under [ADR-0014](adr/0014-pos-2d-order-operations-and-payment-lifecycle.md). Integrated POS 2E adds only the exact Preparation routes and protected cash-settlement handoff described below; it is not deployed or Production authorized. Published-price creation remains fail-closed pending exact Owner authority; POS 2D can consume only an already eligible Published Price with recorded publication authority. `ODB-CAT-39` remains a confirmed exclusion: no Product lifecycle command or route exists.

## 2. Global conventions

### 2.1 URLs and resources

- Base path: `/api/v1`.
- Plural kebab-case resources; opaque lowercase UUID strings in examples.
- Branch-owned collections are nested once: `/branches/{branch_id}/orders`. Child commands use canonical IDs: `/orders/{order_id}/confirmations`.
- Organization-shared resources use `/customers`, `/employees`, `/suppliers`, with authorization-derived Organization scope.
- Commands are nouns describing business actions: `confirmations`, `cancellations`, `dispatch-retries`, `closures`, `receipts`. No `PATCH {status}`.
- Queries are safe `GET`; creation/commands are `POST`; editable drafts use `PATCH`; no business transaction uses `DELETE` as correction.

### 2.2 Request headers

| Header | Requirement |
|---|---|
| `Content-Type: application/json` | Required for JSON bodies. |
| `Accept: application/json` | Recommended; unsupported media returns `406`. |
| `Idempotency-Key` | Required for every retryable create/command listed below; opaque 16–200 characters. |
| `If-Match: "v{version}"` | Required for commands/editable aggregates subject to concurrent modification. |
| `X-Request-ID` | Optional client correlation ID; server validates/returns or creates one. |
| `X-CSRF-Token` | Required for unsafe cookie-authenticated requests if the session adapter uses cookies. |

The authenticated User, Organization, and effective permissions come from the trusted session, never request headers such as `X-User-ID` or `X-Role`.

### 2.3 Success envelopes

Single resource:

```json
{
  "data": {
    "type": "order",
    "id": "018f...",
    "version": 7,
    "attributes": {},
    "relationships": {}
  },
  "meta": { "request_id": "req_..." }
}
```

Collection:

```json
{
  "data": [],
  "meta": {
    "request_id": "req_...",
    "page": { "next_cursor": null, "has_more": false }
  }
}
```

- `201 Created` includes `Location` for a new addressable resource.
- Commands return the authoritative affected aggregate(s), never only `{success:true}`.
- `202 Accepted` is used only when the business command is durably accepted but external/technical completion remains pending; it includes a status resource URL.
- `204 No Content` is limited to logout or commands with no useful representation.

### 2.4 Errors

All non-2xx responses use the envelope defined in the [Error Catalog](after_four_api_error_catalog.md):

```json
{
  "error": {
    "code": "order_version_conflict",
    "message": "Đơn đã được cập nhật trên thiết bị khác.",
    "request_id": "req_...",
    "retryable": false,
    "details": { "current_version": 8 },
    "field_errors": []
  }
}
```

Messages are safe display text; clients branch only on stable `code`.

### 2.5 Pagination, filtering, sorting, and search

- Cursor parameters: `page[after]`, `page[limit]` (default 25, maximum 100).
- Filters: `filter[status]`, `filter[branch_id]`, and domain allowlists. Unknown filters return `invalid_filter`.
- Sorting: `sort=created_at` or `sort=-created_at`; each endpoint publishes an allowlist and stable ID tiebreaker.
- Search: `q` is normalized free text for explicitly searchable fields; it never bypasses Branch/permission filters.
- Operational queues use stable `(scope, status, time, id)` cursors; page-number pagination is not used for mutable queues.

### 2.6 Serialization

| Value | JSON form | Example |
|---|---|---|
| ID | string | `"018f..."` |
| Money | object with decimal-string integer amount and ISO currency | `{"amount":"58000","currency":"VND"}` |
| Quantity/rate | decimal string plus unit where relevant | `{"value":"1.250000","unit":"kg"}` |
| Instant | ISO 8601 UTC | `"2026-11-14T08:30:00Z"` |
| Local date | `YYYY-MM-DD` | `"2026-11-30"` |
| Timezone | IANA name | `"Asia/Ho_Chi_Minh"` |
| Boolean/null | JSON native | `true`, `null` |

Clients never submit localized money strings or floating-point financial values. Responses include Branch timezone where business-date interpretation matters.

### 2.7 Authentication and session behavior

- `WORKSHOP_AGREED` Every protected endpoint requires an active User and server-side authorization.
- `TECHNICAL_PROPOSAL` Initial browser deployment uses an opaque server session carried only in a host-only `Secure`, `HttpOnly`, `SameSite=Lax` cookie. The server stores a one-way secret verifier and enforces revocation and idle/absolute expiry. A bearer-token adapter requires a superseding review; business contracts never expose stored credentials.
- Rails CSRF and origin verification protect every unsafe cookie-authenticated request. `OWNER_CONFIRMED` Production uses one HTTPS origin, with frontend and `/api/v1` through one managed edge, a private Rails origin, explicit trusted proxies, enabled/configured Host Authorization, no default CORS, and non-sensitive health responses. Exact hosting/proxy/network details require deployment/security review; no vendor is selected.
- Login, recovery, credential changes, MFA changes, and privilege-sensitive changes rotate or revoke affected session identity. Logout invalidates the current session.
- Suspended/deactivated User returns `account_inactive`; locked authentication returns the same generic public credential response unless an already authenticated authorized view may safely expose status. Expired/invalid/revoked session returns `authentication_required`.
- `/me` is authoritative for effective roles, Branch scopes, capabilities, and session expiry. Frontend control visibility is convenience only.
- `OWNER_CONFIRMED` Back-office sessions expire after 30 minutes idle and no later than 12 hours. POS sessions lock after 2 minutes idle and require individual reauthentication. Multiple device sessions are allowed with no numeric MVP cap. Session visibility, appropriate new-device notification, anomaly detection/revocation, and Owner all-session revocation are required; exact contracts remain security-review work.
- `OWNER_CONFIRMED` MFA is mandatory for Owner and every Branch Manager; sensitive Branch Manager capabilities require step-up. Ordinary and sensitive capabilities must be explicitly enumerated rather than inferred; the exact capability/factor/step-up contract remains security-review work.

### 2.8 Authorization, Branch scope, audit, and concurrency

- Scope is evaluated server-side against current User lifecycle, effective Role Assignments, immutable resource ownership, and—except for an approved Owner Organization scope—the linked Employee's effective Branch Assignments.
- Invitation Delegation is not a Role Assignment. Only an active Branch Manager with a current delegation may invite Staff, only for assigned Branches, for at most 90 days; the delegate cannot approve assignments, delegate onward, or self-renew. Owner revocation invalidates outstanding unused invitations. Representation and race handling remain unimplemented and review-dependent.
- Collections are scoped before lookup/serialization. UUIDs, client Branch IDs, role headers, selected UI Branches, Devices, and Shifts never grant authority.
- A caller with no visibility receives `404 resource_not_found` where revealing existence would leak cross-Branch data; explicit attempted Branch switching may return `403 branch_scope_violation`.
- Sensitive commands require `reason` where policy says so and always record actor, request ID, effective role/Branch, approver, and time.
- Aggregate responses include integer `version` and `ETag: "v{version}"`. Required `If-Match` mismatch returns `409 concurrent_modification` with current version, never silent last-write-wins.
- Idempotent replay with the same key/fingerprint returns the original semantic result and `Idempotent-Replayed: true`. Same key/different payload returns `409 idempotency_conflict`.

### 2.9 Implemented POS Milestone 2B read-only surface

The following safe `GET` routes are the complete implemented Milestone 2B business surface. Each requires a live opaque cookie Session and Identity-issued `BusinessAuthorization` for the exact capability shown. The path Branch is an untrusted target: Organization ancestry, effective Role Assignment, User–Employee Link, Employee Branch Assignment, required action-bound MFA and resource scope are resolved server-side. Owner Organization scope still requires exact valid MFA evidence; non-Owner access requires all effective Branch evidence. Client actor, role, Organization, capability and employee claims are ignored as authority.

| Method/path | Exact capability | DTO and scope |
|---|---|---|
| `GET /api/v1/branches/{branch_id}/catalog` | `pos.catalog.menu.read` | Brand-active Category/Product/Variant projection for the server-derived Brand. It is not a sellable Branch menu. Every Product reports `pricing_status: price_unavailable`; no price, assortment, stock, sellability or publication fact is fabricated. |
| `GET /api/v1/branches/{branch_id}/orders` | `pos.orders.read` | Branch-scoped Order resource collection with optional `filter[status]`. |
| `GET /api/v1/branches/{branch_id}/orders/{order_id}` | `pos.orders.read` | Exact Branch-and-Order resource or concealed `404 resource_not_found`. |
| `GET /api/v1/branches/{branch_id}/orders/{order_id}/payment` | `pos.payments.read` | Safe aggregate funding/activity status. Orders Application scope is resolved before Payment persistence is read; provider secrets and attempt internals are absent. |
| `GET /api/v1/branches/{branch_id}/orders/{order_id}/preparation` | `pos.preparation.dispatch.read` | Safe Preparation Dispatch status. Orders Application scope is resolved before Dispatch persistence is read; retry/cancel/request behavior is absent. |

Successes use the canonical `data` and `meta.request_id` envelope. Order list responses use `data[]`; single resources use `data.type`, `data.id` and explicit `data.attributes`. The Catalog is one `brand_active_catalog` resource whose bounded `attributes.products` collection preserves the Category/Product/Variant hierarchy. Order and Payment money uses decimal-string `{amount, currency}` objects. Persistence-only fields, raw actor identifiers, idempotency material, provider details and optimistic-lock internals are not serialized.

Order and Catalog collections use `page[after]` and `page[limit]` (default 25, maximum 100). The Catalog additionally accepts `filter[category_id]`; Orders accepts `filter[status]`. Cursors are encrypted, authenticated and bound to the exact Branch and active filters. Orders sort by `(updated_at DESC, id ASC)`; Catalog sorts by `(category.position ASC, product.name COLLATE "C" ASC, product.id ASC)`. A Catalog page reads at most 1,001 active Variant rows and fails closed rather than returning a response if the 1,000-row projection bound would be exceeded. No offset/page-number fallback, total count, snapshot-isolation guarantee or immutable-collection claim exists. Empty and terminal pages return `next_cursor: null` and `has_more: false`.

Malformed/tampered or cross-scope cursors return `400 invalid_cursor`; unsupported filters or pagination shapes return `400 invalid_filter`; authentication failure returns `401 authentication_required`; safely visible capability/MFA denial returns `403 forbidden`; hidden scope or resource absence returns `404 resource_not_found`; recognized dependency unavailability returns retryable `503 service_unavailable`; inconsistent/malformed internal evidence and unexpected defects return generic `500 internal_error`. All use the canonical error envelope and disclose no exception, SQL or persistence detail.

This bounded surface performs no Order, Payment or Dispatch mutation; creates no price/commercial truth; activates no frontend, MFA ceremony, administration or Audit producer; and changes no schema, migration, seed, deployment, production configuration or infrastructure. Implementation is not Operational Acceptance, deployment approval, Production Authorization or evidence that the First Branch is launch-ready.

### 2.10 POS Milestone 2C authoritative Catalog candidate

This exact surface was introduced by [PR #183](https://github.com/dtvip195/after_four/pull/183) and integrated with remediation PRs #184–#187, ending at PR #187 merge `e79c839c3f4adce82704b65cb0572f341feafd45`. It is integrated source, not a deployed or production-authorized capability. Every route requires the live cookie Session. Administration resolves an Identity-issued Organization authorization for the exact capability; Branch commercial reads resolve the existing `pos.catalog.menu.read` authorization and server-derived Branch/Brand ancestry. Unsafe requests require same-origin and CSRF evidence. Client-supplied actor, role, Organization, Brand, Branch, capability, price, and assurance claims never grant authority.

| Method/path | Capability | Contract and boundary |
|---|---|---|
| `GET /api/v1/catalog-contexts` | `catalog.read` | Bounded Organization/Brand/Branch directory for an authorized administrator; maximum 100 Brands and 500 Branches. |
| `GET /api/v1/pos/catalog-contexts` | `pos.catalog.menu.read` | Trusted POS Branch directory. The server derives candidates from effective role scope and returns only Branches that pass the existing session, role, User–Employee Link, Employee Branch Assignment, ancestry, and exact-capability authorization checks. It does not expose the Owner administration directory or accept a browser Branch claim as authority. |
| `GET /api/v1/brands/{brand_id}/catalog-administration?branch_id={branch_id}` | `catalog.read` | Bounded administration snapshot. Collection bounds are reported; truncation is explicit rather than silent. |
| `POST/PATCH /api/v1/brands/{brand_id}/catalog/categories[/{id}]` and `POST .../categories/{id}/transitions` | `catalog.category.manage` | Create/update Category and execute the approved Category lifecycle matrix with optimistic concurrency. |
| `POST/PATCH /api/v1/brands/{brand_id}/catalog/products[/{id}]` | `catalog.product.manage` | Create/update Product. Category reassignment is not accepted. `ODB-CAT-39` excludes every Product lifecycle command/API from this scope. |
| `POST/PATCH /api/v1/brands/{brand_id}/catalog/variants[/{id}]` and `POST .../variants/{id}/transitions` | `catalog.variant.manage` | Create/update Variant and execute the approved Variant lifecycle matrix with optimistic concurrency. |
| `POST/PATCH /api/v1/brands/{brand_id}/catalog/modifier-groups[/{id}]`, `POST .../modifier-groups/{id}/transitions`, and corresponding `modifier-options` routes | `catalog.modifier.manage` | Manage modifier cardinality, options, and their lifecycle. |
| `PUT /api/v1/brands/{brand_id}/catalog/modifier-applications` | `catalog.modifier.manage` | Enable/disable a Group for exactly one Product or Variant, with same-Brand enforcement. |
| `POST /api/v1/brands/{brand_id}/branches/{branch_id}/catalog/price-versions` | `catalog.price.manage` | Create an idempotent Draft Branch Price version. Requires `Idempotency-Key`; `amount_minor` is a canonical positive decimal string in the PostgreSQL signed-`bigint` range (`1`–`9223372036854775807`) and is never accepted from POS quote clients as a JavaScript number. |
| `PATCH .../price-versions/{id}`, `POST .../{id}/submissions`, and `POST .../{id}/cancellations` | `catalog.price.manage` for Draft/Submitted operations; `catalog.price.publish` for a published cancellation | Edit Draft, submit Draft, or cancel with a nonblank reason. A published cancellation fails closed pending `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY`. |
| `POST .../price-versions/{id}/publications` | `catalog.price.publish` | Publication command exists but always fails closed with `policy_decision_required` until `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY` is Owner-decided and implemented. No launch price is inferred or seeded. |
| `PUT /api/v1/brands/{brand_id}/branches/{branch_id}/catalog/assortment` | `catalog.branch_assortment.manage` | Upsert Branch inclusion, availability, and position for one Variant. |
| `POST /api/v1/brands/{brand_id}/branches/{branch_id}/catalog/menu-publications` | `catalog.branch_menu.publish` | Publish the Branch menu revision only when its current Catalog state is complete and sellable under implemented rules. |
| `GET /api/v1/branches/{branch_id}/menu` | `pos.catalog.menu.read` | Branch commercial menu with effective Price, modifier requirements, availability and structured unsellability reasons. Opaque authenticated keyset cursor uses `(position, id)`; default 25, maximum 50. The POS follows every cursor for the same authorized Branch, rejects scope drift/repeated cursors/later-page failure, and applies a 100-page safety bound rather than treating page one as complete. |
| `POST /api/v1/branches/{branch_id}/catalog-quotes` | `pos.catalog.menu.read` | Evaluate one Variant and modifier selection at server time. The server resolves the effective Price and returns evidence/reasons; no client total or price is accepted. This is not an Order or sold-price snapshot. |

Administration mutations require the corresponding exact Organization capability and operation-bound valid MFA assurance. The current repository contains only deterministic test issuance for non-production browser evidence; it does not contain a production enrollment/issuance ceremony. Absence, expiry, action mismatch, or malformed evidence fails closed. All successful Catalog mutations append one of nine registered Organization Audit event types in the same database transaction; audit failure rolls the business mutation back. Reads do not fabricate audit evidence.

Prices use integer VND minor units (VND has zero decimal places in this contract). Effective intervals are persisted and compared as UTC instants with half-open semantics `[effective_from, effective_until)`; `effective_until` may be absent. API clients submit ISO 8601 UTC. The administration UI labels entry/display as UTC and converts no Branch-local commercial day. Branch IANA timezone remains context metadata and does not redefine a Price interval. PostgreSQL excludes overlapping published intervals for the same Branch/Variant, while the effective-price reader returns no fallback when no published interval matches.

Menu sellability is the conjunction of published menu revision, Branch assortment inclusion/availability, active Category/Product/Variant, a current published Price, and valid active modifier configuration. The menu may include unavailable entries so the operator can see structured reasons such as inactive hierarchy, exclusion, unavailable Branch state, missing Price, or invalid modifier configuration. Quotes additionally validate Group minimum/maximum selections, option membership, active state, and duplicates. Neither route mutates an Order.

Mutations return optimistic-lock conflicts rather than last-write-wins. Draft Price creation alone has replay semantics bound to the immutable `Idempotency-Key` plus a persisted canonical request fingerprint. Same-key/same-fingerprint replay returns the original Draft creation result and original Audit receipt even after the Price advances; it never rewrites later lifecycle state. Same-key/different-fingerprint reuse conflicts, and the database uniqueness constraint serializes concurrent duplicate creation. Price amounts are serialized as canonical decimal strings in administration and commercial quote responses. The administration snapshot is deliberately bounded to 100 Categories, 250 Products, 500 Variants, 100 Modifier Groups, 250 Options per Group, 1,000 applications, 500 Price versions, and 1,000 assortment rows, with `collection_bounds` exposing each limit and truncation state.

The remediation candidate accesses Audit Evidence through its Application receipt-lookup contract; Catalog composition does not query Audit Evidence Active Record models. Successful Catalog mutations and their Organization Audit events remain one transaction. The ordinary provisioned runtime database principal uses the operation-specific Catalog boundary documented in the [P3 Runtime Database Security Design](after_four_p3_runtime_database_security_design.md#25-pos-2c-remediation-candidate-evidence-2026-12-03); it cannot use direct DML to publish a Price, cancel a Published Price, alter Product lifecycle, or commit a guarded Catalog mutation without the matching Audit receipt.

The recorded Catalog policy boundaries are:

1. `ODB-CAT-39_PRODUCT_LIFECYCLE_POLICY` — `OWNER_CONFIRMED` scope exclusion for the initial Catalog/POS boundary. No Product lifecycle command/use case/HTTP route exists. Future Product Activate/Deactivate/Archive/Restore transitions and authority require separate Owner authorization; their absence is not an undecided POS 2D prerequisite.
2. `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY` — exact publisher/canceller authority, separation-of-duties/approval reference, and exact launch prices. Until decided, Price publication and published-price cancellation fail closed; no exact launch price is published.

These boundaries do not block the integrated Draft Price preparation, submitted-state preparation, master-data administration, modifiers, Branch assortment, or server-side sellability/quote evaluation. They do block Product lifecycle expansion and real-price operation without verified publication authority/evidence. Production MFA ceremony, deployment configuration, data migration/backfill, Operational Acceptance, and Production Authorization remain separate prerequisites.

### 2.11 POS Milestone 2E Preparation contract

POS 2E means Preparation & Kitchen Execution. PR #195 integrated Phases 1–4 and the authority hardening under [ADR-0015](adr/0015-pos-2e-preparation-execution.md) and [ADR-0016](adr/0016-pos-2e-settlement-and-worker-authority.md) at `99e4f76b8127f6374f13bf5a3040373f13cf06ce`. The integrated source is not deployed, operationally accepted, First Branch ready, or Production authorized. Only the protected runtime cash-settlement transition needed for the Preparation handoff is included; runtime bank-transfer authority, broader Payment/Settlement mutation, Inventory/Recipe consumption, station/worker assignment, cancellation, remake/deviation, handover, Order closure, printing and frontend work remain excluded.

| Method/path | Exact capability | Contract and boundary |
|---|---|---|
| `GET /api/v1/branches/{branch_id}/preparation-tickets` | `pos.preparation.work.read` | Branch-scoped queue. Optional supported lifecycle status filter; oldest-first `(created_at ASC, id ASC)` keyset cursor bound to Branch/filter; default 25, maximum 100. |
| `GET /api/v1/branches/{branch_id}/preparation-tickets/{id}` | `pos.preparation.work.read` | Ticket identity/status/version, operational Order reference, immutable Item display/instruction snapshots and lifecycle evidence. |
| `POST /api/v1/branches/{branch_id}/preparation-tickets/{ticket_id}/items/{id}/starts` | `pos.preparation.work.execute` | Empty data; whole-Item start; `Idempotency-Key`; quoted Ticket `If-Match`; starts the queued Ticket on the first Item start. |
| `POST /api/v1/branches/{branch_id}/preparation-tickets/{ticket_id}/items/{id}/completions` | `pos.preparation.work.execute` | Empty data; whole-Item completion; `Idempotency-Key`; quoted Ticket `If-Match`; never auto-completes Ticket. |
| `POST /api/v1/branches/{branch_id}/preparation-tickets/{id}/completions` | `pos.preparation.work.execute` | Empty data; explicit Ticket completion only when every Item is complete; `Idempotency-Key`; quoted Ticket `If-Match`. |

Every unsafe route requires live Session authentication, same origin, CSRF, exact Branch authorization, server-derived provenance, canonical Audit Evidence, replay receipts and optimistic concurrency. Owner, assigned Branch Manager and assigned Staff use the existing Role Assignment/User–Employee Link/Employee Branch Assignment calculation; no Kitchen role exists. Scope/resource absence is concealed consistently. Responses expose no Payment credential, Audit payload, commercial cost/margin or persistence record.

The Ticket ETag is the quoted strong token `"v{version}"`, derived only from the persisted non-negative Ticket lock version. Preparation commands accept exactly that form in `If-Match`; bare integers, unquoted tokens, weak validators, wildcard validators, multiple validators, and malformed/negative versions fail with `409 concurrent_modification`. A successful new command advances the version once. Exact idempotent replay returns the retained result and version with `Idempotent-Replayed: true` and creates no second Audit event; same-key/different-input reuse returns `409 idempotency_conflict`.

Stable errors are `resource_not_found`, `forbidden`, `invalid_request`, `invalid_state_transition`, `preparation_items_incomplete`, `concurrent_modification`, `idempotency_conflict` and retryable `service_unavailable`. The existing Order preparation read remains compatible and may add the accepted Ticket reference/status. Client input never supplies the system producer or invocation identity: intake derives the producer from registration and uses the persisted Outbox Event UUID as invocation/causation with the Dispatch UUID as correlation.

### 2.12 POS frontend consumer and recovery contract

The integrated React consumer uses only the live routes documented in this contract. Its selected Branch comes from `GET /api/v1/pos/catalog-contexts`; that selection is an untrusted request target and never a capability or scope claim. Successful representations are decoded at the transport boundary before entering UI state. Money remains a decimal-string integer amount, UUIDs remain opaque, and no browser calculation replaces Catalog quote, Order total, Payment funding, Refund, or Preparation state.

Unsafe browser requests carry the sign-in-issued CSRF token, exact `Idempotency-Key`, and quoted `If-Match` where the route requires them; authenticated native Bearer requests use the same command/concurrency contract without browser Origin/CSRF evidence. A browser-restored cookie Session without in-memory/session-storage CSRF evidence remains read-only. Mobile writes actor/Organization/Branch/operation/target, a payload digest and key to its app-private command journal before dispatch. One user-visible command intent retains its key across navigation, process restart and every uncertain response for authoritative reconciliation; exact same-key retry exists only while the mounted interaction still holds and verifies the immutable payload. After navigation/restart, a matching unresolved target requires explicit recovery review and a one-time acknowledgement before a separate intention receives a new identity. Authoritative success or a structured no-commit rejection ends the retry identity. Transport loss, 5xx, abort, malformed JSON and decoder failure are never rendered as financial success or failure.

Safe reads do not require CSRF. In particular, `GET /api/v1/branches/{branch_id}/orders/{order_id}/payment-activity` does not require the mutation-only Origin/CSRF filters; it continues to require the live Session, `pos.payments.review.read`, action-bound MFA, exact Branch/resource scope, protected database function, redaction, and cursor validation. This makes the existing read contract usable by a normal same-origin browser without weakening its financial authorization.

The current Order read projection is a summary and does not return the complete mutable Draft item/version representation required to resume an in-progress cart after reload. The frontend therefore retains Draft details only from command responses and clears them on reload or Branch change. Reconciliation and Refund detail also have no standalone read route; their command results are usable in the current interaction while the redacted activity endpoint provides durable historical visibility. The client must not reconstruct those aggregates from activity rows.

The browser has no production MFA enrollment or step-up initiation endpoint. Required assurance absence remains a backend denial and a documented operational dependency. Provider automation, split/partial tender, Cash Management, cancellation, remake, station/capacity, printer, handover, and Production activation remain outside this consumer contract.

## 3. Shared representations

### 3.1 Order summary

Required fields: `id`, `version`, `branch_id`, `order_number`, `channel`, `status`, optional `customer_id`/`table_session_id`, `items`, authoritative `totals`, `payment_summary`, `preparation_summary`, timestamps. Each item contains immutable sold snapshots plus optional source IDs.

### 3.2 Payment summary

Fields: `id`, `version`, `order_id`, `funding_status`, `attempt_activity`, `target`, `successful`, `refunded`, `remaining`, `fully_settled_at`, and attempt links. Funding and activity values/combinations follow the [Payment Model](after_four_payment_model.md). Attempt fields retain their independent method/kind/status/amount, safe provider reference, timestamps, and safe failure code; never provider secrets or raw payloads.

### 3.3 Stock quantity

Fields: `ingredient_id`, `warehouse_id`, `on_hand`, `available`, `quarantined`, `in_transit_in`, `in_transit_out`, `weighted_average_cost` when capability permits, `version`, `as_of`.

## 4. Identity contracts

| Method/path | Purpose and main fields | Authorization / controls | Main errors |
|---|---|---|---|
| `POST /sessions` | Login: unique `username`, credential proof, optional `device_id`; email is never accepted as login; returns session metadata and `/me` summary | Public; rate-limited with progressive delay; audited failures without secret data; generic response for unknown/inactive/locked identity | `invalid_credentials`, `rate_limited` |
| `DELETE /session` | Logout current session | Authenticated; CSRF if cookie | `authentication_required` |
| `GET /me` | Current User, Employee link, effective roles/capabilities/Branches, expiry | Authenticated | `authentication_required` |
| `GET /sessions` | List current User sessions/devices | Authenticated self | `authentication_required` |
| `POST /sessions/{id}/revocations` | Revoke session | Self or Owner security capability; `Idempotency-Key` | `resource_not_found`, `forbidden` |
| `GET /users` | Account list with status/search | Owner; Organization scope; paginated | `forbidden` |
| `POST /users` | Proposed invitation command; direct active-account creation is forbidden | Owner, or active delegated Branch Manager inviting Staff within assigned Branches; delegation max 90 days; idempotent/audited; exact representation, acceptance, revocation-race controls require review | `validation_failed`, `duplicate_resource`, `identity_policy_unresolved` |
| `POST /users/{id}/deactivations` | Deactivate, preserving history; `reason`, `If-Match` | Owner; audited | `invalid_state_transition`, `concurrent_modification` |
| `GET /employees/{employee_id}/branch-assignments` | Effective assignment history | Owner; Branch Manager within assigned Branch; employee self read where permitted | `resource_not_found` |
| `POST /employees/{employee_id}/branch-assignments` | `branch_id`, `assignment_type`, effective interval, reason | Requires Owner approval for every change; idempotent/audited | `branch_scope_violation`, `effective_period_overlap`, `approval_required` |
| `POST /branch-assignments/{id}/endings` | End assignment at `effective_to` | Requires Owner approval; `If-Match`; audited | `invalid_state_transition`, `approval_required` |

Invitation-only policy, individual 6–8 digit enrolled-POS-only PIN scope, required PIN online defenses, password/PIN security boundaries, lifecycle authority, delegation boundaries, Branch Manager MFA/scope, and Owner recovery principles are Owner-confirmed, but this table does not authorize new endpoints. Authentication lock is temporary/automated; suspension/reactivation and deactivation are Owner-controlled, with explicit audited reactivation and no automatic return after deactivation. Invitation acceptance, exact limiter/lock behavior, Owner-unavailable escalation, identifier change, credential reset, PIN, MFA, and exact Owner-recovery contracts require the [Identity Security Review Checklist](after_four_identity_security_review_checklist.md). No endpoint may expose stored credential, factor, or raw session/recovery material.

## 5. Product and menu contracts

This section preserves the earlier logical proposal. The implemented POS Milestone 2C candidate is defined narrowly and exactly in §2.10; where paths or activation state differ, §2.10 controls the candidate. Product is Brand-global; Categories are flat; every Product remains in its original Category and no reassignment command/API is supported in MVP (`ODB-CAT-41`). Category/Variant create Draft and follow `ODB-CAT-30`–`ODB-CAT-32`; Variant Archive/Restore changes status only and preserves `is_default` and `customer_visible` (`ODB-CAT-40`). Product lifecycle remains fail-closed under `ODB-CAT-39`. Every Product has at most one designated Default; Active requires Active Category and exactly one Active Default independent of visibility (`ODB-CAT-28`, `ODB-CAT-29`, `ODB-CAT-38`). Codes remain separately Brand/type scoped and SKU input is deferred.

| Method/path | Contract | Authorization / controls | Main errors |
|---|---|---|---|
| `GET /branches/{branch_id}/menu` | Effective categories/products/variants, availability, current price, modifiers; filters `category_id`, `available`; search `q` | Any assigned operational role; Branch scope | `branch_scope_violation` |
| `GET /branches/{branch_id}/products/{variant_id}` | Effective detail and modifier cardinality | Assigned Branch | `resource_not_found` |
| `GET /categories` | Brand catalog administration list | Owner/Branch Manager read | `forbidden` |
| `GET /products` / `GET /products/{id}` | Chain catalog/admin detail with variants | Owner/Branch Manager | `resource_not_found` |
| `POST /products` | Proposed Brand-global Product creation with required Category and stable Brand-scoped code; initial Variants are optional while Draft | Authority and exact transaction shape unresolved; idempotent/audited | `duplicate_resource`, `validation_failed` |
| `PATCH /products/{id}` | Proposed editable master fields only; Category reassignment and lifecycle changes are unsupported in MVP | Exact editable fields and authority unresolved; `If-Match`; audit | `concurrent_modification`, `validation_failed` |
| `POST /product-variants/{id}/prices` | New immutable effective Price version: optional `branch_id`, money, interval, approval reference | Publication authority unresolved; idempotent/audited; never overwrite a published version | `effective_period_overlap`, `approval_required` |
| `POST /branches/{branch_id}/product-availabilities` | Explicit Variant availability override, interval, reason; absence means inherit chain default | Publication authority unresolved; idempotent/audited | `effective_period_overlap` |

The effective Price is the explicit Branch version when one exists, otherwise the chain default (`ODB-CAT-07`). Price versions are immutable/effective-dated (`ODB-CAT-08`). Money displayed for a Draft is a provisional authoritative quote: if the effective Price changes, the API must return a revised quote that requires review before confirmation (`ODB-CAT-09`). Confirmation locks the sold Price snapshot (`ODB-CAT-10`). The quote/version-token and acceptance protocol remains technical design. Recipe details/costs require inventory/catalog capabilities and are not included in ordinary menu responses.

No route in this table authorizes Soft Delete or Purge. Catalog Core MVP prohibits both behaviors (`ODB-CAT-35`, `ODB-CAT-37`). Category/Variant state commands require Owner or explicit delegated authority plus validation/audit (`ODB-CAT-25`), while Product lifecycle and Category-reassignment commands are explicitly absent from initial scope (`ODB-CAT-39`, `ODB-CAT-41`). Product Restore policy in `ODB-CAT-24`/`33` is retained for future scope, not exposed here.

## 6. POS and sales contracts

### 6.1 Order commands

The normal POS flow keeps the Order in Draft while staff add, update, and remove items, then confirms it immediately before initiating payment. Once confirmed, sold snapshots are frozen; returning a confirmed unpaid Order to Draft or accepting an amendment is not silently allowed and depends on the unresolved cancellation/correction policy. Confirmed Orders may become Held through an attributed exception or Expired at the configured payment deadline. Neither state is automatically dispatchable or reactivated by a later successful payment; the payment is recorded and routed to an exception review.

These are the implemented **POS 2D — Order Operations** routes. Draft Order is the Cart. `OPP-ARCH-15` is resolved by ADR-0014: a new empty Draft has zero total and no Payment; confirmation atomically creates the exact Payment target. Every mutation is same-origin/CSRF protected, consumes sealed Identity authorization, and appends through the registered `orders.pos_operations` Organization Audit producer in the same transaction. Mutation routes remain Branch nested so authorization scope does not come from an unscoped object identifier. Client actor, Organization, Branch, capability, role, assurance, price, total, dummy amount, or fallback evidence is never accepted as authority.

Quantity members are JSON integers only. A floating-point JSON number such as `1.0` or `1.9`, a numeric string, boolean, null, missing member, zero, negative value, or value above 99 is rejected with a structured `422` response. Confirmation rejects execution inside an ambient transaction weaker than `REPEATABLE READ` with `incompatible_transaction_isolation` before business mutation.

| Method/path | Request / response | Authorization / controls | Main errors |
|---|---|---|---|
| `POST /branches/{branch_id}/orders` | `channel`; optional `currency_code` is normalized and currently must resolve to `VND`; returns empty Draft Order and no Payment reference | `pos.orders.create`; `Idempotency-Key`; same-origin, CSRF, Branch scope; atomic audit | `invalid_request`, `idempotency_conflict`, `resource_not_found` |
| `GET /orders/{id}` | Authoritative Order with independent payment/preparation summaries | Branch-scoped read | `resource_not_found` |
| `GET /branches/{branch_id}/orders` | Cursor list; filters status/channel/date/customer/table | Branch-scoped read | `invalid_filter` |
| `POST /branches/{branch_id}/orders/{id}/items` | `variant_id`, modifier `selections`, quantity 1–99, optional note; returns recalculated Order | `pos.orders.update`; Draft only; `Idempotency-Key`, quoted `If-Match`; server quote only | `order_not_editable`, `price_version_conflict`, `product_unavailable`, `concurrent_modification` |
| `PATCH /branches/{branch_id}/orders/{id}/items/{item_id}` | `quantity`; returns recalculated Order | `pos.orders.update`; Draft only; `Idempotency-Key`, quoted Order `If-Match`; current accepted terms revalidated | same plus `invalid_quantity` |
| `DELETE .../items/{item_id}` | **Not supported.** | — | Use the removal command. |
| `POST /branches/{branch_id}/orders/{id}/items/{item_id}/removals` | Empty body; removes Draft item and returns Order | `pos.orders.update`; idempotent; quoted `If-Match` | `order_not_editable`, `order_item_not_found` |
| `POST /branches/{branch_id}/orders/{id}/pricing` | Empty body; explicitly accepts current server terms for every Draft item, appends immutable per-item before/after acceptance evidence, and reports changed item IDs | `pos.orders.update`; `Idempotency-Key`, quoted `If-Match`; no client totals; exact replay appends no evidence | `product_unavailable`, `concurrent_modification` |
| `POST /orders/{id}/customer-associations` | `SUPERSEDED_PROPOSAL`: the earlier `customer_id`/consented phone-profile illustration is not an approved contract | No endpoint, payload, authorization, consent, or error contract is approved; replacement awaits Customer technical design | Earlier `customer_consent_required` and `customer_merge_required` examples are superseded; no replacement code is approved |
| `POST /orders/{id}/promotion-applications` | `promotion_code`; server determines eligibility/stacking | Draft; `Idempotency-Key`, `If-Match` | `promotion_not_eligible`, `promotion_policy_unresolved` |
| `POST /branches/{branch_id}/orders/{id}/confirmations` | Empty body; revalidates unchanged terms, freezes sold evidence, confirms Order, and returns exact Payment reference | `pos.orders.confirm`; `Idempotency-Key`, quoted `If-Match`; `REPEATABLE READ`; atomic audit | `empty_order`, `price_version_conflict`, `product_unavailable`, `payment_target_conflict` |
| `POST /orders/{id}/cancellation-requests` | `reason`, affected scope and observed preparation state | Before preparation starts: Staff may request and complete with reason/audit. After preparation starts: Owner approval is required. Completed Orders use a separate unresolved exception process. Idempotent/audited; implementation needs an atomic preparation-state fence. | `approval_required`, `invalid_state_transition`, `cancellation_policy_unresolved` |

### 6.2 Payment commands

| Method/path | Request / response | Authorization / controls | Main errors |
|---|---|---|---|
| `POST /branches/{branch_id}/orders/{order_id}/payment-attempts/cash-confirmations` | Empty business body; returns the exact server-derived cash settlement Attempt, Payment status and Preparation handoff status | `pos.payments.cash.confirm`; Staff exact Branch, or MFA-backed Branch Manager/Owner; `Idempotency-Key`; same-origin/CSRF; canonical and compatibility Audit; one transaction | `invalid_request`, `order_not_payable`, `payment_already_fully_settled`, `idempotency_conflict` |
| `POST /branches/{branch_id}/orders/{order_id}/payment-evidence/customer-claims` | Amount/currency, external-reference input, SHA-256 evidence digest and observation time; returns an open, non-settling `claim_only` case | `pos.payments.evidence.submit`; exact Branch; `Idempotency-Key`; raw external reference is hashed server-side | `invalid_payment_evidence`, `idempotency_conflict`, `resource_not_found` |
| `POST /branches/{branch_id}/orders/{order_id}/payment-evidence/bank-observations` | Same bounded evidence shape; server classifies exact, underpayment, overpayment, duplicate or conflict | `pos.payments.bank.observe`; MFA-backed Branch Manager/Owner; bank-origin evidence only; no bank API claim | same as evidence submission |
| `POST /branches/{branch_id}/orders/{order_id}/payment-reconciliation-cases/{case_id}/approvals` | Empty body; only an open exact, unique bank-origin case can settle | `pos.payments.reconciliation.approve`; MFA-backed Branch Manager/Owner; `Idempotency-Key`; settlement, Attempt, Audit and Preparation handoff are atomic | `unverified_payment_evidence`, `duplicate_payment_evidence`, `reconciliation_case_not_open` |
| `POST .../payment-reconciliation-cases/{case_id}/rejections` | `reason_code`; appends rejection decision and resolves the case without settlement | Same reconciliation capability and MFA; immutable decision sequence | `invalid_reconciliation_decision`, `reconciliation_transition_invalid` |
| `POST .../payment-reconciliation-cases/{case_id}/reopenings` | `reason_code`; reopens an explicitly rejected case | Same reconciliation capability and MFA; immutable decision sequence | same as rejection |
| `POST /branches/{branch_id}/orders/{order_id}/refunds` | Positive amount only; method is derived from the successful settlement; returns a requested Refund | `pos.payments.refund.request`; MFA-backed Branch Manager/Owner; `Idempotency-Key`; atomic refundable-balance reservation | `refund_request_invalid`, `refund_not_available`, `refundable_amount_exceeded` |
| `POST .../refunds/{refund_id}/approvals` | Empty body; appends one immutable approval | `pos.payments.refund.approve`; MFA-backed Organization Owner only; `Idempotency-Key`; PostgreSQL independently enforces Owner authority | `refund_approval_conflict`, `refund_transition_invalid` |
| `POST .../refunds/{refund_id}/executions` | Manual cash: evidence digest. Manual bank return: evidence digest plus raw transfer reference, hashed server-side. Provider method: returns pending/unconfigured, never fake success. | `pos.payments.refund.execute`; MFA-backed Branch Manager/Owner; `Idempotency-Key`; append-only execution Attempts | `refund_execution_evidence_invalid`, `refund_transition_invalid`, `idempotency_conflict` |
| `POST .../refunds/{refund_id}/execution-failures` | Enumerated `reason_code`; appends a failed Attempt and permits a later retry with a new key | Same execution authority | `refund_execution_evidence_invalid`, `refund_transition_invalid` |
| `GET /branches/{branch_id}/orders/{order_id}/payment-activity` | Newest-first combined Attempt, reconciliation and Refund activity; encrypted Branch/Order-bound keyset cursor; no raw reference, idempotency key or evidence digest | `pos.payments.review.read`; MFA-backed Branch Manager/Owner; page limit 1–100; protected database read function | `invalid_filter`, `invalid_cursor`, `resource_not_found` |
| `GET /branches/{branch_id}/orders/{order_id}/payment` | Existing safe aggregate funding/activity status, without attempt internals | `pos.payments.read`; authenticated Branch scope | `resource_not_found` |

POS 2F remains exact-balance for successful settlement. Customer claims, underpayment,
overpayment, duplicates and conflicts never settle or dispatch Preparation. A delayed exact
bank-origin observation may settle only after separate authorized review. Excess is retained
as reconciliation evidence and is not revenue, customer credit or a hidden liability model.
There is no unscoped bank feed: an incoming transfer that cannot be matched to an authorized
Branch Order has no success command and must remain outside settlement pending later evidence.
The reserved `unmatched` classification therefore does not claim an automated feed exists.

Refunds are independent financial corrections. Partial Refund does not activate partial
payment or split tender; the original successful Attempt and `fully_settled_at` remain
immutable, cumulative successful Refunds cannot exceed the settled amount, and Order or
Preparation state is never rolled back automatically.

No provider callback, QR/card gateway, provider worker or Cash Session integration is active.
The provider Refund adapter returns `provider_not_configured` as pending evidence. Real
provider execution, bank automation and real-world funds movement require separate external
authorization, credentials and verification.

### 6.3 Preparation status and later cancellation

| Method/path | Contract | Authorization / controls | Main errors |
|---|---|---|---|
| `GET /branches/{branch_id}/orders/{id}/preparation` | Existing Dispatch status; POS 2E may add accepted Ticket reference/status | `pos.preparation.dispatch.read`; exact Branch scope | `resource_not_found` |
| `POST /orders/{id}/preparation-dispatch-retries` | Retry pending paid dispatch; returns Dispatch/ticket | Branch Manager/authorized operator; `Idempotency-Key`; audit | `payment_not_fully_settled`, `dispatch_already_completed` |
| `POST /orders/{id}/cancellations` | Final cancellation only after required approval | Authorized role; `Idempotency-Key`, `If-Match`; audited | `approval_required`, `invalid_state_transition` |

Only the GET route is currently implemented in this subsection. The retry/cancellation rows remain later logical proposals and are not POS 2E worker commands. Post-payment or post-dispatch cancellation does not delete Payment/Preparation; its atomic fence, Refund, deviation, loyalty and stock orchestration remain outside POS 2E.

## 7. Preparation contracts

| Method/path | Contract | Authorization / controls | Main errors |
|---|---|---|---|
| `GET /branches/{branch_id}/preparation-tickets` | Bounded status-filtered queue; stable oldest-first keyset cursor | `pos.preparation.work.read`; Owner/assigned Branch Manager/assigned Staff | `invalid_filter`, `invalid_cursor`, `resource_not_found` |
| `GET /branches/{branch_id}/preparation-tickets/{id}` | Ticket/Items and immutable Order snapshots | `pos.preparation.work.read`; exact Branch scope | `resource_not_found` |
| `POST /branches/{branch_id}/preparation-tickets/{ticket_id}/items/{id}/starts` | Start one whole Item; returns Ticket aggregate | `pos.preparation.work.execute`; `Idempotency-Key`, `If-Match`; canonical Audit | `invalid_state_transition`, `concurrent_modification` |
| `POST /branches/{branch_id}/preparation-tickets/{ticket_id}/items/{id}/completions` | Complete one whole started Item; never auto-completes Ticket | same | `invalid_state_transition`, `idempotency_conflict` |
| `POST /branches/{branch_id}/preparation-tickets/{id}/completions` | Explicit completion only when every Item is complete | same | `preparation_items_incomplete`, `concurrent_modification` |

Only an existing eligible payment-gated Dispatch can create a Ticket. Exactly one supported source Order Item creates exactly one Item; quantity-level progress is absent. Retrying creates/locates the same Ticket and cannot duplicate work. Ready, partial, station, assignment, remake, cancellation, handover and printer routes are outside POS 2E.

## 8. Inventory and procurement contracts

| Method/path | Contract | Authorization / controls | Main errors |
|---|---|---|---|
| `GET /warehouses/{id}/stock` | Positions/lots; filters ingredient/disposition; cost visibility capability | Assigned Branch or organization inventory role | `warehouse_scope_violation` |
| `GET /inventory-positions/{id}/movements` | Cursor immutable ledger | Same scope; sensitive cost fields capability-gated | `resource_not_found` |
| `POST /warehouses/{id}/receipts` | Approved source, items/lot/expiry/cost; returns Goods Receipt + movements | Inventory role; `Idempotency-Key`; audited | `purchase_order_mismatch`, `quantity_invalid` |
| `POST /warehouses/{id}/issues` | ingredient/lot/quantity/reason/source | Inventory role; idempotent; locks stock | `insufficient_stock`, `lot_not_available` |
| `POST /warehouses/{id}/waste-records` | lot/quantity/reason/evidence | Authorized role; idempotent/audited | `insufficient_stock`, `approval_required` |
| `POST /stock-transfers` | source/destination/items/reason; Draft | Inventory role in source; idempotent | `warehouse_scope_violation` |
| `POST /stock-transfers/{id}/approval-requests` | Create approval under configurable policy | Authorized requester; idempotent/audited | `approval_policy_unresolved` |
| `POST /stock-transfers/{id}/dispatches` | Confirm lots/quantities; posts source movements/in transit | Authorized source role; `Idempotency-Key`, `If-Match`; audited | `insufficient_stock`, `transfer_not_approved` |
| `POST /stock-transfers/{id}/receipts` | accepted/quarantine/rejected per item; partial allowed | Authorized destination role; idempotent/versioned/audited | `transfer_over_receipt`, `invalid_state_transition` |
| `GET /stock-transfers/{id}` | Header/items/receipt history/in-transit remainder | Source/destination authorized scope | `resource_not_found` |
| `POST /warehouses/{id}/stocktakes` | Create Draft count | Inventory role; idempotent | `stocktake_already_open` |
| `PATCH /stocktake-items/{id}` | Count quantity/evidence while Draft/Counting | Assigned counter; `If-Match` Stocktake | `stocktake_closed` |
| `POST /stocktakes/{id}/completions` | Approve/post variance movements | Approved role; idempotent/versioned/audited | `approval_required`, `concurrent_modification` |
| `POST /purchase-requests` | Branch need + lines | Branch Manager/inventory role; idempotent | `approval_policy_unresolved` when threshold blocks |
| `POST /purchase-orders` | Supplier/lines/source request | Authorized procurement; idempotent/audited | `approval_required`, `supplier_inactive` |
| `POST /purchase-orders/{id}/sendings` | Commit approved PO as sent | Authorized procurement; idempotent/versioned | `purchase_order_not_approved` |
| `GET /purchase-orders/{id}` | PO, receipts, remaining qty, payable summary | Authorized procurement scope | `resource_not_found` |

Receipt/issue/dispatch/transfer-receipt/stocktake completion commit Stock Movement and Position/Lot/weighted-average updates together. External documents or physical movement are outside the transaction.

## 9. Cash contracts

| Method/path | Contract | Authorization / controls | Main errors |
|---|---|---|---|
| `GET /branches/{branch_id}/cash-drawers` | Shared-drawer/open-session and operating-day float summary | Staff with cash capability/Branch Manager/Owner in Branch | `branch_scope_violation` |
| `POST /cash-drawers/{id}/cash-sessions` | opening count/currency and operating-day reference; Prepared Session | Staff with cash capability; `Idempotency-Key`; audit | `cash_session_already_open` |
| `POST /cash-sessions/{id}/openings` | Verify opening cash sufficiency and open; a new shift session does not allocate a new daily float | Staff with cash capability; idempotent/versioned/audited | `invalid_state_transition`, `cash_opening_insufficient` |
| `POST /cash-sessions/{id}/transactions` | type, signed amount, reason/source; top-ups and expenses remain distinct from revenue | Staff with cash capability; idempotent/versioned/audited | `cash_session_not_open`, `approval_required` |
| `POST /cash-sessions/{id}/countings` | Start counting and submit actual amount | Authorized closing actor; idempotent/versioned | `cash_session_not_open` |
| `POST /cash-sessions/{id}/discrepancy-reasons` | reason; Owner escalation is a durable downstream effect | Closing actor; idempotent/audited | `cash_discrepancy_reason_required` |
| `POST /cash-sessions/{id}/closures` | Close immutable totals | Applicable explicit Cash capability required; holder, delegation, revocation, emergency and separation rules remain `OPEN_DECISION`; idempotent/versioned/audited | `cash_session_unresolved_discrepancy`, `forbidden` |
| `POST /cash-sessions/{id}/adjustments` | Post-close correction transaction, never overwrite | Authorized policy; approval may be required; audited | `approval_required`, `closed_session_direct_edit` |
| `GET /cash-sessions/{id}` | Expected/actual/variance/transactions | Branch cashier self context, Branch Manager/Owner review | `resource_not_found` |

Cash payment confirmation and its Cash Transaction share one future local transaction. Bank/electronic methods never create drawer Cash Transactions. The one shared drawer has one 2,000,000 VND float per operating day; it carries across shifts and is not automatically reset or replenished mid-day. Staff may request top-ups, but Owner authorization and evidence of amount, source, executor, approver, and time are required. Top-ups are not revenue. The initial Operating Day cutoff is `00:00` local time in each Branch's explicitly configured timezone; endpoint representation and future configurable-cutoff enforcement remain unresolved technical design.

Operating Expenses use configurable control thresholds of 200,000 VND per Expense and 500,000 VND cumulative per Operating Day. The thresholds are not approval exemptions or employee spending authority: Employees may record and submit requests, but Owner approval is mandatory before every Expense is incurred or executed, with no emergency pre-approval exception. Self-approval and splitting to evade limits are forbidden. Purpose, recipient, executor, approver, and receipt or explanation evidence are required. Exact enforcement representation remains a design task.

## 10. HR and payroll contracts

### 10.1 Employee, scheduling, and attendance

| Method/path | Contract | Authorization / controls | Main errors |
|---|---|---|---|
| `GET /employees` / `GET /employees/{id}` | Organization list/detail; Branch filter | Owner; Branch Manager assigned scope; Employee self detail | `forbidden`, `resource_not_found` |
| `GET /branches/{id}/shifts` | Cursor/calendar schedule | Branch Manager/Owner Branch; Staff own schedule | `branch_scope_violation` |
| `POST /branches/{id}/shifts` | employee, interval, duties; Draft | Branch Manager/Owner Branch; idempotent/audited | `shift_overlap`, `employee_not_assigned` |
| `POST /shifts/{id}/publications` | Publish schedule | Branch Manager/Owner; idempotent/versioned | `invalid_state_transition` |
| `POST /shift-swap-requests` | shift/replacement/reason | Affected Staff; idempotent/audited | `shift_swap_policy_unresolved` |
| `POST /shift-swap-requests/{id}/decisions` | approve/reject | Branch Manager/Owner in Branch; versioned/audited | `approval_required`, `invalid_state_transition` |
| `POST /branches/{id}/attendance/clock-ins` | employee/device/time authority | Staff self or Branch Manager correction path; idempotent | `employee_not_assigned`, `attendance_already_open` |
| `POST /attendance-records/{id}/clock-outs` | Close actual attendance | Staff self/Branch Manager; idempotent/versioned | `attendance_not_open` |
| `POST /attendance-records/{id}/corrections` | corrected values/reason, preserving original | Branch Manager; approval as policy; audited | `approval_required`, `closed_period` |

### 10.2 Leave and overtime

| Method/path | Contract | Authorization / controls | Main errors |
|---|---|---|---|
| `POST /leave-requests` | interval/type/reason/Branch | Employee self; idempotent | `leave_policy_unresolved`, `validation_failed` |
| `POST /leave-requests/{id}/decisions` | approve/reject/reason | Branch Manager normal; Owner exception (`OWNER_CONFIRMED`); versioned/audited | `approval_required`, `invalid_state_transition` |
| `POST /overtime-requests` | employee, minutes, attendance, reason | Branch Manager proposes (`OWNER_CONFIRMED`); idempotent/audited | `branch_scope_violation` |
| `POST /overtime-requests/{id}/decisions` | Owner approve/reject | Owner only (`OWNER_CONFIRMED`); versioned/audited | `forbidden`, `closed_period` |

### 10.3 Payroll

| Method/path | Contract | Authorization / controls | Main errors |
|---|---|---|---|
| `POST /payroll-periods` | month and following-month payment date | Owner; idempotent/audited | `payroll_period_overlap` |
| `POST /payroll-periods/{id}/calculations` | Recalculate Draft from approved inputs | Payroll capability; idempotent/versioned/audited | `payroll_inputs_incomplete`, `closed_period` |
| `GET /payroll-periods/{id}` | Period status/summary | Owner; Branch Manager limited review | `forbidden` |
| `GET /payroll-periods/{id}/payrolls` | Employee calculations/exceptions | Owner; Branch Manager review scope | `forbidden` |
| `POST /payroll-periods/{id}/branch-manager-reviews` | Complete preliminary review | Branch Manager/Owner; idempotent/versioned/audited | `payroll_review_incomplete` |
| `POST /payroll-periods/{id}/owner-reviews` | Move to Owner Review | Owner; idempotent/versioned/audited | `forbidden` |
| `POST /payroll-periods/{id}/closures` | Freeze period/payroll snapshots | Owner only (`OWNER_CONFIRMED`); idempotent/versioned/audited | `payroll_inputs_incomplete`, `closed_period` |
| `POST /payrolls/{id}/payments` | Record payment outcome/reference | Owner/payroll role; idempotent/audited | `payroll_not_closed` |
| `POST /payrolls/{id}/adjustment-requests` | Post-close amount/reason | Authorized requester; approval policy open | `approval_required` |
| `GET /payrolls/{id}/payslip` | Versioned PDF metadata/download URL | Employee self; Branch Manager policy; Owner | `payslip_not_ready`, `forbidden` |

## 11. Supporting domain contracts

| Domain | Representative endpoints | Status |
|---|---|---|
| Approvals | `GET /approval-requests`, `POST /approval-requests/{id}/decisions` | Contract stable; threshold/self-approval policies `OPEN_DECISION` |
| Reservations/tables | `POST /branches/{id}/reservations`, `POST /reservations/{id}/confirmations`, `/arrivals`, `/cancellations`; `POST /table-sessions`, `/table-assignments` | Resource shape stable; deposits/move/merge/split `OPEN_DECISION` |
| Customer/loyalty | Branch-scoped routes in §18 | `IMPLEMENTED_STAGE_E`: the 2026-12-14 delegation implements the bounded Customer, consent/privacy, optional Order association, Loyalty ledger/redemption/adjustment, and Purchase History contracts. Anonymous Orders remain valid; automatic merge, cross-Brand sharing, Promotion automation, and Production activation remain excluded. |
| Feedback | `POST /branches/{id}/customer-feedback`, `POST /customer-feedback/{id}/triage`, `/resolutions`, `/reopenings` | State machine stable; retention `LEGAL_VALIDATION` |
| Printing | `POST /print-jobs`, `GET /print-jobs/{id}`, `POST /print-jobs/{id}/retries` | Stable and independent from Payment/Preparation; hardware `OPEN_DECISION` |
| Reporting | Owner Dashboard read models for daily/weekly/monthly/custom ranges and comparisons; daily Telegram delivery history/retries | Direction and first-Hoi-An-Branch cutoff `00:00 Asia/Ho_Chi_Minh` are `OWNER_CONFIRMED`; exact metrics, cross-midnight allocation, Branch scope, schedule, recipients, privacy, and failure escalation remain `UNRESOLVED`; no endpoint or Telegram implementation authorized |

## 12. Authorization and audit matrix

This matrix summarizes the endpoint tables; exact capability keys are `TECHNICAL_PROPOSAL`, while role/approval policy retains canonical provenance.

| Endpoint family | Owner | Branch Manager | Staff | Scope | Action | Owner approval | Audit |
|---|---|---|---|---|---|---|---|
| Sessions/self | Yes | Yes | Yes | Self/Organization | Read/create/revoke | No | Login/revoke yes |
| User invitations/role grants | Yes | No by default | No | Organization | Invite/deactivate/grant | Owner approval required; delegate may invite only | Yes |
| Branch assignments | Yes | Assigned Branch read/proposal only | No | Organization/Branch | Create/end | Owner approval required | Yes |
| Menu read | Yes | Yes | Yes | Effective Branch | Read | No | No ordinary read; sensitive access logs as needed |
| Catalog/price write | Yes | Policy-dependent | No | Brand/Branch | Create/update/publish | Price policy open | Yes |
| Draft Order/item | Yes | Yes | Authorized Staff | Branch | Create/update | No | Confirmation/cancel sensitive |
| Payment attempt/settlement | Yes | Yes | Payment capability | Branch | Create/read/reconcile | No ordinary payment; unknown reconciliation audited | Yes |
| Refund/cancel | Yes | Cancellation authority remains stage-specific; every Refund requires Owner approval | Staff cancellation only within the confirmed pre-Preparation boundary; Refund execution authority unresolved | Branch | Request/cancel/approve; reverse only under separately authorized execution policy | Owner approval for every Refund; eligibility, method, amount, executor and completed exception details unresolved | Always |
| Preparation | Yes | Yes | Preparation/service capability | Branch | Read/transition/remake | Remake details open | Deviations yes |
| Inventory movement/transfer | Yes | Threshold/scope | Capability-limited | Warehouse/Branch | Create/approve/dispatch/receive | Threshold open | Always |
| Cash Session/expense | Yes | Assigned-scope operational review; no invented Cash-operation approval authority | Explicit operation-specific Cash capability remains unresolved; Employee may record/submit an Expense request only | Drawer/Branch/Operating Day | Open/post/count/close only with applicable approved capability; record/submit Expense request | Owner for top-up and every Operating Expense; no self-approval or emergency pre-approval exception | Always |
| Scheduling/attendance | Yes | Assigned Branch | Own/read/clock | Branch | Create/publish/record/correct | Overtime Owner only | Corrections/decisions yes |
| Leave | Exception approval | Normal approval | Own request | Branch | Request/decide | Exceptions | Always decision |
| Payroll | Final review/close | Preliminary review | Own payslip | Organization/self | Calculate/review/close/pay | Close Owner only | Always |
| Approval decisions | Yes | Scope/policy | Request only unless policy | Subject scope | Approve/reject | Policy-specific | Always |
| Printing | Yes | Yes | Operational capability | Branch | Create/read/retry | No | Retry/outcome trace |

## 13. Critical transaction and integration boundaries

| Operation | Local transaction | External seam / retry / reconciliation |
|---|---|---|
| Initiate electronic payment | Validate balance; insert pending Attempt/idempotency intent; commit | Payment-provider port called after commit; timeout → unknown, not failure |
| Apply provider result | Verify unique signed event; lock Payment; record outcome; if fully settled insert unique Dispatch + outbox; commit | Replay returns original result; unknown reconciled through provider query adapter |
| Cash payment (future coordination) | Lock Payment and applicable open Cash Session under documented ordering; record successful Attempt, Cash Transaction, settlement, unique Dispatch/outbox/audit atomically | No external provider; printing after commit; ledger details require separate design |
| Preparation dispatch | Lock unique Dispatch; create/locate tickets/items; mark dispatched; commit | Outbox delivery/worker retries; attempt failure leaves Dispatch pending |
| Refund | Persist/validate approved intent; provider I/O outside transaction; apply verified result under Payment lock with revenue/loyalty/cash outbox | Provider query/replay; never edit charge |
| Stock post | Lock Position/Lots; insert Movement and update quantity/cost atomically | Physical movement outside; command retry uses source/idempotency key |
| Transfer dispatch/receipt | Separate locked transactions posting movements/in-transit/valuation | Physical transport between; partial receipt idempotent |
| Print | Commit Print Job | Printer adapter creates append-only Attempt; retry never repeats business action |
| Payroll close | Lock Period/Payrolls; freeze snapshots/Owner decision/outbox | PDF generation and payment tracking after commit |

External adapters are injected behind internal ports only where production and test adapters genuinely vary: payment provider and printer/PDF renderer. HTTP controllers do not contain provider-specific rules.

## 14. Open decisions and implementation impact

| Decision | Affected contracts/state | Owner decision required | Can implementation proceed? |
|---|---|---|---|
| Split/partial payment/check allocation | Payment attempts, settlement, refund, preparation eligibility | Whether allowed; amount/item/check allocation and rounding | Foundation yes; production payment endpoint only exact balance until approved |
| Completed-Order cancellation/refund/remake details | Refund requests, completed Order exceptions, Preparation deviations, inventory/loyalty | Outcomes, allocation, compensation, and completed exception process | Read/foundation yes; unresolved execution blocked |
| Cash drawer topology | Cash Session URLs and one-open-session rule | Number/identity of physical drawers/registers | Foundation model yes; production uniqueness blocked |
| Remaining approval thresholds/self-approval | Approval routes across price, stock, purchase, refund, and other unconfirmed domains | Threshold matrix and segregation outside confirmed cash/expense/cancellation rules | Generic request/decision yes; policy-specific execution blocked |
| Operating-day definition and cash representation | Cash Session, daily float, delegated-expense accumulation, reports | Cutoff/timezone boundary and physical/API representation | Documentation/model design only; implementation blocked |
| Reporting details | Owner Dashboard and daily Telegram report | Schedule, recipients, formulas, cross-midnight allocation, Branch scope, privacy, and failure escalation; the first-Branch cutoff itself is confirmed | Read-model design can proceed; production delivery blocked |
| Transfer cost timing | Transfer receipt valuation | Cost snapshot at dispatch or receipt and rounding | Quantity flow yes; production valuation blocked |
| Customer Profile and association | Customer association/search/create | Stage E implements Vietnam-only mobile validation, Organization-wide admission, scoped views, controlled correction/anonymization, and optional Draft association. No automatic merge or identity inference. | Implemented on the Stage E branch; Production privacy/legal and key-management acceptance remain gated. |
| Payment provider | Attempt fields, webhook/reconciliation adapter | Provider/methods and authoritative result contract | Cash slice yes; electronic integration blocked |
| Offline operations | Idempotency lifetime, device auth, queued commands | Which commands may work offline | Online-authoritative API yes; offline queue blocked |
| Tax/accounting | Totals, invoices, payroll, payable/expense/report contracts | Current legal/accounting/provider obligations | Non-tax prototype/foundation only; production finance acceptance blocked |

## 15. Consistency validation

### Verified alignment

- One Order has one Payment settlement aggregate with many attempts/tenders.
- Full settlement creates one unique pending Preparation Dispatch; attempt failure does not change Payment.
- Order/Payment/Preparation/Print/Delivery states remain independent.
- Branch ownership and authorization derive from immutable root scope.
- Snapshot and effective-version fields required by the data model appear in resource representations/commands.
- Retryable commands expose idempotency and mutable aggregates expose optimistic versions.
- External providers/printers are explicitly outside local database transactions.

### Gaps carried forward, not silently solved

- `payment_allocations` and its contract remain absent until split/check policy is approved.
- Completed-Order exception outcomes and refund/remake orchestration remain policy-blocked; stage-specific cancellation authority is confirmed.
- Tax invoice endpoints are absent pending `LEGAL_VALIDATION`.
- Regional Manager and offline command APIs are absent pending explicit scope.
- Authentication credential method, identity policies, and deployment topology require Owner/security review; proposed session behavior is defined in [ADR-0006](adr/0006-authentication-session-topology.md).

### Prototype compatibility

The existing `/pos` interaction areas map to Menu queries, Draft Order commands, server pricing, Payment attempts, and status resources through future DTO/view-model adapters. `/upstairs-delivery` maps to the independent Delivery resource. No fixture status or client subtotal becomes authoritative.

## 16. Review gate

The authentication-session subset, POS Milestone 2B reads, POS Milestone 2C Catalog surface, and POS 2D Order commands in §6.1 are implemented in source. `OPP-ARCH-15` is resolved by ADR-0014. Source implementation grants no deployment, Operational Acceptance, Production Authorization, production MFA ceremony, future Product lifecycle policy, or exact Price publication authority.

## 17. Platform Administration contract amendment

The Owner-authorized Platform Administration surface uses distinct Root and Owner identity/session channels, the canonical `Brand → Organization → Branch` hierarchy and approved `qualified-majority-v2` governance. Its implemented endpoints, assurance requirements, scope rules, and recorded gaps are canonical in [AF-PLATFORM-ADMIN-API-001](after_four_platform_administration_api.md) and [ADR-0021](adr/0021-qualified-majority-owner-governance.md). That contract supersedes this document's earlier generic Owner-authentication proposal only for the Platform Owner Identity surface; Organization User/POS authentication remains unchanged.

## 18. Stage E Customer, Loyalty, and growth contract amendment

All Customer and Loyalty routes are nested below an authorized Branch and use the existing business
Session, CSRF, Branch authorization, idempotency, optimistic version, and action-bound step-up rules.

| Method and path | Purpose | Principal controls |
|---|---|---|
| `GET /api/v1/branches/{branch_id}/customers?q=...` | Search by canonical mobile or opaque Customer UUID | Organization/Branch-scoped read; safe minimal result; access evidence |
| `POST /api/v1/branches/{branch_id}/customers` | Register active Customer | Customer-register capability; `Idempotency-Key`; phone admission transaction |
| `GET /api/v1/branches/{branch_id}/customers/{id}` | Profile, consent, cases, and Loyalty snapshot | Scoped read; ordinary response does not reveal full contact fields |
| `PATCH /api/v1/branches/{branch_id}/customers/{id}` | Controlled Profile correction | Manage capability; action-bound step-up; `If-Match` |
| `POST /api/v1/branches/{branch_id}/customers/{id}/consent-events` | Append grant/withdrawal evidence | Service capability; `Idempotency-Key` |
| `POST /api/v1/branches/{branch_id}/customers/{id}/service-notes` | Append encrypted service note | Service capability; `Idempotency-Key` |
| `POST /api/v1/branches/{branch_id}/customers/{id}/privacy-cases` | Open privacy-rights case | Service capability; `Idempotency-Key` |
| `POST /api/v1/branches/{branch_id}/customers/{id}/privacy-cases/{case_id}/decisions` | Verify and decide case | Manage capability; action-bound step-up; `If-Match` |
| `POST /api/v1/branches/{branch_id}/customers/{id}/anonymization` | Execute approved anonymization | Manage capability; action-bound step-up; `If-Match` |
| `GET /api/v1/branches/{branch_id}/customers/{id}/purchase-history` | Branch-scoped Order/Payment/Refund history | Scoped read; no duplicated history table |
| `POST /api/v1/branches/{branch_id}/orders/{order_id}/customer-association` | Associate active Customer to mutable Order | Associate capability; `If-Match` |
| `GET /api/v1/branches/{branch_id}/customers/{id}/loyalty` | Account and last 100 ledger entries | Loyalty-read capability |
| `POST /api/v1/branches/{branch_id}/orders/{order_id}/loyalty-redemptions` | Atomically redeem against Order | Redeem capability; `Idempotency-Key`; `If-Match` |
| `POST /api/v1/branches/{branch_id}/customers/{id}/loyalty-adjustment-requests` | Request reasoned adjustment | Adjustment-request capability; `Idempotency-Key` |
| `POST /api/v1/branches/{branch_id}/loyalty-adjustment-requests/{id}/decisions` | Owner approve/reject | Owner action-bound step-up; `If-Match`; no self-approval |

Owner control-plane additions are `GET /api/v1/owner/administration/branch-onboarding`, `PATCH
/api/v1/owner/administration/branches/{id}/onboarding`, `POST
/api/v1/owner/administration/branches/{id}/activation`, `POST
/api/v1/owner/administration/branches/{id}/suspension`, `GET
/api/v1/owner/administration/integrations`, and `GET
/api/v1/owner/administration/growth-overview`. Exact route declarations in
`backend/config/routes.rb` remain the executable contract.

