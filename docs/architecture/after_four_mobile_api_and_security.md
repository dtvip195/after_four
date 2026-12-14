# AFTER FOUR mobile API and security contract

**Document status:** ACTIVE

**Contract state:** Implemented extension of the existing `/api/v1` contract

**Last reviewed:** 2026-12-14 (Asia/Tokyo)

## 1. Contract inheritance

Mobile inherits [ADR-0009](adr/0009-api-conventions-versioning.md), the [API Contract](after_four_api_contract.md), the [API Error Catalog](after_four_api_error_catalog.md), the accepted POS ADRs and [ADR-0024](adr/0024-native-mobile-session-adapter.md). Rails remains authoritative.

The transport adapter supports:

- `EXPO_PUBLIC_API_URL`, with HTTP allowed only in development and HTTPS required in non-development builds;
- `Accept: application/json` and JSON bodies;
- a new UUID `X-Request-ID` per request;
- `Authorization: Bearer <opaque-session>` for protected calls;
- structured errors, field errors, request IDs, retryability and `Retry-After`;
- abort signals;
- `Idempotency-Key` and ETag-style `If-Match: "vN"` headers;
- cursor pagination;
- integer-string VND values; and
- immediate Session invalidation on a protected `401`.

Response decoding accepts only the documented envelope/resource shape. Malformed success data produces `invalid_response` and retains prior client state.

## 2. Mobile Session endpoints

| Method/path | Authentication | Behavior |
|---|---|---|
| `POST /api/v1/mobile/session` | Organization ID, username, password | Issues a new opaque server Session in a no-store JSON response; sets no cookie |
| `GET /api/v1/mobile/session` | Bearer | Non-renewing verification of Session/User/Organization identifiers; never returns the token or extends idle evidence |
| `DELETE /api/v1/mobile/session` | Bearer | Revokes that Session; returns `204` |

The credential retains the existing `<session UUID>.<high-entropy secret>` shape. PostgreSQL stores only its verifier digest. Password failure messages remain generic and the shared password-failure limiter applies to both browser and mobile login.

The Session adapter does not add refresh tokens. Normal authenticated business requests update the server's existing idle evidence without changing immutable absolute lifetime. Cold-process `GET /api/v1/mobile/session` uses a separate read-only database authority and leaves `last_seen_at`, idle expiry, lock version and update time unchanged. Password changes, lock/suspension/deactivation, explicit logout and server revocation invalidate mobile access through the same persistence boundary as web Sessions.

## 3. Secure local evidence

SecureStore key `after-four.mobile-session.v1` contains:

- Session, User and Organization UUIDs;
- username for same-account reauthentication;
- the opaque credential;
- the issued idle and absolute timestamps.

The data is written with `WHEN_UNLOCKED_THIS_DEVICE_ONLY`. Android backup configuration uses the Expo SecureStore plugin's protected-storage exclusion. The local schema and token shape are validated before use; invalid data is deleted. SecureStore read/write/delete failure blocks access rather than falling back to AsyncStorage or preferences.

The issued idle timestamp is not treated as locally renewable authority because the server owns renewal. The immutable absolute timestamp may fail early locally; every actual access is still hydrated/authorized by the server.

Cold-process hydration is validation, not reauthentication. A valid stored credential restores `locked`, and the authenticated navigator is not mounted until password reauthentication rotates the Session. Fresh password sign-in may enter `authenticated`; in-process touch/background evidence enforces the two-minute lock only for that process.

## 4. Mutation identity and unknown outcomes

Every logical mutation goes through the Application command coordinator. Before dispatch it hashes canonical operation, exact typed target and full payload JSON, then commits an app-private SQLite row containing only actor, Organization, Branch, intent ID, operation, target, SHA-256 fingerprint, idempotency key and lifecycle evidence. Credentials, request bodies, payment data and Customer PII are not stored.

1. every new user intention receives a new intent ID and key; operation/target similarity is not identity;
2. only an explicit retry within the still-mounted interaction, with the same actor, Organization, Branch, operation, target and fingerprint, reuses an unresolved identity; after navigation/restart, a matching unresolved target blocks creation until recovery review and one-time acknowledgement permits a separate identity;
3. committed, rejected and proven-not-dispatched rows are retained as durable resolution evidence;
4. changed input never receives a substitute key inside error handling;
5. actor, Organization or Branch change never transfers the prior scope;
6. journal failure before dispatch fails closed and sends nothing; and
7. launch, reconnect and background recovery perform no automatic business mutation replay.

Dispatch phases distinguish `not_started`, `request_started`, `response_received`, `response_parsed` and authoritative contract validation. The centralized endpoint-specific policy treats timeout/abort after dispatch, 408/425/5xx, untyped errors, malformed/truncated JSON and decoder failures as `unknown`. Only proven pre-dispatch errors become `not_dispatched`; only reviewed operation-specific Rails codes become definitive `rejected`. The app never reports failure or success by assumption.

`POST /api/v1/branches/:branch_id/mobile-command-reconciliations` performs a non-renewing, read-only authenticated lookup for one to 50 preserved identities after Session and Branch scope are established. It returns only `committed` with a safe resource reference or `unknown`; a missing context receipt is never non-commit proof and keys are never echoed. SQLite corruption fails closed, unknown rows are not aged out, and the Vietnamese recovery UI permits unrelated work without concealing uncertainty. See [Mobile command recovery](after_four_mobile_command_recovery.md) for exact lifecycle, target, endpoint and operation matrices.

## 5. Reused business API

The native client calls the existing endpoints rather than a parallel mobile domain API:

- Branch directory: `/api/v1/pos/catalog-contexts`;
- menu/quote: `/api/v1/branches/:branch_id/menu`, `catalog-quotes`;
- Orders: collection/detail and existing command subresources;
- Payment: status, bank-transfer instructions and cash confirmation;
- cancellation request;
- Preparation tickets/execution and handoffs;
- Print Jobs and state events;
- catalog availability changes;
- Cash Session read/open/count; and
- Customer search/register.

`packages/contracts` reuses framework-independent money and POS response types plus `formatVnd`. Mobile owns its transport and runtime decoders. Browser cookie/CSRF code is not shared.

## 6. Authorization and capability behavior

The Branch directory contains only Branches for which the server established current POS catalog authority. Each returned Branch also carries a server-authored `capabilities` array. Staff values come from the canonical Staff POS capability policy. Owner and Branch Manager values include only non-sensitive POS capabilities after the current Session has satisfied the existing MFA requirement. Sensitive capabilities are deliberately absent because advertising them cannot replace action-bound step-up evidence.

Mobile uses this array to show or disable workspaces and actions without hardcoding role names or deriving authority from device class. Each subsequent read/mutation still evaluates the exact capability, workforce eligibility, Organization/Branch scope, MFA and action-step-up evidence. A stale capability hint can therefore never authorize an operation: `403` and concealed `404` responses remain authoritative, and UI visibility remains a convenience rather than security enforcement.

## 7. Credential transport compatibility

The browser cookie and mobile Bearer value intentionally share the existing opaque Session format, verifier store, expiry, revocation and authorization context. No second mobile credential authority exists. Header presence is strict: when `Authorization` is absent, browser cookie authentication follows its established Origin/CSRF contract; when the header is present, blank/whitespace, unsupported schemes, malformed/ambiguous Bearer values, invalid values and expired/revoked values all fail without cookie fallback. Only a successfully authenticated Bearer Session bypasses browser Origin/CSRF checks.

## 8. WebAuthn/passkey assessment

Verified repository facts:

- Owner and Branch Manager business authorization requires Session MFA assurance.
- sensitive approvals require action-bound step-up assurance.
- current ceremonies are implemented for browser WebAuthn origin/RP semantics.
- no native RP association files, iOS entitlements, Android asset links, native credential bridge or approved return-link ceremony exists.

Consequently, Owner/Manager business access and sensitive actions fail closed in the current native app. Password-only mobile login can issue a Session but cannot manufacture required assurance. Staff capabilities that do not require MFA remain usable when current role/workforce/Branch evidence permits.

Recommendation requiring separate security acceptance: select a maintained Expo-compatible passkey integration or a narrowly scoped Expo module only after confirming the Production domain, RP ID, Apple Team/application identifiers, Android signing certificate fingerprints, Associated Domains, Digital Asset Links, challenge return path and real-device ceremony. Do not add a custom assertion format.

## 9. Threat and privacy controls

- No token, password, Customer data or financial document is sent to analytics; no analytics/crash provider is configured.
- API errors and logs must never include raw Authorization values.
- Camera permission is purpose-specific and audio recording is disabled.
- Push registration and sensitive deep-link actions are absent.
- Platform Root routes and API clients are absent; request tests prove a mobile token cannot authenticate the separate Root Session endpoint.
- System printing renders only immutable backend document snapshots and HTML-escapes every displayed field.

## 10. Automated evidence

Backend request tests cover issuance, no-store/no-cookie behavior, non-renewing hydration evidence, logout/replay, malformed Authorization fail-closed behavior, password failure parity/rate limiting, expiry, account suspension/revocation, replacement credential behavior, Root exclusion and an actual Bearer-authorized Order mutation.

Mobile tests cover cold hydration/reauthentication and lifecycle locking, strict decoders, centralized outcome classification, distinct command identities, production recovery orchestration, real file-backed SQLite close/reopen, scope/payload conflicts, duplicate taps, Branch decoding, responsive layout, QR parsing/debounce, interrupted Print Job recovery, printer escaping/result semantics, integer input and rendered sign-in validation. Rails request evidence covers authoritative Order and Cash reconciliation after modeled lost responses. The repository contains a Maestro happy-path flow, but it is not recorded as executed without a controlled backend and installed dev build.
