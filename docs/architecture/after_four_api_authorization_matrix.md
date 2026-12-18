# AFTER FOUR API Authorization Matrix

**Document status:** ACTIVE

**Implementation state:** Implemented Pundit HTTP-boundary contract with route-specific request/query evidence

**Inventory base:** `development` at `99c43dbd677ab4bcd5e300967884affe2017f870`
Canonical machine-readable sources: `backend/config/api_authorization.yml`,
`backend/config/api_authorization_test_evidence.yml`, and
`backend/config/api_authorization_route_evidence.yml`

## Inventory result

The Rails router exposes **241 `/api/v1` routes** across **42 controllers**. The
inventory classifies **216 session-protected routes** and **25 narrowly exempted
ingress routes**. An exemption means only that no already-authenticated actor is
available to Pundit; the ingress remains subject to its own authentication or
non-resource behavior:

- password authentication: 3 routes;
- private Platform Root bootstrap, authentication, migration and recovery
  ceremonies: 17 routes;
- single-use invitation or recovery credentials: 3 routes;
- signed Resend webhook: 1 route; and
- deterministic unmatched-route 404: 1 route.

There are no anonymous business-resource read or mutation endpoints.

## Route-by-route contract

Each `controllers.<controller>.actions.<action>` entry in
`backend/config/api_authorization.yml` applies to every Rails route whose
`defaults[:controller]` and `defaults[:action]` match that exact pair. The route
coverage verifier expands those declarations against the live Rails router and
fails when:

1. a live API route has no exact controller/action declaration;
2. the manifest contains a stale controller/action;
3. a protected declaration has no resource-specific policy;
4. a public declaration has no narrow `public_reason`;
5. a collection declaration omits `scope: true`;
6. a controller or ingress security model lacks concrete test evidence; or
7. a route/action evidence ID is missing, stale, duplicated, generic, or not
   connected to the declared request/query example.

The expanded route-by-route table is produced by
`backend/script/api_authorization_matrix`. It includes route number, HTTP verb,
path, controller/action, authentication boundary, resource, policy action,
exact or operation-discriminated capability, query/visibility scope, authority
contract, tenant isolation, and route/action-specific request/query evidence IDs.
The generator rejects generic policy-only references and collection declarations
without a connected query assertion. This keeps the path and verb columns derived
from Rails rather than maintaining a second hand-copied router.
The checked-in generated result is
[`generated/api_authorization_route_matrix.md`](generated/api_authorization_route_matrix.md).

## Policy rules

- Pundit is a Presentation/HTTP adapter. Domain and Application code do not
  depend on Pundit.
- Business policies accept only sealed authorization evidence issued by the
  existing AccessControl/Identity Application contracts. They do not inspect
  editable role names or recreate capability logic.
- Every normal capability action is bound to one exact catalogue identifier.
  Mobile-command reconciliation is the deliberate polymorphic exception: the
  manifest maps each submitted operation discriminator to its original command
  capability, and every command in a batch is authorized independently. Menu
  read authority cannot reconcile payment, refund, cash, Order, or Preparation
  commands.
- Collection scopes return a validated server-side context, business
  authorization and, where required, the trusted `OrderReadScope`. Controllers
  pass those returned values into queries; filtering after retrieval is not an
  authorization mechanism.
- Actions whose query semantics depend on Order visibility declare
  `visibility_scope: order_read`; their policy fails when the trusted scope is
  absent even if capability evidence is otherwise valid.
- Owner policies accept only a trusted Owner context backed by active Brand
  ownership. Platform policies accept only the isolated trusted Platform Root
  context. These principal types are not interchangeable.
- Public, ceremony, webhook and catch-all entries are explicit per-action
  exceptions. The generated matrix states each exception's credential,
  replay/throttling/tenant/device controls and concrete suite. Platform Root
  ceremony ingress additionally follows the
  [managed-device runbook](../development/after_four_platform_root_managed_device_runbook.md).
  Broad controller-wide verification skips are prohibited.

## Adding an API route

1. Add the Rails route and controller action.
2. Add its exact controller/action declaration to
   `backend/config/api_authorization.yml`.
3. Choose a resource-specific policy and policy action. Protected collections
   must set `scope: true`.
4. Call `authorize` using the sealed Application authorization result. Call
   `policy_scope` before a collection query and pass the returned scope into the
   query/use case.
5. Add permitted, denied, unauthenticated, wrong-principal, cross-Brand,
   cross-Branch, inactive/revoked and nested-ID request coverage as applicable.
6. Add the route/action entry to `backend/config/api_authorization_route_evidence.yml`
   with a stable ID, execution type, expected result, and concrete request/query
   example. A controller-wide suite name is not sufficient evidence.
7. Run the route coverage verifier, policy specs, request specs, architecture
   specs and disposable PostgreSQL suite. Regenerate the matrix, then verify it
   byte-for-byte with `script/api_authorization_matrix --check`.

Authentication is necessary but not sufficient: a successful session lookup,
record ID lookup, frontend route guard, or client-supplied Brand/Branch ID never
replaces a policy decision and server-derived scope.
