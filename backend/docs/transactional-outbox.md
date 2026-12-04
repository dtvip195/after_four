# Transactional outbox boundary

**Document status:** ACTIVE

**POS 2E update:** ADR-0015 authorizes the existing `preparation.dispatch_requested` event's bounded consumer. Phase 0 changes no runtime behavior; Phases 1 and 4 implement and harden the acceptance/retry path described below.

Implementation Phase 1 creates `outbox_events` and writes `preparation.dispatch_requested` in the same transaction as eligible full settlement and the unique Preparation Dispatch. It also schedules the independent pending-payment expiration job through Solid Queue.

The delivery boundary is:

1. the business state and `outbox_events` row commit in the same PostgreSQL transaction;
2. an Active Job receives only the outbox identifier after commit;
3. the worker claims and accepts idempotently, recording attempts and retry timing;
4. external I/O never runs inside the business transaction;
5. queue delivery is not the source of business truth and never replaces a domain record such as Preparation Dispatch.

At the POS 2E starting baseline, the consumer, claim protocol, attempt writer, and Preparation Ticket creation are not implemented, so events remain durable with `status = pending`. POS 2E uses Solid Queue/Active Job and the existing Outbox identity; it adds no broker or second queue. The consumer marks the Outbox event published only in the same transaction that creates or verifies the unique Ticket/Items, appends canonical system Audit Evidence, records the attempt, and transitions the Dispatch. Failure leaves the event retryable and never changes Payment truth.
