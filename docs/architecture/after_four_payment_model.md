# AFTER FOUR — Canonical Payment Model

**Document status:** CANONICAL

**Governance state:** POS 2F implementation aligned with accepted ADR-0017; split/partial allocation remains Owner-deferred
**Date:** 2026-12-06
**Scope:** Payment settlement, charge-attempt activity, reconciliation, and preparation eligibility

Owner-confirmed business direction is recorded in the [Owner Decision Baseline](after_four_owner_decision_baseline.md). [ADR-0017](adr/0017-pos-2f-payment-settlement-and-financial-corrections.md) controls the implemented POS 2F cash, reconciliation, Refund and activity-history boundary. Successful settlement remains exact-balance-only.

## 1. Decision

A Payment is the settlement aggregate for one Order. It has two independent state dimensions:

- `funding_status`: authoritative funded/refunded value relative to the Order target;
- `attempt_activity`: whether a charge attempt is active or has an unresolved outcome.

`payment_attempts.status` is the physical Phase 1 lifecycle of one Payment Attempt. Preparation Dispatch remains a separate durable record. No one field may substitute for the others.

Terminology: **Payment Attempt** is the canonical domain and implementation term. `PaymentAttempt` is the Rails model and `payment_attempts` is the physical table. Older historical/proposal documents used **Payment Transaction**/`payment_transactions` for a richer version of this same logical attempt record; Phase 1 has no `PaymentTransaction` model or `payment_transactions` table, and the legacy term does not identify a second implemented concept.

For MVP, a charge command accepts only the exact unpaid target. Partial/split tender, check/item allocation, and `payment_allocations` are not implemented. `partially_paid` remains a reserved representational value but is unreachable through MVP production commands until the Owner approves allocation semantics.

Related decisions: [ADR-0001](adr/0001-rails-modular-monolith.md), [ADR-0007](adr/0007-background-jobs-and-outbox.md), [ADR-0009](adr/0009-api-conventions-versioning.md), and [ADR-0010](adr/0010-database-migrations-and-schema.md).

## 2. State vocabularies

### 2.1 Funding status

| Value | Meaning | Arithmetic invariant |
|---|---|---|
| `unpaid` | No successful funded value. | `successful_amount = 0`, `refunded_amount = 0` |
| `partially_paid` | Successful value is positive but below target. Reserved for a future approved partial-payment policy. | `0 < successful_amount < target_amount`, `refunded_amount = 0` |
| `fully_paid` | Successful value exactly equals target. | `successful_amount = target_amount`, `refunded_amount = 0` |
| `partially_refunded` | The fully funded Payment has a positive successful Refund below its successful value. | `successful_amount = target_amount`, `0 < refunded_amount < successful_amount` |
| `fully_refunded` | Successful Refunds equal all successful funded value. | `successful_amount = target_amount`, `refunded_amount = successful_amount` |

Within the implemented exact-balance Payment aggregate, `successful_amount` is the authoritative allocated sum of successful Payment Attempt amounts and cannot exceed `target_amount`. `refunded_amount` is the authoritative sum of successful Refunds allocated to that funded value. `remaining_amount = target_amount - successful_amount` is derived. Amounts are nonnegative, one currency is used throughout, and Refunds cannot exceed successful funded value.

`OWNER_CONFIRMED` Real money received above the Order target is not revenue and must not be discarded merely because Phase 1 rejects a non-exact confirmation. The received amount, excess, method, reason, actor/approver, time, and linked Payment/Order require evidence, and the excess must be refunded through an appropriate method (`ODB-OP-11`). A future excess/refund evidence model requires separate design; this document does not allocate the excess into `successful_amount`, approve a Refund method, or relax Phase 1 database constraints.

`fully_settled_at` records the first authoritative transition to `fully_paid`; a later Refund does not erase it.

### 2.2 Attempt activity

| Value | Meaning |
|---|---|
| `idle` | No charge attempt is actively processing and no charge outcome requires reconciliation. |
| `processing` | A durable `initiated`/`pending` charge attempt is active. |
| `reconciliation_required` | At least one charge attempt has an unknown outcome that could change funded value. |

Refund activity is owned by Refund records and does not set charge `attempt_activity`.

### 2.3 Payment attempt status

One Payment Attempt (`payment_attempts`) uses `initiated`, `pending`, `unknown`, `succeeded`, `failed`, or `cancelled`. `succeeded`, `failed`, and `cancelled` are terminal. `unknown` may move only to `succeeded` or `failed` through signed provider evidence or an authoritative query.

### 2.4 Manual bank-transfer evidence

POS 2F has no bank API, provider callback or automated QR verification. Customer claims are
stored as `claim_only` and never settle. A separately authorized operator may record evidence
observed on an approved bank-origin surface. The server derives exact, underpayment,
overpayment, duplicate or conflict classification, and every observation opens a
Reconciliation Case. Only an exact, unique bank-origin observation may be approved by an
MFA-backed Branch Manager or Owner. Approval atomically creates the successful bank-transfer
Attempt and the existing Preparation handoff.

Mismatch, excess, duplicate and conflict cases remain open or are rejected with immutable
decisions; they cannot dispatch. Excess is evidence, not revenue or customer credit. No
unscoped incoming-transfer feed exists, so an observation that cannot be linked to an
authorized Branch Order has no settlement command. `unmatched` remains a reserved
classification for a future trustworthy feed rather than a fabricated operating capability.

## 3. Valid and invalid combinations

Exactly seven aggregate combinations are representable:

| `funding_status` | `idle` | `processing` | `reconciliation_required` |
|---|---|---|---|
| `unpaid` | Valid | Valid | Valid |
| `partially_paid` | Valid but MVP-command unreachable | Valid but MVP-command unreachable | Valid but MVP-command unreachable |
| `fully_paid` | Valid | Invalid | Invalid |
| `partially_refunded` | Valid | Invalid | Invalid |
| `fully_refunded` | Valid | Invalid | Invalid |

The invalid combinations are prohibited because a Payment cannot be declared fully funded while an unresolved charge could overpay it, and refund processing/uncertainty belongs to the Refund lifecycle rather than charge activity.

The row-local PostgreSQL check is logically:

```sql
CHECK (
  (funding_status IN ('unpaid', 'partially_paid')
    AND attempt_activity IN ('idle', 'processing', 'reconciliation_required'))
  OR
  (funding_status IN ('fully_paid', 'partially_refunded', 'fully_refunded')
    AND attempt_activity = 'idle')
)
```

## 4. Transitions and guards

| From | Event/command | To | Mandatory guard/effect |
|---|---|---|---|
| `unpaid/idle` | Create exact-balance charge attempt | `unpaid/processing` | Confirmed payable Order; no blocking attempt; amount equals target; durable idempotency identity. |
| `unpaid/processing` | Authoritative failure/cancellation | `unpaid/idle` | Append terminal attempt outcome; preserve history. |
| `unpaid/processing` | Timeout/ambiguous result | `unpaid/reconciliation_required` | Mark attempt `unknown`; forbid new charge and dispatch. |
| `unpaid/processing` | Authoritative exact-balance success while Order is Confirmed and within its active payment window | `fully_paid/idle` | Under Order then Payment lock, apply outcome once and atomically insert unique pending Preparation Dispatch plus outbox event. |
| `unpaid/*` | Authoritative exact-balance success after expiration or while Order is Held/Expired | `fully_paid/idle` | Preserve financial truth and open a late-success review case; do not create Dispatch/outbox or reactivate the Order. |
| `unpaid/reconciliation_required` | Authority proves failure | `unpaid/idle` | Apply evidence once; clear only when no unknown charge attempt remains. |
| `unpaid/reconciliation_required` | Authority proves exact-balance success | `fully_paid/idle` | Same atomic settlement/dispatch boundary as direct success. |
| `unpaid/*` | Observed/received amount differs from target | No automatic settlement transition | Preserve mismatch/excess evidence as later design permits; do not dispatch; resolve or appropriately Refund; audited exception approval where applicable. |
| `partially_paid/*` | Future approved tender event | Defined only by a future policy | Forbidden through MVP production commands. |
| `fully_paid/idle` | Successful approved partial Refund | `partially_refunded/idle` | Lock Payment/original successful Payment Attempt; append Refund; recompute under lock. |
| `fully_paid/idle` or `partially_refunded/idle` | Successful approved remaining Refund | `fully_refunded/idle` | Cumulative successful Refunds equal successful funded value. |

No ordinary command returns a confirmed Payment to `unpaid` or reduces `successful_amount`. Corrections are append-only Refunds or future approved reversal records.

## 5. Reconciliation and concurrency

For the implemented manual bank path, evidence observation occurs before settlement and no
external provider communication exists. Applying an approved exact observation starts a local
transaction that:

1. verifies live reviewer authority, bank-origin source and unique reference;
2. locks the Payment and target Payment Attempt in the documented order;
3. rejects or replays duplicate evidence idempotently;
4. appends/applies the attempt outcome;
5. recomputes authoritative amounts, `funding_status`, and `attempt_activity`;
6. if the first `fully_paid/idle` state is reached, rechecks Order status and the payment deadline under lock; only a Confirmed, unexpired Order receives the unique pending Preparation Dispatch and outbox event;
7. otherwise records the full settlement and an exception review case without dispatch or automatic reactivation;
8. commits before external dispatch, printing, or further provider work.

Deadline decision time is sampled after the Order and Payment locks are held. Command-start time is not authoritative. A decision exactly at the deadline follows the late-success path.

At most one nonterminal or unknown charge attempt may block a Payment in MVP. Reconciliation
evidence is independent of the successful Attempt: exact approval creates the one successful
bank-transfer Attempt, while rejection/reopening appends decisions without changing funded
value. A later provider integration must retain these uniqueness and lock-order rules.

## 6. Preparation dispatch eligibility

Preparation is eligible only when all conditions hold:

- Order is Confirmed and its sold snapshots/target are frozen;
- the payment deadline has not been reached and the Order is neither Held nor Expired;
- `funding_status = 'fully_paid'`;
- `attempt_activity = 'idle'`;
- authoritative successful amount exactly equals target;
- the unique Order Preparation Dispatch is absent or is the same idempotent replay.

Payment success and pending dispatch commit together. A worker failure leaves Payment fully paid and the same Dispatch pending. Retrying dispatch never creates a Payment Attempt and never duplicates Preparation Tickets. Print failure cannot mutate Payment or Preparation truth.

A late successful notification is not lost: it may make Payment `fully_paid/idle`, but an Expired/Held Order receives a review case instead of Dispatch. The review path is deliberately separate from payment truth and cannot silently reactivate an Order.

Observed excess or mismatched evidence does not satisfy this gate. A future excess-refund workflow must preserve exact target allocation and cannot dispatch from ambiguous evidence.

## 7. Enforcement split

| Layer | Responsibilities |
|---|---|
| PostgreSQL | Non-null fields; allowed values; seven-combination and refund arithmetic checks; one Payment per Order; attempt/evidence/decision/refund idempotency; append-only terminal, reconciliation and Refund history; exact Branch/Organization scope; cumulative Refund reservation/execution bounds; protected cash/bank/refund authority; canonical Audit completion; one Dispatch per Order; and narrow protected activity reads. |
| Rails use case | Acquire sealed Identity authorization; derive amount, currency, evidence classification and Refund method; retain exact-balance policy and Domain transitions; orchestrate Payment, Audit, Dispatch/Outbox, reconciliation and Refund state through Application ports. Rails cannot generically write runtime financial relations after provisioning. |
| Adapter | Initiate/query/verify provider-specific behavior without owning Payment truth. |
| Tests/operations | Request, constraint, concurrency, replay, timeout, reconciliation, rollback, paid-but-undispatched recovery, and queue/backlog visibility. |

The provisioned ordinary runtime supports the protected cash command, controlled bank
evidence/reconciliation functions, Refund commands and protected Payment activity query. It
has no generic DML or direct reads over private reconciliation/Refund relations. Owner/test/
migration paths retain privileged compatibility for fixtures and controlled maintenance, but
they are not ordinary runtime authority. Activation requires the ADR-0016 coordinated drain,
migration, deploy, provisioning and probe barrier. No Production credential, deployment,
bank/provider integration or Production readiness is established by the source implementation.

## 8. Deferred decisions

The correction does not decide whether partial/split tender will ever be allowed. Before enabling `partially_paid`, the Owner must approve tender count, allocation target, rounding, check/item allocation, cancellation/refund allocation, retry behavior, reporting, and operator UX. No `payment_allocations` table or API field is authorized by this document.

POS 2F records overpayment as immutable reconciliation evidence and keeps the Payment unpaid;
it does not allocate excess or create a liability. The return method, accounting treatment,
unscoped bank-feed matching and operational escalation remain outside this milestone. Partial
payment, split tender and multiple successful methods remain Owner-deferred. Provider
callbacks, provider Refund execution, Cash Sessions and drawer accountability require later
authorized designs and real external/operational prerequisites.
