# AFTER FOUR mobile POS feature parity

**Document status:** ACTIVE

**Evidence state:** Repository implementation matrix; no physical-device claim

**Last reviewed:** 2026-12-14 (Asia/Tokyo)

## Status legend

- `Implemented`: repository code calls the real backend contract.
- `Automated`: focused automated coverage exists; it does not imply device acceptance.
- `Prepared`: configuration or flow exists but needs an external environment/device.
- `Blocked`: required authority, provider, passkey association, hardware or business input is absent.
- `Deferred`: backend capability exists, but this initiative did not safely finish the native interaction.

## Workflow matrix

| Workflow | Web/backend capability | Mobile state | Automated evidence | Remaining acceptance |
|---|---|---|---|---|
| Staff password sign-in | Implemented | Implemented with opaque Bearer adapter | Backend request + rendered form tests | Real dev-build login on each OS |
| Cold Session hydration/revocation/logout | Implemented | Implemented, fail-closed | Backend expiry/replay/suspension tests; reducer tests | Background/kill testing on devices |
| Two-minute POS lock | Requirement and web behavior | Implemented for inactivity/background | Reducer and configured constant | Timed real-device lifecycle acceptance |
| Owner/Manager MFA | Browser WebAuthn | Blocked; no policy downgrade | Server denials remain active | RP/app associations and native passkey integration |
| Action step-up | Browser WebAuthn | Blocked; sensitive actions not implemented | Existing backend suites | Native passkey ceremony and security review |
| Authorized Branch selection and capability-aware UI | Implemented | Implemented from filtered server directory and per-Branch server capability set | Backend request + strict decoder tests | Multi-Branch/capability-change device test |
| Published Catalog/menu | Implemented | Implemented with complete cursor collection | Strict decoder/typecheck | Controlled backend integration |
| Categories/search | Implemented | Implemented, Vietnamese normalization | Pure filtering is compiled; layout tests | Vietnamese input/IME device acceptance |
| Product details/modifiers | Implemented | Implemented with min/max UI and server quote | Strict quote decoder | Real menu combinations |
| Stockout/availability | Implemented | Implemented read/change with version | Backend existing suites; mobile typecheck | Capability-denial and conflict E2E |
| Create draft Order | Implemented | Implemented | Backend Order request tests; command-intent tests | Controlled E2E |
| Add/change/remove item | Implemented | Implemented with `If-Match` | Existing backend suites; command-intent tests | Conflict/network interruption E2E |
| Reprice/confirm Order | Implemented | Implemented | Existing backend suites | Controlled E2E |
| Order list/detail/recovery | Implemented | Implemented, cursor list and pull refresh | Decoder/typecheck | Large-list/device UX |
| Cash confirmation | Implemented | Implemented; no fake settlement | Existing backend payment suites; command identity | Disposable-data E2E only |
| Bank-transfer instructions | Implemented | Implemented read-only; never auto-settles | Strict decoder/typecheck | Test beneficiary configuration; no live account |
| Payment evidence/reconciliation | Implemented | Deferred; privileged paths require step-up | Backend remains covered | Native passkey plus workflow acceptance |
| Refund request/approval/execution | Implemented | Deferred/blocked; no fake provider success | Backend remains covered | Passkey, controlled execution and Owner acceptance |
| Cancellation request | Implemented | Implemented | Existing backend suites; command identity | Controlled state-combination E2E |
| Cancellation approval/closure/remake recovery | Implemented | Blocked or deferred | Backend remains covered | Passkey and full recovery UX |
| Cash Session status/open/count | Implemented | Implemented | Existing backend suites; input tests | Real shift acceptance |
| Cash close/discrepancy/movements | Implemented with capability/step-up | Blocked/deferred | Backend remains covered | Native passkey and Owner operational acceptance |
| Daily closing | Implemented with sensitive finalization | Blocked/deferred | Backend remains covered | Native passkey and close-day acceptance |
| Preparation ticket list/detail | Implemented | Implemented | Existing backend suites; strict decoders | Kitchen device acceptance |
| Item/ticket execution | Implemented | Implemented with version/idempotency | Existing backend suites; command identity | Concurrent-worker E2E |
| Handoff/readiness/completion | Implemented | Implemented | Existing backend suites | Service-counter E2E |
| Customer search/register | Implemented | Implemented with masked data | Existing backend suites; strict decoder | Controlled PII/privacy acceptance |
| Customer association/Loyalty redemption | Implemented | Deferred | Backend remains covered | Cart integration and end-to-end point reconciliation |
| Customer privacy/manage | Implemented with step-up | Blocked | Backend remains covered | Passkey and privacy workflow acceptance |
| Full Inventory ledger | Implemented backend/admin scope | Not a mobile POS goal | Backend remains covered | None; avoid scope expansion |
| QR scan to Variant | Backend has Variant UUID only | Implemented for exact UUID QR | Parser/debounce tests | Camera permission/focus/low-light devices |
| Retail EAN/UPC | No authoritative code mapping | Blocked, intentionally not guessed | Parser rejects arbitrary codes | Backend identifier decision/data |
| Print Job lifecycle | Implemented | Implemented create/list/submit/unknown/fail/reprint | Adapter escaping/result tests | Exact printer model/protocol |
| System print dialog | OS capability | Implemented as fallback; always physical `unknown` | Fake adapter contract | OS/device behavior; not printer proof |
| Offline Catalog cache | Permitted but not required | Not implemented | N/A | Decide freshness/privacy only if needed |
| Offline mutations | Explicitly prohibited | Not implemented | Command tests prevent new identity on unknown outcome | Separate Owner/security/business decision required |
| Deep links/push | No justified current workflow | Not implemented | N/A | Provider/privacy/domain decision if scope changes |

## Device-class acceptance matrix

Automated layout logic proves only breakpoint behavior. These rows remain physically unverified:

| Class | Portrait | Landscape/resizable | Camera | Printing | Lifecycle/network |
|---|---|---|---|---|---|
| Android phone | Pending emulator/device | Pending | Pending physical | Pending exact hardware | Pending |
| Android tablet | Pending emulator/device | Pending split/resizable | Pending physical | Pending exact hardware | Pending |
| iPhone | Pending simulator/device | Pending where supported | Pending physical | Pending AirPrint/vendor | Pending |
| iPad | Pending simulator/device | Pending multitasking | Pending physical | Pending AirPrint/vendor | Pending |

No row may be upgraded based only on a web build, screenshot, simulated print result or TypeScript test.
