# AFTER FOUR — POS Operational Readiness Assessment Update

**Document status:** ACTIVE

**Assessment date:** 2026-12-06 (Asia/Tokyo)

**Assessment state:** `FRONTEND_READY_WITH_EXTERNAL_OPERATIONAL_DEPENDENCIES`

**Authority boundary:** This is an engineering readiness assessment. It is not Operational
Acceptance, First Branch approval, deployment approval, or Production Authorization.

## Readiness matrix

| Capability | Evidence | Classification |
|---|---|---|
| Session, Branch scope, CSRF and command readiness | Authenticated real-API flows, read-only restored session behavior, Branch Staff denial, cross-Branch concealment | Frontend ready; production identity/MFA ceremony external |
| Menu, quote, Draft, item editing, repricing and confirmation | Live Catalog/Orders contracts, server totals, optimistic versions, exact error states | Ready within current API; Draft recovery external |
| Exact cash settlement | Consequential confirmation plus backend exact-balance settlement | Ready within current bounded workflow |
| Bank evidence and reconciliation | Evidence form validation, confirmation, real approval flow, redacted activity | Ready within current workflow; no automated bank/provider intake |
| Refund operations | Request/approval/execution separation, confirmations, real Owner/Staff authority proof | Ready within current manual workflow; production MFA and durable detail read external |
| Preparation execution | Queue/detail, item start/complete, final Ticket confirmation, cursor-window polling | Ready within current workflow; station/capacity/handover absent |
| Financial review | Human status/method labels, redacted activity, cursor continuation | Ready within existing read; no standalone Case/Refund reconstruction |
| Recovery | Unknown outcome, idempotent retry, request ID, field errors, retry timing, stale-version refresh | Frontend ready |
| Accessibility/responsive | Semantic labels/focus, non-color statuses, 44px operational targets, no overflow at 390/768/1440 | Engineering evidence complete; real hardware/AT certification external |
| Design governance | Canonical Design System, Decision Register, ADR-0019, authenticated showcase | Ready for current internal scope |
| Deployment and live operations | No environment, monitoring, support ownership, training, runbook exercise, or production MFA proof in this program | External dependency; not authorized |

## Operational hazards that remain blocked

1. A restored Draft cannot be reconstructed because the current read model does not return
   its complete mutable items/version.
2. Reconciliation Case and Refund command results cannot be reconstructed after reload from
   a dedicated detail route.
3. Production action-bound MFA enrollment/initiation has no browser contract.
4. Cash drawer/session control, cancellation/remake, station routing/capacity, printing,
   handover, Order closure, provider/card/QR, automated bank observation, and split tender do
   not exist as approved workflows.
5. Deployment, monitoring, incident ownership, staff training, rehearsal, First Branch
   approval, and Production Authorization remain separate gates.

## Conclusion

The implemented frontend is fit for continued integrated engineering and controlled
non-Production evaluation of the workflows the backend actually supports. It is not a
complete cafe operating system and must not be represented as Production-ready until the
external capability and governance gates above are closed by their owners.

