# AFTER FOUR mobile hardware, scanning, printing and offline policy

**Document status:** ACTIVE

**Implementation state:** Safe abstractions implemented; physical compatibility unverified

**Last reviewed:** 2026-12-14 (Asia/Tokyo)

## 1. Camera and barcode contract

The current commercial menu exposes `variant_id` but no retail barcode, SKU lookup endpoint, operational QR namespace or code-to-record mapping. The mobile scanner therefore enables only QR and accepts only an exact canonical Variant UUID. It then looks up that UUID in the currently loaded, server-authorized Branch menu.

Implemented states:

- permission pending/denied and “ask again” behavior;
- camera mount failure;
- exact UUID success;
- invalid payload;
- unknown Variant for the current menu;
- 1.5-second duplicate suppression; and
- manual UUID fallback.

The client rejects arbitrary URLs, EAN/UPC numbers and guessed product codes. Common retail formats may be enabled only after the backend owns a unique identifier mapping and lookup contract.

Physical acceptance must cover phone/tablet permission UX, focus, low light, damaged labels, glare, orientation, repeated scans, front/back camera behavior and representative Android/iOS hardware. The current repository does not prove those properties.

## 2. Printer boundary

The Rails Operations context owns immutable document snapshots, fingerprints, original/reprint relationships and Print Job state. Mobile never reconstructs financial truth from current screen state. It requests a `customer_receipt` or `preparation_ticket` job and renders the returned snapshot.

The `PrinterAdapter` boundary reports:

- transport kind;
- whether physical confirmation is possible;
- paper-width capability; and
- Vietnamese Unicode handling.

Two adapters exist:

1. `FakePrinterAdapter` for deterministic tests; and
2. `SystemPrintAdapter` over `expo-print` as an OS-dialog fallback.

The system adapter HTML-escapes every backend field and supports Vietnamese Unicode at the OS renderer. Its Promise proves only that the dialog completed/closed, not that paper emerged. The integration records `submitted_to_browser` and then `unknown` (or `failed` on an OS error); it never records `operator_confirmed` automatically. If the application or dialog is interrupted after submission, the reloaded list exposes an operator action that records the existing audited `submitted_to_browser → unknown` transition. It never assumes success and does not automatically print again. Only `unknown`/`failed` jobs expose creation of a related reprint with an explicit reason and the backend's original document fingerprint semantics.

## 3. Hardware information still required

Before a real transport adapter is authorized, collect:

- exact manufacturer, model, firmware and regional variant;
- Android/iOS support statement and maintained SDK/protocol license;
- network, Bluetooth Classic/BLE, USB/OTG or AirPrint transport;
- authentication/pairing and concurrent-client behavior;
- 58 mm/80 mm printable width, DPI, cut/cash-drawer commands;
- UTF-8/Vietnamese coverage, code pages and raster fallback;
- status reporting for paper-out, cover-open, disconnect and completed output;
- reconnection, duplicate prevention and job identity behavior; and
- supported OS/device matrix.

“ESC/POS compatible” is insufficient evidence. A vendor adapter should be added only for a selected maintained protocol. If it requires native code, use CNG plus `expo-dev-client`; do not commit generated native directories. Physical confirmation may be recorded only when the protocol or an explicit operator ceremony supplies credible evidence.

## 4. Online-first/offline policy

Disallowed without a separate Owner/security/business decision:

- offline Order, Payment, Refund, Cash, Loyalty, Inventory or availability mutation queues;
- automatic replay after reconnect;
- local settlement or authorization;
- treating timeout as failure or success; and
- changing the idempotency key merely because a response was lost.

Implemented behavior:

- global connection banner from `expo-network`;
- reads report unavailable without mutating prior authoritative state;
- mutations conservatively report unknown outcome on transport, 5xx, abort, malformed-response and decoder uncertainty;
- the original command identity is transactionally persisted before dispatch and retained across navigation/process restart for authoritative reconciliation; exact same-key retry is available only while the mounted interaction still holds the immutable payload;
- changed payload, actor, Organization or Branch scope cannot silently reuse a pending key;
- no background queue, AsyncStorage draft or automatic financial retry exists; and
- logout/revocation uncertainty is explicitly reported.

A read-only Catalog cache is permitted in principle but is not implemented. If later justified, it needs a freshness timestamp, Branch/Organization partitioning, invalidation policy, sensitivity review and visible stale marker. It may never silently make an unavailable Variant sellable.

## 5. Recovery procedure

When a mutation outcome is unknown:

1. do not infer success or failure and do not automatically issue a different command;
2. after reauthentication and Branch initialization, enumerate the actor/Organization/Branch-scoped SQLite journal;
3. query the Rails command-reconciliation endpoint using the preserved operation, typed target and idempotency identity;
4. record `committed` only from context-owned authoritative evidence and retain a missing receipt as `unknown`;
5. permit an explicit exact retry only while the original mounted interaction can reconstruct the immutable payload;
6. after navigation/restart, block the same operation and target until recovery review and one-time acknowledgement permits a distinct new intent/key; and
7. escalate unresolved financial/physical outcomes through the recovery screen or Print Job recovery workflow.

For printing specifically, a restored `submitted_to_browser` job must first be explicitly reconciled to `unknown` with the audited backend event. An `unknown` result remains unknown. Create a related reprint only after operator review; never change the original job to confirmed because the dialog closed.

## 6. Notifications, links and background work

No push provider, device token, sensitive notification payload, background financial task, Universal Link or App Link is configured. The development URL scheme exists only for local routing. Future notification/link work requires Branch-aware server authority, token revocation, privacy copy, redacted payloads, domain association and takeover tests. It must not carry credentials or direct privileged action authority.
