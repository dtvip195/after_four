# AFTER FOUR — Stage E Completion Report

**Document status:** ACTIVE
**Report date:** 2026-12-14 (Asia/Tokyo)
**Stage:** E — Growth & Platform Maturity
**Branch:** `feat/stage-e-growth-platform-maturity`
**Worktree:** `/Users/tad/project/after_four-stage-e`
**Starting integration SHA:** `5ae3ab8`
**Software verdict:** `STAGE_E_COMPLETE`
**Operational verdict:** `STAGE_E_OPERATIONAL_ACCEPTANCE_PARTIAL`

## 1. Executive Stage E verdict

All four authorized software workstreams are implemented and locally verified: Customer/CRM, basic
Loyalty, safe visibility for the named Resend integration, and bounded multi-Branch onboarding/reporting.
Stage E does not activate Production and does not claim legal certification, live provider readiness,
real Customer consent, or readiness of a second physical Branch.

Operational acceptance remains partial because qualified Vietnamese privacy/legal review, Production
key management, Resend sender-domain/credential verification, real operating data, and a real second-
Branch launch rehearsal are external prerequisites. These are not software acceptance failures.

## 2. Repository baseline

- Stage A, B, C, and merged Stage D PR #206 were present at the `origin/development` base.
- Stage D Inventory/Recipe/management-cost contracts are reused; no Inventory functionality is duplicated.
- The Stage E worktree was created from `5ae3ab8` and all implementation stayed on the dedicated feature
  branch.
- No migration, seed, bootstrap, or test touched `after_four_development`; all stateful verification used
  invocation-owned PostgreSQL 18.7 clusters.
- No Production operation, deployment, external purchase, credential creation, or provider send occurred.

## 3. Customer/CRM results

- Separate Customer, User, and Employee identity; optional Customer association and valid guest Orders.
- Vietnamese domestic mobile value object rejects international, fixed-line, legacy, and unknown inputs
  without guessing or repairing them.
- Organization-wide, concurrency-safe current/former phone admission; duplicate Profile creation is
  rejected without identity disclosure.
- Encrypted Profile payload, keyed phone/email digests, masked search results, purpose-bound append-only
  access events, encrypted service notes, optimistic corrections, and no PII in URLs.
- Branch-scoped Purchase History is projected from authoritative Order/Payment/Refund records; no duplicate
  sales history table.
- Append-only purpose-specific consent grants/withdrawals. Purchase never implies marketing opt-in.
- Replay-safe privacy cases, verification/decision workflow, SLA dates, controlled anonymization, terminal
  nonidentifying Profile state, restricted former phone, and preserved financial/audit evidence.
- Existing Owner policy prohibits automatic merge/history/value transfer. Stage E therefore implements
  controlled correction and durable material review, not a merge endpoint.

## 4. Loyalty results

- One shared Account per Organization-bound Customer Profile with Branch-attributed events.
- Earn formula: one point per complete 10,000 VND of eligible successful net paid amount.
- Redemption: one point = 1,000 VND, minimum 10 points, at least 1,000 VND remains payable.
- Order persists gross, Loyalty reduction, and authoritative payable amount atomically.
- Ledger is append-only and uniquely sequenced by Account, request, and source/movement identity; cached
  balance and sequence are changed only with the ledger append under lock.
- Payment completion earns once under concurrent delivery. Successful Refund execution appends a
  proportional linked reversal; original earning evidence remains.
- Reversal may create a negative balance after prior redemption; ordinary redemption cannot spend an
  insufficient/negative balance.
- Points do not expire and no tier system is introduced.
- Manual adjustment uses request/decision separation, reason, action-bound Owner step-up, optimistic
  version, replay protection, and prohibition on self-approval.

## 5. Integration results

- Resend remains the sole named external provider. Existing encrypted delivery payload, durable delivery
  ledger, stable provider idempotency key, signed webhook verifier, bounded retry, unknown-outcome recovery,
  suppression, and health projection are reused.
- Owner Growth displays safe configuration-presence flags and overdue/stale/orphaned/suppression counts;
  recipients, payloads, API keys, and webhook secrets are not exposed.
- Customer marketing SMS, electronic invoice, and accounting export are visibly gated. No generic public
  API/webhook platform, tax engine, placeholder provider adapter, or false success state was added.
- No external provider request was sent during Stage E verification.

## 6. Multi-Branch results

- Owner-created Branches start suspended with versioned onboarding evidence.
- Activation requires valid operating settings, a real active Branch Manager assignment, a published menu,
  and a Branch-local assortment. Activation rechecks current facts and fails closed.
- A Manager may be invited into a suspended Branch only when its authorized onboarding profile exists;
  Staff invitations still require an active Branch.
- Legacy Branches remain operational without fabricated onboarding checklists or historical approvals.
- Catalog identity/prices remain Brand-authoritative; assortment/menu, availability, staff scope, cash,
  Inventory, settings, and operational facts remain Branch-local.
- Owner Growth compares real per-Branch Customer creation, Orders, gross, Loyalty redemption, successful
  paid value, and Refunds, with Organization-wide Customer/Loyalty totals. Missing cost evidence is not
  synthesized.

## 7. Privacy and legal review

The implementation follows purpose limitation, minimization, opt-in evidence, access audit, controlled
rights handling, anonymization without financial-history deletion, and fail-closed processor status.
Research is recorded in
[Stage E Vietnam privacy research](../research/after_four_stage_e_vietnam_privacy_legal_research_2026_12_13.md).

Qualified Vietnamese counsel must review the applicable Law 91/2025/QH15 and Decree 356/2025/NĐ-CP
obligations, Decree 330/2025/NĐ-CP marketing rules, notices/lawful bases, rights and incident procedures,
processor/cross-border assessment, retention schedule, and the future transition to Law 27/2026/QH15.
This report is not legal advice or a compliance certification.

## 8. Architecture and bounded-context ownership

- Customers owns Profile/admission/consent/privacy/service evidence.
- Loyalty owns Account, ledger, redemption, and adjustment evidence.
- Orders owns optional Customer association and commercial totals.
- Payments supplies successful settlement/refund facts through a Loyalty Application port.
- Organization owns Branch identity; onboarding is an application coordinator over explicit authoritative
  seams, not a new hierarchy.
- Reporting owns the growth projection behind an Application port/use case. Owner Administration no longer
  reaches into Reporting Infrastructure.
- Platform Notifications owns the Resend adapter and delivery evidence.
- Identity continues to own trusted business/Owner authorization and action-bound step-up.

Packwerk and the repository architecture specs report no dependency offense. The implementation introduces
no new gem or frontend runtime dependency; existing Rails/PostgreSQL, WebAuthn, Resend, React, shadcn, and
Lucide capabilities were sufficient.

## 9. API and frontend workflows

The exact API amendment is listed in
[API Contract §18](../architecture/after_four_api_contract.md#18-stage-e-customer-loyalty-and-growth-contract-amendment).
Executable route declarations are in `backend/config/routes.rb`.

Frontend additions:

- `/customers`: lookup, registration, minimized Profile, controlled correction, encrypted service note,
  consent, privacy case/decision/anonymization, Branch-scoped Purchase History, balance and ledger.
- `/pos`: optional Customer association and Loyalty redemption on the authoritative Draft Order.
- `/owner/growth`: Branch onboarding, prerequisites, activate/suspend, named integration status, and
  Branch comparison.

All sensitive Customer corrections/privacy decisions/anonymization, Loyalty approvals, and Branch lifecycle
commands use the existing action-bound WebAuthn step-up rather than blanket Staff MFA.

## 10. Database migrations

| Version | Purpose |
|---|---|
| `20261213040000` | Customer/Profile/evidence, Order association/totals, Loyalty, Branch onboarding, immutable evidence controls |
| `20261213040100` | Customer command identity and authoritative Order total/item invariants |
| `20261213040200` | Explicit Brand Owner/Root actor type for onboarding evidence; aborts rather than fabricating historical classification |
| `20261213040300` | Backward-compatible legacy zero-redemption Order total synchronization |
| `20261213040400` | Organization-scoped idempotency for privacy cases and Loyalty adjustment requests |

All migrations are additive or explicitly irreversible to preserve evidence. The full empty migration chain
generated `db/structure.sql`; a separate structure-load database was schema-equivalent. No actual
Development or Production migration was authorized or run.

## 11. Delegated decision register

The 16 material decisions and their alternatives, rationale, risk, consequences, and acceptance criteria
are in [Stage E Delegated Owner Decisions](../architecture/after_four_stage_e_delegated_owner_decisions.md).
Every entry is `DELEGATED_OWNER_DECISION_APPROVED`, dated 2026-12-14, and explicitly does not allocate a
canonical `ODB-*` identifier or fabricate an Owner signature.

## 12. Acceptance matrix

| # | Scenario | Status | Principal evidence |
|---:|---|---|---|
| 1 | Register a Customer | PASS | Customer repository/request specs; Playwright |
| 2 | Guest checkout | PASS | Existing Order regression; optional association design |
| 3 | Authorized Customer lookup | PASS | Request spec + minimized Playwright lookup |
| 4 | Associate an Order | PASS | Request spec; Order version/Branch scope |
| 5 | Purchase History | PASS | Projection/API + Playwright |
| 6 | Unpaid Order not completed purchase | PASS | Purchase projection status/paid filtering tests |
| 7 | Refund history | PASS | Payment/Refund projection regression |
| 8 | Detect duplicate Customer | PASS | Repository + concurrent registration spec |
| 9 | Authorized Profile correction | PASS | Repository/API, action-step-up integration |
| 10 | Consent and opt-out | PASS | Append-only grant/withdrawal spec |
| 11 | Privacy and Branch access | PASS | Authorization/request/access-evidence specs |
| 12 | Correction does not alter historical Orders | PASS | Cross-context ownership and Order persistence regression |
| 13 | Earn eligible points | PASS | Points policy, Payment use-case and repository specs |
| 14 | Prevent duplicate earning | PASS | Concurrent same-Payment spec |
| 15 | Ledger and balance | PASS | DB/repository invariant specs |
| 16 | Redeem with sufficient balance | PASS | Atomic repository/request flow |
| 17 | Reject insufficient balance | PASS | Points/repository policy specs |
| 18 | Prevent duplicate redemption | PASS | Unique Order/source/request constraints and replay flow |
| 19 | Reverse after Refund | PASS | Refund use case + proportional ledger reversal |
| 20 | Prior redemption before Refund | PASS | Negative reversal balance policy/repository spec |
| 21 | Preserve original earning | PASS | Append-only trigger and ledger spec |
| 22 | Cross-Branch attribution | PASS | Two-Branch Reporting projection spec |
| 23 | Reject unauthorized manual adjustment | PASS | capability, requester/approver separation, step-up specs |
| 24 | Missing provider config fails closed | PASS | notification configuration/health specs + Owner UI |
| 25 | Secret storage/redaction | PASS | notification/deployment security specs |
| 26 | Webhook signature | PASS | Resend verifier and unsigned request specs |
| 27 | Duplicate provider event | PASS | idempotent provider-event spec |
| 28 | Provider timeout recovery | PASS | uncertain-outage recovery spec |
| 29 | Retry without duplicate irreversible work | PASS | stable idempotency/delivery-attempt specs |
| 30 | Integration status/failure visibility | PASS | bounded health spec + Owner UI |
| 31 | No false external success | PASS | delivery lifecycle and UI status tests |
| 32 | Authorized Branch creation | PASS | Owner Administration regression; suspended default |
| 33 | Onboarding prerequisites | PASS | `ManageBranchOnboarding` integration spec + Playwright |
| 34 | Assign Manager | PASS | active Manager prerequisite fixture and policy |
| 35 | Assign Staff to correct Branch | PASS | existing workforce/Identity authorization regression |
| 36 | Reject cross-Branch access | PASS | POS authorization/full regression |
| 37 | Owner cross-Branch reporting | PASS | Reporting projection + Owner UI |
| 38 | Branch-local availability | PASS | Catalog/availability regression |
| 39 | Shared vs local configuration | PASS | Branch onboarding and Catalog regression |
| 40 | Brand-level Customer behavior | PASS | Organization/Brand constraints and scoped repository specs |
| 41 | Shared Loyalty without duplicate points | PASS | shared Account + concurrent earning |
| 42 | Branch financial attribution | PASS | Reporting projection reconciles Orders/Payments/Refunds |
| 43 | Branch suspension/revocation | PASS | onboarding lifecycle and trusted scope regression |
| 44 | One Branch cannot mutate another | PASS | authorization/resource-scope regression |
| 45 | Draft recovery | PASS | full backend regression |
| 46 | Cash Session | PASS | full backend regression |
| 47 | Refund execution | PASS | full backend regression + Loyalty hook unit spec |
| 48 | Daily Closing | PASS | full backend regression |
| 49 | Preparation/handoff | PASS | full backend regression |
| 50 | Printing/reprint | PASS | full backend regression |
| 51 | Stockout | PASS | full backend regression |
| 52 | Inventory/Recipe | PASS | merged Stage D regression |
| 53 | Staff/Manager security | PASS | full backend regression/architecture specs |
| 54 | Owner Governance | HISTORICAL PASS | full backend regression at Stage E; admission later superseded by ADR-0027, non-admission `qualified-majority-v2` retained |
| 55 | Historical reports/transactions | PASS | schema equivalence + backup/restore/hash regression |

Automatic Customer merge/consolidation is intentionally unavailable under superior Owner policy. Its
concurrency acceptance is satisfied by rejecting duplicate admission under race without rewriting either
history or value. Speculative webhooks for unselected providers are gated, not simulated.

## 13. Security and reliability evidence

| Check | Result |
|---|---|
| Focused Customer/Loyalty/concurrency/schema | 19 examples, 0 failures |
| Focused integration/security/architecture/schema | 77 examples, 0 failures |
| Full backend suite | 1,381 examples, 0 failures; seed `3794`; 6m19s |
| Backend coverage | 88.48% lines; 64.86% branches |
| Stage E Playwright | 3 tests, 0 failures; desktop Chromium; 390/768/1440 px layout probes |
| RuboCop | 1,424 files, no offenses |
| Packwerk | 1,406 files, no offenses or stale violations |
| Zeitwerk | eager load successful |
| Brakeman 8.1.1 | 0 errors, 0 security warnings |
| bundler-audit | no known vulnerabilities in the installed advisory snapshot |
| Frontend | typecheck PASS; oxlint PASS; production build PASS |
| Schema equivalence | PASS from full empty migration chain versus structure load |
| PostgreSQL security provisioning | PASS, including Stage E mutable/append-only classifications |
| Concurrency | duplicate Customer and same-Payment Loyalty earning serialized |
| Existing load evidence | 60 operations, 320.42 ops/s, p95 45.02 ms, 0 errors/deadlocks/duplicates |
| Plausible second Branch | two-Branch authoritative projection and UI attribution PASS |

The final Vite build route-lazy-loads both Stage E workspaces. The main minified chunk is 488.88 kB,
below the 500 kB advisory threshold; the Customer and Owner Growth chunks are emitted separately.

## 14. External provider dependencies

- Resend Production activation still requires an Owner-controlled account, API key, webhook secret,
  verified sender domain, approved sender address, processor terms, and operational alert ownership.
- Customer marketing SMS needs a named provider and qualified privacy/advertising review.
- E-invoice needs qualified Vietnamese tax/legal review, a selected provider, credentials, numbering and
  correction responsibility.
- Accounting export needs a named consumer and approved versioned data contract.
- No dependency is silently represented as configured or successful.

## 15. Residual risks

- Qualified legal review may require notice, retention, processor, rights-SLA, incident, or cross-border
  changes before Production.
- Customer verification is recorded as state but Stage E does not invent a telecom/identity proof provider.
- Shared/family phone and carrier-reassignment disputes need an Owner-approved assisted workflow; no bypass
  of phone admission exists.
- One-Owner adjustment separation can leave a request pending; it never permits self-approval.
- Growth reporting is an initial operational projection, not a hundreds-of-Branches warehouse/SLA.
- Full real-device WebAuthn, provider, printer, and second physical Branch rehearsal remain operational work.
- The Stage E migrations are verified only on disposable PostgreSQL; applying them to Development or any
  later environment needs separate authorization and preflight.

## 16. Explicit exclusions and recommended next step

Excluded: automatic Customer merge/value transfer, Promotions/campaign engine, tiers/expiry, public API,
generic webhook platform, speculative SMS/e-invoice/accounting adapters, tax engine, general ledger,
franchise management, inter-Branch inventory transfer automation, offline-first sync, Production activation,
and deployment.

Recommended next steps after PR review/CI:

1. Obtain qualified Vietnamese privacy/legal review and approve the resulting notice/retention/processor
   package.
2. Prepare a separately authorized Development migration rehearsal against a backed-up non-Production
   database; do not infer that authority from this report.
3. Supply Owner-controlled encryption/digest keys and named-provider configuration through the approved
   secret path, then perform sandbox/provider-domain verification.
4. Enter real second-Branch settings, Manager, assortment, and menu evidence; conduct an operational UAT
   without fabricating readiness.
5. Merge and deploy only through separately authorized repository and Production procedures.
