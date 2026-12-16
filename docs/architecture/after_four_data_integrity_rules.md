# AFTER FOUR — Data Integrity Rules

**Document status:** CANONICAL

**Last reconciled:** 2026-12-16

Application validation provides useful errors; PostgreSQL is authoritative for invariants that must
survive concurrency, retries, alternate writers, and process failure.

## Hierarchy and tenancy

1. Every Branch references exactly one Brand directly.
2. Every workforce account references exactly one Brand.
3. Owner assignment is unique by Owner; a Brand may have multiple Owners.
4. Composite keys/FKs prevent cross-Brand account, Branch, Permission Profile, Employee, and membership
   relationships.
5. Operational records retain immutable Brand/Branch attribution where historical evidence requires it.
6. No Organization column or fallback ancestry exists.

## Authentication and authorization

1. Exactly one Platform Root identity may exist.
2. Root, Owner, and workforce sessions reference only their own identity plane.
3. Password/security lifecycle changes revoke affected sessions.
4. A workforce membership is unique for an account/Branch active relationship and pins one eligible
   published/superseded revision.
5. Grants are unique by revision and exact code/dimension.
6. Titles, Employee assignments, and client claims are never persisted as runtime permission evidence.

## Lifecycle and immutable evidence

1. State columns accept only declared values and valid timestamp/actor shapes.
2. Terminal or historical commercial/financial facts are not deleted or silently rewritten.
3. Append-only audit, ledger, movement, event, and evidence tables reject destructive ordinary writes.
4. One command idempotency key identifies one semantic request; mismatched replay conflicts.
5. Cancellation lifecycle uses `awaiting_approval`, `executed`, and `closed`; active-case uniqueness is
   enforced per Order.

## Catalog

1. Category/Product/Variant codes are unique within their Brand and entity namespace.
2. Effective published Price intervals do not overlap for the same Branch/Variant commercial key.
3. Published commercial history is immutable; corrections create new evidence.
4. Branch assortment/menu/availability references same-Brand Catalog and Branch records.
5. A sold Order Item retains exact Price/publication and product/modifier snapshots.

## Orders, Payments, and Preparation

1. Order number and command receipts are Branch-safe and idempotent.
2. Successful funding and attempt activity are consistent; unknown outcomes require reconciliation.
3. Successful refunds cannot exceed eligible funded value.
4. Preparation dispatch is created from eligible fully paid Order evidence and consumed exactly once.
5. Preparation tickets/items retain immutable Order-source fingerprints.
6. Cancellation fences prevent new preparation/payment success after operational cancellation.

## Cash, inventory, customer, and loyalty

1. One eligible open Cash Session exists per drawer/operating boundary.
2. Counts, discrepancies, handovers, and movements retain actor/time/reason evidence.
3. Inventory movements are authoritative and immutable; positions cannot cross material/Branch scope.
4. Customer phone admission is unique within the implemented Brand namespace.
5. Loyalty ledger entries are immutable and balance-affecting operations retain source evidence.
6. Daily Closing revisions are immutable and finalization fails while authoritative blockers remain.

## Migration safety

Schema migrations must set bounded lock/statement timeouts where contraction could block, validate data
before adding constraints, and fail closed on ambiguous ancestry. Development/test cleanup may be
destructive only after local/disposable identity is proven. Production connections and data are outside
the authorization of repository modernization.

## Historical link map

<a id="5-historical-snapshots-and-effective-dates"></a>
<a id="50-catalogpricing-mvp-rules"></a>
<a id="6-immutable-confirmed-transactions"></a>
<a id="9-inventory-and-weighted-average-integrity"></a>
<a id="15-audit-approval-and-retention-requirements"></a>

