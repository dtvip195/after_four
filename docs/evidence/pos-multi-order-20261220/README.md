# POS multi-order verification

**Document status:** ACTIVE

The POS opens one empty workspace without writing to the database. The first
item creates a draft on demand. The add-tab action creates an independent
draft. Subsequent commands address the server-assigned Order ID and keep the
existing version and idempotency checks.

Each mounted workspace owns its order, customer form, configuration, command
status and payment state. Commands for a single order serialize. Commands for
different orders can run concurrently. The Branch and workspace lifetime
guards prevent a pending response from updating a different workspace.

Recovery stores open workspace references in the browser session, partitioned
by Brand, operator and Branch. Order contents are loaded through the existing
authorized API. An unresolved draft creation can be reconciled with its
original idempotency key. Closing a tab removes its reference from the
workspace and preserves the server Order and its history. Customers use the
existing name and phone contract. The schema and API contracts are unchanged.

## Headed Chrome

The screenshots use disposable fixtures. The large catalogue prices test exact
integer presentation.

- [Desktop 1440 × 900](pos-1440.png)
- [Small desktop 1280 × 800](pos-1280.png)
- [Tablet 768 × 1024](pos-768.png)
- [Mobile 390 × 844](pos-390.png)
- [Customer modal](customer-modal.png)

## Regression coverage

- Two tabs can have competing in-flight work. A delayed quantity response for
  the first order cannot replace the second order's quantities or notes.
- Customer registration and association target the selected order. Reload
  restores both drafts and the customer and notes belonging to each order.
- Losing the draft creation response recovers the committed Order. Reload and
  adding a product do not create another Order.
- Cash settles one confirmed order while the other remains payable. Reload
  displays the authoritative settlement on the paid order.
- Stale writes reconcile against an authorized order read. Preparation and
  cancellation use their existing domain workflows.
- Cross-Branch denial is exercised in the Manager browser flow. The backend
  request suite covers cross-Brand denial and draft idempotency.
