# AFTER FOUR Stage E — Vietnam Privacy and Consumer-Communication Legal Research

**Document status:** ACTIVE

**Research date:** 2026-12-13 (Asia/Tokyo)

**Scope:** Customer/CRM, Loyalty, cross-Branch Customer access, customer communications, processors and external providers.

**Authority:** Research support for Owner-delegated Stage E implementation; not legal certification.

## 1. Executive position

Vietnam's dedicated Personal Data Protection Law, Law No. 91/2025/QH15, took effect on 2026-01-01. Decree No. 356/2025/NĐ-CP, which details implementation, took effect on the same date. The official Ministry of Public Security (MPS) summary confirms that the law applies to Vietnamese organizations and individuals, foreign organizations and individuals in Vietnam, and foreign parties directly involved in processing data of Vietnamese citizens and covered persons. It also confirms rights to know, consent or refuse, withdraw consent, access, correct, request provision/deletion/restriction, object, complain, litigate and seek compensation. [Law 91/2025/QH15 metadata and effective date](https://vanban.chinhphu.vn/?docid=214590&pageid=27160&typegroupid=3), [MPS effective-law and data-subject-rights summary](https://www.mps.gov.vn/bai-viet/luat-bao-ve-du-lieu-ca-nhan-chinh-thuc-co-hieu-luc-thi-hanh-tu-ngay-01-01-2026-1767186124), [Decree 356/2025/NĐ-CP metadata](https://vanban.chinhphu.vn/?docid=216387&pageid=27160).

For Stage E, Customer registration must therefore remain optional, collection must be purpose-bound and minimal, marketing consent must be separate from a purchase or Loyalty account, consent evidence must be immutable/auditable, and Customer-rights requests need an operational workflow. Cross-Branch use inside the same Brand is not a blanket permission: it still needs a disclosed purpose, least-privilege access and auditable use. External processors and any foreign hosting/provider require a separate compliance review before activation.

This note is a technical/legal issue-spotting package, not qualified Vietnamese legal advice. A Vietnamese lawyer or appropriately qualified compliance professional must confirm legal bases, notices, retention periods, business-size exemptions, impact-assessment filings, cross-border processing and incident-notification duties before real Customer data or communications are activated.

## 2. Current and upcoming instruments

| Instrument | Status at 2026-12-13 | Stage E relevance |
|---|---|---|
| Law 91/2025/QH15 on Personal Data Protection | Effective 2026-01-01 | Primary rights, consent, transfer, processing and enforcement framework. [Official law record](https://vanban.chinhphu.vn/?docid=214590&pageid=27160&typegroupid=3) |
| Decree 356/2025/NĐ-CP | Effective 2026-01-01 | Rights-request deadlines, consent mechanics, security, personnel, processor/cloud obligations, impact assessments and filing/update requirements. [Official decree record](https://vanban.chinhphu.vn/?docid=216387&pageid=27160) |
| Decree 330/2026/NĐ-CP | Effective 2026-08-19 | Administrative sanctions, including invalid consent, default opt-in, missing consent logs, excessive processing and continued processing after restriction. [Government explanation](https://xaydungchinhsach.chinhphu.vn/phat-nang-hanh-vi-xu-ly-du-lieu-ca-nhan-thu-thap-khi-chua-co-su-dong-y-cua-chu-the-du-lieu-ca-nhan-119260822180409203.htm) |
| Consumer Protection Law 19/2023/QH15 | Effective 2024-07-01 | Customer-information security and consumer incident duties. [Official law record](https://vanban.chinhphu.vn/?classid=1&docid=208363&pageid=27160) |
| Decree 91/2020/NĐ-CP on spam/advertising calls, email and messages | Operational in 2026; MPS still administers name-identifier procedures under it | Prior opt-in, Do-Not-Advertise checks, sender identity and opt-out controls for communications. [MPS 2026 implementation answer](https://mps.gov.vn/hoi-dap/chi-tiet-cau-hoi/23435679-8d3a-4aaa-a0df-76d95d29f78a?page=%2F), [official regulatory summary](https://cspl.mic.gov.vn/Pages/TinTuc/tinchitiet.aspx?tintucid=138202) |
| Law 27/2026/QH16 amending four commercial/consumer laws | Promulgated 2026-11-13; effective 2027-07-01 | Transition item. Official legislative materials emphasize separating contract-necessary data from advertising/personalization and protecting withdrawal and voluntary choice. It is not yet the operative rule on the research date. [Government promulgation and effective date](https://xaydungchinhsach.chinhphu.vn/cong-bo-lenh-cua-chu-tich-nuoc-ve-10-luat-linh-vuc-kinh-te-tai-chinh-dau-tu-119261212055150687.htm), [National Assembly policy explanation](https://quochoi.vn/tintuc/Pages/tin-hoat-dong-cua-quoc-hoi.aspx?ItemID=102275) |

## 3. Purpose limitation and data minimization

MPS guidance describes Customer names, phone numbers, delivery addresses, email, transaction history, images, location and financial-account information as potentially protected personal data. Processing must have a legal basis, stay within the stated purpose and scope, and remain protected throughout processing. The same guidance warns against collecting excessive information, continuing retention after the purpose has ended, using phone numbers for advertising without satisfying legal conditions, sharing Customer lists for an incompatible purpose, or allowing Staff to copy data outside controlled systems. [MPS Customer-data compliance guidance](https://mps.gov.vn/chinh-sach-phap-luat/bai-viet/canh-giac-nguy-co-vi-pham-phap-luat-trong-bao-ve-du-lieu-ca-nhan-khach-hang-1787901431), [MPS purpose-and-scope guidance](https://mps.gov.vn/bai-viet/khuyen-cao-doanh-nghiep-chu-dong-trong-bao-ve-bi-mat-kinh-doanh-bi-mat-cong-nghe-va-tai-san-tri-tue-1791963920).

Stage E technical position:

- Collect only display name plus a normalized phone or email when the Customer voluntarily chooses identification; do not require both.
- Do not collect identity-card images, date of birth, home address, payment credentials, health, precise location or biometrics for ordinary café CRM/Loyalty.
- Keep guest checkout fully valid and do not coerce Customer registration.
- Declare separate purposes for transaction association, Loyalty operation, service communication and marketing.
- Do not expose Customer contact data in URLs, analytics, printer output, operational logs or broad list views.
- Require a reason and audit record for staff access to detailed purchase history, notes, export, correction, merge or anonymization.

## 4. Consent and legal basis

The current law recognizes non-consent processing in limited cases, including performance of the data subject's agreement, urgent protection of lawful interests, state functions and other cases established by law. Parties relying on a non-consent case must still establish process, responsibility, safeguards, risk assessment and a complaint mechanism. [Government summary of Law 91 Article 19 cases](https://xaydungchinhsach.chinhphu.vn/cac-truong-hop-xu-ly-du-lieu-ca-nhan-khong-can-su-dong-y-cua-chu-the-du-lieu-119250725163811636.htm).

Consent, where used, must be voluntary, informed, clear, specific and separately selectable for each purpose. Decree 330 sanctions default consent, ambiguous instructions, treating silence as consent, failing to identify the data/purpose/controller, failing to let the person choose per purpose, and failing to retain provable consent logs. [Government explanation of Decree 330 consent sanctions](https://xaydungchinhsach.chinhphu.vn/phat-nang-hanh-vi-xu-ly-du-lieu-ca-nhan-thu-thap-khi-chua-co-su-dong-y-cua-chu-the-du-lieu-ca-nhan-119260822180409203.htm).

Stage E technical position:

- Record the processing purpose, notice version, channel, affirmative action, actor/source and timestamp in an append-only consent event.
- Default all optional communications to off.
- Separate service communications from marketing preferences by channel.
- Make withdrawal as accessible as opt-in and stop further optional processing after withdrawal.
- Never infer marketing consent from an Order, phone-number entry, Customer creation or Loyalty participation.
- Treat the “agreement performance” basis as a legal-review question per workflow; do not label every CRM feature as contract-necessary.

## 5. Customer rights and operational deadlines

Law 91 rights include knowledge, consent/refusal/withdrawal, access, correction, provision, deletion, restriction, objection and remedies. MPS guidance applying Decree 356 states that systems should support an initial response within two working days, stopping processing or correcting data within 15 days, and deleting data within 20 days where the request is valid. [MPS law-rights summary](https://www.mps.gov.vn/bai-viet/luat-bao-ve-du-lieu-ca-nhan-chinh-thuc-co-hieu-luc-thi-hanh-tu-ngay-01-01-2026-1767186124), [MPS Decree 356 deadlines](https://mps.gov.vn/chinh-sach-phap-luat/bai-viet/canh-giac-nguy-co-vi-pham-phap-luat-trong-bao-ve-du-lieu-ca-nhan-khach-hang-1787901431).

Stage E should implement a request case, not an immediate destructive button:

1. Receive and timestamp the request without exposing data to an unverified requester.
2. Verify authority proportionately and record the verification method without copying unnecessary identity documents.
3. Classify access, correction, restriction, objection, withdrawal, export or deletion/anonymization.
4. Calculate the applicable deadline and surface overdue risk.
5. Preserve financial, Order, Payment, Refund, Loyalty and audit evidence required by law or legitimate dispute/audit needs while removing unnecessary profile identifiers where legally permitted.
6. Record the decision, legal/retention reason, affected fields and completion evidence.

Qualified counsel must confirm how the 2/15/20-day rules apply to each request and which transactional/audit records must remain identifiable or may be pseudonymized.

## 6. Retention, deletion and anonymization

The legal framework requires purpose-appropriate retention and provides deletion rights subject to legal exceptions. The official Data Law guidance also requires a defined deletion/destruction process and records of deletion activity. [Government full text and retention/deletion discussion for Decree 13](https://xaydungchinhsach.chinhphu.vn/toan-van-nghi-dinh-13-2023-nd-cp-bao-ve-du-lieu-ca-nhan-119230516104357809.htm), [MPS Data Law deletion-process guidance](https://mps.gov.vn/hoi-dap/chi-tiet-cau-hoi/8b6f68c4-6e2b-4887-8aa1-99c6e461d225?page=%2F).

Stage E should therefore:

- Store a policy code and next-review timestamp rather than inventing an unverified universal retention period.
- Preserve immutable transactional and Loyalty evidence but separate mutable/contact profile data from financial history.
- Support approved anonymization that replaces Customer contact/profile fields while retaining non-identifying transaction, refund, ledger and audit facts.
- Never delete or rewrite Orders, Payments, Refunds or Loyalty ledger movements to satisfy a profile request.
- Make anonymization/correction a privileged, attributable workflow with dry-run impact, optimistic locking and fail-closed conflicts.
- Block re-identification through Customer notes, exports, logs and merge aliases.

The actual retention schedule, tax/accounting retention interaction and anonymization sufficiency require qualified Vietnamese legal and accounting review.

## 7. Security, access logging and incidents

MPS guidance calls for role-appropriate access, encryption or de-identification in storage and transit, monitoring for abnormal access, annual security/compliance review and processor/cloud agreements. Decree 330 sanctions processing beyond the necessary scope and continued processing after a valid restriction. [MPS Decree 356 control guidance](https://mps.gov.vn/chinh-sach-phap-luat/bai-viet/canh-giac-nguy-co-vi-pham-phap-luat-trong-bao-ve-du-lieu-ca-nhan-khach-hang-1787901431), [MPS Decree 330 purpose/minimization enforcement](https://mps.gov.vn/chinh-sach-phap-luat/bai-viet/su-dung-internet-trong-doanh-nghiep-canh-bao-nguy-co-vi-pham-phap-luat-va-trach-nhiem-phap-ly-1794792413).

Two incident clocks may apply. MPS states that Consumer Protection Law Article 19 can require notification to the competent authority within 24 hours after detecting an information-system attack that creates Customer-information security risk, while Personal Data Protection Law Article 23 can require notification within 72 hours after detecting a violation capable of harming life, health, honor, dignity or property. If both apply, the 72-hour period does not delay the 24-hour duty. [MPS dual-notification guidance](https://mps.gov.vn/bai-viet/canh-bao-nguy-co-vi-pham-phap-luat-ve-an-ninh-mang-doi-voi-doanh-nghiep-ho-kinh-doanh-trong-qua-trinh-chuyen-doi-so-1785806444).

Stage E technical position:

- Audit Customer profile, detailed history, consent, merge, export, rights-request and anonymization access.
- Redact contact details and secrets from logs and error payloads.
- Apply Brand/Branch/capability scopes on the server; never rely on hidden UI controls.
- Use immutable append-only evidence for consent, Loyalty and privacy-case actions.
- Start an incident decision clock at detection, with the stricter 24-hour operational escalation target.
- Preserve evidence and legal holds; do not run automatic destructive remediation.
- Include affected purpose, data classes, Customer population, processors, containment and notification status in incident evidence.

Counsel must determine whether a specific incident triggers either statutory clock, who must be notified and whether direct Customer notice is required.

## 8. Processors, sharing and cross-border transfer

Law 91 permits transfer with consent, internal sharing within one organization when consistent with the established purpose, controller-to-processor/third-party transfer under law, competent-authority request and other statutory cases. It does not convert all internal access into unrestricted use. [Government summary of Law 91 transfer cases](https://xaydungchinhsach.chinhphu.vn/quoc-hoi-da-thong-qua-luat-bao-ve-du-lieu-ca-nhan-119250626153701582.htm).

MPS guidance states that cloud/processor contracts should define processing flows, duties, incident notification and deletion/destruction on exit. It also states that foreign storage or international cloud use can constitute cross-border transfer requiring an impact-assessment dossier, with a 60-day filing period; processing impact assessments similarly have a 60-day period, and updates may be periodic or triggered by material change. [MPS Decree 356 processor and impact-assessment guidance](https://mps.gov.vn/chinh-sach-phap-luat/bai-viet/canh-giac-nguy-co-vi-pham-phap-luat-trong-bao-ve-du-lieu-ca-nhan-khach-hang-1787901431).

Stage E technical position:

- Share one Customer identity only inside the same Brand, with Branch attribution and least-privilege views.
- Do not share Customer identity across Brands.
- Staff see only the fields needed for checkout/service; Manager and Owner access remains purpose- and capability-bound.
- Keep every external Customer-data integration disabled until a named provider, processor agreement, data-flow inventory, hosting-location review, impact assessment and Owner-controlled credentials exist.
- Retain provider-neutral internal contracts only for demonstrated workflows; do not build a public webhook/customer-data platform.
- Treat business-size exemptions and filing relief as unresolved until legal/company-status review; do not assume AFTER FOUR qualifies.

## 9. Marketing and communication preference

Decree 91/2020 requires advertisers to check the Do-Not-Advertise list and permits advertising messages, email and calls only after prior user agreement. Its text requires clear refusal functionality; upon refusal, the advertiser must acknowledge the request and stop the refused advertising. MPS was still administering identifier/Brandname procedures under this Decree in 2026. [Official Decree 91 summary](https://cspl.mic.gov.vn/Pages/TinTuc/tinchitiet.aspx?tintucid=138202), [official signed Decree text: prior consent and Do-Not-Advertise duties](https://vbpl.vn/FileData/Tw/Lists/vbpq/Attachments/143897/VanBanGoc_91.signed.pdf#page=7), [official signed Decree text: refusal requirements](https://vbpl.vn/FileData/Tw/Lists/vbpq/Attachments/143897/VanBanGoc_91.signed.pdf#page=10), [MPS 2026 Brandname procedure](https://mps.gov.vn/hoi-dap/chi-tiet-cau-hoi/23435679-8d3a-4aaa-a0df-76d95d29f78a?page=%2F).

Stage E technical position:

- Model marketing consent separately for SMS, email and call.
- Require affirmative opt-in and store evidence; no pre-checked option and no bundled “Customer/Loyalty terms + marketing”.
- Record opt-out immediately, prevent future queueing, and retain a suppression record without using it for marketing.
- Check Do-Not-Advertise/provider prerequisites at dispatch time when an actual provider is later authorized.
- Keep marketing dispatch inactive in Stage E unless a named provider, registered sender requirements, real credentials and legal review are separately approved.
- Service messages must be narrowly defined and must not carry disguised promotional content.

## 10. Cross-Branch Customer and Loyalty controls

One Brand-level Customer identity and Brand-level Loyalty balance can be technically compatible with the law if the disclosed purpose covers participating Branches and access is necessary, scoped and auditable. It is not appropriate to expose full contact information or detailed history to all Staff merely because the Branches share a Brand.

Recommended controls:

- Global normalized-contact duplicate detection uses protected digests and exact normalized values only inside controlled persistence; never expose the digest.
- Search results minimize contact display and require an authorized Branch context.
- Orders and Loyalty ledger entries retain exact Branch attribution.
- Owners may access Brand-level aggregates; Branch Managers see their exact Branch unless a specific Customer-service capability and policy grants a minimized cross-Branch view.
- Customer preferences apply Brand-wide only when the notice says so; Branch-specific service notes remain Branch-scoped unless explicitly escalated.
- Branch suspension revokes operational access but does not destroy history.
- Merge preserves original Customer IDs as non-searchable aliases and never rewrites historical Orders or Loyalty movements.

## 11. Stage E implementation gates

### Safe to implement as technical capability

- Optional Customer profile and guest checkout.
- Data minimization and server-side field/capability policies.
- Append-only consent and communication-preference events.
- Audited rights-request cases, correction and controlled anonymization.
- Brand-level Customer identity with Branch-attributed access/history.
- Immutable Loyalty ledger and Branch attribution.
- Processor/integration status showing `unconfigured`/`disabled` rather than false success.
- Incident, access and privacy audit evidence.

### Must remain inactive pending external/legal facts

- Real Customer import or production collection notice.
- Marketing SMS/email/calls or provider dispatch.
- Foreign-hosted Customer-data processor activation.
- Filing of processing or cross-border impact assessments.
- Reliance on a small/micro/startup exemption.
- A fixed production retention schedule.
- Automated deletion of legally relevant financial/transaction records.
- Legal conclusion that Customer/Loyalty data can be shared with another Brand.

## 12. Qualified Vietnamese legal-review dossier

Before operational activation, provide counsel with:

1. Entity and business-size classification, Brand/Organization structure and participating Branches.
2. Field-level data inventory, purposes, legal-basis proposal, data sources and recipients.
3. Vietnamese Customer notice and each consent/withdrawal screen.
4. Customer-rights workflow, identity-verification approach and 2/15/20-day handling matrix.
5. Retention schedule and mapping of profile data versus Order/Payment/Refund/Loyalty/audit evidence.
6. Branch/role access matrix and access-audit policy.
7. Processor list, contracts, hosting locations, sub-processors and deletion/incident terms.
8. Processing-impact and cross-border-impact assessment applicability and filing timetable.
9. Marketing channels, Brandname/sender requirements, Do-Not-Advertise check and opt-out design.
10. Incident playbook mapping the 24-hour and 72-hour notification triggers.
11. Transition review for Law 27/2026/QH16 before its 2027-07-01 effective date.

## 13. Research limitations

- This review is current to 2026-12-13 and uses official government, National Assembly, MPS and Ministry of Industry and Trade sources. Regulations and official interpretations may change.
- Official summaries are used to identify technical duties, but they do not replace a complete article-by-article professional review of the signed Vietnamese texts and the facts of AFTER FOUR's legal entity and processing operations.
- No legal declaration, impact-assessment dossier, provider registration, Brandname application or regulator filing was prepared or submitted.
- No conclusion is made that a particular exemption applies.
- Technical implementation acceptance must remain separate from legal and operational activation acceptance.
