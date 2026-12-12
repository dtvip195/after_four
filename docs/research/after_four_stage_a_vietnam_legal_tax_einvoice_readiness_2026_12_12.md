# AFTER FOUR — Stage A Vietnam Legal, Tax, and Electronic-Invoice Readiness

**Document status:** ACTIVE

**Research state:** `PRIMARY_SOURCE_RESEARCH_COMPLETE — BLOCKED_EXTERNAL_DECISION`

**As-of date:** 2026-12-12 (`Asia/Ho_Chi_Minh` for First Branch operations)

**Scope:** `LR-A01`; household-business registration, tax administration, accounting records, electronic invoices, point-of-sale invoice operations, and directly dependent food-safety opening evidence

**Authority boundary:** Research and professional-decision preparation only. This document is not legal, tax, or accounting advice; does not register a business; does not select an invoice provider; does not decide `CORE-OD-03` or `CORE-OD-04`; and grants no implementation, publication, opening, or Production authority.

## 1. Executive readiness matrix

| Gate | Verified state | Missing evidence or decision | Status |
|---|---|---|---|
| Seller form and registration | The Owner-confirmed plan is a Vietnamese household business (`Hộ kinh doanh`). Nghị định 168/2025/NĐ-CP, as amended, provides the household-business registration route. | No registered household business, named proprietor, registered name, registered address evidence, industry registration, tax identifier, or current certificate is in repository evidence. | `BLOCKED_OWNER_FACT` |
| Tax registration | Under Article 85 of Nghị định 168/2025/NĐ-CP, the household-business registration certificate is also its tax-registration certificate. | There is no certificate or tax-registration evidence to validate. | `BLOCKED_OWNER_FACT` |
| Tax method and filing | The 2026 household-business tax corpus is in force and includes Nghị định 68/2026/NĐ-CP as amended by Nghị định 141/2026/NĐ-CP and consolidated in 25/2026/VBHN-NĐ-BTC. | Actual seller identity, revenue forecast/actual revenue, activity classification, channels, method election, filing frequency, applicable rates, effective-period facts, and professional conclusion are absent. | `BLOCKED_EXTERNAL_DECISION` |
| Price tax treatment and rounding | VND is the accounting monetary unit. The repository intentionally leaves tax inclusion/display and transaction-rounding boundaries unresolved. | Qualified conclusions for `CORE-OD-03` and `CORE-OD-04`, followed by explicit Owner decisions, are absent. | `BLOCKED_EXTERNAL_DECISION` |
| Electronic-invoice obligation | The current e-invoice framework is Luật 108/2025/QH15, Nghị định 254/2026/NĐ-CP, and Thông tư 91/2026/TT-BTC. Direct-to-consumer food-service/restaurant activity is expressly within the cash-register e-invoice category in Article 6(1)(c) of Nghị định 254. | Applicability to the final registered activity, exact invoice type, registration route, transition, signing method, issuer account, operational procedure, and provider are not decided. | `BLOCKED_EXTERNAL_DECISION` |
| Invoice provider/process | The Tax Department publishes providers that meet Article 12(1) criteria under Thông tư 91/2026/TT-BTC. | No provider due diligence, price/SLA review, provider selection, contract, credentials, test account, or end-to-end rehearsal exists. | `BLOCKED_EXTERNAL_DECISION` |
| Statutory records | Accounting and tax sources require transaction evidence and prescribed household-business books; Accounting Law Article 41 supplies category-dependent retention periods. | The exact method-specific book set, responsible accountant/service, document map, retention classification, legal holds, and backup procedure are not accepted. | `BLOCKED_EXTERNAL_DECISION` |
| Food-service opening evidence | Food-safety law requires applicable operating conditions and, unless exempt, an eligibility certificate. The current 2026 transition must be checked. | Exact exemption/certificate classification, local competent authority, premises evidence, health/training evidence, and site inspection are absent. | `BLOCKED_EXTERNAL_DECISION` |
| AFTER FOUR technical capability | Canonical architecture explicitly defers tax-invoice entities/fields and endpoints pending legal validation and provider selection. | No approved provider contract or implementation specification exists; integration must not be built speculatively. | `BLOCKED_BY_DESIGN` |

**Stage A result for `LR-A01`: `BLOCKED_EXTERNAL_DECISION`.** Public-source research narrows the decision package, but it cannot replace the required Vietnamese professional determination or the Owner's missing seller/provider decisions. The First Branch must not be represented as legally, fiscally, or invoice-operationally ready.

## 2. Facts currently established for AFTER FOUR

The [Owner Decision Baseline](../architecture/after_four_owner_decision_baseline.md#first-branch-fact-and-planning-intake--owner-confirmed-2026-11-25-no-new-odb-allocation) records only the following relevant facts/plans:

- the intended seller form is a Vietnamese household business;
- it is not registered and the First Branch is not operating;
- the planned site is on Hai Bà Trưng, Hội An and is described as family premises;
- rent is paid to a family member under an oral arrangement without a written lease/agreement;
- the planned household-business name, proprietor, registration details, tax-registration details, further premises facts, and documents are deferred;
- intended customer receipts are cash and bank transfer to a separate business account, but no bank/account/QR/settlement evidence exists; and
- exact tax treatment/display (`CORE-OD-03`) and monetary precision/rounding (`CORE-OD-04`) remain Owner-deferred pending qualified input.

These are Owner-supplied plans, not registration, tax, title/lease, food-safety, invoice-provider, or operating evidence. They are insufficient to assign a tax method, rate, invoice type, or opening date.

## 3. Controlling official-source baseline

### 3.1 Business and tax registration

Nghị định [168/2025/NĐ-CP](https://vanban.chinhphu.vn/?classid=1&docid=214334&orggroupid=2&pageid=27160), effective 2025-07-01, is the registration baseline and was amended by [296/2026/NĐ-CP](https://vanban.chinhphu.vn/?classid=1&docid=218986&pageid=27160&typegroupid=4), effective 2026-07-23. The official Government full-text publication records that:

- Article 82 permits one individual or household members to register the household business and makes them liable with all their assets for its activity;
- Article 83 permits an eligible individual/household member to register only one household business nationwide and prohibits operating under the household-business name without registration;
- Article 85 makes the household-business registration certificate also the tax-registration certificate, while clarifying that it is not itself a licence for a conditional business activity;
- Article 89 requires continuing compliance with conditions for a conditional business activity;
- Article 94 permits in-person, postal, or online registration; and
- Article 99 routes formation to the commune-level business registration authority for the registered office. See the official Government [full text and household-business chapter](https://xaydungchinhsach.chinhphu.vn/toan-van-nghi-dinh-168-2025-nd-cp-ve-dang-ky-doanh-nghiep-119250702175708554.htm) and [formation procedure](https://xaydungchinhsach.chinhphu.vn/thu-tuc-hanh-chinh-trong-linh-vuc-thanh-lap-va-hoat-dong-cua-ho-kinh-doanh-119250708142514155.htm).

Implication: AFTER FOUR needs the actual proprietor/household-member decision, registered name, registered office and use evidence, activity codes, starting date, and registration result before an adviser can complete the seller-specific tax/invoice analysis. The oral family-premises arrangement is a fact for professional review; this report does not decide whether additional property/consent documents are legally necessary.

### 3.2 2026 tax administration and household-business tax corpus

The first Owner-supplied source is [Luật Quản lý thuế 108/2025/QH15](https://vanban.chinhphu.vn/?docid=216541&pageid=27160), issued 2025-12-10. Article 52 makes the law generally effective on 2026-07-01, while Article 13 and household-business/individual-business use of e-invoices under Article 26 took effect on 2026-01-01; the official [signed text, page 64](https://datafiles.chinhphu.vn/cpp/files/vbpq/2026/01/108-qh15.signed.pdf#page=64) also records the transition from Luật 38/2019/QH14.

For household-business tax policy and procedures, the current source chain includes:

- [Nghị định 68/2026/NĐ-CP](https://vanban.chinhphu.vn/?docid=217111&pageid=27160), effective 2026-03-05;
- [Nghị định 141/2026/NĐ-CP](https://vanban.chinhphu.vn/?docid=217960&pageid=27160), which amended Nghị định 68;
- the Ministry of Finance consolidated text [25/2026/VBHN-NĐ-BTC](https://vanban.chinhphu.vn/?classid=0&docid=219194&pageid=27160), issued 2026-08-13;
- [Thông tư 18/2026/TT-BTC](https://vanban.chinhphu.vn/?classid=1&docid=217174&orggroupid=4&pageid=27160), amended by [Thông tư 50/2026/TT-BTC](https://vanban.chinhphu.vn/?classid=1&docid=218092&orggroupid=4&pageid=27160), and consolidated in [24/2026/VBHN-TT-BTC](https://vanban.chinhphu.vn/?docid=219107&pageid=27160); and
- [Thông tư 152/2025/TT-BTC](https://vanban.chinhphu.vn/?docid=216533&orggroupid=4&pageid=27160), effective 2026-01-01, for household-business accounting.

The Tax Department's official summary of consolidated text 25 states that annual revenue up to VND 1 billion is outside VAT and resident individual-business PIT under the cited regime; above VND 1 billion, tax obligations arise, and the method changes with facts and revenue bands. See the Tax Department summaries from [Điện Biên](https://dienbien.gdt.gov.vn/wps/portal/!ut/p/z0/JcrRCoIwFIDhp_FynKPTbV4WRShJUBB6bmLTYSuZibN6_IQu_osPfiCogbx-u14HN3o9rG5I3DDNi6O6Xk7lbiux2J-rjTzkCVYCSqB-GM1_dY9pog1QO_pgvwHqzllv1iKcXbARevuZI2yXNtyXlYYrmXIpWcKlYmmmEpYjZkxolQnT8VjFAl5Pan6XHH0n/) and [Sơn La](https://sonla.gdt.gov.vn/wps/portal/!ut/p/z0/JcrRCoIwFADQr_Fx3Ls5dT4aRShJUBC6l5hr2Eq2ZLP6_IQeDxyQ0IF06m1HFa13alrdy_yKvKwP4nI-NttNgfXu1FbFvmTY5tCAHCc__Kt9zLOsQGrvovlG6IJ3k0ow2GgSdOYTEtSLjvdlZSoGzlKBhGUaCc9oToQSlCA1imaFSDm7wesp-x-sON-E/).

This does **not** determine AFTER FOUR's result. The adviser must use the final registered seller, actual/forecast revenue, activities and channels, effective dates, and any subsequent instrument. Earlier 2026 guidance using a VND 500 million threshold was changed; it must not be copied into operating rules. The Government was also consulting on a further draft amendment beginning 2026-12-01; an [official draft page](https://vanban.chinhphu.vn/?pageid=30187&title=du-thao-nghi-dinh-sua-doi-bo-sung-mot-so-dieu-cua-nghi-dinh-so-320-2025-nd-cp-quy-dinh-chi-tiet-&vbid=7970) is not enacted law and is a launch-date recheck item, not a current control.

The Tax Department has answered that restaurant household-business activity is treated as food-service activity for percentage-on-revenue examples, but the answer is fact-specific. It cannot establish AFTER FOUR's rate or method without qualified review of the registered activities, revenue band, transaction mix, and current law. See the official [Đà Nẵng Tax Department Q&A](https://danang.gdt.gov.vn/wps/portal/!ut/p/z0/JcrRCoIwFADQr_Fx3KuTkY8FQUZgoYbel7jbnKxkSxrR5xf0eOAAwQAU-O1nTj4GXn4eSd2wrOrT5to2u_Nhj3Xfya67tLLpJRyB5iXqf_X3daUtkIkhTZ8Eg-XAYc7w5dOUoeM1Q-bcOFVIoawpROl4ElpLFNparCqHhc0tPB80fgHDmUsj/).

### 3.3 Electronic invoices and cash-register invoices

The second Owner-supplied source is [Nghị định 254/2026/NĐ-CP](https://vanban.chinhphu.vn/?classid=1&docid=218689&orggroupid=2&pageid=27160), issued 2026-06-30 and effective 2026-07-01. It implements Luật 108 for e-invoices/e-documents. [Thông tư 91/2026/TT-BTC](https://vanban.chinhphu.vn/?classid=1&docid=219006&orggroupid=4&pageid=27160) is the same-date implementing circular and is also effective 2026-07-01.

Relevant provisions of Nghị định 254 include:

- Article 6(1)(a): organizations and household/individual businesses generally use coded e-invoices, subject to the alternatives in Article 6(1)(b)-(c).
- Article 6(1)(c): economic organizations and household/individual businesses with direct-to-consumer activity in listed sectors including food service and restaurants use cash-register e-invoices. If an operator in those activities has already registered the Article 6(1)(a) or (b) path, the decree says it is not required to register the cash-register form. The Tax Department-hosted [official signed text, page 8](https://web.gdt.gov.vn/wps/wcm/connect/3bf75d42-c2df-4f5f-a8b7-1a4770a06367/254_2026_ND-CP_30062026-signed.pdf?CACHEID=ROOTWORKSPACE3bf75d42-c2df-4f5f-a8b7-1a4770a06367&MOD=AJPERES#page=8) contains the full rule.
- Article 6(1)(d): household/individual businesses with annual revenue above VND 1 billion, or sales of assets subject to ownership/use registration, must apply coded e-invoices or cash-register e-invoices connected to the tax authority.
- Article 9: for goods, issue time is transfer of ownership/use; for services, it is completion, or receipt where payment occurs before/during the service, subject to stated exceptions. See the official [signed text, page 16](https://web.gdt.gov.vn/wps/wcm/connect/3bf75d42-c2df-4f5f-a8b7-1a4770a06367/254_2026_ND-CP_30062026-signed.pdf?CACHEID=ROOTWORKSPACE3bf75d42-c2df-4f5f-a8b7-1a4770a06367&MOD=AJPERES#page=16).
- The decree requires the seller to retain transaction-level data sufficiently for retrieval, reconciliation, and provision to competent authorities in the specified cases; see the official [signed text, page 21](https://web.gdt.gov.vn/wps/wcm/connect/3bf75d42-c2df-4f5f-a8b7-1a4770a06367/254_2026_ND-CP_30062026-signed.pdf?CACHEID=ROOTWORKSPACE3bf75d42-c2df-4f5f-a8b7-1a4770a06367&MOD=AJPERES#page=21).

The cafe's mixed sale/service characterization, exact issuance moment, whether every direct consumer transaction or a legally permitted route applies, buyer-information handling, night-hours exception, signing, data transmission, and correction sequence require an article-level professional/provider determination. AFTER FOUR must not infer these from the POS's internal `Order` or `Payment` state names.

For substantive invoice errors, the current Tax Department procedure implementing Thông tư 91 permits correction or replacement under the specified cases and requires the tax-system notice flow; see the official [procedure for erroneous e-invoices](https://web.gdt.gov.vn/wps/portal/!ut/p/z0/JcrLDoIwFATQX3HTZdOLQCtLwsIHMdEFBLoht-VRlBSJxfj5Am4mcybDJCuYtPjpO3T9aHFYXEpeJfc0ydMc4HiKBJyvWXjL9jHEsGcXJrthVP9r_5gmGTOpR-uar2NFV7vdBusIvLFaTEBr54wmsKYx277WSs_ambkh4B2EJ-qQ01q1AQ1QaYrQIOWtDxii4r6I2Ospyx9tjNgf/). Technical design must therefore preserve original/correction lineage and never rewrite an issued invoice in place.

### 3.4 Provider/issuance mechanism

Cục Thuế publishes organizations that meet the solution-provider criteria in Article 12(1) of Thông tư 91. Examples of official current publication records include [Thông báo 888/TB-CT dated 2026-10-05](https://gdt.gov.vn/wps/portal/!ut/p/z0/jY7LasMwEEV_pVl4KTQyei5LsklDoIXGJNoYPWzJrZEaorT9_MjJvnRzZ85lYA7W-Ih1Mt9TMGXKycyVT5r367fdutt1APLwuoHtfi-6w3YD8C7wC9ZhzvZxOn2cz_oZa5dTGX4LPgZfnu6QSgMX01duwLlSomtgyRjv_bL2Lk7uWns6EM6ACeQFHRGlTCHlgSFvuRk8JUQRs_z9W-zfOnWm4efy8Ig5BWtyAy20vKaUVvnRIw5ji6j1gJThAilGrGyFIJID_vrUls1hdQNbHPr1/) and [Thông báo 1004/TB-CT dated 2026-11-11](https://hanoi.gdt.gov.vn/wps/wcm/connect/6cb693ec-6fa9-470c-8e8a-0f2d8406189d/THONG%2BBAO%2BSO%2B1004.pdf?CACHEID=ROOTWORKSPACE6cb693ec-6fa9-470c-8e8a-0f2d8406189d&MOD=AJPERES#page=1).

Being listed is a regulatory-screening input, not a provider-selection decision or proof that a product fits AFTER FOUR. The minimum procurement evaluation is:

1. current presence on the official list and the exact approved service category;
2. support for the selected household-business and cash-register/coded-invoice route;
3. tax-authority registration assistance and a non-Production test environment;
4. Vietnamese F&B/POS transaction, correction/replacement, refund, and outage procedures;
5. stable API or approved manual process, idempotency, status retrieval, reconciliation/export, and original-to-correction lineage;
6. service availability, incident support, recovery, data export/return, retention, and exit portability;
7. personal-data and credential handling, access logs, sub-processors, breach/incident duties, and least-privilege credentials;
8. total price, contract duration, invoice volume, overage, implementation, support, and termination cost; and
9. a witnessed rehearsal covering sale, buyer request, failure-before/after acceptance, duplicate retry, correction/replacement, offline/provider outage, and authoritative reconciliation.

**Recommended mechanism, pending professional and Owner selection:** use one provider/process from the current official list that supports the finally selected invoice route. Do not build a statutory invoice engine inside AFTER FOUR and do not select a provider solely from this research.

### 3.5 Accounting and record retention

[Thông tư 152/2025/TT-BTC](https://vanban.chinhphu.vn/?docid=216533&orggroupid=4&pageid=27160) requires household businesses to use the applicable prescribed accounting documents/books. The Tax Department explains that the exact book set depends on revenue/method; official examples distinguish a revenue book from the four-book set for the taxable-income method. See the official [Tax Department accounting Q&A](https://web.gdt.gov.vn/wps/portal/!ut/p/z0/JcpBD4IgGIDhv8LFI-OzUPHYOjRcrkNbUy4NAdFQyGKtn5_V7X22lwjSEOHla7QyjsHLaXUr8ivQkh_Z5XzaZjUFnu6hqjlLD5ySigg7he6_jrdlETsiVPDRvCNprI7oBx8TeMrr6gTU7BIYtPumnJGX3qIhoPgIaHA6gT6DnhVZgamEElPTd1jmmwIbxZQqtVHUdOTuRPsBpWoaAg!!/).

Article 41 of [Luật Kế toán 88/2015/QH13](https://vanban.chinhphu.vn/?docid=183198&pageid=27160) requires safe preservation, transfer to archive within 12 months of year/work completion, and category-specific retention: at least five years for management/operational accounting documents not directly used to record books/prepare financial statements; at least ten years for documents directly used for accounting books/financial statements, books, and annual statements; and permanent retention for historically/economically important records. See the official [Article 41 text](https://vbpl.vn/FileData/TW/Lists/vbpq/Attachments/95924/VanBanGoc_88.2015.QH13.pdf#page=20).

These periods are not permission to delete an AFTER FOUR record automatically. A qualified reviewer must map each invoice, provider response, transaction detail, Order/Payment record, correction, accounting document/book, filing, bank/cash proof, audit event, and food-safety/supplier record to the controlling category and any longer rule/legal hold. Until an accepted schedule exists, cleanup of financial/invoice evidence must fail closed.

### 3.6 Food-service operating gate

Article 34 of [Luật An toàn thực phẩm 55/2010/QH12](https://vanban.chinhphu.vn/?classid=1&docid=96032&pageid=27160&typegroupid=3) requires an eligible facility to meet applicable food-safety conditions and have the food-business activity registered; Government rules define exemptions. Articles 36-37 describe the certificate file/process and three-year validity. See the official [Article 34](https://vbpl.vn/FileData/TW/Lists/vbpq/Attachments/25495/VanBanGoc_55_2010_QH12.pdf#page=19) and [Articles 36-37](https://vbpl.vn/FileData/TW/Lists/vbpq/Attachments/25495/VanBanGoc_55_2010_QH12.pdf#page=20).

[Nghị định 15/2018/NĐ-CP](https://vanban.chinhphu.vn/?docid=192829&pageid=27160) remains important to the exemption/implementation analysis. The 2026 source state is transitional: [Nghị quyết 15/2026/NQ-CP](https://vanban.chinhphu.vn/?classid=1&docid=217667&orggroupid=2&pageid=27160), effective 2026-04-06, suspended [Nghị định 46/2026/NĐ-CP](https://vanban.chinhphu.vn/?docid=216827&pageid=27160&typegroupid=4) and maintained Nghị định 15 during the stated period. A professional/local-authority review must identify the current controlling text and competent authority at the actual opening date.

Regardless of certificate classification, the Food Safety Law imposes operating and traceability duties; the official text requires food businesses to check origin/labels, retain food records, support traceability, stop unsafe food, and report/cooperate on incidents. See the official [business-duty text](https://vanban.chinhphu.vn/default.aspx?docid=96032&pageid=27160).

## 4. Qualified professional decision package

### 4.1 Facts/documents the Owner must resume and supply

The following are genuinely missing; public research cannot substitute for them:

1. intended proprietor and whether the registration is by one individual or household members;
2. proposed registered name, registered address, proof/consent/right to use the site, and whether a written family premises/rent arrangement will exist;
3. exact registered activities and any takeaway/delivery/online channels;
4. intended opening date and forecast monthly/annual revenue, plus expected transaction count and average ticket;
5. actual menu/product classifications and whether listed prices are intended tax-inclusive or tax-exclusive;
6. bank-account/QR ownership and seller/payment-flow facts;
7. staffing and whether payroll/withholding/social-insurance questions enter opening scope;
8. planned accounting method/service provider and available source-document practices;
9. food preparation, water, storage, supplier/traceability, packaging, premises, and staff health/training evidence; and
10. desired invoice delivery/customer-information experience and outage/manual fallback constraints.

The Owner Decision Baseline says the named proprietor, registration/tax facts, and further premises facts were deferred and must not be requested again until the Owner resumes them. Consequently this package is ready, but cannot be completed or issued as if those facts existed.

### 4.2 Questions for a qualified Vietnamese adviser

The written opinion must answer, with article-level citations, effective dates, amendments/transitions, and explicit facts relied on:

1. Is the intended household-business form and proposed registration file appropriate for the actual site, participants, activities, and channels?
2. Which registrations, licences/certificates, notifications, and local procedures must be complete before opening, including food-safety treatment and premises evidence?
3. What tax-registration result follows from registration, and what other electronic tax-account/access setup is needed?
4. Which VAT/PIT method, revenue band, rates, filing periods, first-return deadlines, year-end/transition rules, and account/wallet notifications apply?
5. How must mixed products/services, takeaway/dine-in, discounts, free items, service charges, refunds, returns, voids, tips, and bank/cash payments be classified?
6. Are displayed prices tax-inclusive or tax-exclusive; what invoice disclosure is required; and what computation precision, rounding boundary, aggregation, residual, and correction rules close `CORE-OD-03/04`?
7. Which e-invoice route applies, at what revenue/activity/date thresholds, and may/should AFTER FOUR use the cash-register route under Article 6(1)(c)?
8. What is the invoice issuance moment for the cafe's actual order/payment/handover flow, including advance payment, cancellation, refund, error, replacement, night hours, and provider outage?
9. What buyer data is required or optional, how should consumer refusal/no-data cases be represented, and how is personal data minimized?
10. What source documents and exact S1/S2 book set must be maintained, by whom, in what form, and with what filing/reconciliation cadence?
11. What retention category and period applies to every invoice, correction, tax filing, book, provider response, transaction detail, payment proof, supplier/food-safety record, and system audit record?
12. Which provider service category and test/acceptance evidence are sufficient, and which process remains valid during Internet/provider/printer failure?
13. Which facts must be rechecked immediately before opening because the law or implementation guidance changed after the opinion's issue date?

### 4.3 Required signed output

Accept a professional determination only if it identifies the adviser/firm and qualifications, scope and reliance limitations, issue/as-of date, exact seller and site facts, controlling sources and transitions, conclusions per question above, worked transaction/invoice examples, unresolved assumptions, and actions reserved to the Owner. The dormant [Qualified Professional Review RFQ](../architecture/after_four_qualified_professional_review_rfq.md) supplies the repository's existing competence, independence, disclosure, and deliverable criteria; activating it still requires separate Owner authority.

## 5. Operational procedure after qualified determination

No step below is authorized by this research alone. The safe sequence is:

1. Owner resumes and confirms the missing seller/site/revenue facts.
2. Owner separately authorizes engagement of a qualified Vietnamese tax/accounting professional and controlled disclosure.
3. Professional issues the fact-specific written determination.
4. Owner records `CORE-OD-03`, `CORE-OD-04`, the opening compliance checklist, and the selected invoice route.
5. Owner selects a provider/process after official-list verification and commercial/security/operational due diligence.
6. Complete household-business, tax, food-safety, and e-invoice registrations through the competent authorities/provider.
7. Configure a non-Production provider environment and rehearse the accepted invoice/correction/outage procedures.
8. Only then authorize the minimum provider-specific AFTER FOUR integration, if a software integration is still needed.
9. Reconcile each accepted invoice to the authoritative Order/Payment facts without changing either domain's financial history.
10. Obtain Owner acceptance of the complete registration/provider/rehearsal evidence before first live sale.

## 6. AFTER FOUR technical boundary and future requirements

Current repository architecture is correctly fail-closed:

- the [Business Domain Model](../architecture/after_four_business_domain_model.md#12-other-operational-domains) marks tax-invoice fields, numbering, issuance/correction, provider, and retention as `LEGAL_VALIDATION`;
- the [Data Dictionary](../architecture/after_four_data_dictionary.md#13-deferred-dictionary-items) defers tax-invoice entities/fields pending legal validation and provider selection; and
- the [API Contract](../architecture/after_four_api_contract.md#gaps-carried-forward-not-silently-solved) states that tax-invoice endpoints are absent pending legal validation.

Once decisions exist, the minimum technical specification should preserve these boundaries:

- Billing/invoice integration consumes immutable authoritative Order/Payment snapshots; it does not recalculate or own Order settlement;
- one provider-specific adapter or approved manual handoff, not a generic tax engine;
- idempotent issuance with an authoritative provider-status lookup after unknown outcomes;
- immutable local references to invoice type, number/symbol, seller, branch/location, provider ID, issue timestamp, transaction snapshot/hash, amount/tax presentation, and status;
- explicit original/adjustment/replacement lineage with no in-place rewrite of issued evidence;
- durable retry/outbox only if the selected provider/API and accepted failure model require it;
- least-privilege credentials, secrets outside source, safe logs, access auditing, and no unnecessary buyer data;
- transaction-level reconciliation/export and evidence retention under the accepted schedule; and
- a bounded manual fallback that never fabricates an invoice, number, provider acceptance, tax result, or historical approval.

This work must remain unimplemented until the professional conclusion, Owner decisions, and provider contract define the real interface.

## 7. Decision and dependency register

| ID | Required decision/evidence | Owner / external owner | Current result |
|---|---|---|---|
| `LR-A01-D01` | Resume actual household-business proprietor/name/site/registration facts | Owner | `BLOCKED_OWNER_FACT` |
| `LR-A01-D02` | Written Vietnam tax/accounting/invoice/food-safety determination | Qualified Vietnamese professional | `BLOCKED_EXTERNAL_DECISION` |
| `CORE-OD-03` | Tax treatment and price/invoice display | Owner after professional input | `OWNER_DEFERRED` |
| `CORE-OD-04` | Precision, rounding, aggregation, residual, correction | Owner after professional input | `OWNER_DEFERRED` |
| `LR-A01-D03` | Food-safety certificate/exemption and opening evidence for actual premises | Qualified/local competent authority + Owner | `BLOCKED_EXTERNAL_DECISION` |
| `LR-A01-D04` | Invoice route and provider/process | Owner after professional/provider due diligence | `BLOCKED_EXTERNAL_DECISION` |
| `LR-A01-D05` | Provider credentials, registration acceptance, and witnessed non-Production rehearsal | Selected provider + Owner | `NOT_STARTED` |
| `LR-A01-D06` | Provider-specific technical implementation authority, if needed | Owner | `NOT_AUTHORIZED` |

## 8. Research limitations and launch conclusion

- Source checking used official Government, National Legal Database, Ministry of Finance/Tax Department, and business-registration publications. No vendor marketing source controls a finding.
- Public sources establish rules and effective dates, but not the missing AFTER FOUR facts or a professional application of those rules.
- The 2026 corpus changed during the year and a further draft was open in December. The professional must perform a fresh current-law check at engagement and immediately before opening.
- No authority, adviser, provider, supplier, or installer was contacted. No account, registration, filing, invoice, payment, purchase, or Production action occurred.
- No general ledger, tax engine, accounting system, or invoice integration is authorized or proposed for immediate implementation.

**Final legal/tax/e-invoice readiness status: `BLOCKED_EXTERNAL_DECISION`.**
