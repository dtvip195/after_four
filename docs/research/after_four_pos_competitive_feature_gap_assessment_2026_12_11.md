# AFTER FOUR — POS Competitive Feature Gap Assessment

**Document status:** ACTIVE

**Research status:** `RESEARCH COMPLETE — DECISION INPUT ONLY`

**Research cutoff / access date:** 2026-12-11 (Asia/Tokyo)

**Repository assessment base:** branch `development`, HEAD `5130354c9e07d94cca306f6bb99888ad651c9bf8`, inspected with the pre-existing working tree preserved. Because the worktree already contained concurrent changes, this is an assessment of the files actually inspected, not a claim that every observed capability is committed at that SHA.

**Scope:** competitor identity and first-party capability evidence for POSVN, KiotViet Café/FnB and Sapo FnB; direct inspection of AFTER FOUR backend, frontend, tests and canonical decisions; gap prioritization for a one-Branch, approximately 50-seat specialty café. This report changes no product decision, authorization, roadmap, application source, schema, test, dependency, service or database state.

## Part A — Executive assessment

### A.1 Overall maturity

AFTER FOUR is a **security- and correctness-oriented operational POS core, but not yet a complete first-Branch café operating system**. The real staff-facing flow can select a published Branch menu, create and edit a Draft Order, validate modifiers and authoritative pricing, confirm the Order, record exact-cash settlement or manually review bank evidence, dispatch paid work, execute item/ticket Preparation, and run controlled Refund/reconciliation commands. Those are not model-only claims: routes, pages, typed API clients, authorization boundaries and real-API browser tests exist.

The product is materially incomplete around that core. It lacks the daily operating envelope that established FnB products document: tables and areas, order transfer/merge/split, cash-session custody, cancellation/remake/closure, receipt and kitchen printing, ingredient inventory and procurement, staff scheduling, customer/loyalty workflows, meaningful closing reports and external channels. Several of those areas have approved business direction or strong architecture documents but no usable workflow. AFTER FOUR must not be represented as Production-ready merely because its domain boundaries are sophisticated.

The existing readiness assessment independently reaches the bounded state `FRONTEND_READY_WITH_EXTERNAL_OPERATIONAL_DEPENDENCIES` and identifies missing Draft reconstruction, durable financial-detail recovery, browser MFA initiation, cash sessions, cancellation/remake, station routing, printing, handoff, Order closure and provider/card/QR behavior (`docs/research/after_four_pos_operational_readiness_assessment_update_2026_12_06.md:7,16-45`).

### A.2 Highest operational risks

1. **Interrupted work can strand the operator.** The current POS page stores the active Draft in component state; the readiness assessment records that a restored Draft cannot reconstruct its complete mutable state. The financial workspace likewise cannot reconstruct a Reconciliation Case or Refund from a dedicated detail read after reload.
2. **Cash custody is not controlled.** Exact-cash settlement exists, but the approved shared drawer, opening count, closing count, handover, top-up and variance evidence do not (`ODB-CASH-01`–`ODB-CASH-11`).
3. **Confirmed/paid exceptions have no complete operational path.** Cancellation before/after Preparation, remake, compensation, Refund linkage and final Order closure remain unresolved or absent. This is a customer-service and financial-control risk, not a competitor-checklist issue.
4. **The launch commercial surface is not fully operable.** Catalog/assortment administration exists, but Price publication is deliberately fail-closed pending the recorded Owner decision. A launch menu and safe price-change path therefore require an explicit governance/activation gate.
5. **The expected payment mix is not operationally closed.** Planning assumes approximately 70% bank transfer, yet Owner QR material/provider handling is absent; the current product records human evidence and review rather than receiving authoritative bank settlement.
6. **No capacity or outage claim is proven.** Peak planning is 40–60 Orders/hour but is explicitly not load-tested. Offline selling and later synchronization are absent.
7. **Management visibility is not a report.** The dashboard counts confirmed Orders and in-progress Tickets from bounded first-page read models and labels itself “not realtime”; daily close, cash flow, product mix, expense and margin reporting are not application capabilities.

### A.3 Where AFTER FOUR is stronger

- **Explicit financial and dispatch invariants.** Persisted verified Payment gates Preparation; late/unknown/mismatched Payment has controlled evidence and review behavior rather than a client-side status shortcut.
- **Duplicate and concurrency defenses are visible and tested.** Commands carry `Idempotency-Key`; mutable Order/Preparation operations use `If-Match`/versions; a real-API test proves consistent replay and stale-update rejection with HTTP 409.
- **Server-authoritative scope and least privilege.** Branch scope is derived from trusted identity state; cross-Branch denial is concealed as 404; dependency failure fails closed; Staff cannot elevate to Owner financial authority.
- **Accountable sensitive operations.** Refund request, approval and execution are separate; reconciliation decisions and redacted Payment activity exist. Public competitor material rarely establishes equivalent idempotency or immutable-evidence guarantees.
- **Good change architecture.** ADR-0011 mandates Domain/Application/Infrastructure/Presentation responsibilities and forward-only Layered DDD adoption without forcing speculative abstractions. Orders, Payments and Preparation are separated and the modular monolith preserves future multi-Branch evolution.
- **Catalog provenance.** Price versions, Branch assortment, Commercial Quote and confirmed Order snapshots establish a stronger provenance direction than a mutable “current price” alone, even though publication remains gated.

### A.4 Where competitors are materially ahead

KiotViet FnB and Sapo FnB both document staff-operable table/bill manipulation, combined payments and integrated QR, kitchen/printer routing, ingredient stock and daily inventory movements, QR/delivery channels, workforce administration and broad operational reports. These are high-frequency café workflows, not merely architecture foundations. Their public evidence is weaker on internal correctness guarantees, disaster recovery, idempotency and advanced kitchen exception semantics; breadth should not be mistaken for stronger invariants.

POSVN cannot be scored as a software competitor from the available evidence. The official site identifies a hardware/software distributor and solution consultant, but no uniquely named proprietary FnB application or product manual. Confirmation from the Owner/vendor is required; this report intentionally does not substitute POS365, PosApp, Việt POS or POSS.

### A.5 Recommended direction

Keep the current secure Order/Payment/Preparation core and close the smallest safe operating loop around it. The recommended order is: (1) make the approved launch catalog and business-user security operational; (2) make interrupted Orders and financial cases recoverable; (3) add cash custody and confirmed-Order exception handling; (4) prove throughput, recovery and receipt/kitchen fallback; (5) add table service, ingredient controls and daily close; only then pursue retention, delivery and multi-Branch breadth. This is a recommendation for Owner decision, not implementation authorization.

## Research method and confidence

- Official product pages, official help centers and official developer documentation are the preferred evidence.
- `VERIFIED` means a first-party operational document describes the workflow or behavior.
- `MARKETING_CLAIM` means a first-party landing page advertises the capability but does not specify an operational contract.
- `UNVERIFIED` means the reviewed sources do not establish the capability. It does **not** prove absence.
- Retail-only documentation is not promoted to an FnB capability without an explicit FnB source.
- Report and dashboard claims are not treated as accounting, tax or legal compliance evidence.
- Feature availability can depend on subscription tier, device, operating system, branch count or a separately activated integration.

## Part B — Competitor feature matrix

### B.1 Vendor and product identity

| Requested competitor | Verified vendor / product identity | Official website | Scope established by sources | Assessment disposition |
|---|---|---|---|---|
| POSVN | **Công ty TNHH POS Việt Nam / POS Viet Nam Company Limited**, tax ID `0309912121`. The company's own site describes it as a wholesaler/retailer of cash-register equipment and a consulting/distribution partner for third-party hardware and software. | [posvietnam.com.vn](https://posvietnam.com.vn/gioi-thieu/) | Retail, restaurant and hotel solution consulting/distribution; cash-register hardware. No uniquely named proprietary FnB software product, feature manual, SaaS service contract or official product matrix was found. | **AMBIGUOUS / UNVERIFIED.** Do not substitute PosApp, POS365, Việt POS, POSS or another similarly named vendor. Owner/vendor confirmation of the exact product is required before feature comparison. |
| KiotViet | **Công ty Cổ phần Công nghệ KiotViet**, product family **KiotViet FnB / ngành Ăn uống, Giải trí**. Official terms from the KiotViet ecosystem also identify the legal service provider by the earlier Citigo name; current corporate site uses Công ty Cổ phần Công nghệ KiotViet. | [kiotviet.vn](https://www.kiotviet.vn/) / [about.kiotviet.vn](https://about.kiotviet.vn/) | Cloud/web and mobile POS/management product for FnB, with POS, menu, kitchen, inventory, workforce, reporting, payment and integration modules. | Evaluated as **KiotViet FnB**, not generic KiotViet retail, except where a row is explicitly labeled retail-only. |
| Sapo | **Công ty Cổ phần Công nghệ Sapo / Sapo Technology JSC**, product **Sapo FnB — Quản lý nhà hàng và dịch vụ**. | [sapo.vn](https://www.sapo.vn/) / [Sapo FnB help](https://help.sapo.vn/quan-ly-nha-hang-dich-vu) | Web administration plus iOS/Android/tablet/POS workflows for restaurant, café and service operations. Current public pricing shows Start Up and Pro positioning with plan-dependent limits. | Evaluated as **Sapo FnB**, not generic Sapo POS/Omnichannel unless explicitly stated. |

### B.2 Functional-area comparison

| Area | POSVN | KiotViet FnB | Sapo FnB | Evidence confidence and material limitations |
|---|---|---|---|---|
| **A. Core POS and order management** | `UNVERIFIED`: no official proprietary application workflow identified. | `VERIFIED`: FnB help documents table/area orders, moving and merging tables/orders, splitting orders, paying selected items early, takeaway, cancellations/returns, permissions and multi-method payment. Mobile staff workflows mirror POS operations. | `VERIFIED`: official help documents dine-in, takeaway and delivery orders; table/area states; split/merge order, table transfer, cancellation, payment request; cash/transfer/QR/card and multiple methods; receipt/invoice printing. | High for described workflows. Exact concurrent-edit conflict policy, partial-refund allocation and cash-drawer hardware semantics remain `UNVERIFIED`. Sources `KV-02`, `KV-03`, `KV-04`, `SAPO-02`, `SAPO-03`, `SAPO-04`. |
| **B. Café-specific menu management** | `UNVERIFIED`. | `VERIFIED`: menus include regular/prepared/produced items, toppings, fixed/custom combos, timed combos, buffet, notes and imported menus; temporary out-of-stock has documented online/offline behavior. Ingredient norms support prepared products. Exact built-in ice/sugar/temperature taxonomy is `UNVERIFIED`; it may be modeled through toppings/options/notes. | `VERIFIED`: menu/category/item management, item choice groups, toppings/notes, ingredient norms and inventory-linked menu items are documented. Low-stock visibility is documented. Exact café-specific size/temperature/ice/sugar rule semantics and general combo constraint behavior are not fully established in reviewed help. | High for menu/item foundations; medium for advanced modifier rules. Sources `KV-02`, `KV-05`, `KV-06`, `SAPO-01`, `SAPO-05`, `SAPO-06`. |
| **C. Bar and kitchen operations** | `UNVERIFIED`. | `VERIFIED`: orders can be confirmed/sent to kitchen; GrabFood orders can print and route to kitchen; QR orders distinguish pending confirmation from reported-to-kitchen items. Menu and order documentation supports item notes and preparation routing. Detailed KDS priority, remake lifecycle, post-dispatch correction and printer-failure recovery are `UNVERIFIED`. | `VERIFIED`: orders are sent to kitchen/bar, and official FAQ documents routing items to different kitchen/bar printers. Application help covers kitchen printing and preparation-oriented roles. Detailed item queue priority, remake/handoff lifecycle and durable printer-failure recovery are `UNVERIFIED`. | Medium-high for dispatch/routing; low for advanced KDS lifecycle and failure handling. Sources `KV-02`, `KV-07`, `KV-13`, `SAPO-01`, `SAPO-16`. |
| **D. Inventory and procurement** | `UNVERIFIED`. | `VERIFIED`: ingredients, tools and inventory-tracked menu/topping items; recipe norms and automatic deduction; stocktake, disposal, branch transfer, receipt, input invoices, supplier history/debt and import/return history. Reports expose stock value, movement and disposal. Lot/expiry/FEFO and precise consumption-recognition event are not established by the reviewed high-level source. | `VERIFIED`: ingredients, units, starting/minimum quantity, cost (Pro-dependent), receipt types including purchase/branch transfer/other, issue, stocktake, movement history, low-stock state and inventory value. Marketing/help states automatic deduction on completed sale/order. Supplier/PO depth, lot/expiry/FEFO and valuation method are `UNVERIFIED`. | High for routine inventory; medium/low for accounting valuation and food-safety lot controls. Sources `KV-02`, `KV-08`, `KV-09`, `SAPO-05`, `SAPO-06`, `SAPO-07`. |
| **E. Payments and financial operations** | `UNVERIFIED`. | `VERIFIED`: cash, transfer, card, wallet, points/voucher and combined payments; VietQR and bank/wallet confirmation integrations; cash-shift/open-close behavior is referenced in current FnB flows; electronic-invoice information collection/issuance workflows and financial/payment-method reports exist. Provider-grade reconciliation, reversal guarantees and legal correctness are not established. | `VERIFIED`: cash, bank transfer, card, wallet, integrated QR and up to multiple payment methods per order; tips, customer debt, cash sessions/handover, receipts, refunds/cancellations, cashbook and electronic invoices. Plan/integration limitations apply. Tax compliance still requires specialist verification. | High for payment UI, medium for settlement/reconciliation, not evidence of tax/accounting compliance. Sources `KV-04`, `KV-10`, `KV-11`, `KV-12`, `SAPO-04`, `SAPO-08`, `SAPO-09`, `SAPO-10`. |
| **F. Customer relationship and marketing** | `UNVERIFIED`. | `VERIFIED`: customer records, purchase/payment-linked loyalty points, point redemption, vouchers, customer reports and QR/self-ordering. The broad solution guide claims customer care and automated loyalty. Membership tiers, segmentation and birthday/retention campaign operations need more specific plan/workflow evidence. | `VERIFIED`: customer records, history, accumulated points and membership rank are exposed in app help; points can be redeemed during payment; QR Order and Website Order are operationally documented. Detailed segmentation, automated birthday/retention campaigns, feedback and service-recovery workflow remain `UNVERIFIED`. | Medium-high for customer/loyalty basics; low for campaign automation. Sources `KV-02`, `KV-03`, `KV-04`, `SAPO-01`, `SAPO-04`, `SAPO-11`. |
| **G. Staff and workforce management** | `UNVERIFIED`. | `VERIFIED`: distinct user accounts, branch-scoped roles, fine-grained permissions, login time windows, employee records, schedules, attendance, shift changes, leave/violations, payroll foundations and employee reports. Operation history is filterable by employee/branch/action. | `VERIFIED`: configurable restaurant roles and permissions, employee performance reports, QR/GPS attendance, shifts/timesheets and approval/rejection of manual attendance requests. Attendance is explicitly **FnB Pro only**. Public landing page claims payroll support; exact payroll rules/commission calculation were not independently verified in reviewed help. | High for authorization/attendance; medium for payroll. Sources `KV-14`, `KV-15`, `KV-16`, `SAPO-12`, `SAPO-13`, `SAPO-14`. |
| **H. Reporting and business intelligence** | `UNVERIFIED`. | `VERIFIED`: daily close/sales, finance, product, stock movement/disposal, customer, supplier, employee, channel and branch/time filters; reports advertise revenue, profit, stock value and debt. Forecasting and automated business alerts beyond ordinary stock/operational notifications are `UNVERIFIED`. | `VERIFIED`: revenue by time/hour, item, employee, payment method and channel; inventory movement/consumption, promotion, cash/financial and profit views. These are management reports, not accounting certification. Forecasting is `UNVERIFIED`. | High for operational reporting, medium for profit semantics, no tax/accounting assurance. Sources `KV-17`, `SAPO-15`, `SAPO-18`. |
| **I. Channels and integrations** | `UNVERIFIED`. | `VERIFIED`: GrabFood and ShopeeFood integration, synchronized menu/orders, QR ordering, VietQR, electronic invoice workflows and an official FnB Partner API. A separate official public API/webhook document exists for the KiotViet platform; plan entitlements must be confirmed for the intended FnB account. | `VERIFIED`: QR Order, Website Order, GrabFood/ShopeeFood processing, Ahamove/GrabExpress/manual delivery partners, bank/QR/wallet integrations and electronic invoices. A public Sapo FnB API/webhook entitlement was not verified in reviewed sources. | High for named channel integrations; medium for APIs because access/plan approval may apply. Sources `KV-03`, `KV-07`, `KV-18`, `KV-19`, `SAPO-01`, `SAPO-11`, `SAPO-17`. |
| **J. Platform reliability and security** | `UNVERIFIED`: the vendor site establishes hardware/solution distribution, not application security or reliability behavior. | `VERIFIED` in limited scope: offline state changes and later synchronization are documented for temporary menu availability; older official material refers to offline invoice synchronization. Roles, branch permissions and action history are documented. Full offline selling guarantees, cross-device conflict resolution beyond the documented “last action by operation time” rule, idempotency, backup/recovery, device management, session security and monitoring SLAs remain `UNVERIFIED`. | `VERIFIED` for detailed roles/permissions and operational logs exposed through permissions. Generic Sapo POS has an official offline-sales guide, but that is **not sufficient evidence that Sapo FnB has identical offline behavior**; FnB help only exposes an offline-server connection and data-sync controls. Concurrency, idempotency, backup/recovery, device/session security and monitoring SLAs remain `UNVERIFIED`. | Medium for authorization/audit; low for reliability internals. Sources `KV-05`, `KV-15`, `KV-16`, `SAPO-12`, `SAPO-19`, `SAPO-20`. |

### B.3 Verified operational advantages materially ahead of a minimal café POS

1. **Table and bill manipulation is operational, not merely modeled.** Both KiotViet FnB and Sapo FnB document transfer, merge and split flows; KiotViet also documents early payment of selected items.
2. **Inventory is connected to daily procurement and loss workflows.** Both products cover ingredients, receipt/issue/stocktake and automatic deduction; KiotViet additionally exposes supplier debt/history and disposal/branch transfer in one solution overview.
3. **Multiple tender and integrated QR are mature staff workflows.** Both products document combined payment, not only a list of payment methods.
4. **Food-delivery and self-ordering channels are first-class.** GrabFood/ShopeeFood and QR ordering are documented by both; Sapo also documents Website Order and manual/integrated delivery partners.
5. **Workforce administration extends beyond accounts.** KiotViet documents schedules, attendance, violations and payroll foundations; Sapo documents GPS/QR attendance and approval of correction requests, although Pro-tier limits apply.
6. **Operational reporting is wide.** Both expose payment/channel/employee/item/inventory/financial views, but those claims must not be confused with audited accounting or tax compliance.

### B.4 Important competitor limitations and unresolved evidence

- **POSVN cannot yet be compared as software.** The exact proprietary product is not identified. All POSVN feature cells remain `UNVERIFIED` pending Owner/vendor clarification.
- **Plan and device differences are material.** Sapo FnB attendance and ingredient cost fields are Pro-dependent. Sapo Start Up publicly limits devices; KiotViet publishes multiple FnB plans and per-branch pricing. A feature observed in help may still require the correct tier or integration activation.
- **“Offline” is not one portable feature.** KiotViet documents offline behavior for specific FnB operations and gives explicit cross-device staleness limitations. Sapo's detailed offline-sales contract reviewed here belongs to generic Sapo POS, not conclusively Sapo FnB.
- **Reports are not compliance.** Neither product's reporting/help pages prove legally correct Vietnamese bookkeeping, electronic-invoice configuration, tax treatment, inventory valuation or payment settlement.
- **Reliability internals are mostly private.** Public documentation does not establish end-to-end idempotency, duplicate-request protection, backup RPO/RTO, disaster recovery, immutable audit storage or formal concurrency guarantees.
- **Advanced kitchen lifecycle is under-documented.** Dispatch and printer routing are clear; remake, post-dispatch correction, serving/handoff, printer retry/dead-letter handling and multi-station queue prioritization are not fully established.
- **Café modifier semantics remain incomplete.** Toppings/options/notes exist, but exact reusable rules for size, temperature, ice and sugar, including min/max selection and price interactions, are not consistently documented.

### B.5 Detailed competitor capability ledger

`V` = verified in the cited first-party operational material; `M` = first-party marketing/high-level claim only; `U` = unverified in the reviewed sources; `L` = verified with a material limit. Source IDs resolve to exact URLs in the source register below. “U” means insufficient evidence, not proof of absence.

| Area | Capability | POSVN | KiotViet FnB | Sapo FnB | Evidence / limitation |
|---|---|---|---|---|---|
| A | Fast order creation | U | V | V | `KV-02`; `SAPO-01`, `SAPO-02`; device/tier differences apply. |
| A | Dine-in / takeaway | U | V | V | `KV-02`, `KV-13`; `SAPO-02`. |
| A | Tables / areas | U | V | V | `KV-02`, `KV-13`; `SAPO-01`–`SAPO-03`. |
| A | Table/order transfer, merge, split | U | V | V | `KV-03`, `KV-13`; `SAPO-03`. |
| A | Split bill / partial payment | U | L | L | KiotViet documents selected-item early payment; Sapo documents split Orders and combined tender. A durable partially-settled balance lifecycle is not established: `KV-04`, `KV-13`; `SAPO-03`, `SAPO-04`. |
| A | Order modification / cancellation | U | V | V | `KV-02`, `KV-13`; `SAPO-03`; exact post-kitchen compensation semantics remain U. |
| A | Discounts / promotions | U | L | L | Discount/voucher/points use is documented; a complete campaign rule lifecycle was not established: `KV-04`; `SAPO-04`, `SAPO-15`. |
| A | Refunds / voids | U | L | V | KiotViet cancellation/return behavior is described at solution level; Sapo exposes paid/refunded/cancelled flows: `KV-02`; `SAPO-10`, `SAPO-12`. Provider reversal guarantees remain U. |
| A | Multiple staff editing one Order | U | U | U | Accounts and mobile workflows exist, but conflict/merge semantics were not verified. |
| A | Cashier shift / reconciliation | U | L | V | Current KiotViet flows reference cash shifts; Sapo documents opening/closing/count/difference/handover: `KV-02`, `KV-17`; `SAPO-08`, `SAPO-15`. |
| A | Receipt / invoice printing | U | V | V | `KV-02`, `KV-07`; `SAPO-01`, `SAPO-16`, `SAPO-19`; durable printer-failure recovery remains U. |
| B | Variants (size) | U | V | V | `KV-06`; `SAPO-01`. Exact temperature/ice/sugar taxonomies remain U. |
| B | Toppings / add-ons / notes | U | V | V | `KV-02`, `KV-06`; `SAPO-01`. |
| B | Modifier selection rules | U | L | L | Options/toppings are verified; reusable min/max and cross-option constraints were not fully established. |
| B | Combos / bundles | U | V | L | Fixed/custom/timed combos in `KV-02`; Sapo broad menu evidence does not establish comparable constraint depth. |
| B | Recipe / ingredient mapping | U | V | V | `KV-02`, `KV-08`; `SAPO-05`, `SAPO-06`. |
| B | Availability / out of stock | U | V | V | `KV-05`; `SAPO-05`, `SAPO-06`; cross-device/offline limitations apply. |
| B | Time-based menu / pricing | U | L | U | KiotViet timed combos verified, general schedule/effective-price contract U: `KV-02`. |
| B | Product prep instructions | U | L | L | Item notes and kitchen routing are supported; reusable recipe-instruction/version behavior U. |
| C | Preparation ticket / kitchen dispatch | U | V | V | `KV-02`, `KV-07`; `SAPO-01`, `SAPO-16`. |
| C | KDS / status / item completion | U | L | L | Dispatch/screens are described, but a complete item-state contract equivalent to AFTER FOUR's is not established. |
| C | Priority / queue management | U | U | U | No sufficiently specific first-party evidence reviewed. |
| C | Changes after dispatch | U | L | L | Basic Order changes are documented; kitchen acknowledgement/compensation contract remains U. |
| C | Remake / kitchen cancellation | U | U | U | Advanced exception lifecycle not established. |
| C | Multiple stations / printer routing | U | L | V | KiotViet routing is described in integrated flows; Sapo explicitly documents kitchen/bar assignment: `KV-07`; `SAPO-16`. |
| C | Printer failure recovery | U | U | U | Hardware configuration is not durable retry/dead-letter evidence. |
| C | Serving / handoff | U | U | U | No complete custody/handoff workflow established. |
| D | Ingredient stock / automatic consumption | U | V | V | `KV-02`, `KV-06`, `KV-08`; `SAPO-05`, `SAPO-06`. Recognition timing and correction semantics need confirmation. |
| D | Stock movement / receiving | U | V | V | `KV-02`, `KV-08`; `SAPO-06`, `SAPO-07`. |
| D | Purchase orders / suppliers | U | L | L | KiotViet supplier/debt/history is verified; complete PO approval lifecycle is not. Sapo receipt types are verified; supplier depth U: `KV-09`; `SAPO-07`. |
| D | Stocktake / adjustment | U | V | V | `KV-02`, `KV-17`; `SAPO-06`. |
| D | Waste / spoilage / loss | U | V | L | KiotViet disposal is explicit; Sapo stock issue is broader than food-waste workflow: `KV-02`; `SAPO-06`. |
| D | Low-stock alert | U | L | V | KiotViet exposes stock/reporting; precise alert delivery U. Sapo minimum/low-stock fields verified: `SAPO-05`, `SAPO-06`. |
| D | Expiry / lot / FEFO | U | U | U | Not established in reviewed FnB sources. |
| D | Units / conversions | U | L | L | Units exist; robust recipe/purchase-unit conversion rules were not established. |
| D | Cost, margin, valuation | U | L | L | Management reports/value fields exist; valuation method and accounting correctness U: `KV-17`; `SAPO-05`, `SAPO-15`, `SAPO-18`. |
| E | Cash / transfer / QR / card | U | V | V | `KV-04`, `KV-10`, `KV-12`; `SAPO-04`, `SAPO-09`; provider/plan availability applies. |
| E | Payment reconciliation | U | L | L | Bank confirmations/reports exist; provider-grade exception/reversal guarantees U. |
| E | Multiple tenders per Order | U | V | V | `KV-04`; `SAPO-04`. |
| E | Refund / reversal | U | L | L | UI/workflow verified; actual provider reversal guarantees U. |
| E | Cash drawer / session / variance | U | L | V | Sapo gives the strongest reviewed operational contract: `SAPO-08`; KiotViet current workflow references need purchase-time confirmation. |
| E | Expense / cashbook | U | L | V | `KV-17`; `SAPO-01`, `SAPO-15`. |
| E | Electronic invoice / tax integration | U | L | L | Workflows/integrations exist (`KV-11`; `SAPO-01`, `SAPO-12`), but legal/tax correctness is explicitly not inferred. |
| F | Customer / history | U | V | V | `KV-02`; `SAPO-01`, `SAPO-04`. |
| F | Loyalty / tier / voucher | U | L | L | Points/voucher/rank evidence exists; complete tier and reversal rules U: `KV-04`; `SAPO-04`. |
| F | Promotion campaign / segmentation | U | M | U | Broad customer-care claim in `KV-02`; no sufficiently specific automation contract. |
| F | Birthday / retention / feedback | U | U | U | Not established. |
| F | QR / digital menu | U | V | V | `KV-03`; `SAPO-11`. |
| G | Accounts / roles / Branch permission | U | V | V | `KV-14`; `SAPO-12`. |
| G | Attendance / scheduling | U | V | V/L | `KV-15`; `SAPO-13`, `SAPO-14`; Sapo is Pro-only. |
| G | Payroll / commission | U | L | M | KiotViet payroll foundations in `KV-15`; Sapo landing claim only. Exact payroll law/rules U. |
| G | Staff performance | U | V | V | `KV-17`; `SAPO-15`. |
| G | Audit / sensitive approvals | U | L | L | Action logs/permissions verified, immutability and complete maker-checker rules U: `KV-16`; `SAPO-12`. |
| H | Daily close and sales dimensions | U | V | V | `KV-17`; `SAPO-15`. |
| H | Profit / cash / inventory reporting | U | L | L | Management reports only, not accounting assurance: `KV-17`; `SAPO-15`, `SAPO-18`. |
| H | Forecasting / proactive alerts | U | U | U | Ordinary operational/stock signals are not forecasting evidence. |
| I | GrabFood / ShopeeFood | U | V | V | `KV-07`, `KV-18`; `SAPO-17`. |
| I | Online / QR ordering | U | V | V | `KV-03`; `SAPO-11`, `SAPO-17`. |
| I | Delivery integrations | U | V | V | `KV-07`, `KV-18`; `SAPO-17`. |
| I | Payment gateway / e-invoice | U | V/L | V/L | Named integrations verified; entitlement/legal correctness limited. |
| I | Public API / webhook | U | V/L | U | KiotViet FnB Partner API exists (`KV-19`); account approval/coverage apply. Sapo FnB entitlement not verified. |
| I | Export / import | U | L | U | Some KiotViet history/report export is documented; broad portable data contract U. |
| J | Offline selling / later sync | U | L | U | KiotViet documents bounded operations with staleness; Sapo generic POS evidence cannot be promoted to FnB: `KV-05`; `SAPO-19`, `SAPO-20`. |
| J | Concurrent updates / deduplication | U | L | U | KiotViet describes last-action behavior for one offline feature, not general idempotency. |
| J | Backup / recovery / monitoring SLA | U | U | U | Public product material does not establish RPO/RTO or formal monitoring. |
| J | Audit / RBAC / Branch isolation | U | V/L | V/L | Roles and activity logs verified; storage immutability and penetration/security assurance U. |
| J | Device / session security | U | L | L | Device/app configuration and permissions exist; strong session/authentication contract U. |

## Competitor source register

All sources below were accessed on **2026-12-11 (Asia/Tokyo)**.

### POSVN / POS Việt Nam

| ID | Source | Evidence supported | Confidence / limitation |
|---|---|---|---|
| `POSVN-01` | [Giới thiệu — Công ty TNHH POS Việt Nam](https://posvietnam.com.vn/gioi-thieu/) | Legal/trading identity, tax ID, cash-register equipment business, solution consulting and distribution of third-party hardware/software. | High for vendor identity; does not identify a proprietary FnB software product. |
| `POSVN-02` | [FoodtechVN 2024 catalogue — POS Vietnam Co., Ltd., p.20](https://foodtech-vn.com/upload/Gloex-Foodtech-2024-Catalogue.pdf#page=20) | Independent event catalogue corroborates company name, website, hardware/distributor positioning and retail/restaurant/hotel scope. | Medium-high corroboration; not a product manual. |

### KiotViet FnB

| ID | Source | Evidence supported | Confidence / limitation |
|---|---|---|---|
| `KV-01` | [Về chúng tôi — KiotViet Corporation](https://about.kiotviet.vn/) | Current corporate identity and product history. | High for vendor identity. |
| `KV-02` | [Tổng quan các nhóm giải pháp KiotViet — FnB](https://www.kiotviet.vn/huong-dan-su-dung-kiotviet/fnb-he-thong-giai-phap-kiotviet/tong-quan-cac-nhom-giai-phap-kiotviet/) | Menu types, toppings/combos, inventory norms/deduction, stocktake, disposal, transfer, purchase/input invoice, loyalty, customer care and management scope. | High-level official help; precise lifecycle triggers may remain unclear. |
| `KV-03` | [Gọi món qua mã QR](https://www.kiotviet.vn/huong-dan-su-dung-kiotviet/fnb-thuc-don-dien-tu/goi-mon-qua-ma-qr) | QR self-ordering, pending kitchen confirmation and split/merge order behavior. | High for described workflow. |
| `KV-04` | [Thanh toán — KiotViet FnB](https://www.kiotviet.vn/huong-dan-su-dung-kiotviet/fnb-thanh-toan/thanh-toan/) | Single/combined tender, cash/transfer/card/wallet, points/voucher and dynamic QR behavior. | High; bank/provider availability varies. |
| `KV-05` | [Hết món tạm thời](https://www.kiotviet.vn/huong-dan-su-dung-kiotviet/fnb-goi-mon/het-mon-tam-thoi/) | Temporary menu availability, offline local effect, later sync and explicit cross-device staleness/conflict behavior. | High for this feature only; not a general offline guarantee. |
| `KV-06` | [Món thường](https://www.kiotviet.vn/huong-dan-su-dung-kiotviet/fnb-thuc-don/mon-thuong/) | Ordinary/menu-linked stock items and deduction after completed payment. | High for described item type. |
| `KV-07` | [GrabFood — KiotViet FnB](https://www.kiotviet.vn/huong-dan-su-dung-kiotviet/app-quan-ly-fnb/grabfood/) | Automatic GrabFood order sync, centralized processing, stock deduction and kitchen/receipt routing. | High; requires linked merchant account. |
| `KV-08` | [Quản lý hàng hóa trong kho hàng](https://www.kiotviet.vn/huong-dan-su-dung-kiotviet/fnb-hang-hoa/quan-ly-hang-hoa-trong-kho-hang/) | Ingredient/tool/inventory-tracked item types and movement history. | High. |
| `KV-09` | [Quản lý nhà cung cấp](https://www.kiotviet.vn/huong-dan-su-dung-kiotviet/fnb-nha-cung-cap/nha-cung-cap/) | Supplier profile, purchase/return history and payable debt. | High. |
| `KV-10` | [Thanh toán QR code / VietQR](https://www.kiotviet.vn/huong-dan-su-dung-kiotviet/thanh-toan-qr-code-web-fnb/) | Invoice-specific VietQR display and configuration. | High; source shows an earlier update date and provider behavior can change. |
| `KV-11` | [Lấy thông tin xuất hóa đơn điện tử bằng mã QR](https://www.kiotviet.vn/huong-dan-su-dung-kiotviet/fnb-thiet-lap-ban-dau-hddt/lay-thong-tin-xuat-hoa-don-dien-tu-bang-ma-qr/) | Electronic-invoice information collection, expiry and edit history. | High for workflow; explicitly not automatic invoice issuance solely from QR submission. |
| `KV-12` | [Điều khoản Digi Invoice/VIB cho giao dịch QR](https://kms-cdn.kiotviet.vn/kfin/prod/dieu-kien-dieu-kien-su-dung-dich-vu-digi-invoice-cua-vib-danh-cho-giao-dich-thanh-toan-bang-qr.pdf) | Bank notification used to update transaction success; legal service-provider name in the documented agreement. | High for named integration; provider-specific. |
| `KV-13` | [Cập nhật đơn trên ứng dụng nhân viên](https://www.kiotviet.vn/huong-dan-su-dung-kiotviet/fnb-cap-nhat-don/cap-nhat-don/) | Move/merge/split table/order and early payment of selected items on mobile. | High. |
| `KV-14` | [Quản lý người dùng — FnB](https://www.kiotviet.vn/huong-dan-su-dung-kiotviet/fnb-thiet-lap/quan-ly-nguoi-dung/) | User accounts, branch/role permissions, individual overrides and access-time windows. | High. |
| `KV-15` | [Chấm công — FnB](https://www.kiotviet.vn/huong-dan-su-dung-kiotviet/quan-ly-nhan-vien-web-fnb/cham-cong-fnb/) | Scheduling, attendance, shift changes, leave/replacement, violation deductions and history. | High for documented module; dated update should be rechecked during purchase. |
| `KV-16` | [Lịch sử thao tác — FnB](https://www.kiotviet.vn/huong-dan-su-dung-kiotviet/huong-dan-bar-cafe-nha-hang/lich-su-thao-tac-web-fnb/) | Filter/export by employee, branch, function, action and time. | High for UI exposure; does not prove immutable storage. |
| `KV-17` | [Báo cáo — FnB](https://www.kiotviet.vn/huong-dan-su-dung-kiotviet/fnb-bao-cao/bao-cao/) | Sales, product, stock, customer, supplier, employee, channel and financial report categories. | High for report availability; figures are not accounting assurance. |
| `KV-18` | [KiotViet FnB tích hợp GrabFood và ShopeeFood](https://www.kiotviet.vn/kiotviet-fnb-tich-hop-grabfood-va-shopeefood-quan-ly-tinh-gon-but-pha-doanh-thu/) | First-party announcement of menu/order processing for both delivery platforms. | Medium-high; announcement is less detailed than help workflow. |
| `KV-19` | [KiotViet FnB Partner API](https://developers.fnb.kiotviet.vn/docs/partner-api/intro) | Official FnB partner API documentation exists. | High for interface existence; access approval, coverage and plan entitlement require confirmation. |
| `KV-20` | [Bảng phí dịch vụ KiotViet](https://www.kiotviet.vn/phi-dich-vu) | Multiple food/entertainment tiers, branch/account limits and plan-dependent API/workforce options. | Medium: the page contains multiple industry tables; obtain a written FnB quotation for exact entitlement. |

### Sapo FnB

| ID | Source | Evidence supported | Confidence / limitation |
|---|---|---|---|
| `SAPO-01` | [Tổng quan các tính năng trên ứng dụng Sapo FnB](https://help.sapo.vn/tong-quan-cac-tinh-nang-tren-ung-dung-sapo-fnb-nha-hang-va-dich-vu) | End-to-end app surface: orders, tables, kitchen changes, payment, QR Order, delivery apps, customer/cashbook/e-invoice. | High overview; follow detailed sources for edge behavior. |
| `SAPO-02` | [Tạo đơn hàng trên ứng dụng Sapo FnB](https://help.sapo.vn/tao-don-hang-tren-ung-dung-sapo-fnb) | Dine-in, takeaway, delivery, device support and order completion/report timing. | High. |
| `SAPO-03` | [Thực hiện thao tác trên đơn hàng](https://help.sapo.vn/thuc-hien-thao-tac-tren-don-hang-tren-ung-dung-sapo-fnb) | Split/merge orders, table transfer, payment request and cancel; permission/eligibility conditions. | High. |
| `SAPO-04` | [Thanh toán đơn hàng trên ứng dụng Sapo FnB](https://help.sapo.vn/thanh-toan-don-hang-tren-ung-dung-sapo-fnb) | Cash, transfer, integrated QR, multiple tenders, debt, points, duplicate-risk warning and network limitations. | High; provider availability varies. |
| `SAPO-05` | [Tạo nguyên liệu trên trang quản trị Sapo FnB](https://help.sapo.vn/tao-nguyen-lieu-tren-trang-quan-tri-sapo-fnb) | Ingredient units, starting/minimum stock and Pro-dependent cost field. | High. |
| `SAPO-06` | [Tổng quan quản lý tồn kho trên Sapo FnB](https://help.sapo.vn/tong-quan-quan-ly-ton-kho-tren-sapo-fnb) | Receipt, issue, stocktake and movement history. | High-level official help. |
| `SAPO-07` | [Tạo phiếu nhập kho nguyên liệu/mặt hàng](https://help.sapo.vn/tao-phieu-nhap-kho-nguyen-lieu-mat-hang-tren-trang-quan-tri-sapo-fnb) | Purchase, inter-restaurant transfer and other receipt types, documents and quantities/costs. | High; cost fields are tier/config dependent. |
| `SAPO-08` | [Mở ca và kết ca thu tiền](https://help.sapo.vn/mo-ca-va-ket-ca-thu-tien-tren-ung-dung-sapo-fnb) | Opening cash, expected/actual/difference, withdrawals, device-scoped sessions and handover states. | High; device-scoped cancellation visibility is a documented limitation. |
| `SAPO-09` | [Thiết lập phương thức thanh toán](https://help.sapo.vn/thiet-lap-phuong-thuc-thanh-toan-tren-trang-quan-tri-sapo-fnb) | Integrated QR/wallet/bank/card and custom payment methods; web-admin-only setup and permissions. | High. |
| `SAPO-10` | [Cấu hình FnB trên máy tính tiền](https://help.sapo.vn/cau-hinh-fnb) | Paid/refunded/cancelled invoice views and refund/cancel effect in reports/cashbook. | Medium-high; device-specific. |
| `SAPO-11` | [QR Order trên Sapo FnB](https://help.sapo.vn/qr-order-tren-phan-mem-sapo-fnb) | QR self-order setup, branding, throttling and pause/availability configuration. | High. |
| `SAPO-12` | [Thêm mới vai trò nhân viên](https://help.sapo.vn/them-moi-vai-tro-nhan-vien-tren-trang-quan-tri-sapo-fnb) | Detailed restaurant management/sales permissions including reports, invoice refund/cancel/e-invoice and activity logs. | High. |
| `SAPO-13` | [Chấm công FnB](https://help.sapo.vn/cham-cong-fnb) | GPS attendance and time/payroll-oriented records; Pro-only limitation. | High for module availability. |
| `SAPO-14` | [Quản lý bảng chấm công và xử lý yêu cầu](https://help.sapo.vn/quan-ly-bang-cham-cong-va-xu-ly-yeu-cau-cham-cong) | Timesheet review and approval/rejection of manual attendance requests; Pro-only. | High. |
| `SAPO-15` | [Giới thiệu màn hình tổng quan Sapo FnB](https://help.sapo.vn/gioi-thieu-man-hinh-tong-quan-sapo-fnb) | Revenue, discount/tax/refund, hourly, employee, tender, channel and cash-session summaries. | High for dashboard fields; not accounting assurance. |
| `SAPO-16` | [FAQs Sapo FnB](https://support.sapo.vn/faqs-sapo-fnb) | Kitchen/bar assignment and printer routing. | Medium-high; FAQ lacks failure semantics. |
| `SAPO-17` | [Phần mềm quản lý nhà hàng Sapo FnB](https://fnb.sapo.vn/phan-mem-quan-ly-nha-hang) | First-party product scope, Website Order, GrabFood, delivery, inventory and staff/report positioning. | Marketing-level for broad claims; use help pages where available. |
| `SAPO-18` | [Báo cáo tài chính trên quản trị Sapo FnB](https://help.sapo.vn/bao-cao-tai-chinh-tren-quan-tri-sapo-fnb) | Revenue, cost, profit and financial management report surface. | High for UI availability; not legal/accounting validation. |
| `SAPO-19` | [Cài đặt thiết bị ngoại vi trên ứng dụng Sapo FnB](https://help.sapo.vn/cai-dat-thiet-bi-ngoai-vi-tren-ung-dung-sapo-fnb) | Device/app scope, printer/secondary display, notifications, explicit “offline server” connection and sync controls. | Medium: does not document full offline-sales contract. |
| `SAPO-20` | [Sapo POS Offline guide](https://help.sapo.vn/huong-dan-ban-hang-offline-tren-pos) | Detailed generic Sapo POS cache/service-worker/offline/sync constraints. | High for Sapo POS, **not transferable to Sapo FnB without confirmation**. |
| `SAPO-21` | [Bảng giá Sapo FnB](https://fnb.sapo.vn/phan-mem-fnb) | Start Up/Pro positioning, branch/device limits and public price display at access time. | Medium: promotional pricing changes; obtain written quotation and entitlement matrix. |

## Competitor-research conclusion

KiotViet FnB and Sapo FnB are materially ahead of a minimal POS in operational breadth: table/bill manipulation, procurement-linked inventory, multi-tender/QR payment, delivery and self-order channels, workforce administration and wide management reporting are documented as staff-facing workflows. Their public documentation is much weaker on correctness guarantees: concurrency, idempotency, immutable evidence, disaster recovery, advanced kitchen exception handling, exact inventory recognition and audited Vietnamese accounting/tax compliance remain largely unverified.

POSVN must not be scored as a comparable software product until the Owner identifies the intended vendor/product. The most defensible current interpretation is POS Viet Nam Company Limited as a hardware and solution distributor, not a named proprietary POS application.

## Part C — AFTER FOUR capability matrix

### C.1 Status rules and repository evidence register

Exactly one primary status is assigned to every capability below:

- `IMPLEMENTED_END_TO_END`: usable through the actual staff workflow with backend/API/frontend and relevant verification evidence.
- `IMPLEMENTED_BACKEND_ONLY`: executable backend capability exists but no operational frontend workflow was found.
- `PARTIALLY_IMPLEMENTED`: meaningful pieces exist, but the business process is not complete.
- `FOUNDATION_ONLY`: domain, architecture, policy, documentation or non-runtime calculation groundwork only.
- `PLANNED_OR_AUTHORIZED`: explicitly approved scope/direction/authorization exists, but the capability is not operational.
- `NOT_FOUND`: neither relevant implementation nor an approved plan was found after reasonable inspection.
- `UNVERIFIED`: evidence is insufficient to determine actual status.

Evidence shorthand:

| ID | Concrete repository evidence |
|---|---|
| `AF-ROUTES` | `frontend/src/App.tsx:63-68` exposes `/dashboard`, `/pos`, `/orders`, `/kitchen`, `/notifications`, `/menu`. `backend/config/routes.rb:148-214` exposes Catalog administration, Branch menu/quote, Order, Payment/reconciliation/Refund and Preparation routes. No matching runtime routes were found for tables, cash sessions, inventory/procurement, customers/loyalty/promotions, reporting or POS integrations. |
| `AF-POS` | `frontend/src/features/pos/pages/pos-page.tsx` (`PosPage`, `ProductConfiguration`, `OrderPanel`) loads the published Branch menu, searches, selects dine-in/takeaway, creates a Draft, validates modifiers through Commercial Quote, changes/removes items, reprices, confirms and records exact cash. `frontend/src/features/pos/order-api.ts` applies `Idempotency-Key` and `If-Match`. |
| `AF-PAY` | `frontend/src/features/pos/hooks/use-payment-workspace.ts` and `payment-api.ts` provide cash confirmation, customer/bank evidence, reconciliation decision, Refund request/approval/execution/failure and redacted activity. `backend/app/controllers/api/v1/payment_operations_controller.rb` enforces authenticated session, same-origin/CSRF and idempotency on commands. |
| `AF-PREP` | `frontend/src/features/pos/pages/kitchen-page.tsx:113-119,160-170` provides a 15-second polling queue, ticket detail, item start/complete and explicit ticket completion. `preparation-api.ts` is the typed real API adapter. |
| `AF-CAT` | `frontend/src/features/catalog/pages/catalog-admin-page.tsx` and `catalog-api.ts` provide real Catalog, Variant, Modifier, Price Draft/submission, assortment and menu preview workflows. `PolicyGates` explicitly says Price publication is safely locked pending `price_publication_decision`. |
| `AF-AUTH` | `backend/app/controllers/concerns/pos_business_authorization.rb` derives trusted scope, fails closed on dependency outage and conceals resource-scope denial as 404. `identity/domain/value_objects/pos_capability.rb:34-53` defines granular POS capabilities; `identity/domain/policies/pos_capability_policy.rb:42-56` requires exact scope and MFA for privileged roles. |
| `AF-E2E` | `frontend/tests/e2e/pos-operations-real-api.spec.ts:11-275` covers Owner cash→Preparation→Refund→bank reconciliation, Staff privilege denial, phone/tablet/desktop, connection-safe retry, duplicate replay, stale 409 and polling/pagination. `catalog-real-api.spec.ts:11-137` covers Catalog→published menu, trusted Staff scope, revocation and responsive layouts. Existing report `after_four_pos_frontend_validation_and_regression_report_2026_12_06.md` records 34 Playwright tests passing; this assessment did not rerun them. |
| `AF-READINESS` | `docs/research/after_four_pos_operational_readiness_assessment_update_2026_12_06.md:7-45` records `FRONTEND_READY_WITH_EXTERNAL_OPERATIONAL_DEPENDENCIES` and the explicit recovery/MFA/cash/cancellation/routing/printing/handoff/provider gaps. |
| `AF-ODB` | Canonical `docs/architecture/after_four_owner_decision_baseline.md`: planning at lines 279-291; Order/Payment at 297-316; Cash at 318-345; Reporting at 347-367; Customer/Loyalty/Promotion scope and non-authorization at 596-695. |
| `AF-ARCH` | `docs/architecture/adr/0011-project-wide-layered-ddd.md:24-58` mandates Layered DDD and dependency direction. Runtime contexts are present under `backend/app/contexts/{catalog,identity,orders,organization,payments,platform,preparation,workforce}`; `sales` and `billing` contain boundaries/placeholders rather than the listed operational features. No runtime inventory, procurement, customer, loyalty, promotion or reporting context was found. |
| `AF-COMM` | Commercial Workstream 03 establishes evidence discipline, not runtime stock: `docs/research/AFTER_FOUR_COMMERCIAL_WORKSTREAM_03_EXECUTION_MANIFEST.md:73-118` records 0/52 verified and 0/52 calculable costs, zero accepted quotations/purchases/physical packaging validations; `after_four_commercial_v1_external_ingredient_supplier_research.md:163-219` says all 52 combinations lack approved ingredient lines/recipe quantities and no Product/Variant packaging mapping exists. |

The older `docs/architecture/after_four_pos_capability_audit.md` is retained as historical evidence but predates the current real frontend and is not used as current-state authority. This documentation drift is itself a maintenance risk.

### C.2 Detailed capability assessment

| Area | Expected café capability | AFTER FOUR primary status | Concrete evidence / operational completeness | Competitor comparison and identified gap |
|---|---|---|---|---|
| A | Fast Order creation | `IMPLEMENTED_END_TO_END` | `AF-POS`, `AF-ROUTES`, `AF-E2E`: real menu→Draft→items→reprice→confirm. | Comparable core path; fewer speed aids and peripheral integrations than established products. |
| A | Dine-in and takeaway | `IMPLEMENTED_END_TO_END` | `PosPage` exposes both channels; server snapshots carry channel. | Channel choice exists, but dine-in has no Table/seat identity. |
| A | Tables and areas | `NOT_FOUND` | No routes/context/runtime page; `floor-selector` is design/demo code, not an operational domain. | Both verified competitors are materially ahead; high-frequency gap for ~50 seats/80% dine-in. |
| A | Transfer / merge / split Table or Order | `NOT_FOUND` | No command/API/UI/test found. | Both competitors document staff workflows. |
| A | Split bill / persistent partial Payment | `NOT_FOUND` | `AF-ODB` `P1A-OD-01` explicitly defers partial/split tender; current flow is exact-balance. | Competitors support split/combined flows, but copying now would violate a settled deferral. |
| A | Draft modification before confirmation | `IMPLEMENTED_END_TO_END` | `changeItemQuantity`, `removeOrderItem`, `repriceOrder`, optimistic version and stale 409 in `AF-POS`/`AF-E2E`. | Strong correctness; active Draft recovery after refresh remains missing. |
| A | Post-confirm modification / cancellation / void | `PLANNED_OR_AUTHORIZED` | `AF-ODB` `ODB-OP-12`–`14` define direction/authority but mark it not implemented; no route/UI. | Competitors have operational cancellation; AFTER FOUR needs cross-context compensation policy first. |
| A | Discounts / Promotions | `PLANNED_OR_AUTHORIZED` | `AF-ODB` Production MVP scope is Owner-confirmed but implementation is explicitly `NOT_AUTHORIZED`; no runtime route/context. | Competitors expose basic discounts; do not build until pricing/allocation/refund rules are decided. |
| A | Refund request / approval / execution evidence | `PARTIALLY_IMPLEMENTED` | `AF-PAY`/`AF-E2E` cover manual lifecycle and separation; `AF-READINESS` says durable detail reconstruction and production MFA initiation are absent. No provider fund movement. | Stronger evidence separation than public competitor docs; less operational integration. |
| A | Concurrent staff on one Order | `PARTIALLY_IMPLEMENTED` | Optimistic locking, `If-Match`, idempotency and stale 409 prevent silent overwrite; no collaborative presence/merge/reload UX. | Competitor conflict behavior is also mostly U; AFTER FOUR has better explicit technical evidence but incomplete staff UX. |
| A | Cashier shift / cash reconciliation | `PLANNED_OR_AUTHORIZED` | Shared-drawer/open/close/handover/top-up/variance policies are confirmed in `AF-ODB`, but no API/UI/runtime. | Sapo is materially ahead with a documented cash-session flow. |
| A | Receipt / invoice printing | `NOT_FOUND` | No receipt/printer route, adapter, page or failure test. | Both competitors document printing and routing. |
| B | Product/category/Variant management | `IMPLEMENTED_END_TO_END` | `AF-CAT`, `AF-ROUTES`, `catalog-real-api.spec.ts`; real API administration and menu consumption. | Solid core, but price publication remains gated. |
| B | Size/temperature/ice/sugar choices | `PARTIALLY_IMPLEMENTED` | Generic Variants and Modifier Groups can express choices; no approved café taxonomy, full price interaction or product applicability evidence for all launch items. | Competitors also document options more clearly than exact rule semantics. |
| B | Toppings / add-ons | `IMPLEMENTED_END_TO_END` | Modifier Group/Option/Application administration, quote validation and POS selection in `AF-CAT`/`AF-POS`. | Comparable generic capability. |
| B | Modifier selection rules | `IMPLEMENTED_END_TO_END` | Menu exposes minimum/maximum selections; POS config and server quote validate acceptance. | This is one of the more complete café-specific surfaces. |
| B | Combo / bundle | `NOT_FOUND` | No aggregate, route, UI or plan found. | KiotViet is verified ahead; H2 unless the launch menu requires it. |
| B | Recipe / ingredient mapping | `FOUNDATION_ONLY` | Domain/commercial documents and evidence templates exist; no runtime context, model/API/UI. `AF-COMM` prohibits assuming recipes/costs. | Both verified competitors operationalize recipe norms and consumption. |
| B | Manual Branch assortment / availability | `IMPLEMENTED_END_TO_END` | `AF-CAT` assortment mutation and published-menu sellability; POS disables unsellable items. | Strong base; no rapid bar-side stockout control or inventory-driven availability. |
| B | Inventory-driven out-of-stock | `NOT_FOUND` | No inventory or consumption runtime. | Both competitors are ahead. |
| B | Time-based menus / pricing | `NOT_FOUND` | Effective Price architecture exists, but no complete scheduled publication/operator workflow; publication is gated. | KiotViet has limited verified timed-combo evidence. |
| B | Product-level prep instructions | `PARTIALLY_IMPLEMENTED` | POS line note reaches the Order; no versioned reusable Product preparation instruction or acknowledgement workflow found. | Basic notes comparable; structured instruction lifecycle absent. |
| C | Preparation tickets / web KDS | `IMPLEMENTED_END_TO_END` | `AF-PREP`, `AF-ROUTES`, `AF-E2E`: real queue/detail and explicit completion. | AFTER FOUR has unusually clear state semantics; competitors have broader hardware routing. |
| C | Ticket status tracking | `IMPLEMENTED_END_TO_END` | Queued/in-progress/completed filtering and polling. | Comparable core workflow. |
| C | Item start / completion | `IMPLEMENTED_END_TO_END` | Item-level start/complete commands; Ticket completes only after items. | Stronger public evidence than competitor material reviewed. |
| C | Priority and queue management | `NOT_FOUND` | No priority field/command/UI/SLA. | Competitor support also U; add only from actual operating need. |
| C | Order changes after dispatch | `NOT_FOUND` | No correction/acknowledgement/compensation contract found. | Established products allow common changes, though advanced semantics are under-documented. |
| C | Remake / kitchen cancellation | `PLANNED_OR_AUTHORIZED` | `AF-ODB` has waste/remake and cancellation direction, not runtime behavior. | Important exception gap for first Branch. |
| C | Multiple preparation stations | `NOT_FOUND` | No station assignment/routing/capacity model or UI. | Sapo printer routing verified; H2 unless physical layout proves H1 need. |
| C | Printer routing / failure handling | `NOT_FOUND` | No printer adapter, outbox/retry or operator recovery UI. | Competitors route printers; neither public source proves durable failure semantics. |
| C | Serving / handoff | `NOT_FOUND` | Preparation completion explicitly does not mean handoff or Order closure (`AF-ODB`); no custody UI. | Material dine-in service gap. |
| D | Ingredient inventory | `FOUNDATION_ONLY` | Logical domain/research evidence only; no runtime context, route or UI (`AF-ARCH`, `AF-COMM`). | Both competitors are materially ahead. |
| D | Recipe-based consumption | `FOUNDATION_ONLY` | Recipe/BOM research protocol exists; 0/52 combinations are accepted costable baselines. | Competitors document automatic deduction; AFTER FOUR must settle recognition/correction timing. |
| D | Stock movements / receiving | `FOUNDATION_ONLY` | Business model vocabulary only; no executable use case. | Routine competitor capability. |
| D | Purchase Orders / suppliers | `FOUNDATION_ONLY` | Procurement research exists, but no runtime records/API/workflow. | KiotViet supplier history/debt is verified; Sapo receiving is verified. |
| D | Stocktake / adjustment | `FOUNDATION_ONLY` | Approved discovery direction, no operational capability. | Both competitors are ahead. |
| D | Waste / spoilage / loss | `PLANNED_OR_AUTHORIZED` | `P2B-INV-OD-04B` requires separate deviation evidence; no workflow. | Important control prerequisite for trustworthy cost/margin. |
| D | Low-stock alerts | `FOUNDATION_ONLY` | Inventory alert intent may appear in domain material; no runtime detector/notification. | Competitors expose low-stock state. |
| D | Expiry / lot / FEFO | `NOT_FOUND` | No implementation or approved plan found. | Also U in reviewed competitor FnB sources; not justified for H1 without ingredient-risk evidence. |
| D | Unit conversion | `FOUNDATION_ONLY` | Commercial templates require conversions but supply no accepted runtime model. | Prerequisite to recipe consumption/costing. |
| D | Cost / margin calculation | `FOUNDATION_ONLY` | Read-only Commercial validators and formulas exist; application reporting does not, and missing evidence stays unavailable. | Competitors show management figures; AFTER FOUR's evidence discipline is stronger but non-operational. |
| D | Inventory valuation | `FOUNDATION_ONLY` | No runtime ledger or approved valuation method. | Competitor UI claims do not prove accounting correctness. |
| E | Exact cash settlement | `IMPLEMENTED_END_TO_END` | Cash confirmation in `AF-POS`, server Payment workflow and real-API E2E. | Usable for an Order, but disconnected from physical drawer/session custody. |
| E | Manual bank evidence / reconciliation | `PARTIALLY_IMPLEMENTED` | Customer claim, bank observation, review decision and activity exist; actual Owner QR material/authoritative bank intake absent (`AF-PAY`, `AF-ODB`). | Strong controlled review; less convenient than integrated QR/bank confirmation. |
| E | QR / card / wallet | `NOT_FOUND` | No provider/gateway flow found; Owner QR itself is not operational. | Both competitors are materially ahead. |
| E | Multiple tenders | `NOT_FOUND` | Explicit Owner deferral; exact-balance only. | Do not implement until policy is reopened. |
| E | Refund / reversal | `PARTIALLY_IMPLEMENTED` | Manual evidence workflow exists; no provider reversal and incomplete recovery after reload. | P1 durability/integration gap. |
| E | Cash drawer / session / variance | `PLANNED_OR_AUTHORIZED` | Canonical policies exist, runtime absent. | Critical first-Branch control gap. |
| E | Expenses / cashbook | `PLANNED_OR_AUTHORIZED` | Owner-confirmed expense limits/approval evidence in `AF-ODB`; no runtime capability. | Competitors provide daily cashbook/expense surfaces. |
| E | E-invoice / Vietnamese tax integration | `NOT_FOUND` | Canonical scope explicitly places tax calculation/filing, invoice/e-invoice and statutory accounting outside the current application (`AF-ODB:361-367`). | External specialist/provider decision; do not infer legal compliance from competitor UI. |
| F | Customer profile / phone lookup / history | `PLANNED_OR_AUTHORIZED` | Production MVP scope is Owner-confirmed; implementation explicitly not authorized, no runtime context. | Both competitors are operationally ahead. |
| F | Loyalty points | `PLANNED_OR_AUTHORIZED` | Persistent ledger is MVP scope; formulas/reversal/cross-Branch details unresolved. | Competitors offer basic points; AFTER FOUR should wait for decisions and core stabilization. |
| F | Membership tiers | `NOT_FOUND` | No approved tier model or implementation found. | Sapo exposes rank at a basic level; not necessary for H1. |
| F | Vouchers / coupons / Promotions | `PLANNED_OR_AUTHORIZED` | Advanced engine scope/directions exist but implementation is not authorized; material rules remain undecided. | Competitors have basic discount/voucher workflows. |
| F | Segmentation / birthday / retention campaigns | `NOT_FOUND` | No approved runtime scope found. | Competitor detailed automation evidence is weak; H3 until customer foundation proves value. |
| F | Feedback / service recovery | `NOT_FOUND` | No workflow/plan found. | Could later connect to confirmed exception/refund paths. |
| F | QR ordering / digital menu | `NOT_FOUND` | No customer-facing ordering route or workflow. | Both competitors are materially ahead; H2/H3 depending channel strategy. |
| G | Employee accounts / roles | `IMPLEMENTED_END_TO_END` | Auth/session, invitations and role/capability enforcement exist; Staff and Owner flows are exercised. | Security depth is an advantage; routine workforce breadth is not. |
| G | Branch-level permissions | `IMPLEMENTED_END_TO_END` | `AF-AUTH` and E2E prove trusted scope, revocation and cross-Branch concealment. | Strong architectural advantage. |
| G | Attendance / time tracking | `NOT_FOUND` | No runtime route/page/context found. | Competitors are ahead; manual workaround acceptable for four Employees initially. |
| G | Shift scheduling | `PLANNED_OR_AUTHORIZED` | Shift publication/change/handover direction exists in `AF-ODB`; no runtime workflow. | H2 after cash/operational close. |
| G | Payroll / commissions | `NOT_FOUND` | No approved implementation or runtime; payroll is a specialist/external concern. | Do not copy broad competitor claims into H1. |
| G | Staff performance reports | `NOT_FOUND` | No application reporting. | H2 after trustworthy Order/shift facts. |
| G | Operational audit log | `PARTIALLY_IMPLEMENTED` | Sensitive POS actions and Payment activity are attributable/redacted; no single complete staff-facing audit surface across all POS areas. | Public competitor immutability is U; AFTER FOUR has strong primitives. |
| G | Sensitive-operation approval | `PARTIALLY_IMPLEMENTED` | Refund/reconciliation and Platform administration have explicit approvals; cancellation/cash/expense/workforce operations lack runtime approval workflows. | Strong pattern, incomplete coverage. |
| H | Daily closing | `PLANNED_OR_AUTHORIZED` | Approved daily report/cash distinctions exist; current dashboard is a bounded snapshot only. | Both competitors provide actual close/report surfaces. |
| H | Product/category/time/payment reporting | `PLANNED_OR_AUTHORIZED` | Formulas and scope confirmed, no runtime query/UI. | Material management gap. |
| H | Gross profit / contribution margin | `FOUNDATION_ONLY` | Evidence-backed calculation rules exist; recipe/BUY/packaging inputs missing and must never default. | Competitor profit displays are broader but not accounting assurance. |
| H | Ingredient/waste/variance reports | `FOUNDATION_ONLY` | No runtime inventory facts. | Blocked by Inventory foundation. |
| H | Employee / Branch comparisons | `NOT_FOUND` | No report runtime; initial one Branch makes Branch comparison H3. | Competitors offer both. |
| H | Cash flow / expenses | `PLANNED_OR_AUTHORIZED` | Reporting scope separates revenue/receipts and includes Expenses/float/top-up; no application. | High-value daily control gap. |
| H | Forecasting / business alerts | `NOT_FOUND` | No forecast/alert capability found. | Competitor evidence also U; not H1. |
| I | GrabFood / ShopeeFood | `NOT_FOUND` | No runtime adapters/routes. `upstairs-delivery` is a demo fixture, not a product integration. | Both competitors verified ahead; defer until core is stable and channel economics are known. |
| I | Online / QR ordering | `NOT_FOUND` | No operational customer channel. | Both competitors ahead; not required to prove first-Branch counter operations. |
| I | Delivery integration | `NOT_FOUND` | No operational adapter or dispatch workflow. | H3 unless business mix changes. |
| I | Payment gateway | `NOT_FOUND` | No provider integration. | Integrated QR may become H2 after manual bank flow is stable. |
| I | Public API / webhooks | `NOT_FOUND` | Internal API is not a public integration contract; no partner lifecycle/keys/webhook contract. | KiotViet API is verified; not an H1 requirement. |
| I | Export / import | `NOT_FOUND` | Catalog data may be administered through API, but no staff-facing portable export/import capability found. | Approved baseline explicitly defers Excel reporting export. |
| J | Offline selling / later sync | `NOT_FOUND` | Unknown-outcome retry exists, but no local sale ledger/sync/conflict policy. | KiotViet has bounded offline evidence; Sapo FnB remains U. One-device assumption makes full offline-first scope questionable without outage evidence. |
| J | Concurrent update safety | `PARTIALLY_IMPLEMENTED` | Optimistic versions/stale 409 protect mutations; active staff UX does not reload/merge collaborative changes. | Technical evidence is stronger than competitors' public docs. |
| J | Duplicate request protection | `IMPLEMENTED_END_TO_END` | Idempotency keys persist intent; connection retry and duplicate replay are E2E tested. | Distinct architectural advantage. |
| J | Backup / recovery | `FOUNDATION_ONLY` | Platform/database safety and restore documentation exist, but POS Production RPO/RTO and exercised recovery are not established by this assessment. | Competitor public evidence is U; still a launch risk. |
| J | Audit / accountability | `PARTIALLY_IMPLEMENTED` | Strong for implemented sensitive workflows, incomplete for missing domains and no consolidated POS operator view. | Architectural advantage with product-surface gap. |
| J | Role-based authorization | `IMPLEMENTED_END_TO_END` | `AF-AUTH`, `AF-E2E`; server-side and fail-closed. | Strong advantage. |
| J | Multi-Branch isolation | `IMPLEMENTED_END_TO_END` | Trusted exact-Branch scope and cross-Branch 404 are tested even though initial launch is one Branch. | Good H3 foundation without needing enterprise UI now. |
| J | Device management | `NOT_FOUND` | No device enrollment, trust, revocation or inventory workflow. | H2/H3; initial plan assumes one POS Device. |
| J | Session / authentication security | `PARTIALLY_IMPLEMENTED` | Passkey/session/CSRF/same-origin/MFA policy exists; `AF-READINESS` records missing production action-bound MFA browser initiation for POS sensitive actions. | Security foundation strong; operational ceremony is a launch dependency. |
| J | Monitoring / operational alerts | `PARTIALLY_IMPLEMENTED` | Health/readiness and notification foundations exist; no demonstrated POS SLO, alert ownership, dashboard or incident rehearsal. | Competitor SLAs are U, but AFTER FOUR still needs its own evidence. |

### C.3 Architecture differentiation and risks

**Defensible advantages**

1. Orders, Payments and Preparation have separate state and authority boundaries, reducing the chance that a UI convenience silently changes financial or dispatch truth.
2. Server-side Branch scope, action capabilities, MFA requirements, CSRF/same-origin checks, idempotency and optimistic locking are explicit and tested.
3. Sensitive Payment/Refund actions preserve actor and lifecycle evidence; Catalog pricing aims to preserve immutable provenance.
4. The modular monolith plus ADR-0011 gives testable seams and future multi-Branch evolution without premature microservices.

**Weaknesses / over-engineering risks**

1. Governance and architecture breadth exceeds the staff-operable product surface. Adding more contexts before closing the café operating loop would deepen this imbalance.
2. Some canonical/historical documents lag the current source, increasing the chance of false “missing” or false “complete” conclusions.
3. Several strong write-side workflows lack complete reload/detail read models. Correct commands do not compensate for operators being unable to resume interrupted work.
4. Exact authority and evidence design can delay basic workflows if every edge case is solved before a bounded H1 path. The remedy is not bypassing controls; it is choosing the smallest explicit H1 policy and deferring nonessential variants.
5. Empty or placeholder Sales/Billing boundaries and rich proposed-domain material do not deliver product value. New abstractions should require a demonstrated use case, as ADR-0011 already says.
6. The test suite demonstrates correctness scenarios but not 40–60 Orders/hour, outage recovery, printer behavior, backup RPO/RTO or a live first-Branch rehearsal.

## Part D — Prioritized gap register

### D.1 Scoring method

- **Impact (I):** 1 negligible, 5 could prevent safe operation, cause material loss or block required control.
- **Frequency (F):** 1 rare, 5 every shift/many Orders.
- **Implementation complexity (C):** 1 small, 5 cross-context/external/high-risk. The separate S/M/L/XL estimate is relative delivery size, not a commitment.
- Priority is judgment-based, not a numerical sum. A manual workaround, an explicit Owner deferral, missing legal evidence and dependency order can lower or raise priority. No row grants implementation authorization.

| Gap ID | Capability / current status | I/F/C | Business impact and why it matters | Priority | Dependencies | Size | Horizon | Acceptance outcome needed |
|---|---|---:|---|---|---|---|---|---|
| `GAP-01` | Authorized launch Catalog/Price publication — `PARTIALLY_IMPLEMENTED` | 5/2/3 | Staff can sell only from an authoritative published menu; publication is deliberately fail-closed. Initial launch and later price correction cannot depend on direct data edits. | **P0** | Owner price/tax/rounding/publication decision; Catalog/Identity | M | H1 | Approved launch Product/Variant/Modifier/Price/assortment snapshot is published through an authorized workflow; history is immutable; rollback/correction and staff menu verification are proven. |
| `GAP-02` | Draft and financial-case recovery after refresh/restart — `PARTIALLY_IMPLEMENTED` | 5/3/3 | A transient browser failure can strand an in-progress Order, Reconciliation Case or Refund even when the write-side state is correct. This risks duplicate work and unsafe manual recovery. | **P0** | Orders/Payments read models; auth/session; idempotency | M | H1 | Operator can reload/reopen the authoritative mutable Draft and every pending financial case, with current version and safe next actions; retry never duplicates a command. |
| `GAP-03` | Cash Session/drawer custody — `PLANNED_OR_AUTHORIZED` | 5/5/4 | Cash is expected for ~30% of Payments across 2–3 shifts. Order-level cash confirmation without opening count, handover, close, variance and top-up evidence creates material loss/fraud exposure. | **P0** | Cash policy closure; Payments/Workforce/Reporting; physical drawer | L | H1 | Every shift has attributed open/count/handover/close; expected versus actual and discrepancies are immutable; Owner top-up/variance authority is enforced; Orders reconcile to the Session. |
| `GAP-04` | Confirmed/paid cancellation, void, remake and Order closure — `PLANNED_OR_AUTHORIZED` | 5/3/5 | Real cafés must correct wrong, unavailable or failed items. Without a controlled path, staff either serve the wrong item or create off-system financial and stock corrections. | **P0** | Orders, Payments/Refund, Preparation fence, future Inventory, audit; Owner policy | XL | H1 | Pre-prep and post-prep cases enforce the approved actor, reason and atomic fence; refund/remake/waste consequences are explicit; completed exceptions and final closure are separate and auditable. |
| `GAP-05` | Operational Owner-bank QR and manual verification flow — `PARTIALLY_IMPLEMENTED` | 5/5/3 | Bank transfer is the planned ~70% Payment method. Evidence/review commands exist, but the actual QR/reference/observed-payment operator path is not launch-ready. | **P0** | Secure QR/account material; Payments; staff SOP; no automatic proof assumption | M | H1 | POS shows the authorized QR/reference without leaking account secrets, staff compare authoritative amount/reference, mismatches fail closed, unknown outcomes resume safely, and a paid Order dispatches exactly once. |
| `GAP-06` | Business-user provisioning and action-bound MFA ceremony — `PARTIALLY_IMPLEMENTED` | 5/5/3 | Privileged financial commands require fresh assurance, but the readiness report identifies no production browser initiation contract. A secure backend that staff cannot satisfy is not operational. | **P0** | Identity/Workforce; supported authenticators; recovery/runbook | M | H1 | Owner and assigned Staff can enroll/sign in/step up on target devices; privilege and Branch scope are proven; loss/recovery and revoked access are rehearsed without Platform Root substitution. |
| `GAP-07` | Peak/outage/retry/recovery acceptance — `UNVERIFIED` | 5/4/2 | 40–60 Orders/hour is only a planning input. No throughput, recovery time, database restore or first-Branch rehearsal proves the system can survive a service peak or interruption. | **P0** | Representative environment/data; observability; operator runbook | M | H1 | Agreed peak scenario, retry storms, restart/reload and restoration meet explicit error/latency/data-loss criteria; evidence is recorded and failed gates block launch. |
| `GAP-08` | Vietnamese receipt/e-invoice/tax operating decision — `NOT_FOUND` | 5/3/2 | Legal obligations cannot be inferred from competitor features or management reports. Launching without a qualified determination risks noncompliance; building a tax engine without evidence is worse. | **P0 launch gate; not necessarily a build** | Vietnamese legal/tax specialist; chosen invoice provider/process | S/M | H1 | Qualified written determination identifies applicable receipt/e-invoice/tax duties and the compliant external/manual/product boundary; no unsupported compliance claim remains. |
| `GAP-09` | Receipt and kitchen printing with fallback — `NOT_FOUND` | 4/5/4 | Customer proof and kitchen communication need a reliable physical/digital fallback. A browser KDS alone does not cover printer/device/network failure. | **P1** | Hardware choice; Catalog/Orders/Preparation; print adapter/outbox | L | H1 | Correct template routes to intended destination; duplicates are controlled; disconnect/retry/failure is visible; staff can use a tested fallback without losing audit truth. |
| `GAP-10` | Tables/areas and transfer/merge — `NOT_FOUND` | 4/5/4 | ~50 seats and ~80% dine-in make table identity and moves high-frequency. Manual table labels are a short-term workaround, not efficient steady operation. | **P1** | Service/Table policy; Orders; UI concurrency | L | H1 | Staff can see occupancy, bind/move/merge Orders without rewriting history, prevent conflicting occupancy and preserve actor/time evidence. Bill splitting remains separately deferred. |
| `GAP-11` | Kitchen exception, station and handoff loop — `PARTIALLY_IMPLEMENTED` | 4/4/4 | Item completion exists, but unavailable-item, remake, post-dispatch correction, station routing and served/handoff states are absent. Completion is not customer custody. | **P1** | Preparation, Orders cancellation, future Inventory, device/printer decisions | L/XL | H1/H2 | Each exception has an attributed state/reason and acknowledgement; routing/fallback matches the actual bar/kitchen layout; serving/handoff closes the operational loop without pretending to close the Order. |
| `GAP-12` | Ingredient inventory, recipes, receiving, stocktake and waste — `FOUNDATION_ONLY` | 5/5/5 | Without trustworthy stock/recipe facts, procurement, availability, loss control and margin remain manual/unavailable. Competitors are far ahead, but AFTER FOUR's 0/52 accepted costing baseline prevents fabricated automation. | **P1** | Physical recipe/BOM and packaging evidence; Inventory policy; Catalog/Orders/Preparation/Procurement | XL | H1/H2 | Approved units/conversions/recipes exist; receiving/movement/stocktake/waste are attributed; consumption timing/corrections are deterministic; low-stock and cost outputs expose missing evidence rather than defaulting. |
| `GAP-13` | Daily close and management reporting — `PLANNED_OR_AUTHORIZED` | 5/5/4 | Owner cannot reconcile sales, receipts, Refunds, expenses, cash, cancellations or exceptions from the current two-count dashboard. | **P1** | Cash Session, Orders/Payments/Refund, expenses; operating-day policy; later Inventory | L | H1 | Daily close distinguishes sales from cash flow, reconciles methods/cash Session/exceptions, preserves evidence, and shows unavailable COGS/profit when inputs are missing. |
| `GAP-14` | Durable Refund/reversal completion — `PARTIALLY_IMPLEMENTED` | 5/2/3 | Maker-checker evidence exists, but reload recovery and actual fund-return proof/provider behavior are incomplete. A recorded “execution” must not overstate money movement. | **P1** | Payments read model; chosen Payment methods/providers; MFA | M | H1 | Pending Refund reopens after reload; authorized approval/execution is method-specific; success/failure evidence matches actual fund movement; reconciliation and customer communication are explicit. |
| `GAP-15` | Rapid item availability / stockout control — `PARTIALLY_IMPLEMENTED` | 4/4/2 | Assortment exists, but staff need a bounded, fast way to stop selling an unavailable drink/ingredient without unsafe Catalog changes. | **P1** | Catalog/Identity; later Inventory; multi-device invalidation | M | H1 | Authorized staff can mark bounded availability with reason/expiry; every active POS/KDS observes it promptly; existing Orders remain historical; offline/stale behavior is explicit. |
| `GAP-16` | Backup, monitoring, alert ownership and incident rehearsal — `FOUNDATION_ONLY` | 5/2/3 | Health endpoints and documents do not establish RPO/RTO, alert response or POS data recovery. Operational truth must be recoverable. | **P1** | Hosting/DB provider; runbooks; on-call ownership; Production authorization | M/L | H1 | Backup/restore drill meets approved RPO/RTO; health/SLO/error alerts reach an accountable person; an incident exercise proves escalation and customer-safe fallback. |
| `GAP-17` | Customer Profile and purchase history — `PLANNED_OR_AUTHORIZED` | 3/3/4 | Required for the approved Production MVP and later service recovery/retention, but anonymous Orders are acceptable initially and privacy/authority details are material. | **P2** | Customer policy/legal/privacy; Orders pseudonymous reference; authorization | L | H2 | Phone admission, scope, privacy, history and anonymization follow approved rules; anonymous sale remains possible; no implicit merge. |
| `GAP-18` | Loyalty and Promotion foundation — `PLANNED_OR_AUTHORIZED` | 3/3/5 | Retention value is plausible, but formulas, allocation, stacking, reversal and authority remain undecided. Building before stable pricing/refunds/customer identity risks financial defects. | **P2** | `GAP-17`; Pricing; Orders; Refund; Owner decisions | XL | H2 | Ledger and benefit lifecycle reconcile to settled eligible value; cancellation/Refund reversal is deterministic; Promotion evidence is immutable and server-authoritative. |
| `GAP-19` | Attendance, scheduling and staff performance — mixed `NOT_FOUND` / `PLANNED_OR_AUTHORIZED` | 3/4/4 | Four Employees can use a manual rota initially; integrated shifts become valuable after cash/handovers and trustworthy Order facts exist. | **P2** | Workforce policy; Cash Sessions; reporting | L | H2 | Published shifts, changes and handovers are attributable; time facts support approved reports without turning the POS into an unverified payroll engine. |
| `GAP-20` | QR ordering / digital menu — `NOT_FOUND` | 2/2/4 | Adds convenience and channel capacity but is not needed to prove safe counter/table operations. It increases abuse, availability, customer identity and kitchen-load concerns. | **P3** | Stable Catalog/availability/Orders/Preparation; rate limits | L | H3 | Customer order is clearly pending/accepted, availability and price are authoritative, abuse is bounded, and kitchen dispatch follows the same Payment policy. |
| `GAP-21` | GrabFood/ShopeeFood/delivery — `NOT_FOUND` | 3/2/5 | Competitors are ahead, but channel fees, menu sync, stock, refunds and reconciliation add cross-system failure modes before core stability. | **P3** | Channel economics/Owner decision; Catalog/availability/Orders/Payments/Inventory | XL | H3 | Named-provider contract, menu/order state mapping, reconciliation, cancellation/refund and outage ownership are proven end-to-end. |
| `GAP-22` | Full offline-first selling/synchronization — `NOT_FOUND` | 3/1/5 | One initial POS Device lowers concurrency breadth; a full local ledger/conflict engine is costly. Short outages still need a tested manual fallback and recovery, but evidence does not justify a full offline platform now. | **P3 / defer** | Outage evidence; device/security model; all write contexts | XL | H3 | Reassess after measured outages; if approved, prove identity, sequence, price/stock/payment conflicts, deduplication and safe sync. |
| `GAP-23` | Public API/webhook ecosystem — `NOT_FOUND` | 2/1/5 | No current partner demand; publishing unstable internal contracts would create security/support debt. | **P3 / defer** | Stable domain contracts; partner need; auth/rate limits/versioning | XL | H3 | Build only against a named integration need with scoped credentials, versioning, replay/idempotency and support ownership. |
| `GAP-24` | Split tender / persistent partial Payment — `NOT_FOUND` | 2/2/5 | Useful in mature operations but explicitly Owner-deferred and dependent on allocation, rounding, cancellation, Refund, reporting and UX policy. | **REJECT for current horizon** | Explicit Owner reopening plus full policy closure | XL | H3 | No work until the deferral is explicitly reopened; acceptance must cover allocation/reversal/reconciliation, not only UI. |
| `GAP-25` | General ledger, tax engine and full payroll — `NOT_FOUND` | 2/2/5 | These are specialist systems outside current application scope. Competitor “financial/payroll” marketing is not a reason to build regulated engines. | **REJECT** | External accounting/payroll/e-invoice providers and qualified advice | XL | — | Integrate/export only when a named operational/legal requirement exists; never represent management reports as statutory accounting. |
| `GAP-26` | Advanced forecasting/AI alerts — `NOT_FOUND` | 1/1/4 | No trustworthy history or inventory facts yet; forecasts would create false precision. | **REJECT now / reconsider H3** | Stable reporting and sufficient clean history | L/XL | H3 | Reconsider only with a measurable decision use case, baseline accuracy and accountable action policy. |

### D.2 Why the P0/P1 priorities are justified

**P0** recommendations are bounded to launch truth and control, not competitor parity. `GAP-01` is needed to sell the approved menu without data edits. `GAP-02` prevents interrupted work from becoming duplicate or off-system Orders. `GAP-03` controls physical cash expected every day. `GAP-04` handles inevitable wrong/unavailable/failed items without corrupting Payment or Preparation truth. `GAP-05` operationalizes the planned majority Payment method while preserving the Owner's “alert is not proof” rule. `GAP-06` makes existing security requirements satisfiable by real business users. `GAP-07` tests the actual planned peak and recovery instead of asserting capacity. `GAP-08` is a qualified compliance decision gate; it does **not** recommend building a tax engine.

**P1** recommendations close high-frequency operations with short-term manual workarounds that should not become steady-state controls. They cover receipt/kitchen fallback, dine-in Table handling, kitchen exceptions/handoff, ingredient/cost control, daily close, durable Refunds, rapid stockout and exercised backup/monitoring. Inventory is P1 rather than P0 because a controlled manual stock process can support a bounded initial opening, but it must not be used to claim automated COGS or margin.

## Part E — Recommended roadmap

This is sequencing advice for a later Owner-approved roadmap. It creates no implementation tasks or authorization.

### E.1 First-Branch operational readiness (H1 gate)

1. **Close decisions and evidence first:** qualified receipt/e-invoice/tax determination; authorized launch price publication; target devices/printers; physical bar/kitchen/handoff layout; cash discrepancy/cancellation consequences bounded to H1.
2. **Make the current core resumable:** authoritative Draft, Payment review and Refund detail reads; restart/reload recovery; command replay and stale-version UX.
3. **Make money accountable:** business-user enrollment/MFA; operational Owner QR/manual observation; Cash Session open/count/handover/close; controlled pre-/post-prep cancellation and Refund execution evidence.
4. **Make service physically operable:** receipt/kitchen routing and fallback, rapid item availability, bounded Table identity/move/merge, kitchen exceptions and serving/handoff.
5. **Prove rather than assume readiness:** 40–60 Orders/hour scenario, device/network/service interruption, backup/restore, alert escalation and a full shift rehearsal with cash close. Final Operational Acceptance and Production Authorization remain separate Owner gates.

### E.2 Stabilization and operational controls (late H1 / H2)

1. Admit measured recipes, units, packaging and BUY inputs; then implement receiving, stock movement, stocktake, consumption, waste and low-stock on evidence-backed facts.
2. Deliver daily close and management reporting from authoritative Order/Payment/Cash/Refund/Expense facts; keep COGS/profit unavailable until inputs qualify.
3. Add station routing/capacity only after observing the actual bar/kitchen bottleneck; keep printer/KDS failure recovery explicit.
4. Extend operational audit and approvals to Cash, cancellation, Inventory deviations and shift handover; exercise incident and access-revocation procedures.

### E.3 Growth and customer retention (H2)

1. Implement the approved Customer profile/privacy/history boundary while retaining anonymous sales.
2. Decide and then implement Loyalty ledger semantics before Promotion breadth; prove Refund/cancellation reversals first.
3. Add scheduling/attendance and staff performance only from trustworthy shift/Order facts; integrate with, rather than recreate, specialist payroll.
4. Consider QR ordering after Catalog availability, kitchen load, Payment gating and abuse controls are stable.

### E.4 Multi-Branch and platform expansion (H3)

1. Prove second-Branch demand before Branch comparison, inter-Branch inventory transfer and centralized operational dashboards.
2. Add delivery marketplaces/payment integrations one named provider at a time with explicit menu, state, reconciliation and outage contracts.
3. Publish APIs/webhooks only for a named partner need; retain current internal API freedom meanwhile.
4. Reassess offline-first sync, advanced device management and forecasting from measured outages, operating history and multi-Branch complexity—not competitor marketing.

### E.5 Features explicitly not to build yet

- Partial/split tender: explicitly deferred; do not reopen through incidental UI work.
- A full accounting/general-ledger, Vietnamese tax or payroll engine: use qualified providers/integrations when requirements are known.
- Broad Promotion/campaign automation before Customer, pricing, Refund and benefit-reversal rules are decided.
- A general public API/webhook platform without a named consumer.
- Full offline-first distributed synchronization without outage evidence and a device/security policy.
- Forecasting/AI alerts before reliable reporting and inventory history.
- Enterprise-grade reservation, complex floor planning, loyalty tiers or multi-Brand customer discovery for the one-Branch H1 scope.
- Marketplace breadth before core cancellation, reconciliation, inventory and incident handling are stable.

## Part F — Risks, unknowns and decisions required

### F.1 Competitor unknowns

1. **POSVN identity/product:** exact proprietary software is unconfirmed. Owner/vendor must provide the product name, official product URL, edition and manual/demo access. Until then all POSVN capability claims remain `UNVERIFIED`.
2. **Subscription and device entitlement:** help-center presence does not prove a feature is included in the intended KiotViet/Sapo plan, device or Branch count. Obtain written entitlement/quotation before procurement.
3. **Reliability/security:** neither competitor's public material proves general idempotency, conflict handling, backup RPO/RTO, immutable audit, session security or monitoring SLA.
4. **Advanced kitchen behavior:** remake, post-dispatch correction, serving/handoff and printer retry/dead-letter semantics remain under-documented.
5. **Accounting/legal correctness:** reports, profit fields and e-invoice buttons do not establish Vietnamese legal, tax or accounting compliance.
6. **Offline behavior:** KiotViet evidence is operation-specific; the detailed Sapo offline guide is generic Sapo POS and cannot be assumed for Sapo FnB.

### F.2 AFTER FOUR unknowns / evidence limits

1. This was static/read-only inspection. No service was restarted; no application/database command, migration, seed, load test, browser run, printer test, network-failure rehearsal or restore drill was performed.
2. Existing E2E pass results are taken from the 2026-12-06 validation report, not rerun on the current dirty worktree.
3. Runtime/Production configuration, external provider credentials, actual launch Catalog data, target POS/kitchen hardware and physical workflow were not verified.
4. No accepted recipes/BOMs, purchase units, supplier quotes, packaging allocations or physical yield/waste evidence exist for the 52 priced combinations; runtime COGS/margin cannot be truthfully claimed.
5. The current source has stronger POS behavior than some older architecture/audit documents. A controlled current-state documentation reconciliation is needed, but this task did not modify those documents.
6. `IMPLEMENTED_END_TO_END` in this report means the bounded Development staff workflow evidenced in source/tests; it does not mean Production deployment, external integration, load capacity, First Branch approval or Final Operational Acceptance.

### F.3 Owner decisions / external dependencies before work

- Confirm which “POSVN” software product/edition should be compared.
- Resolve the bounded Price publication/tax/rounding/zero-price decisions needed for launch Catalog activation.
- Approve the smallest H1 cancellation/remake/refund/closure consequence matrix across Orders, Payments and Preparation; do not silently invent Inventory consequences.
- Select target receipt/kitchen devices and physical station/handoff flow.
- Confirm Cash discrepancy escalation/disposition details and the exact manual fallback during POS/service outage.
- Obtain qualified Vietnamese receipt/e-invoice/tax advice and choose the external/manual boundary.
- Supply/approve secure Owner bank QR handling and operator SOP without treating notifications as Payment proof.
- Admit physical recipe/BOM/unit/yield/waste/packaging/supplier evidence before authorizing automated Inventory or COGS.
- Separately authorize any future source, schema, test, dependency, service, database, Production or Git change.

### F.4 Assessment conclusion

The next product decision should not be “match KiotViet/Sapo feature count.” AFTER FOUR should preserve its stronger payment/dispatch invariants, idempotency, scope isolation and audit orientation, then fund the small set of daily operating controls that make those strengths usable by café staff. Competitor breadth is most persuasive for Tables, cash sessions, ingredient operations, daily close and channel convenience; it is not evidence that AFTER FOUR needs split tender, a public API, full offline sync, forecasting or regulated accounting engines now.

