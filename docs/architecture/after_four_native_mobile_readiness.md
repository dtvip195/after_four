# AFTER FOUR Native Mobile Readiness

**Document status:** ACTIVE
**Decision state:** Foundation recommendation; native implementation not authorized
**Last reviewed:** 2026-12-14 (Asia/Tokyo)

## 1. Recommendation

Use React Native with Expo development builds as the first candidate because the team can reuse TypeScript domain contracts, validation shapes, design tokens and product vocabulary while retaining native modules for credentials, scanning and printers. Do not share React DOM components directly and do not put authoritative pricing, authorization, financial or inventory rules in the client. Native Android/iOS remains gated until Owner workflow and hardware acceptance.

Choose fully native Kotlin/Swift only if measured printer/scanner/background/peripheral constraints cannot be supported safely by maintained Expo/React Native modules. This is a prototype exit criterion, not a pre-emptive dependency decision.

## 2. API and security assessment

The versioned JSON API, request IDs, idempotency, Branch scope and authoritative server workflows are suitable foundations. Gaps to close before implementation are a formally generated mobile API contract/client, device acceptance matrix, mobile session/refresh design, supported WebAuthn/passkey ceremony on embedded/system browsers, deep-link/app-link registration, push-notification privacy policy and explicit offline behavior.

Store session material only in Keychain/Keystore-backed secure storage. Use system browser/passkey APIs; never embed credentials, recovery material or provider keys. Device type grants no role. Server authorization and step-up remain binding.

Offline browsing may cache non-sensitive reference data with expiry. Do not queue orders, payments, refunds, cash movements, loyalty redemption or stock mutations offline without a separately approved conflict, integrity, idempotency and fraud model.

## 3. Capability matrix

| Capability | Android | iOS | Readiness gate |
|---|---|---|---|
| Tablet full POS | Candidate | Candidate | Responsive workflow and sustained shift acceptance |
| Mobile compact POS | Candidate | Candidate | Must remain sale-capable, not management-only |
| Passkeys/WebAuthn | Credential Manager/system browser | AuthenticationServices/system browser | RP/app association and real-device proof |
| Camera/barcode | Mature native APIs | Mature native APIs | Permission/privacy and supported symbologies |
| Network printing | Vendor/ESC-POS dependent | Vendor/AirPrint/vendor dependent | Exact printer SDK/protocol test |
| USB printing | Broad but device/OTG dependent | Restricted/accessory dependent | Hardware-specific proof |
| Bluetooth printing | Permission/vendor dependent | MFi/BLE/vendor dependent | Exact model, reconnection and duplicate proof |
| Push notifications | FCM | APNs | Provider accounts, consent, token lifecycle |
| Deep links | App Links | Universal Links | Domain association files and takeover tests |
| Secure storage | Keystore-backed | Keychain-backed | Threat model and backup/restore behavior |

Printer compatibility cannot be inferred from “ESC/POS”; firmware, code page, transport, cut commands and vendor SDK must be tested on the exact model.

## 4. Proposed stages

1. Owner accepts the browser workflows on tablet and mobile, including failure/recovery.
2. Freeze/document mobile API/session contracts and generate a typed client without duplicating business rules.
3. Build a non-Production shell for sign-in, Branch selection and read-only menu.
4. Prototype one complete synthetic POS sale online, passkey flow and connection-loss behavior.
5. Prototype exact receipt/kitchen printers, camera/barcode and background constraints on target hardware.
6. Add management workflows only after the POS core; run security, accessibility, performance and store-policy reviews.
7. Complete signing, privacy manifests, Play/App Store accounts, release tracks, crash/telemetry redaction and incident rollback before launch.

## 5. Start prerequisites

Owner browser workflow acceptance; exact tablet/mobile/printer candidates; supported OS floor; approved session/passkey design; approved offline policy; legal/privacy/tax review; store accounts and signing custody; provider choices; threat model; test devices; release/monitoring ownership; explicit native implementation authorization.
