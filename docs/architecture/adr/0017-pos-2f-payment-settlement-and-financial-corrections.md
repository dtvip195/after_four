---
status: accepted
date: 2026-12-05
---

# ADR-0017: POS 2F Payment settlement, reconciliation, and financial corrections

**Document status:** CANONICAL

**Decision status:** Accepted

**Implementation status:** Engineering complete on `development` with recorded limitations; not deployed or Production authorized

**Owner classification:** `OWNER_DELEGATED_POS_2F_PRODUCT_AND_TECHNICAL_DECISION`

**Decision date:** 2026-12-05

**Provenance:** The Owner's POS 2F Full Autonomous End-to-End Research, Design,
Implementation & Completion authorization delegates the bounded product and technical
decisions needed to complete this workstream. It does not authorize Production activity,
real financial transactions, provider onboarding, credentials, or external commitments.

## Context

ADR-0014 creates one exact Payment target atomically with Order confirmation. ADR-0016
protects exact-balance cash settlement and the settlement-to-Preparation handoff, but the
repository has no supported settlement command route, canonical Payment Audit Evidence,
general reconciliation workflow, runtime bank-transfer authority, or Refund operation.
Provider, bank API, and Cash Management infrastructure are not available. Partial payment,
split tender, and multiple methods for one Order remain Owner-deferred.

The existing cash kernel is retained rather than replaced: Order-first locking, one local
PostgreSQL transaction, immutable terminal Attempt evidence, semantic replay, live Identity
and Workforce revalidation, exact Dispatch-or-late-review completion, and rollback on Audit
or Outbox failure remain mandatory.

## Decision

### Payment and Attempt lifecycle

Payment remains the aggregate for one confirmed Order's immutable target. Payment Attempt
remains one method-specific attempt and its authoritative outcome. Funding state and attempt
activity stay independent. POS 2F supports one exact-balance successful tender per Order;
partial funding, split tender, and successful attempts across multiple methods remain
unreachable.

Cash confirmation is an authenticated, Branch-nested, idempotent command with an empty
business payload. The server reads the locked Payment target and currency; request data never
supplies an authoritative actor, role, Branch, amount, currency, capability, or result. Staff
may use the existing exact-Branch cash capability. Branch Manager and Owner cash authority
retains the existing Session MFA rule.

### Manual bank-transfer evidence and reconciliation

POS 2F activates no bank API, QR provider, card gateway, or automated callback. It implements
a controlled manual-evidence workflow:

1. an authorized Branch operator records immutable evidence as either a customer claim or an
   observation from an approved bank-origin surface;
2. the server derives whether linked evidence is under, exact, over, duplicate, or conflicting
   relative to the Payment; `unmatched` is reserved for a future trustworthy unscoped feed;
3. every material item opens a Payment Reconciliation Case;
4. only bank-origin evidence with an exact amount/currency and a unique bank reference may be
   approved for settlement;
5. approval requires an exact-Branch Branch Manager or Organization Owner, live Session MFA,
   and a method-specific capability; and
6. approval, successful bank Attempt, aggregate settlement, canonical Audit Evidence, and the
   existing Preparation Dispatch or late-success case commit atomically.

A screenshot, spoken notification, typed customer claim, or employee assertion alone cannot
settle a Payment. Underpayment, overpayment, unmatched evidence, duplicates, and conflicts
remain open or are explicitly rejected; they never dispatch Preparation. Excess is not
revenue and POS 2F does not create customer credit or another liability. A rejected case may
be reopened by a new append-only decision when new evidence is recorded. A settled decision
is never reopened to rewrite financial truth; later reversal evidence opens a new case.

No unscoped bank feed is configured. A transfer that cannot be linked to an authorized Branch
Order has no settlement command and remains an operational exception outside the application;
the schema vocabulary does not claim that such a feed or automated matching exists.

### Refund and reversal

Refund is a separate financial aggregate linked to the original Payment and Order. It has an
immutable request amount, reason, requester, approval decision, execution Attempts, and Audit
history. Original Payment Attempts are never changed or deleted.

Every Refund requires explicit Owner approval with live Session MFA. A Refund may be full or
partial; this does not activate partial payment or split tender. The cumulative successful
Refund amount may not exceed the Payment's successful amount. Manual cash-return and
bank-transfer-return evidence may be recorded by an Owner or Branch Manager with the exact
execution capability and MFA. A failed execution Attempt is immutable and may be retried with
a new idempotency key. Provider-dependent execution remains unavailable and fails closed as
`provider_not_configured`; it cannot be reported as succeeded without provider authority.

Refund success updates only Payment refund totals and status. It does not cancel, reopen, or
otherwise mutate Order or Preparation. Provider reversal or disputed settlement is evidence
for a new reconciliation case, not an implicit Refund or a rewrite of the original success.

### Authorization and Audit Evidence

POS 2F adds distinct capabilities for bank-evidence submission/read, reconciliation review,
Refund request/read, Refund approval, and Refund execution. A cash capability never grants
bank or Refund authority. Non-Owner Branch access continues to require the capability,
effective Role Assignment, effective User–Employee relationship, and effective Employee
Branch Assignment. Owner authority never requires an Employee record. PIN is not MFA.

All new financially significant operations append registered Organization Audit Evidence in
the same transaction as their business mutation. Human provenance comes only from sealed
Identity authorization. Payment settlement temporarily retains the append-only legacy
`audit_events` row required by ADR-0016 while also requiring the exact canonical receipt.
Historical legacy rows are retained without invented Organization, Session, or assurance
provenance. Compatibility dual-write is bounded to this settlement transition and is removed
only through a later reviewed contract migration.

### Database and transaction authority

Application owns business decisions. PostgreSQL independently protects exact scope, state,
idempotency, immutable evidence, cumulative Refund bounds, live authorization, canonical
Audit receipt, and settlement handoff completion. Runtime roles receive no generic mutation
on Payment evidence, reconciliation, Refund, or private transition relations.

The global lock order is Order, Payment, existing Attempt/evidence rows in stable identity
order, Refund/Reconciliation aggregate, Preparation Dispatch, Outbox identity, and Audit
completion. External provider or bank communication never occurs while these locks are held.
No external communication is implemented by this decision.

Forward migrations follow ADR-0010. Evidence is never fabricated during backfill. Because
authority and grants contract at the activation point, the ADR-0016 stop/drain/checkpoint/
migrate/deploy/provision/probe barrier remains mandatory; old binaries fail closed after the
authority switch.

## Considered options

- Trust an operator's bank-transfer assertion directly: rejected because it would make a
  caller-controlled claim equivalent to financial authority.
- Wait for a provider before implementing any noncash workflow: rejected because controlled
  bank-origin evidence and review can be completed without pretending that automation exists.
- Generalize one settlement endpoint and capability across methods: rejected because method
  proof and authority differ, and a broad capability would weaken the cash boundary.
- Model Refund as a negative Payment Attempt: rejected because approval, execution, retry,
  unknown outcomes, and cumulative bounds form an independent lifecycle.
- Rewrite historical legacy Audit rows: rejected because missing provenance cannot be
  reconstructed safely.
- Add Cash Session and drawer accounting inside Payments: rejected because Cash Management
  owns that state and is not implemented or authorized by this milestone.

## Consequences

POS 2F can be engineering-complete without an external provider. Cash and controlled manual
bank evidence are the supported methods; QR automation, card/gateway, provider callbacks,
provider Refund execution, and Cash Management ledger coordination remain unavailable.
Partial payment, split tender, and multiple successful methods per Order remain deferred.

This decision grants no deployment, Production migration, real payment/refund, external
onboarding, Operational Acceptance, First Branch readiness, or Production Authorization.
