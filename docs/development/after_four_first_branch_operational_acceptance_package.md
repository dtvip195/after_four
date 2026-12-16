# AFTER FOUR First-Branch Operational Acceptance Package

**Document status:** ACTIVE
**Acceptance state:** Software evidence available; Owner, hardware and external-provider acceptance pending
**Last reconciled:** 2026-12-16 (Asia/Tokyo)

## 1. Evidence rule

“Automated-test verified” means repository behavior passed in disposable/local environments. It does not mean the workflow was physically performed on the café PC, tablet, mobile, printer, network or real provider. The Stage A–E completion reports remain the detailed software evidence; this package does not upgrade their external gates.

## 2. Workflow matrix

| Workflow | Implemented | Automated evidence | Owner acceptance | Physical test / remaining gate |
|---|---|---|---|---|
| Staff authentication and correct Branch access | Yes | Verified in identity/authorization suites | Required | Real devices/passkeys and role roster pending |
| Order create/modify/draft/reload recovery | Yes | Verified in Stage A/C and browser suites | Required | Tablet/mobile sustained use pending |
| Cancellation, void and remake | Yes | Verified in Stage B/C | Required | Printer/kitchen handling pending |
| Payment recording/manual verification | Yes | Verified in Stage B | Required | Real beneficiary/payment operations prohibited until separately authorized |
| Refund request/approval/execution evidence | Yes | Verified in Stage B | Required | Real refund/provider flow pending |
| Cash Session and Daily Closing | Yes | Verified in Stage B | Required | Till count, shift handoff and printed evidence pending |
| Preparation/kitchen execution | Yes | Verified in Stage C | Required | Kitchen display/printer/device placement pending |
| Receipt and preparation printing | Browser print surfaces exist | Browser/software evidence only | Required | Printer model, transport, width, cut/reconnect blocked |
| Stockout/availability | Yes | Verified in Stage C/D | Required | Live menu/physical stock procedure pending |
| Inventory, receipts, stocktake, waste and cost | Yes | Verified in Stage D | Required | Staff process and physical count pending |
| Customer, consent, privacy and loyalty | Yes | Verified in Stage E | Required | Legal/privacy review and staff acceptance pending |
| Branch/multi-Branch scope and audit history | Yes | Verified in authorization/database suites | Required | First-site roster and governance drill pending |
| Session expiry, timeout, connection-loss recovery | Yes where specified | Automated session/recovery suites | Required | Real Wi-Fi/ISP/router interruption pending |
| Application restart recovery | Yes | Disposable multi-process/restart evidence | Required | Windows reboot/Docker auto-recovery pending |

No workflow is marked physically accepted by this document.

## 3. Immediate Owner test sequence

In an isolated, non-Production acceptance environment with synthetic data:

1. Sign in as each intended role and confirm only the correct Brand/Organization/Branch.
2. Create, edit, reprice, confirm and recover a Draft Order after reload.
3. Exercise cash and manual bank evidence paths, cancellation/remake and a synthetic Refund lifecycle.
4. Open/close Cash Session and Daily Closing; reconcile control totals and Audit entries.
5. Drive Preparation intake, start/complete/recovery and stockout behavior.
6. Receive inventory, post stocktake/waste and inspect cost visibility.
7. Exercise Customer consent/privacy/loyalty with synthetic identities only.
8. Expire a session, interrupt connectivity, restart application services and confirm fail-closed/recovery outcomes.
9. Verify Platform Root only over the private path and confirm public Root negative probes.

Do not use real payments, beneficiary accounts, Customer PII or Production data.

## 4. Physical acceptance

For every candidate tablet and mobile, record OS/version, browser/app build, screen/orientation, Wi-Fi behavior, WebAuthn/passkey behavior, full POS flow latency, reconnect behavior and sustained cashier results. Both form factors must complete a sale-capable POS flow; mobile is not management-only.

For every printer, record exact model/firmware, USB/Bluetooth/Ethernet/Wi-Fi transport, driver, paper width, Vietnamese text, logo/tax layout, cut behavior, duplicate prevention, unplug/reconnect, power-cycle and kitchen/receipt routing. Unknown models remain blocked, not compatible by assumption.

On the Windows server, rehearse controlled reboot, power/UPS loss, router/ISP/public-tunnel outage, internal LAN/DNS/Root TLS outage, Docker/WSL failure, low disk and restoration onto isolated replacement storage. Root must never gain a public or remote fallback.

## 5. Sign-off gates

- **Can test now:** synthetic software workflows, public/private local edge, auth/scope, image build and disposable restore.
- **Needs physical equipment:** real Windows host, tablet, mobile, printer, router/Wi-Fi, UPS and sustained shift.
- **Needs provider or site configuration:** public domain/DNS, Cloudflare Tunnel, internal Root DNS/trusted TLS, exact Windows Firewall/LAN policy, registry, monitoring/paging, backup destination and email. VPN/Tailscale access is not authorized.
- **Needs legal/business review:** privacy retention/consent, tax/receipt, real payment/refund, backup retention, RPO/RTO and incident ownership.
- **Needs explicit Owner approval:** PR merge, shared/Production migration, provider activation, Production data/traffic and launch.

Production remains blocked until the real host/security/support gate, independent restore, monitoring alerts, physical acceptance, legal/business decisions and deployment authorization are signed.
