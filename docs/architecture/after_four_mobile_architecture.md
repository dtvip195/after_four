# AFTER FOUR native mobile architecture

**Document status:** ACTIVE

**Implementation state:** Repository implementation complete; device, passkey, printer and release acceptance externally blocked

**Last reviewed:** 2026-12-14 (Asia/Tokyo)

## 1. Scope and authority

`apps/mobile` is the single Expo/React Native application for Android phones, Android tablets, iPhones and iPads. Its display name is `AFTER FOUR POS`. It is a native client of the Rails API, not a mobile management system, a second business-rule engine, a web wrapper, or a Platform Root client.

This implementation was authorized by the Native Mobile Application Development initiative. That authorization does not approve Production deployment, store publication, signing credentials, real payment processing, live beneficiaries, public ingress changes, physical-printer compatibility, or a weaker identity policy.

## 2. Technology baseline

| Concern | Implemented selection | Evidence |
|---|---|---|
| Expo | SDK 58.1.3, Continuous Native Generation | `apps/mobile/package.json`, official agent diagnostic |
| React Native | 0.88.2 | `apps/mobile/package.json` |
| React | 19.3.0 | `apps/mobile/package.json` |
| Routing | Expo Router 58.1 | `apps/mobile/src/app/` |
| Native development | `expo-dev-client`; no committed `ios/` or `android/` directories | package/config and CNG status |
| Credential storage | `expo-secure-store` | Session infrastructure |
| Command recovery | `expo-sqlite` app-private journal | Command coordinator infrastructure |
| Camera | `expo-camera` QR scanning | Scanner feature |
| Printing fallback | `expo-print` system dialog | Printer adapter |
| Connectivity | `expo-network` | Global offline banner |
| API transport | `expo/fetch` | Mobile API client |
| Updates | `expo-updates`, fingerprint runtime policy, separated channels | app/EAS configuration |
| Testing | Jest Expo, React Native Testing Library, prepared Maestro flow | package scripts and `e2e/` |

The SDK packages were resolved through Expo-compatible installation. Expo Go is not the acceptance environment because SecureStore, camera, printing, updates and the dev client form a native surface.

## 3. Layered structure

```text
apps/mobile/
  src/app/                 thin Expo Router route adapters
  src/components/          business-agnostic native UI
  src/features/            mobile presentation and application orchestration by feature
  src/infrastructure/      HTTP, secure storage, environment and command identity adapters
  src/theme/               native semantic design tokens
  e2e/                     controlled-environment Maestro flows
packages/contracts/        framework-independent money and POS TypeScript contracts
```

Responsibility follows ADR-0011:

- Presentation: route adapters, screens, form state, adaptive layout and accessibility.
- Application: Session lifecycle, Branch context, command-intent orchestration and reconciliation prompts.
- Infrastructure: Bearer transport, response decoders, SecureStore, camera, system printing and network state.
- Domain: remains in the Rails Bounded Contexts. Mobile performs input-shape checks and presentation calculations only; it does not decide price, settlement, cash variance policy, Order transitions, authorization, inventory, Loyalty or financial truth.

Browser modules are not imported. The mobile bundle contains no `window`, `document`, `sessionStorage`, DOM component, CSS, Radix/shadcn component, or cookie/CSRF transport assumption.

## 4. Navigation and lifecycle

The root boundary hydrates and verifies secure Session evidence before mounting any business route. Signed-out, locked, unavailable and Branch-selection states are gates outside the authenticated navigator. The authenticated navigator provides four stable tabs:

1. POS;
2. Orders;
3. Operations; and
4. More/Session.

Detail routes remain thin adapters for orders, preparation, scanning, handoff, print jobs, availability, cash and customers. Deep-link handling is intentionally limited to the development scheme; no Universal Link/App Link association or sensitive action link is claimed. Push notification and background transaction registration are absent because no current server workflow justifies them.

Foreground touch activity resets a local two-minute POS lock timer. Background time counts toward the same lock. Resuming after the threshold shows reauthentication rather than business data. A new application process validates any stored server credential without renewing its server idle evidence and then enters `locked`; process-local timestamps are never treated as durable activity evidence. Missing/corrupt lifecycle evidence, SecureStore failure, process termination and system restart therefore cannot unlock a protected route. This local lock does not extend, replace or override the server's idle and absolute Session limits.

## 5. Adaptive native design

The native token module translates the canonical warm-white, coffee, beige, charcoal, clay, status-color, spacing, radius and typography semantics from the AFTER FOUR design system. Components use React Native primitives, visible pressed/disabled/loading states, semantic accessibility roles and a minimum 44/48-point touch geometry.

Layout is based on `useWindowDimensions()`, not device model:

- below 760 logical pixels, catalog and cart use progressive disclosure for one-handed phone operation;
- at or above 760, catalog and cart render side by side;
- product columns derive from remaining pane width;
- orientation changes, iPad multitasking and Android resizable windows naturally recompute layout;
- both modes expose the same underlying Order and Payment operations, subject only to server authorization.

Vietnamese is the primary UI language. VND formatting uses integer strings/`BigInt`; the client does not use floating point for monetary presentation. High-frequency cashier workflows intentionally avoid decorative animation.

## 6. Server authority and integrity

Every Branch is returned by `/api/v1/pos/catalog-contexts` after server role, workforce, Organization and Branch evaluation. The response includes the server-authored, non-sensitive POS capability set used for native navigation and action visibility; endpoint authorization remains the enforcement boundary. The chosen Branch is memory-only and is revalidated on each Session mount. Device class never grants or removes a permission.

Mutations send request IDs, opaque Bearer authentication, `Idempotency-Key`, and `If-Match` where the API defines version concurrency. One application-level command coordinator, independent of navigation and screen lifecycle, hashes the canonical JSON payload and transactionally records actor, Organization, Branch, operation, target, fingerprint, key and state in an app-private SQLite journal before dispatch. It stores no credential or raw request payload. The unique logical-command scope reuses the original key for an identical retry, blocks a changed payload while unresolved, and isolates different actors/Organizations/Branches. Success or a structured Rails no-commit 4xx removes the entry; transport/abort failures, malformed/truncated responses, decoder failures and uncertain server/proxy responses mark it `unknown`. A new key is never substituted for an unresolved command.

The journal is recovery state, not an offline queue. It never automatically sends work after reconnect or launch. An operator-initiated identical retry replays the original key against Rails' authoritative idempotency contract; reads remain the first reconciliation path where they expose the result. Journal initialization, schema, integrity or persistence failure blocks dispatch. SQLite is selected because multiple transactional records and unique scope enforcement exceed SecureStore's credential-focused key/value role.

See [Mobile API and security](after_four_mobile_api_and_security.md) and [ADR-0024](adr/0024-native-mobile-session-adapter.md) for the binding transport and identity design.

## 7. Implemented feature surfaces

- Staff sign-in, cold hydration, revocation, logout, lock and password reauthentication.
- Authorized Branch directory and switching.
- Published commercial menu pagination, categories, Vietnamese search, Variant configuration and quote validation.
- Draft creation, item add/quantity/remove, repricing, confirmation and authoritative detail recovery.
- Payment status, bank-transfer instructions without auto-settlement, and cash confirmation.
- Cancellation request; privileged approval remains gated.
- Preparation ticket list/detail, item start/complete, ticket complete and service handoff.
- Branch Variant availability/stockout changes.
- Cash Session read/open/count; privileged reconciliation/finalization remains gated.
- Customer search and registration; server-controlled PII masking.
- QR scanning of exact authoritative Variant UUIDs with permission/error/duplicate/manual fallback handling.
- Print Job list/create/submit/unknown/failure/reprint flow over a hardware-independent adapter.

The exact implemented/tested/deferred state is in the [Mobile feature parity matrix](after_four_mobile_feature_parity.md).

## 8. Required documentation coverage

The initiative's required documents are intentionally divided by authority rather than duplicated:

| Required subject | Canonical/supporting location |
|---|---|
| 1. Mobile architecture | this document |
| 2. Expo project structure | sections 2–3 and `apps/mobile/README.md` |
| 3. Mobile API contracts | [Mobile API and security](after_four_mobile_api_and_security.md) |
| 4. Mobile Session ADR | [ADR-0024](adr/0024-native-mobile-session-adapter.md) |
| 5. Secure storage | API/security document and ADR-0024 |
| 6. WebAuthn/passkeys | API/security document and ADR-0024 |
| 7. Responsive design system | section 5 |
| 8. Feature parity | [Feature parity matrix](after_four_mobile_feature_parity.md) |
| 9. Camera/barcodes | [Hardware/offline policy](after_four_mobile_hardware_and_offline.md) |
| 10. Printer architecture | Hardware/offline policy |
| 11. Offline behavior | Hardware/offline policy |
| 12. Android/iOS setup | [Development, release and acceptance](../development/after_four_mobile_development_release_and_acceptance.md) |
| 13. Build procedures | Development/release document |
| 14. Testing/acceptance | Development/release document |
| 15. Release/rollback | Development/release document |

## 9. External acceptance boundary

Repository tests do not prove camera focus, low-light scanning, physical printer output, Vietnamese printer code pages, sustained-shift ergonomics, real app/domain passkey association, App/Play Store policy, signing custody, Production API reachability, or four-class physical-device behavior. Those items remain explicitly external and must not be described as implemented physical compatibility.
