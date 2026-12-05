---
status: accepted
date: 2026-12-05
---

# ADR-0016: POS 2E Settlement and Worker Authority

**Document status:** CANONICAL

**Decision status:** Accepted

**Implementation status:** Implemented and integrated by PR #195 at `99e4f76b8127f6374f13bf5a3040373f13cf06ce`; not deployed

**Owner classification:** `OWNER_DELEGATED_POS_2E_TECHNICAL_DECISION`

**Decision date:** 2026-12-05

## Context

ADR-0012 requires one Payment Application transaction to persist successful settlement, the unique Preparation Dispatch, its Outbox event, and audit evidence. ADR-0015 assigns Preparation recovery decisions to Application and uses a token-fenced database lease for worker execution. At this decision's adoption point, the implementation merged by PR #194 strengthened pair consistency and transaction binding, but three authority gaps remained for the later PR #195 implementation to close:

1. ordinary runtime SQL can construct Payment and Payment Attempt rows whose shape opens the Preparation handoff context;
2. a worker-provided terminal classification can be retained and later treated as quarantine evidence without proving the classified condition; and
3. the shared worker role can read stored lease tokens from the base Attempt relation.

These are provenance and least-privilege gaps. They do not change Payment, Preparation, retry, or kitchen business policy.

## Decision

### Settlement authority

Successful settlement uses a Payment-owned trusted transition interface coordinated by `Payments::Application::UseCases::ConfirmSettlement`. After the existing Order-then-Payment locks, the interface revalidates the live Identity Session, actor, scoped role, Workforce evidence where applicable, Organization/Branch ancestry, and the fixed `pos.payments.cash.confirm` capability through a fixed-search-path PostgreSQL owner function. The raw authenticated Session secret is supplied only as a bind value and matched to its stored digest; it is neither persisted nor logged.

The function derives authoritative database time and binds a private, one-use context to the current backend and transaction, exact Order, Payment, new Attempt identity, method, amount, currency, idempotency identity, actor, Session, correlation, authorization evidence, fixed producer, and expected database transition. Effective Workforce assignment is row-locked with the other authority evidence so concurrent revocation fences completion. Application Domain behavior remains authoritative for settlement rules. Database guards independently require the persisted Attempt and Payment outcome, exact correlation-bound Payment Audit event, and eligible Dispatch or late-review reference to match the context before completion. A Preparation settlement context may exist only for that applied transition. Preparation consumes the verified fact and never infers successful settlement from caller input.

The runtime role loses broad Payment/Attempt mutation. Initial unpaid Payment creation remains available only through the existing authorized Order-confirmation transition. Settlement-critical writes are performed only by the Payment transition interface. Owner/migration credentials remain outside the runtime guarantee.

The current bounded runtime authority is cash confirmation. Existing internal Phase 1 bank-transfer behavior remains characterized under privileged development/test ownership but is not exposed through the runtime authority interface because no approved bank-settlement capability or authoritative evidence contract exists.

### Why no new signing key

Four approaches were evaluated:

| Approach | Decision | Reason |
|---|---|---|
| Database-owned transition callable with row identifiers only | Rejected | The shared runtime principal could invoke it directly; `SECURITY DEFINER` changes privilege, not caller legitimacy. |
| Application-signed authorization envelope | Rejected for this campaign | It can resist database-only forgery, but introduces key injection, custody, rotation, overlap, revocation, canonical signing, and incident procedures that the current repository and deployment do not supply. A signature would prove only possession of that new key. |
| Separate settlement authority process or database credential | Rejected | A second connection cannot share the required local PostgreSQL transaction without disproportionate redesign and new Production credential/infrastructure work. |
| Existing live Identity Session plus database revalidation | Selected | It already supplies a separately held raw secret, persisted verifier, actor/role/Workforce/Branch facts, capability vocabulary, expiry/revocation, and the transaction-compatible pattern used by Order and Preparation commands. |

No Payment signing key is introduced. Session secret custody, expiry, revocation, and rotation remain owned by the existing Identity Session design. This decision does not claim protection after compromise of both the application Session secret and the runtime database credential.

### Recovery evidence and decision ownership

`Preparation::Application::DispatchRecoveryPolicy` remains the canonical owner of the two-minute lease, eight-attempt budget, bounded backoff, retry/skip/quarantine decision, and terminal classification vocabulary. PostgreSQL keeps defensive ceilings and concurrency constraints but does not independently define a competing recovery policy.

Every retained failure is bound to the exact Outbox event, Dispatch where present, Attempt, system invocation, failure reference, producer, decision time, and available immutable source fingerprint carried across an intake rollback. Its database-derived facts include the event payload/digest, expected Dispatch payload, Dispatch/Order scope and state, schema/item counts, Attempt number, and retained Ticket facts where present. Database-verifiable terminal conditions are derived again from locked persisted rows. A classification string or arbitrary JSON value is never sufficient. Transient dependency failures remain retryable. Transaction-control failures without durable terminal facts are transient rather than immediate quarantine.

Quarantine revalidates its evidence and current Attempt history under lock, is unique per event, and remains visible to readiness. Retry exhaustion counts retained failed Attempts. Historical evidence is never fabricated.

### Worker lease confidentiality and ownership

The Preparation worker role loses `SELECT` on the base Attempt relation. Candidate discovery uses a narrow owner-function projection that excludes `lease_token`. A successful claim returns a new opaque token only to that caller; active validation, heartbeat, success, and failure use operation-specific functions and do not echo stored tokens. Readiness and ordinary Application objects expose no lease token and do not describe `lease_owner` as authenticated identity.

All current worker instances share one database login. PostgreSQL therefore cannot authenticate one process independently from another. The established guarantee is limited to current, unexpired, non-enumerable lease capability plus database fencing. A process that obtains another process's in-memory token can use it, and a holder of the shared worker credential can compete to claim unleased work. Independent worker identity requires separately governed infrastructure and credentials.

### Migration and deployment compatibility

Applied migrations are never rewritten. Forward migration adds the private transition/evidence structures and versioned interfaces, verifies historical compatibility, updates guards, and contracts unsafe grants. Because old code requires the grants being removed, ordinary dual-running compatibility would preserve the bypass. Deployment therefore uses a controlled fail-closed barrier:

1. stop settlement entry and drain Preparation scheduling/execution;
2. wait for active leases to complete or expire;
3. acquire the deterministic cutover locks, verify preflight queries atomically, and satisfy backup/restore criteria;
4. apply the forward migration with explicit lock and statement timeouts;
5. deploy the matching application code and converge the provisioner;
6. run actual-role settlement, worker, privilege, and readiness probes; and
7. resume traffic only after verification.

Old binaries fail closed after the authority switch. Before the switch, rollback may remove unused expanded objects. After protected evidence is written, recovery is roll-forward; broad legacy grants must not be restored as rollback. No Production migration, secret, role, or deployment is performed by this repository campaign.

## Consequences

The selected modules are deep at operation-specific seams: Payment Application learns one transition interface, and Preparation Application learns capability-free candidate and evidence-bound failure interfaces. PostgreSQL hides authorization verification, private contexts, row guards, fencing, and evidence linkage behind those interfaces.

The design preserves existing transaction atomicity, idempotency, lock order, Payment truth, late-success review, retry budget, backoff, lease expiry, quarantine visibility, and Preparation execution. It adds a maintenance barrier and relies on the existing Identity Session infrastructure for runtime cash-settlement authority. It does not establish a bank-settlement authority, independent worker identity, Production readiness, or First Branch readiness.
