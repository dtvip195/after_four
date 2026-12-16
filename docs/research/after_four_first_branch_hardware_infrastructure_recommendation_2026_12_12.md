# AFTER FOUR — First-Branch Hardware and Infrastructure Recommendation

**Research date:** 2026-12-12 (Asia/Tokyo)

**Target:** AFTER FOUR Hội An, one initial approximately 50-seat café Branch

**Document status:** SUPERSEDED

**Research state:** Decision package; no purchase, installation, or Operational Acceptance

**Stage:** Stage A / `LR-A05`
**Overall status:** `PARTIALLY_COMPLETE — OWNER PROCUREMENT AND PHYSICAL ACCEPTANCE REQUIRED`

> Procurement observations remain historical evidence, not current network authority. Any VPN capability mentioned as a router product feature does not authorize remote Platform Root access. The Owner's 2026-12-16 policy allows Root only from the same internal LAN as the Windows 11 server; see [ADR-0023](../architecture/adr/0023-public-private-ingress-and-cafe-server-runtime.md).

## 1. Executive recommendation

Use a deliberately small first-Branch topology:

1. one wired Apple-silicon counter workstation with an adjustable 23.8-inch monitor and a Touch ID numeric keyboard;
2. one 11-inch Android KDS tablet on a fixed powered stand;
3. one business gateway, one managed PoE switch, and one ceiling/wall Wi-Fi 6 access point, with a separate 4G backup WAN;
4. separate UPS coverage for the counter and network equipment unless a site survey proves they share one protected equipment location;
5. no barcode scanner at opening;
6. defer receipt-printer and cash-drawer purchase until the invoice process, print integration, and cash-custody decision are fixed; if those gates select paper, use one Ethernet Epson TM-T82IV and one electrically compatible 24 V RJ12 drawer;
7. acquire roaming FIDO2 keys only after `LR-OD-06` fixes the business-user authenticator and recovery policy. Touch ID is a platform authenticator, not a substitute for a required independent roaming credential.

The sourced major-equipment observation is approximately **54.4–57.6 million VND**, excluding mouse, mounts, cables, installation, ISP/SIM service, tax or shipping differences, and conditional printer/drawer/security keys. This is a planning range, not a quote or purchase authorization. The conditional printer adds approximately **3.58–5.16 million VND**; a locally listed basic drawer adds approximately **0.635 million VND**, but drawer quality and electrical compatibility still require supplier confirmation.

This recommendation does **not** establish hardware readiness. The application has responsive browser evidence at 390, 768, and 1440 CSS pixels, but its repository browser runs use desktop Chromium and virtual authenticators. No target Mac, Android tablet, printer, drawer, router failover, UPS runtime, or full-shift physical rehearsal is recorded. Procurement and physical installation therefore remain blocked on Owner selection and on-site acceptance.

## 2. Evidence classes and decision labels

| Label | Meaning in this document |
|---|---|
| `VERIFIED_COMPATIBILITY_FACT` | Supported by the manufacturer, a standard, or repository source. It does not prove AFTER FOUR's physical setup. |
| `PRICE_OBSERVATION` | Public Vietnam price observed on or shortly before 2026-12-12. Promotions, stock, tax, shipping, and model revisions can change. |
| `RECOMMENDATION` | Engineering judgement constrained by the current one-Branch workflow. |
| `OWNER_DECISION_REQUIRED` | The Owner must select the item, budget, custodian, or operational policy. |
| `PHYSICAL_VALIDATION_REQUIRED` | An installer or acceptance rehearsal must verify the real site/device. |
| `BLOCKED_EXTERNAL_DEPENDENCY` | Purchase or activation must wait for legal, provider, policy, or implementation work. |

## 3. Repository-derived software boundary

### 3.1 What the current application supports

- The React/Vite application exposes `/dashboard`, `/pos`, `/orders`, `/kitchen`, and `/menu`; the browser consumes server-authoritative Catalog, Order, Payment, and Preparation state. [ADR-0018](../architecture/adr/0018-pos-frontend-ux-integration.md)
- Operational routes are checked at 390, 768, and 1440 CSS-pixel widths and require at least 44 px targets at operational call sites. [ADR-0019](../architecture/adr/0019-pos-frontend-design-system-and-operational-ux.md)
- The Playwright project currently defines one `desktop-chromium` target. Viewport tests demonstrate layout reflow, not real iPadOS, Android, touch, thermal, glare, battery, kiosk, or physical-authenticator behavior. [`frontend/playwright.config.ts`](../../frontend/playwright.config.ts)
- The browser must remain online to reach authoritative backend state. Its tested offline behavior preserves a command's unknown outcome and same-intent retry; it is not an offline sales ledger. [`frontend/tests/e2e/pos-operations-real-api.spec.ts`](../../frontend/tests/e2e/pos-operations-real-api.spec.ts)
- WebAuthn calls use `navigator.credentials.create()` and `navigator.credentials.get()` in existing Root/Owner control-plane flows. Ordinary workforce authentication and the exact H1 business authenticator policy remain a separate Stage A decision/implementation boundary.

### 3.2 What is absent and must not be inferred

- No application print-job pipeline, browser print acceptance, receipt-printer control, drawer-open command, scanner input workflow, device-management platform, or full offline-first synchronization is currently delivered.
- Cash Session/drawer custody is Stage B and is not authorized by this hardware recommendation.
- Legal invoice issuance and the selected compliant provider/process are unresolved. A thermal paper printout must not be called a statutory invoice without the qualified determination.
- Responsive UI tests do not prove the Samsung KDS device, Safari, Chrome on Android, Touch ID, or any roaming key works with the deployed RP ID/origin/TLS configuration.

## 4. Decision-ready equipment matrix

| Area | Recommended item/specification | Why it fits the current boundary | Status/gate |
|---|---|---|---|
| Counter computer | Current base **Mac mini M6**, 16 GB unified memory, at least 256 GB SSD, Gigabit Ethernet | A current, supported Apple-silicon desktop gives a wired browser station and can pair with Apple's Touch ID keyboard. POS browser workload does not justify Pro silicon. | `OWNER_DECISION_REQUIRED`; target-browser rehearsal required. |
| Counter display | **Dell P2425H**, 23.8-inch FHD IPS, height/tilt/swivel/pivot stand, VESA 100 mm, HDMI/DP | Compact for a counter, adjustable for operator posture, and supports a secured arm if the included stand is unstable in the site layout. | `OWNER_DECISION_REQUIRED`; installer checks sightline, glare, counter depth, and VESA need. |
| Keyboard | **Magic Keyboard with Touch ID and Numeric Keypad (USB-C)** | Numeric pad suits amount entry; Touch ID supplies local user verification on compatible Apple-silicon Macs. | `OWNER_DECISION_REQUIRED`; not a roaming authenticator. Keep charging cable available. |
| Pointing device | Wired or rechargeable business mouse, full-size, replaceable without pairing dependence | Avoids making a trackpad or touch monitor a workflow prerequisite. | Obtain supplier quote; verify cable/receiver custody. |
| KDS | **Samsung Galaxy Tab A11+ Wi-Fi 6/128 GB**, 11-inch, fixed lockable stand, continuous approved power, matte/protective cover | Current 11-inch Android device with more lifecycle headroom than the older A9+. The KDS does not require Owner Touch ID for ordinary Preparation work. | `PHYSICAL_VALIDATION_REQUIRED`; Chrome/viewport, wake lock, heat, Wi-Fi roaming, touch, and 8-hour shift test required. |
| Receipt/kitchen printer | Conditional **Epson TM-T82IV C31CL47412**, 80 mm, Ethernet + USB + serial, one destination only | Epson specifies 250 mm/s, Vietnamese support, auto-cutter, and Ethernet. It is a candidate, not a proven AFTER FOUR integration. | `BLOCKED_EXTERNAL_DEPENDENCY`: legal invoice choice, print capability, document ID/duplicate/retry policy, and physical test. |
| Cash drawer | Conditional one shared steel drawer, 5-note/8-coin class, manual lock/key, **24 V RJ12** interface verified against TM-T82IV | Matches the approved one-drawer physical direction without creating a till fleet. | `BLOCKED_EXTERNAL_DEPENDENCY`: Stage B cash custody and electrical/supplier acceptance. Never connect a telephone cable. |
| Barcode scanner | **Do not buy for opening** | The menu is selected in the browser and no accepted barcode workflow exists. A scanner would add hardware without a caller. | Revisit only for approved packaged-SKU intake/sale; then test a USB HID 1D/2D unit. |
| Business gateway | **TP-Link Omada ER605 V2 or later**, patched firmware | Multi-WAN/link backup, VLAN, DHCP reservation, firewall, and wired Gigabit satisfy a small Branch. | `OWNER_DECISION_REQUIRED`; verify exact hardware revision and update before exposure. |
| PoE switch | **TP-Link SG2008P/TL-SG2008P**, 8 Gigabit ports, 4 PoE+ ports, 62 W budget | Powers one EAP610 and leaves bounded room for a later approved device; VLAN/ACL support separates business and guest traffic. | `OWNER_DECISION_REQUIRED`; confirm revision/controller compatibility. |
| Wi-Fi AP | **TP-Link EAP610**, Wi-Fi 6 AX1800, PoE+, ceiling/wall mount | One AP is a reasonable starting hypothesis for a 50-seat café, not a coverage fact. | `PHYSICAL_VALIDATION_REQUIRED`: RF survey decides location and whether one AP is enough. |
| Backup WAN | **TP-Link Archer MR600** 4G+ Cat 6 via Ethernet into ER605 WAN2, with a dedicated business SIM | Avoids relying on an employee phone hotspot and lets the gateway own failover. | `OWNER_DECISION_REQUIRED`: carrier, data plan, SIM custodian, signal survey, failover policy. |
| Counter UPS | **APC BVX1200LI-MS**, 1200 VA/650 W, AVR | Protects workstation/monitor for controlled save/recovery; it is not a promise of long operation. | `PHYSICAL_VALIDATION_REQUIRED`: measure real load and runtime. |
| Network UPS | A second **BVX1200LI-MS**, or a supplier-sized equivalent after measured load | Keeps ONT, gateway, switch, AP, and backup modem alive if network gear is physically separate. | Site survey decides whether separate UPS is required. |
| Privileged WebAuthn | Conditional **Yubico Security Key C NFC** (FIDO2-only) or 5C NFC if additional protocols are actually required | USB-C + NFC roaming credential is independent of Mac Touch ID and can support a recovery/cross-device policy. | `BLOCKED_EXTERNAL_DEPENDENCY`: `LR-OD-06`, backend ceremony compatibility, exact required metadata, and custody plan. |

## 5. Manufacturer compatibility evidence

### 5.1 Counter and Touch ID

- Apple's current Vietnam store lists the base Mac mini M6 from **24,999,000 VND**. The current product has Ethernet, HDMI and Thunderbolt/USB-C connectivity. [Apple Vietnam Mac mini store](https://www.apple.com/vn-smb/shop/buy-mac/mac-mini) (`VERIFIED_COMPATIBILITY_FACT`, `PRICE_OBSERVATION`).
- Apple lists the Magic Keyboard with Touch ID and Numeric Keypad at **4,615,000 VND**. It is explicitly for Mac models with Apple silicon. [Apple Vietnam keyboard listing](https://www.apple.com/vn/shop/product/mxk83za/a/magic-keyboard-v%E1%BB%9Bi-touch-id-v%C3%A0-numeric-keypad-cho-c%C3%A1c-phi%C3%AAn-b%E1%BA%A3n-mac-s%E1%BB%AD-d%E1%BB%A5ng-chip-apple-silicon-usb%E2%80%91c-ti%E1%BA%BFng-anh-m%E1%BB%B9-ph%C3%ADm-%C4%91en) (`VERIFIED_COMPATIBILITY_FACT`, `PRICE_OBSERVATION`).
- Apple's troubleshooting guidance says the USB-C Touch ID keyboard requires an Apple-silicon Mac and macOS 15.1 or later; direct USB pairing is part of recovery. [Apple Support](https://support.apple.com/en-gb/102356) (`VERIFIED_COMPATIBILITY_FACT`).
- WebAuthn requires an exact RP/origin ceremony and distinguishes platform authenticators from roaming authenticators. A fingerprint performs local user verification; biometric data is not disclosed to the relying party. [W3C WebAuthn Level 3](https://www.w3.org/TR/webauthn-3/) (`VERIFIED_COMPATIBILITY_FACT`).
- Credential APIs require a secure context. Localhost is suitable for Development, but the future deployed origin must use valid HTTPS and the configured RP ID. [MDN CredentialsContainer](https://developer.mozilla.org/en-US/docs/Web/API/Navigator/credentials) (`VERIFIED_COMPATIBILITY_FACT`).

**Consequence:** Touch ID is convenient for the fixed counter, but procurement cannot establish that a particular AFTER FOUR credential policy is satisfied. Run registration, sign-in, session MFA, and every selected action-bound step-up on the exact target browser/origin before acceptance. Maintain a non-biometric fallback allowed by the approved policy; kitchen moisture or damaged fingertips can reduce Touch ID reliability.

### 5.2 Display

Dell's official P2425H material specifies a 23.8-inch 1920×1080 IPS panel up to 100 Hz, height/tilt/swivel/pivot adjustment, HDMI/DisplayPort, VESA 100×100, and a security-lock slot. [Dell commercial monitor guide](https://www.delltechnologies.com/asset/en-us/products/electronics-and-accessories/briefs-summaries/dell_monitors_family_brochure_-_commercial.pdf#page=13) and [P2425H data sheet](https://www.delltechnologies.com/asset/tr-tr/products/electronics-and-accessories/technical-support/dell-24-monitor-p2425h-datasheet.pdf#page=8) (`VERIFIED_COMPATIBILITY_FACT`). Vietnam price observations were **4.37–4.69 million VND**. [Lê Phụng price list](https://lephung.vn/download/42/bang-gia/1984/bang-gia-linh-kien-gan-ngoai.pdf#page=2) and [The Gioi Di Dong listing](https://www.thegioididong.com/man-hinh-may-tinh/dell-p2425h-23-8-inch-fhd-ips-100hz-5ms) (`PRICE_OBSERVATION`).

The included cable may not match the Mac mini's desired HDMI path; include one certified HDMI cable or compatible USB-C/DisplayPort adapter in the installer bill and test cold boot/wake behavior.

### 5.3 KDS tablet

Samsung Vietnam launched the Galaxy Tab A11+ Wi-Fi at a recommended price from **6,690,000 VND**; current local observations for 6/128 GB were approximately **6.99–7.59 million VND**. [Samsung Vietnam launch](https://news.samsung.com/vn/samsung-galaxy-tab-a11-ra-mat-hieu-nang-vuot-troi-trai-nghiem-giai-tri-dinh-cao) and [current retail observation](https://rate.vn/tablets/samsung-galaxy-tab-a11-plus) (`VERIFIED_COMPATIBILITY_FACT`, `PRICE_OBSERVATION`). Samsung's business listing confirms an 11-inch Wi-Fi model. [Samsung Vietnam business listing](https://www.samsung.com/vn/business/tablets/galaxy-tab-a/galaxy-tab-a11-plus-silver-256gb-wi-fi-sm-x230nzsexxv/).

This is a **candidate**, not accepted compatibility. Before purchase or within a return window, verify:

- current Chrome and Android security updates;
- `/kitchen` at 768×1024-equivalent portrait and landscape widths, 200% browser zoom, and touch-only operation;
- login/session restoration after screen lock, browser restart, AP roaming, and power loss;
- reliable continuous power without battery swelling or heat concentration in the selected stand;
- screen visibility in the real preparation lighting and distance;
- no public/guest account, notification leakage, or saved shared credentials.

### 5.4 Thermal printer and drawer

- Epson Vietnam specifies the TM-T82IV C31CL47412 at up to 250 mm/s, 80/58 mm paper, USB-B + serial + Ethernet, Vietnamese text support, 27.2 W operating power, two-million-cut auto-cutter life, and 5–45°C operation. [Epson Vietnam](https://www.epson.com.vn/Doanh-nghi%E1%BB%87p/M%C3%A1y-in/POS/Epson-TM-T82IV-Thermal-Receipt-Printer/p/C31CL47412) (`VERIFIED_COMPATIBILITY_FACT`).
- Epson's technical guide exposes a separate drawer-kick connector. The compatible drawer circuit uses 24 V and an RJ12 modular connector, with load resistance/current constraints; Epson explicitly warns not to connect it to a wired telephone system. [TM-T82IV Technical Reference Guide, pp. 39–40](https://download4.epson.biz/sec_pubs/bs/pdf/TM-T82IV_trg_en_revB.pdf#page=39) (`VERIFIED_COMPATIBILITY_FACT`).
- Vietnam listings observed **3.58 million VND including VAT** and **5.16 million VND including VAT** for the USB/serial/Ethernet version. [TNC](https://www.tnc.com.vn/may-in-hoa-don-epson-tm-t82iv.html) and [Logico](https://logico.com.vn/may-in-hoa-don-epson-tm-t82iv-dp17796) (`PRICE_OBSERVATION`). A local basic JJ405 drawer listing was **635,000 VND**, but it is not manufacturer evidence of Epson electrical compatibility. [Local drawer price list](https://mucinht.com/bang-gia/) (`PRICE_OBSERVATION`).

**Consequence:** Ethernet capability is necessary but not sufficient. AFTER FOUR currently has no approved print adapter or browser-print acceptance. Do not buy on an “ESC/POS compatible” claim alone. The acceptance sample must prove UTF-8/Vietnamese content, stable document ID, explicit reprint/duplicate marking, cutter behavior, drawer pulse only after the approved cash event, network loss/reconnect, no duplicate print after retry, and manual key custody.

### 5.5 Network

- TP-Link specifies up to multi-WAN link backup, 802.1Q VLAN, DHCP reservations, firewall controls, and Gigabit ports for ER605. [TP-Link Vietnam ER605](https://www.tp-link.com/vn/business-networking/vpn-router/er605/v1/) (`VERIFIED_COMPATIBILITY_FACT`). Current V2 Vietnam observations were approximately **1.35–1.63 million VND**. [APShop](https://apshop.vn/products/tp-link-omada-gigabit-vpn-router-er605-lt-r605-v2) and [HACOM](https://hacom.vn/can-bang-tai-tp-link-er605-tl-r605-v2) (`PRICE_OBSERVATION`).
- Omada disclosed critical/high command-injection vulnerabilities in older gateway firmware and states ER605 must be at least `2.3.1 Build 20251015 Rel.78291`; a 2026 release note lists `2.4.3 Build 20260512 Rel.09923` for supported V2 revisions. [Omada security bulletin](https://support.omadanetworks.com/us/bulletin/108455/) and [ER605 release note](https://static.tp-link.com/upload/firmware/2026/202606/20260603/ER605%28UN%29_V2_2.4.3_Release%20Note.pdf) (`VERIFIED_COMPATIBILITY_FACT`). Verify the exact hardware suffix before applying firmware.
- TP-Link specifies 8 Gigabit ports, four 802.3af/at PoE+ ports, and a 62 W budget for SG2008P/TL-SG2008P. [TP-Link Vietnam SG2008P](https://www.tp-link.com/vn/business-networking/omada-switch-poe/tl-sg2008p/v2.6/) (`VERIFIED_COMPATIBILITY_FACT`). Vietnam observations were approximately **2.10–2.27 million VND**. [Lê Phụng](https://lephung.vn/san-pham/tp-link-sg2008p) and [SMNET](https://smnet.vn/danh-muc/thiet-bi-mang/tp-link/) (`PRICE_OBSERVATION`).
- EAP610 provides AX1800 Wi-Fi 6, one Gigabit port, PoE+, and ceiling/wall mounting. [TP-Link Vietnam EAP610](https://www.tp-link.com/vn/business-networking/omada-wifi-ceiling-mount/eap610/v2.20/) (`VERIFIED_COMPATIBILITY_FACT`). One current Vietnam observation was **1.96 million VND**. [SMNET](https://smnet.vn/san-pham/tp-link-eap610/) (`PRICE_OBSERVATION`). Manufacturer coverage figures are lab estimates and must not replace an RF survey.
- Archer MR600 provides 4G+ Cat 6, Nano SIM, a Gigabit WAN/LAN port, and Ethernet handoff. [TP-Link Vietnam MR600](https://www.tp-link.com/vn/home-networking/3g-4g-router/archer-mr600/v3/) and [manufacturer data sheet](https://static.tp-link.com/upload/product-overview/2024/202404/20240402/Archer%20MR600_datasheet.pdf) (`VERIFIED_COMPATIBILITY_FACT`). Vietnam observations were approximately **2.60–3.80 million VND**. [MaxSmart](https://maxsmart.vn/product/bo-dinh-tuyen-4g-lte-tp-link-archer-mr600-ac1200/) and [WiFi.com.vn](https://wifi.com.vn/4g-tp-link-mr600.html) (`PRICE_OBSERVATION`).

### 5.6 UPS

APC specifies BVX1200LI-MS as 1200 VA/650 W, line-interactive AVR, with approximately five minutes at a 300 W half-load and one minute at 650 W full load. [APC product data sheet](https://image.makewebeasy.net/makeweb/0/gQaj1Blnd/Document/Back_UPS_BVX1200LI-MS.pdf) (`VERIFIED_COMPATIBILITY_FACT`). Vietnam observations were approximately **2.689–2.99 million VND**. [SBig Vietnam comparison](https://sbig.vn/item/bo-luu-dien-ups-apc-bvx1200li-ms/) and [Phúc Anh](https://www.phucanh.vn/giai-phap-doanh-nghiep.html?brand=msi%2Colivetti%2Cnew-united%2Capc) (`PRICE_OBSERVATION`).

Runtime is load- and battery-condition-dependent. The acceptance test must measure the real counter and network loads, replacement date, alarm audibility, clean shutdown/recovery, and whether the thermal printer's peak load should be excluded from battery outlets. A UPS is for continuity and controlled recovery; it does not authorize operating through an extended outage.

### 5.7 Roaming WebAuthn key

Yubico specifies FIDO2/WebAuthn over USB-C and NFC for its Security Key/YubiKey families. [YubiKey technical data sheet](https://docs.yubico.com/hardware/yubikey/datasheet/_static/YubiKey_technical_data_sheet.pdf) (`VERIFIED_COMPATIBILITY_FACT`). A current Vietnam authorized-reseller observation lists the FIDO2-only Security Key C NFC at **990,000 VND**, and the multi-protocol YubiKey 5C NFC at **1,990,000 VND**. [DigiBit](https://digibit.vn/) (`PRICE_OBSERVATION`).

Choose the lower-cost FIDO2-only model unless an approved, demonstrated non-FIDO protocol needs the 5 Series. Quantity, primary/backup custody, permitted attachment/backup metadata, and recovery behavior are security-policy decisions, not procurement assumptions.

## 6. Connectivity and cabling plan

```text
Primary ISP ONT
      │ WAN1
      ▼
  ER605 gateway ◀──── Ethernet WAN2 ──── MR600 + dedicated 4G SIM
      │ LAN trunk
      ▼
 SG2008P managed PoE switch
      ├── Cat6 / business VLAN ── counter Mac mini
      ├── Cat6 / printer VLAN  ── conditional TM-T82IV
      ├── PoE / POS WLAN       ── EAP610 ── KDS tablet
      └── future approved port only; unused ports disabled

Guest Wi-Fi: isolated VLAN/SSID, no access to POS, printer, gateway management, or local services.
Network equipment: locked ventilated location on network UPS.
Counter equipment: separate UPS if it is not co-located with the network equipment.
```

Installer requirements:

- survey the actual floor plan, walls, kitchen metal/steam sources, counter depth, cable route, sockets, grounding, and ISP demarcation;
- use labeled solid-copper Cat6 runs and terminated wall/patch points; do not leave loose across-floor cables;
- reserve DHCP addresses for managed devices; do not expose printer or gateway management to guest Wi-Fi or public Internet;
- separate management, POS/device, and guest networks with VLAN/ACL rules and test denial, not merely different SSID names;
- change default credentials, store router recovery material separately, disable unnecessary remote/cloud management, update supported firmware, export a redacted configuration backup, and assign a named network custodian;
- secure Mac mini, monitor, printer, router/switch, and tablet stands against accidental movement/theft while preserving ventilation and service access;
- label both ends of every power/network cable and keep one known-good spare HDMI, Ethernet patch lead, power adapter where replaceable, and two approved thermal-paper rolls if printing is selected.

## 7. Failure and manual fallback procedures

| Failure | Immediate action | Safe fallback | Recovery evidence |
|---|---|---|---|
| Primary ISP down | Confirm local LAN remains healthy; ER605 moves to tested WAN2. | Continue only if HTTPS/backend reachability and authoritative reads succeed. | Gateway event, outage start/end, carrier, affected commands, failback test. |
| Both WANs down | Stop new digital financial commands; preserve the current visible IDs and unknown outcomes. | Use the Owner-approved numbered manual docket only if the legal/invoice and financial outage SOP permits it; otherwise pause sale. Never treat later re-entry as automatic or duplicate-safe without reconciliation. | Numbered dockets, custodian, customer communication, later authoritative reconciliation. |
| Counter browser/computer fails | Do not re-submit an unknown command with a new intent key. | Use another pre-enrolled accepted device to reopen the stable Order/Case/Refund URL/state; KDS is not assumed to be a privileged counter. | Device/incident ID, last authoritative state, recovery time, duplicate-count check. |
| KDS fails | Preparation lead records last authoritative Ticket IDs; mark device unavailable. | Open `/kitchen` on a preaccepted backup browser or use numbered manual kitchen dockets. Do not infer payment or close Orders from paper alone. | Ticket sequence, duplicate/missing check, recovery time. |
| Printer fails | Keep the sale/invoice state separate from paper output. Mark printer unavailable. | Customer document follows the qualified provider process; kitchen uses a numbered manual docket if approved. Reprint must visibly say duplicate and retain the same document identity. | Print job/document ID, attempt, error, reprint reason, operator. |
| Cash drawer pulse fails | Do not repeatedly fire the printer port. | Named custodian opens with controlled key under approved Cash Session/outage procedure. | Actor, reason, time, Cash Session reference; reconcile drawer afterward. |
| Power failure | UPS maintains network/counter long enough for controlled stop; do not assume full-shift runtime. | Finish only commands whose authoritative result is visible; otherwise record unknown outcome and stop. | UPS alarm/runtime, load, shutdown/restart times, readiness and reconciliation checks. |
| Touch ID unavailable | Clean/dry sensor/finger, connect keyboard directly, then follow approved fallback. | Use a separately registered allowed roaming authenticator or recovery path; never share another person's biometric/credential. | Authenticator ID metadata and security event only; never biometric data or secrets. |

## 8. Procurement-cost register

All values are public observations in VND, not supplier quotations. Confirm part number, revision, warranty, VAT invoice, stock, shipping, and Hội An installation before purchase.

| Line | Quantity | Observed unit range | Planning subtotal | Gate |
|---|---:|---:|---:|---|
| Mac mini M6 base | 1 | 24,999,000 | 24,999,000 | Owner selects storage/warranty. |
| Magic Keyboard Touch ID + Numeric Keypad | 1 | 4,615,000 | 4,615,000 | Target WebAuthn/Touch ID test. |
| Dell P2425H | 1 | 4,370,000–4,690,000 | 4,370,000–4,690,000 | Site ergonomics/stand. |
| Samsung Tab A11+ Wi-Fi 6/128 | 1 | 6,990,000–7,590,000 | 6,990,000–7,590,000 | Device acceptance/return window. |
| ER605 V2+ | 1 | 1,350,000–1,629,000 | 1,350,000–1,629,000 | Revision + patched firmware. |
| SG2008P/TL-SG2008P | 1 | 2,100,000–2,268,000 | 2,100,000–2,268,000 | Revision/controller check. |
| EAP610 | 1 | 1,960,000 | 1,960,000 | RF survey may change quantity. |
| Archer MR600 | 1 | 2,599,000–3,799,000 | 2,599,000–3,799,000 | Carrier/SIM/signal survey. |
| APC BVX1200LI-MS | 2 | 2,689,000–2,990,000 | 5,378,000–5,980,000 | Measured load/runtime and physical topology. |
| **Major-equipment total** |  |  | **54,361,000–57,530,000** | Excludes items below. |
| Mouse, HDMI/DP, tablet stand/case/power, rack/lockbox, Cat6/patching, installer | lot | Supplier/site quote required | not included | Physical survey. |
| ISP and backup-SIM recurring service | monthly | Provider quote required | not included | Owner/provider contract. |
| Epson TM-T82IV Ethernet version | conditional 1 | 3,580,000–5,160,000 | not in total | Legal + print workflow. |
| Shared compatible drawer | conditional 1 | preliminary 635,000 | not in total | Cash policy + electrical verification. |
| Security Key C NFC | conditional | 990,000 each | not in total | `LR-OD-06` and custody count. |
| YubiKey 5C NFC | conditional alternative | 1,990,000 each | not in total | Only if extra protocols are approved. |

The Mac is the largest discretionary cost. If the Owner already owns a supported Apple-silicon Mac that can be dedicated, secured, and accepted for counter use, reuse can remove the Mac purchase while retaining the keyboard/monitor/network plan. A cheaper Windows mini-PC path is also possible, but it substitutes Windows Hello or a roaming key for Touch ID and requires a separate exact-model TPM, lifecycle, driver, browser, and WebAuthn review; no model is approved by this document.

## 9. Owner decision register

| ID | Exact decision required | Recommended outcome | Consequence if deferred |
|---|---|---|---|
| `HW-OD-01` | Approve counter platform and budget | Approve Apple-silicon counter track, preferably reuse if a dedicated acceptable Mac exists; otherwise base Mac mini M6. | No target-device acceptance or procurement. |
| `HW-OD-02` | Approve Touch ID versus roaming-key requirements and custodians | Use Touch ID for fixed-device convenience; separately decide FIDO2 key quantity/custody under `LR-OD-06`. | Privileged business-user assurance remains unproven. |
| `HW-OD-03` | Approve KDS hardware and mount location | One Tab A11+ candidate; buy only with return window and run target acceptance immediately. | Kitchen remains browser-only/unrehearsed. |
| `HW-OD-04` | Select network installer, ISP, backup carrier, and named network custodian | ER605 + SG2008P + EAP610 + MR600, patched and segmented; require site/RF/power survey. | Connectivity/failover remains assumed. |
| `HW-OD-05` | Decide whether opening requires physical customer/kitchen printing | Defer purchase until qualified invoice process and one-route print acceptance; prefer KDS plus numbered paper fallback meanwhile. | Paper output remains unavailable; legal/provider process must supply customer document path. |
| `HW-OD-06` | Select one shared drawer and key custodians | Choose only after Stage B Cash Session authority; require manual-key and 24 V RJ12 compatibility. | Physical cash custody remains uncontrolled/unaccepted. |
| `HW-OD-07` | Approve outage/manual-docket authority and custodians | Use pre-numbered dockets only under a written legal/financial SOP; define who may start/stop it and reconcile. | Any extended outage must pause sale rather than create ungoverned records. |
| `HW-OD-08` | Approve procurement cap and spare policy | Approve major-equipment cap only after quotes; hold one cable/adapter/paper spare, no spare printer/tablet initially unless site SLA demands it. | Procurement cannot proceed. |

## 10. External/installer validation register

| Dependency | Required evidence | Status |
|---|---|---|
| Legal invoice/provider decision | Qualified written decision on issuer, timing, paper/customer delivery, outage, correction/refund, retention | `BLOCKED_EXTERNAL_DECISION` |
| Business-user authenticator policy | Approved H1 action codes, allowed authenticator properties, enrollment/recovery and custody | `BLOCKED_OWNER_DECISION` |
| Cash custody | Stage B Cash Session/drawer policy, custodian and manual-key control | `OUT_OF_STAGE_A_IMPLEMENTATION` |
| Physical layout | Counter/kitchen/network-room dimensions, ventilation, glare, cable routes, outlets, grounding | `UNVERIFIED` |
| RF survey | Measured 2.4/5 GHz coverage/interference at counter, kitchen, seating and service path | `UNVERIFIED` |
| Internet | Primary ISP SLA/ONT and backup carrier signal/data plan at the Branch | `UNVERIFIED` |
| UPS | Measured load/runtime, battery replacement ownership, alarm/shutdown drill | `UNVERIFIED` |
| Printer/drawer | Exact part numbers, electrical compatibility, Vietnamese output, network retry/reprint/drawer acceptance | `BLOCKED_EXTERNAL_DEPENDENCY` |
| Device acceptance | Mac Chrome/Safari as selected; Tab Android Chrome; physical authenticator; restart/lock/update behavior | `UNVERIFIED` |
| Full-shift rehearsal | Four representative sessions, target devices, WAN/power/printer/KDS failures, opening-to-close evidence | `NOT_STARTED` |

## 11. Physical acceptance checklist

The installer and Owner should not sign acceptance until all applicable items pass:

1. record asset ID, serial, exact model/hardware revision, warranty, firmware/OS/browser version, MAC address, location, custodian, purchase invoice, and replacement date where relevant;
2. prove Mac wired Ethernet, monitor wake, keyboard cable recovery, Touch ID registration/assertion, and allowed roaming-key ceremony on the exact deployed HTTPS origin;
3. prove Owner/Manager/Staff sessions and Branch scope on the target counter without sharing OS accounts or browser profiles;
4. prove `/pos`, `/orders`, `/kitchen`, and `/menu` at actual screen scale with touch/mouse/keyboard-only operation, 200% zoom, visible focus, no horizontal clipping, and Vietnamese input/output;
5. run a representative eight-hour KDS session, including screen lock, charger, heat, Wi-Fi reconnect, browser restart, and no hidden critical controls;
6. verify guest-to-POS, guest-to-printer, and untrusted-to-management traffic is denied; verify wired POS remains operational when guest Wi-Fi is busy;
7. disconnect WAN1 and prove tested WAN2 recovery; disconnect both WANs and execute the approved stop/manual-docket procedure without duplicate authoritative commands;
8. remove AC power and record UPS runtime at actual load, clean stop, router/ONT/AP/KDS/counter recovery order, application readiness, and unresolved-command reconciliation;
9. if printing is selected, print Vietnamese sample, barcode/QR only if legally/provider required, duplicate/reprint marking, network-loss recovery, cutter, paper-out, and power-cycle cases;
10. if drawer is selected, prove exact command timing, no pulse on failed/unknown payment, key custody, open-state indication if used, and cash reconciliation under the approved Stage B process;
11. rehearse manual fallback with numbered materials and reconcile every sample back to authoritative system records;
12. record Owner acceptance separately. A successful bench test is not Final Operational Acceptance or Production Authorization.

## 12. Recommendation boundaries and conclusion

This package closes the **technical shortlist and topology design** portion of `LR-A05`. It does not close procurement, installation, software printing, cash custody, legal invoices, business-user MFA, backup/restore, or full-shift Operational Acceptance.

Recommended next action: obtain an on-site network/power/ergonomics quote using this bill of materials, and authorize one bounded target-device acceptance session before placing the non-returnable order. Keep printer, drawer, and authenticator quantities out of that order until their governing legal/security/business decisions are recorded.

**Final hardware-workstream status:** `FIRST_BRANCH_HARDWARE_RECOMMENDATION_COMPLETE_PROCUREMENT_AND_PHYSICAL_ACCEPTANCE_BLOCKED`
