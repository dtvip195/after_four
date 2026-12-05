# AFTER FOUR — POS 2F Payment & Settlement Engineering Completion Report

**Document status:** ACTIVE

**Date:** 2026-12-06

**Starting baseline:** `3128464923cb850247a65047b941ecf3b80e048a`

**Integration branch:** `development`

**Engineering state:** `POS_2F_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS`

**Operational state:** Not deployed; no Production migration, provider activation or real financial operation performed

## 1. Scope and decision basis

The Owner authorized autonomous POS 2F implementation while retaining the Production and
external-operation boundary. [ADR-0017](../architecture/adr/0017-pos-2f-payment-settlement-and-financial-corrections.md)
is the accepted decision. POS 2F preserves the POS 2D Order target, the POS 2E protected
settlement-to-Preparation handoff, the Owner deferral of partial/split/multiple tender, and
the operational-POS boundary that excludes general ledger, accounting, tax and e-invoice
work.

The implementation extends the existing settlement kernel rather than creating another one.
Payments owns financial facts; Orders supplies the immutable target; Identity and Workforce
supply sealed authority; Preparation owns Dispatch/Ticket execution; Platform Audit Evidence
owns the canonical event store.

## 2. Implemented capabilities

### 2.1 Exact cash settlement

- Authenticated Branch-nested runtime API with same-origin, CSRF and exact capability checks.
- Empty business payload; amount and currency are always read from the locked Payment.
- Existing Order-then-Payment lock order, semantic idempotency and protected transition are
  retained.
- Successful Attempt, Payment aggregate, compatibility Audit, canonical Organization Audit,
  Preparation Dispatch and Outbox completion remain one local transaction.
- Direct runtime Payment/Attempt DML remains denied.

### 2.2 Controlled bank evidence and reconciliation

- Customer claims and bank-origin observations are distinct sources. Customer claims are
  always `claim_only` and cannot settle.
- The server classifies linked bank observations as `underpayment`, `exact`, `overpayment`,
  `duplicate` or `conflict`; callers cannot choose classification.
- Every observation creates immutable evidence and an open Reconciliation Case.
- Rejection and reopening append immutable sequenced decisions. Exact approval also appends
  a decision and may settle only a unique bank-origin reference with exact amount/currency.
- Approval, successful bank-transfer Attempt, Payment settlement, canonical Audit and the
  existing Preparation handoff commit atomically.
- Delayed exact observations can be approved after review. Claims, discrepancies, duplicates
  and conflicts remain non-settling and cannot create Preparation.
- No unscoped bank feed exists. A transfer that cannot be linked to an authorized Branch
  Order has no settlement command. `unmatched` remains reserved for a later trustworthy feed;
  the source does not claim automated matching or bank verification.

### 2.3 Refund financial corrections

- Refund is a separate aggregate with request, immutable Owner approval and append-only
  execution Attempts. The original settlement Attempt is never edited or removed.
- Request amount is a positive integer and the method is derived from the successful tender:
  `cash_manual`, `bank_transfer_manual` or future `provider`.
- Outstanding requests reserve refundable balance under the Payment lock. Concurrent requests
  cannot reserve more than the remaining successful value.
- Owner-only approval is enforced in Application code and by a validated PostgreSQL check.
- Manual cash success requires an evidence digest. Manual bank success additionally requires
  a transfer reference that is SHA-256 digested before persistence.
- Failed execution is immutable and retryable with a new idempotency key.
- The provider adapter has no credentials and records `provider_not_configured` as pending;
  it cannot fabricate success.
- Successful partial/full Refunds update only `refunded_amount` and funding status. They do
  not erase `fully_settled_at`, cancel the Order, or roll back Preparation.

### 2.4 Protected financial activity history

`GET /api/v1/branches/{branch_id}/orders/{order_id}/payment-activity` returns a unified,
newest-first ledger of Payment Attempts, reconciliation evidence/decisions, Refund requests,
Owner approvals and execution Attempts. It uses an encrypted, authenticated cursor bound to
the exact Branch and Order, with a maximum page size of 100. The response excludes raw
external references, idempotency keys, evidence digests, Session secrets and provider data.

The runtime cannot read the private reconciliation/Refund tables directly. A fixed-signature
`SECURITY DEFINER` query revalidates live Owner/Branch Manager review authority and returns
only the bounded projection.

## 3. Authorization matrix

| Operation | Staff | Branch Manager | Owner |
|---|---|---|---|
| Exact cash confirmation | Exact Branch | Exact Branch + action MFA | Organization + action MFA |
| Customer claim evidence | Exact Branch | Exact Branch + action MFA | Organization + action MFA |
| Bank-origin observation | Denied | Exact Branch + action MFA | Organization + action MFA |
| Reconciliation read/approval/reject/reopen | Denied | Exact Branch + action MFA | Organization + action MFA |
| Refund request | Denied | Exact Branch + action MFA | Organization + action MFA |
| Refund approval | Denied | Denied | Organization + action MFA |
| Refund execution/failure | Denied | Exact Branch + action MFA after Owner approval | Organization + action MFA |

For non-Owners, Identity Role Assignment, User–Employee Link and Workforce Employee Branch
Assignment must all be effective. Owner authority does not require Employee evidence. Every
protected function revalidates the live Session secret digest and authority; caller-supplied
actor, Branch, capability, role, amount, classification or result is not trusted.

## 4. Audit and sensitive evidence

Financial settlement, reconciliation and Refund mutations append registered Organization
Audit Evidence with exact actor/Session/correlation/capability/assurance and Branch/Order/
Payment references. The business mutation and event are atomic. The settlement transition
also retains the legacy Branch `audit_events` row required by ADR-0016 and proves the exact
canonical receipt before commit. Historical legacy evidence is not rewritten or backfilled
with invented provenance.

Raw bank and Refund transfer references are never stored. SHA-256 digests support uniqueness
and evidence correlation without exposing the original reference. Activity reads redact even
those digests. The repository contains no bank credentials, provider keys, webhook secrets or
real financial data.

## 5. Database integrity and authority

The POS 2F migrations and protected functions enforce:

- one exact Payment target per Order and one exact successful settlement;
- terminal Attempt immutability and exact aggregate arithmetic;
- server-derived evidence classification and unique/idempotent requests;
- immutable reconciliation decisions and Refund execution Attempts;
- exact Organization/Branch/Order/Payment foreign-key scope;
- cumulative successful plus reserved Refund value at or below settled value;
- `unpaid`, `partially_paid`, `fully_paid`, `partially_refunded` and `fully_refunded`
  arithmetic consistency;
- Owner-only Refund approval;
- canonical Audit and Preparation handoff completion; and
- no generic runtime DML or direct private-history reads.

The runtime receives only the fixed protected functions. Actual provisioned-login tests prove
direct Payment/Attempt/transition/refund mutation and private reconciliation/Refund reads are
denied while authorized functions remain usable.

## 6. Forward migration and deployment order

ADR-0010 applies. Existing migrations were not rewritten. The forward sequence is:

1. `20261205109000` completes protected settlement authority.
2. `20261205110000` binds canonical Payment Audit Evidence.
3. `20261205111000` creates reconciliation evidence/case/decision history.
4. `20261205112000` enables protected controlled-bank settlement.
5. `20261205113000` creates Refund operations and validates Payment refund arithmetic.
6. `20261205114000` installs protected Refund authority and execution functions.
7. `20261205115000` adds the protected financial activity query.
8. `20261205116000` validates Owner-only Refund approval history.

The compatible deployment remains non-rolling: stop/drain writers and workers, checkpoint,
back up, migrate, deploy matching application code, provision exact roles/grants, run negative
and positive probes, then resume. Migration preflights fail closed on incompatible populated
financial history; they do not invent actor, approval, settlement, Refund or Audit evidence.
No shared or Production database was migrated during this campaign.

## 7. API and implementation locations

- Payment Application/Domain/Infrastructure: `backend/app/contexts/payments/`
- Composition and HTTP adapter: `backend/app/composition/payment_composition.rb`,
  `backend/app/controllers/api/v1/payment_operations_controller.rb`
- Presenters/cursor: `backend/app/presenters/api/v1/payment_*`
- Database authority: `backend/db/migrate/20261205109000_*` through
  `backend/db/migrate/20261205116000_*`
- Provisioning/verifier: `backend/app/contexts/platform/database_security/infrastructure/`
- Canonical financial Audit registrations:
  `backend/app/contexts/platform/audit_evidence/infrastructure/pos_payment_*`

## 8. Verification record

All verification used the isolated PostgreSQL 18.7 database created for this campaign or a
per-example disposable database. No shared or Production database was addressed.

| Gate | Result |
|---|---|
| Full backend | `1034 examples, 0 failures`, seed `2159`; 92.38% line and 69.67% branch coverage |
| Focused POS 2D/2E/2F + Identity/Workforce | `493 examples, 0 failures`, seed `46984` |
| Authorized B2 disposable database proofs | `23 examples, 0 failures`, seed `7159` |
| Former-failure architecture/request/cleanup seed | `92 examples, 0 failures`, seed `2159` |
| Fresh migrations and structure | Migrations through `20261205116000`, fresh `structure.sql` dump, structure load, security dump and schema-equivalence checks passed |
| Database authority and concurrency | Actual provisioned-role, direct-DML/read denial, Branch scope, settlement/refund/reconciliation, separate-connection concurrency, idempotency, Outbox and Preparation recovery proofs passed inside the focused/full suites |
| Architecture and loading | Packwerk validate/check and Rails Zeitwerk check passed |
| Static/security | RuboCop `932 files, no offenses`; Brakeman `0` warnings; bundler-audit found no vulnerabilities using advisory commit `254155b09d7c1257dea60a9b4e7dbc108a95e732` |
| Documentation | `262` Markdown documents and `36` canonical declarations verified; current-status validator `4` runs / `5` assertions; CI workflow security verified `10` pinned action uses |
| Frontend regression | Node `24.22.1`; TypeScript typecheck, Oxlint and Vite production build passed |

The tests prove cash replay and one handoff, claims and bank classification, delayed approval,
mismatch/duplicate/conflict non-settlement, immutable rejection/reopening, partial/full Refund,
failed execution/retry, concurrent Refund reservation, activity pagination/redaction, forward
migration safety and actual provisioned runtime authority. They do not prove deployment,
external bank/provider behavior, physical cash custody or real financial movement.

## 9. Checkpoint commits

| Commit | Increment |
|---|---|
| `8bcb256` | Accepted POS 2F architecture and discovery reconciliation |
| `99e5374` | Protected authenticated cash API and canonical settlement Audit |
| `27b2f7d` | Controlled bank evidence, reconciliation and atomic bank settlement |
| `9757ed7` | Protected Refund request/approval/execution operations |
| `47eb070` | Protected paginated Payment activity history |
| `d9b60fe` | Reconciliation failure contracts and discrepancy regression coverage |
| `8e05c3b` | Owner-only Refund approval in Application and PostgreSQL authority |
| `d184ff8` | Historical populated-database Refund migration fixture correction |
| `48071fd` | Architecture boundaries, exact route allowlists and cross-suite cleanup closure |

## 10. Recorded limitations

- No bank API, automated bank matching, unscoped incoming-transfer intake, QR/card gateway,
  provider callback or provider credentials exist.
- Provider Refund execution remains pending/unconfigured; no real funds are moved.
- Cash Session, drawer accountability, physical cash reconciliation and cash-management
  reporting are outside Payments and not implemented.
- Partial payment, split tender and multiple successful methods remain Owner-deferred.
- Overpayment remains evidence only; no customer-credit/liability or accounting model is
  created.
- No frontend Payment workflow, Production deployment, Operational Acceptance or Production
  Authorization is established.
- The existing shared Preparation worker-login limitation and coordinated deployment barrier
  remain as recorded by POS 2E.

## 11. Outcome boundary

Outcome: `POS_2F_ENGINEERING_COMPLETE_WITH_RECORDED_LIMITATIONS`.

Automated source verification is complete. Deployment, Operational Acceptance, Production
migration/data mutation, Production Authorization, provider onboarding and real-world financial
operation remain unauthorized and unperformed.
