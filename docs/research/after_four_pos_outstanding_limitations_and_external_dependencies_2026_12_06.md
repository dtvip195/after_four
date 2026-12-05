# AFTER FOUR — POS Outstanding Limitations & External Dependencies

**Document status:** ACTIVE

**Recorded:** 2026-12-06 (Asia/Tokyo)

## Backend/API dependencies

| Dependency | Why frontend cannot close it |
|---|---|
| Complete Branch-scoped mutable Order read | Required for truthful Draft recovery after reload; summary data is insufficient. |
| Reconciliation Case and Refund detail reads | Required to reconstruct current command aggregates after reload; activity is history, not aggregate state. |
| Production MFA enrollment/initiation | Capability checks fail closed without a real action-bound ceremony. |
| Provider/card/QR and automated bank contracts | No approved server integration or settlement authority exists. |
| Cash Session/drawer management | No owning workflow or contract exists. |
| Cancellation, remake, station/capacity, printing, handover, Order close | No approved domain/application workflow exists. |
| Split/partial tender | Explicitly deferred; exact balance only remains authoritative. |
| Inventory/Recipe operational integration | Outside current POS frontend contracts. |

## Operational and governance dependencies

- Production environment, secrets, domain/TLS, monitoring, alert ownership, incident response,
  backups, restoration, and support escalation.
- Real device, printer, network-loss, accessibility/assistive-technology, and peak-load trials.
- Staff roles, training, cash/refund/reconciliation procedures, rehearsal, and acceptance.
- Published commercial data authority, First Branch approval, Operational Acceptance, and
  Production Authorization.
- Official logo/marketing identity and any future dark theme.

## Frontend follow-up after contracts exist

When the owning contracts are approved, the next frontend sequence is: complete Draft
recovery, durable financial detail reload, production MFA ceremony, then only the operational
workspaces explicitly authorized by their domain owners. Each remains a separate scoped
change; this program does not pre-authorize them.

