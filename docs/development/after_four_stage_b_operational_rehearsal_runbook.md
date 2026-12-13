# AFTER FOUR Stage B First-Branch Operational Rehearsal

**Document status:** ACTIVE

**Verification state:** Automated simulation complete; physical full-shift rehearsal and Owner sign-off pending

**Date:** 2026-12-13 (Asia/Tokyo)

## 1. Purpose and safety boundary

This runbook is the one-day rehearsal and sign-off package for the first 50-seat Branch. It covers Cash Session custody, dine-in and takeaway Orders, cash and manually verified bank payment, Preparation, cancellation, remake, Refund, handover, count, variance, Daily Closing, historical reads, and interruption recovery.

The repository has automated simulations for these states. The physical rehearsal has not occurred. Do not mark an external step complete without named actors, timestamps, retained application evidence, and—where required—physical drawer or authorized-bank-source evidence.

Use only an expressly authorized non-Production or launch-rehearsal environment until Production authorization is granted. Do not use invented bank details, submit a real transfer, or claim a real payout merely to make the checklist pass.

## 2. Identities, routes, and prerequisites

Normal business operation uses the workforce identity plane, not Platform Root and not the equal-Owner control-plane Session.

- Owner control plane: `/owner/sign-in` then `/owner/administration`.
- Owner business-user provisioning: **Owner business access** on `/owner/administration`; accept through `/workforce/invitation`.
- Business-user sign-in: `/sign-in`.
- Business passkey enrollment and Session MFA: `/security`.
- Operational dashboard: `/dashboard`.
- POS: `/pos`; Orders and financial recovery: `/orders`; Preparation: `/kitchen`.
- Cash custody: `/cash`; Daily Closing: `/daily-closing`.

Before the rehearsal, verify and record:

- [ ] The selected environment and database are explicitly authorized and are not Production unless Production is separately authorized.
- [ ] The Branch is the intended AFTER FOUR Hội An Branch, timezone `Asia/Ho_Chi_Minh`.
- [ ] The Owner has an active normal business User, User–Employee link, `owner` Role Assignment, and effective Branch Assignment.
- [ ] Each Manager/Staff participant has an individual User and effective Branch Assignment; no shared login is used.
- [ ] Owner and Branch Manager have enrolled business WebAuthn credentials and can establish required Session MFA.
- [ ] The physical shared drawer is empty of unrecorded movements and the approved opening float is 2,000,000 VND.
- [ ] The printer, tablet/terminal, network, and power-recovery procedure are available for physical testing.
- [ ] Real bank configuration, if used, passed the procedure in §3. Otherwise bank collection remains fail closed and the bank scenarios are marked `BLOCKED`, not simulated as real.
- [ ] The prior Operating Day has no open Cash Session, discrepancy, handover, reconciliation case, Refund, cancellation case, or remake.

## 3. Owner bank-beneficiary activation procedure

This procedure requires a separately authorized real bank destination and the stable runtime secret `AFTER_FOUR_BANK_BENEFICIARY_ENCRYPTION_KEY`. The decoded key must be exactly 32 bytes, be stored in the environment's approved secret manager, be backed up independently, and never be committed or pasted into tickets, logs, screenshots, or this runbook. Changing or losing the key makes retained ciphertext unreadable; key rotation requires a separately reviewed re-encryption plan.

1. Obtain the bank name, exact account holder, and account identifier from an authoritative bank statement or account-management screen. A chat message or customer screenshot is insufficient.
2. If QR will eventually be enabled, obtain the raw approved EMVCo TLV payload from the authoritative source. Do not use an image decoded from an unknown or customer-provided QR. The current POS validates and retains the payload but does not render a scannable QR.
3. Sign in at `/owner/sign-in`, open `/owner/administration`, select the exact Brand, Organization, and Branch, and locate **Activate bank beneficiary configuration**.
4. Enter only the bank name, account holder, account identifier, and optional raw QR payload. Never enter an online-banking password, API credential, OTP, recovery code, or card secret.
5. Select **Verify & activate configuration** and complete the action-bound Owner WebAuthn step-up. Record the returned configuration version, digest, masked account suffix, actor, and timestamp. The raw account identifier must not appear in the retained evidence.
6. Leave QR collection disabled in the current UI. A separately reviewed renderer or authoritative bank-provided display is required before scanning can be tested. When one exists, scan it on a separate trusted device with the official banking application without authorizing or submitting a transfer; confirm the destination bank, holder, account identifier, currency, Order amount and reference against the authoritative source.
7. Run non-financial exact, wrong-amount, duplicate-reference, delayed/unmatched, and bank-source-unavailable rehearsals using authorized test evidence. A customer assertion must never settle an Order.
8. If any destination, amount, reference, checksum, or Branch scope differs, stop bank collection and revoke the active version on `/owner/administration`. Replacement creates a new immutable version; it never edits history.

Production bank transfer stays disabled until this procedure has signed evidence. Server TLV/CRC validation alone is not destination validation.

## 4. Full-shift scenario matrix

Each row must be marked `PASS`, `FAIL`, `BLOCKED`, or `NOT_RUN` in the operator record. “Expected” describes required behavior, not an observed result.

| Scenario | Preconditions and responsible role | Operational steps | Expected state and financial effect | Audit evidence and failure handling | Pass criterion |
|---|---|---|---|---|---|
| 1. Open Cash Session | Approved 2,000,000 VND physical float; no active Session. Named Staff/Manager/Owner custodian. | Sign in through `/sign-in`; select Branch; open `/cash`; physically count; enter 2,000,000; open Session. | One `SHARED` drawer and one active Session; custodian named; expected and counted opening both 2,000,000; no revenue. | Opening count, actor, idempotency key, time. If count differs, enter reason and retain discrepancy; never silently top up. | One active Session reloads with exact custodian/count and no duplicate opening. |
| 2. Staff authorization | Active User, Employee link, Branch Assignment, Role. Staff plus Owner/Manager reviewer. | Sign out/in; verify correct Branch; attempt ordinary POS action and one Owner-only action. | Ordinary Staff action allowed; Owner-only action denied without leaking data. | Authentication/authorization event and safe denial code. Suspend operation if Branch or role is wrong. | Correct positive and negative authorization; no shared Session. |
| 3. Dine-in Order | Active Session and published menu/Price. Staff. | `/pos`: create dine-in draft, add items, reprice, confirm. | Confirmed Order has immutable quoted items and exact VND total; Payment unpaid; no cash change yet. | Order/audit IDs and Price provenance. On stale Price, reprice and ask customer before confirmation. | Reload shows identical Order, items, channel, and total. |
| 4. Takeaway Order | Same as scenario 3. Staff. | Create and confirm a takeaway Order. | Separate confirmed Order and unpaid Payment; no cross-order evidence. | Order/audit IDs. Resolve stale menu through authoritative refresh. | Both Orders remain distinct and Branch-scoped. |
| 5. Cash payment | Confirmed unpaid Order; active custodian; cash received. Custodian. | In `/orders`, select exact Order; confirm exact locked balance as cash once; reload. | Payment fully paid; one successful Attempt; one customer-receipt movement; one Preparation dispatch; expected cash increases once. | Payment Attempt, movement source ID, dispatch/outbox, audit. On response loss, read recovery/activity before retrying the same key. | Payment, movement, and dispatch each exist exactly once; duplicate command replays. |
| 6. Bank payment | Active, scan-verified real beneficiary and authorized bank source. Observer then different Owner/Manager reviewer. | Show server instructions; customer transfers; observer verifies actual credit and records reference/digest/time; different reviewer approves exact reconciliation. | Payment settles only after authoritative observation and review; no drawer movement; Preparation dispatches once. | Configuration version/digest, observer/reviewer IDs, evidence/case/decision. If source unavailable, wrong, duplicate, delayed, or unmatched, keep reconciliation open and do not dispatch. | Actual credit maps once to correct Order with two distinct actors and retained evidence. |
| 7. Preparation and handoff | Settled Order and dispatch. Kitchen Staff. | `/kitchen`: accept ticket, start items, complete items/ticket, record handoff. | Preparation progresses queued → in progress → completed; financial state unchanged. | Ticket/item receipts, actor/time, audit/outbox. On reload/restart, use retained status; do not recreate ticket. | One ticket/item set, exact Order snapshot, no duplicate dispatch. |
| 8. Unpaid cancellation | Unpaid draft/confirmed Order; Staff/Manager/Owner. | In `/orders`, request cancellation with reason before work starts. | Order cancelled; no Refund; queued work fenced/cancelled if present. | Cancellation case/events and reason. Unknown Payment outcome blocks closure. | No successful Payment or Refund invented; case can close only when blockers clear. |
| 9. Paid/post-start cancellation | Paid Order with Preparation started. Staff requester, Owner approver. | Request cancellation; Owner completes action-bound WebAuthn approval. | Order cancelled operationally; separate exact Refund obligation; original Payment and Preparation preserved; consequence recorded. | Exact action intent binds user, Session, Branch, case, Order, and decision. If factor/intent expires or differs, obtain a new challenge; do not reuse evidence. | One executed case, one fence/consequence, and unresolved Refund remains visible. |
| 10. Remake | Started/completed affected item and approved exception. Staff requester, Owner approver, kitchen executor. | Request linked remake; Owner approves; queue and complete replacement work. | One `PreparationRemake`; original item unchanged; no new Order, Payment, or customer charge. | Remake request/approval/queue/completion events. If not approved or original work never started, reject. | Completed remake links exact case/item and adds zero sales. |
| 11. Refund | Approved Refund. Owner approver and different Owner/Manager executor; cash executor is current custodian or recorded Owner recovery actor. | Persist intent; perform controlled physical cash payout or manual bank payout; record evidence and bank reference where applicable; reload recovery. | Refund succeeds once; Payment refunded amount advances once; cash method adds one cash outflow, bank method adds none. | Approval/execution actors, immutable attempt, evidence digests, cash source movement. On timeout/unknown, stop and read recovery; never create a new key or claim payout success. | Actor separation, exact amount/method, one payout fact, one cash movement where applicable. |
| 12. Authorized movement | Proven need for top-up/correction. Owner approver, different current custodian executor. | Owner authorizes exact amount/reason; custodian executes and physically moves cash. | One top-up/correction movement; expected cash changes; sales unchanged. | Authorization, execution, source classification, evidence digest. If actors match or Session closed, fail closed. | Movement appears once and Daily Closing revenue excludes it. |
| 13. Custody handover | Active outgoing Session; different incoming actor physically present. | Outgoing actor counts and requests handover; incoming actor independently verifies count and accepts. | Predecessor closes through handover; successor Session opens with carried count; custody changes once. | Both actors, expected/actual/variance, request/acceptance keys. Disagreement keeps outgoing custody and opens visible discrepancy. | Distinct actors and exactly one successor; no float duplication. |
| 14. Closing count and variance | Active custodian; all cash movements recorded. Custodian, then Owner for nonzero variance. | Physically count; record actual and reason; if nonzero, Owner records disposition and any separately authorized linked correction; close. | Expected/actual/variance persist; no tolerance/write-off; closed Session is immutable. | Count, discrepancy, disposition, correction link, actors. Do not edit earlier movement/count. | Reload retains exact variance even after disposition; close only when guards pass. |
| 15. Daily Closing | Operating Day complete; all finalization blockers cleared. Manager/Owner prepares; Owner finalizes. | `/daily-closing`: prepare provisional; inspect source references/totals/blockers; Owner performs exact WebAuthn step-up and finalizes. | Immutable final revision in `Asia/Ho_Chi_Minh`; gross, Refund, net, cash, bank, drawer, cancellation, and remake totals derive from sources. | Source IDs/counts/digests/fingerprint, actor/time. Any open Session, discrepancy, handover, unknown Payment, reconciliation, Refund, cancellation, or remake blocks finalization. | Blocker-free final reloads identically and traces every total to source facts. |
| 16. Historical retrieval | Final report exists. Owner/Manager with read authority. | Reload browser/application; reopen `/daily-closing` for day; inspect `/orders`, `/cash`, and activity history. | Same final revision and immutable source history; later authoritative fact creates linked correction revision, never edit/reopen. | Read and correction audit evidence. Treat mismatch as incident; preserve original records. | Hash/source references and financial totals match the finalized evidence. |
| 17. Browser/network interruption | Known Order/payment/refund command in progress. Operator. | Before-acceptance case: disconnect before submit and reconnect. After-acceptance case: interrupt response after server acceptance; reload authoritative recovery/activity. | Before acceptance creates nothing; after acceptance retains exactly one command result and safe replay. | Idempotency key, command receipt/activity, safe error code. Never infer failure from a missing response. | No duplicate settlement, payout, movement, dispatch, or case event. |
| 18. Application restart | Durable state exists and no command is being fabricated. Operator plus technical observer. | Stop only the authorized local/non-Production application process; restart against same disposable/rehearsal database; sign in and reload all active work. | Database state survives; Sessions follow configured auth semantics; pending financial/operational cases remain visible. | Process timestamps, health check, pre/post IDs and counts. If database identity differs, stop immediately. | Pre/post control totals and identities match; recovery reads succeed without mutation. |

## 5. Automated simulation package

From `backend/`, the non-Production simulations run only through the repository-owned disposable harness:

```bash
PATH=/Users/tad/.rbenv/shims:/opt/homebrew/opt/postgresql@18/bin:/opt/homebrew/bin:/usr/bin:/bin \
  script/run_disposable_tests \
  spec/requests/cash_sessions_spec.rb \
  spec/requests/pos_payment_operations_spec.rb \
  spec/requests/order_operational_recovery_spec.rb \
  spec/requests/daily_closings_spec.rb \
  spec/integration/stage_b_peak_load_rehearsal_spec.rb \
  spec/integration/stage_b_backup_restore_rehearsal_spec.rb
```

Additional concurrency and failure evidence is exercised by:

```bash
PATH=/Users/tad/.rbenv/shims:/opt/homebrew/opt/postgresql@18/bin:/opt/homebrew/bin:/usr/bin:/bin \
  script/run_disposable_tests \
  spec/domains/orders/infrastructure/transactions/order_operations_concurrency_spec.rb \
  spec/services/payments/concurrent_confirmation_spec.rb \
  spec/services/payments/deadline_concurrency_spec.rb \
  spec/services/payments/transaction_recovery_spec.rb \
  spec/integration/payment_database_integrity_concurrency_spec.rb \
  spec/integration/preparation_execution_concurrency_spec.rb \
  spec/domains/preparation/infrastructure/retry_dispatch_concurrency_spec.rb \
  spec/domains/preparation/infrastructure/transaction_recovery_spec.rb \
  spec/domains/identity/infrastructure/active_record_business_action_assurance_spec.rb
```

These commands prove deterministic software behavior in disposable environments. They do not prove real bank connectivity, device ergonomics, staff training, physical custody, printer behavior, or Production capacity.

## 6. Physical evidence record and sign-off

Record only safe references: environment, Branch ID, operating day, actor IDs, Order/case/report IDs, configuration version/digest, masked account suffix, timestamps, safe provider reference, and pass/fail notes. Redact customer personal data and never retain passwords, raw passkeys, bootstrap/invitation tokens, account credentials, OTPs, encryption keys, or full bank account identifiers.

- [ ] All 18 scenarios have a status and named observer.
- [ ] Every physical cash count was independently witnessed and matches retained software evidence.
- [ ] A separately reviewed QR renderer or authoritative bank display exists, and its scan showed the approved destination without submitting a transfer. Until then this item is `BLOCKED`.
- [ ] Real bank observation/reviewer separation passed, or bank collection remained disabled and was marked `BLOCKED`.
- [ ] Cash and bank Refund procedures used different approver/executor actors and no blind retry.
- [ ] Interruption/restart recovery produced no duplicate financial or Preparation facts.
- [ ] Daily Closing source references and physical drawer count were reconciled.
- [ ] Owner reviewed all failures/exceptions and recorded remediation or accepted gate.
- [ ] Owner grants Final Operational Acceptance separately.
- [ ] Production deployment/migration authorization exists separately.

Until those boxes have evidence, the correct verdict is `OPERATIONAL_ACCEPTANCE_PARTIAL` even when Stage B software acceptance is complete.
