# AFTER FOUR Native Mobile Readiness

**Document status:** ACTIVE
**Decision state:** Native implementation authorized and present; external acceptance remains pending
**Last reviewed:** 2026-12-14 (Asia/Tokyo)

## 1. Current verdict

The Owner's Native Mobile Application Development initiative superseded this document's earlier implementation gate. `apps/mobile` now implements the authorized Expo/React Native repository scope with shared TypeScript contracts, native adapters and real Rails API workflows. React DOM modules are not shared, and authoritative pricing, authorization, financial, inventory and Customer rules remain server-side.

The repository implementation is ready for review, not Production or physical acceptance. Full Kotlin/Swift remains an evidence-driven exit only if exact printer/scanner/background constraints cannot be supported safely by maintained Expo/React Native modules.

## 2. API and security assessment

The versioned JSON API, request IDs, idempotency, Branch scope and authoritative server workflows are the implemented foundation. The opaque mobile Session adapter, strict mobile client/decoders, secure storage, offline policy, device matrix and hardware abstractions are documented in the [Mobile architecture](after_four_mobile_architecture.md), [API/security contract](after_four_mobile_api_and_security.md), [feature matrix](after_four_mobile_feature_parity.md) and [hardware/offline policy](after_four_mobile_hardware_and_offline.md).

Session material is stored only through Keychain/Keystore-backed SecureStore. Native passkey association remains unresolved, so Owner/Manager and step-up operations fail closed rather than using an embedded/custom credential workaround. Device type grants no role; server authorization remains binding.

Offline browsing may cache non-sensitive reference data with expiry. Do not queue orders, payments, refunds, cash movements, loyalty redemption or stock mutations offline without a separately approved conflict, integrity, idempotency and fraud model.

## 3. Capability matrix

| Capability | Android | iOS | Readiness gate |
|---|---|---|---|
| Tablet full POS | Implemented, unaccepted | Implemented, unaccepted | Responsive workflow and sustained shift acceptance |
| Mobile compact POS | Implemented, unaccepted | Implemented, unaccepted | Physical phone workflow acceptance |
| Passkeys/WebAuthn | Credential Manager/system browser | AuthenticationServices/system browser | RP/app association and real-device proof |
| Camera/barcode | QR UUID implemented | QR UUID implemented | Permission/focus/low-light physical proof; backend retail-code mapping |
| Network printing | Vendor/ESC-POS dependent | Vendor/AirPrint/vendor dependent | Exact printer SDK/protocol test |
| USB printing | Broad but device/OTG dependent | Restricted/accessory dependent | Hardware-specific proof |
| Bluetooth printing | Permission/vendor dependent | MFi/BLE/vendor dependent | Exact model, reconnection and duplicate proof |
| Push notifications | FCM | APNs | Provider accounts, consent, token lifecycle |
| Deep links | App Links | Universal Links | Domain association files and takeover tests |
| Secure storage | SecureStore adapter | SecureStore adapter | Device migration/backup/uninstall acceptance |

Printer compatibility cannot be inferred from “ESC/POS”; firmware, code page, transport, cut commands and vendor SDK must be tested on the exact model.

## 4. Implementation and acceptance stages

1. Completed in repository: mobile API/Session contract, Staff sign-in, Branch selection and real Catalog/Order/Payment/Preparation operations.
2. Completed in repository: responsive phone/tablet UI, secure storage, connection-loss policy, QR UUID scanning, Print Job abstraction and automated tests.
3. Pending: controlled backend E2E and four simulator/emulator classes.
4. Pending external: native passkey association/ceremony and security acceptance.
5. Pending external: exact receipt/kitchen printer, camera and sustained-shift physical tests.
6. Pending external: final identity, signing, privacy/store accounts, release tracks, monitoring and rollback acceptance.

## 5. Remaining external prerequisites

Exact phone/tablet/printer candidates; supported OS floor; approved native passkey design; legal/privacy/tax review; Production app identifiers; store accounts and signing custody; physical test devices; EAS project/monitoring ownership; and separate build, publication and Production authorization. The [development/release guide](../development/after_four_mobile_development_release_and_acceptance.md) is the acceptance procedure.
