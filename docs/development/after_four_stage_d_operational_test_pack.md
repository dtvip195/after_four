# AFTER FOUR Stage D First-Branch Operational Test Pack

**Document status:** ACTIVE

**Operational status:** READY FOR OWNER-LED NON-PRODUCTION REHEARSAL

**Date:** 2026-12-13 (Asia/Tokyo)

**Database rule:** use an invocation-owned disposable database or an explicitly authorized non-Production rehearsal database; never Production.

## 1. Purpose and evidence classes

This pack verifies the software workflow and prepares factual first-Branch data entry. Keep these evidence classes separate:

| Class | May become operational fact? | Handling |
|---|---|---|
| Automated software fixture | No | Names must say `synthetic`; disposable DB only |
| Commercial candidate Recipe/BOM | No | Reference only; re-enter only after factual validation and approval |
| Actual supplier document/receipt | Yes | Record supplier/document, received/accepted/rejected quantities and supported actual cost |
| Physical inventory count | Yes | Two-person controlled count where practical; enter exact base quantity |
| Owner/Manager-approved Recipe | Yes | Actual formulation/yield/evidence; approve and activate with step-up |
| Estimated or remembered cost | No | Leave missing/unvalued; do not enter 0 |

Record each scenario as `PASS`, `FAIL`, `NOT_RUN`, or `BLOCKED`, with operator, Branch, timestamp, request ID and screenshot/document reference. Never copy a raw authentication secret into evidence.

## 2. Preconditions

1. Verify local/non-Production environment and exact database target.
2. Verify migration `20261213030000` is UP.
3. Sign in as Staff, exact Branch Manager and Owner test identities with correct Branch scope.
4. Confirm `/inventory` loads and Production is not connected.
5. Prepare factual evidence separately: supplier document, actual material labels/pack sizes, actual Recipe worksheet, calibrated scale/container, and count sheet.
6. Freeze receiving/consumption briefly for opening count or record a clear cutoff.

Abort on wrong environment, unknown Branch, missing authority or any pre-existing unexplained data.

## 3. Software rehearsal with synthetic data

### A. Material and UOM

1. Create synthetic mass, volume and count materials.
2. Verify kg→g, l→ml and each conversion.
3. Reject mass→volume and a package with no positive factor.
4. Attempt duplicate Branch code and verify conflict.
5. Verify another Branch cannot read or mutate the material.

### B. Supplier and receiving

1. Create a synthetic supplier.
2. Receive one material with accepted/rejected quantity and verified synthetic cost evidence.
3. Receive another with missing cost.
4. Verify normalized quantity, actor/time/document and exactly one receipt movement.
5. Retry the same idempotency key; verify replay, not a second movement.
6. Verify missing cost displays `unvalued`, never `0`.

### C. Opening count and stocktake

1. Count an uninitialized material at zero and another at a positive quantity.
2. Verify both sessions are `counted` and ledger is unchanged before approval.
3. Have Owner/Manager perform WebAuthn step-up and post with a reason.
4. Verify zero becomes authoritative zero, positive variance appends a movement, original lines remain unchanged.
5. Attempt stale and Staff posting; verify rejection.
6. Post a synthetic Receipt after count but before stocktake approval; verify posting applies only the captured variance and preserves that Receipt.
7. Race the first Receipt against an uninitialized opening count; verify posting fails and requests recount rather than erasing or fabricating stock.

### D. Recipe lifecycle

1. Author a clearly synthetic Recipe with two materials, batch yield, serving yield and evidence marker.
2. Reject empty/duplicate/incompatible components.
3. Submit, then verify Staff cannot approve.
4. Owner/Manager step-up, approve and activate at a valid time.
5. Schedule a second version for a later effective timestamp; verify a start before the cutoff uses the first version and a start after it uses the second.
6. Verify the prior version is superseded, retained, and has a non-overlapping effective interval.
7. Confirm no Commercial candidate became effective automatically.

### E. Consumption, cancellation/remake and stockout

1. Start a Preparation Item for a Variant with no effective Recipe: verify manual control continues and no consumption exists.
2. Start a Recipe-backed Item with sufficient initialized stock: verify one consumption, Recipe version and movements.
3. Retry start: verify no duplicate.
4. Cancel after start: verify consumption remains.
5. Process an approved remake: verify its distinct Preparation start creates additional consumption, no customer charge is invented.
6. Try uninitialized and insufficient stock: verify Item start rolls back with intervention; Order/Payment remain unchanged.
7. Use Stage C manual stockout and verify stale POS cannot bypass it.

### F. Waste and cost visibility

1. Record each applicable waste reason with explanation.
2. Verify stock reduces once and waste cost uses the then-current basis when known.
3. Verify inventory value, Recipe standard cost, consumption and waste totals reconcile to movements.
4. Verify unknown costs make totals unavailable, not zero.
5. Verify Staff cannot load management cost report.
6. For a synthetic paid Order, verify gross sales uses the historical Order Item line snapshot, not current Catalog Price.
7. Verify only succeeded Refunds are allocated pro rata, a full Refund removes the applicable net sale, and pending/failed Refunds do not.
8. Verify a remake adds actual consumption cost without duplicating sales.
9. Verify management gross margin is net cohort sales less actual consumption cost; contribution after waste is separate and both are labeled non-accounting.
10. Break one synthetic source link or leave cost unvalued and verify the dependent result becomes missing, never zero.
11. Generate more than one movement page, load the next cursor and verify stable order with no duplicates or gaps.

## 4. Factual activation procedure

1. **Material register:** Owner/Manager confirms name, kind, base/purchase unit, pack factor, storage/perishable/lot needs and provenance for each actual item.
2. **Supplier evidence:** create only actual suppliers and retain document references. Do not imply invoice payment.
3. **Opening count:** at an announced cutoff, physically count every activated material. Record uncounted items as `NOT_INITIALIZED`, not zero.
4. **Recipe register:** enter actual MAKE formulas/yields from trials. Reviewer compares the physical worksheet before approval.
5. **BUY mapping:** link only confirmed BUY finished variants and receive actual quantities/cost evidence.
6. **Activation:** Owner/Manager approves Recipe and stocktake with action step-up. Activate incrementally, not all menu items blindly.
7. **Reconciliation:** compare receipt/count/consumption/waste movement totals at end of rehearsal day.

## 5. Daily operating procedure

- Receiving operator checks supplier, unit/factor, accepted/rejected quantity, document and cost assurance before posting.
- Preparation start is the single consumption point. An intervention is resolved by factual receipt/count, manual stockout, or existing cancellation/remake policy—never fictitious stock.
- Record waste promptly with explanation.
- Use a controlled stocktake cutoff; reviewer posts variance with a reason.
- Review uninitialized/unvalued materials and movement reconciliation daily during launch stabilization.

## 6. Stop conditions

Stop and preserve evidence when:

- environment/Branch/database is unexpected;
- a retry creates duplicate receipt/consumption/movement;
- balance becomes negative;
- a candidate/unapproved Recipe is consumed;
- a missing cost displays as zero;
- historical evidence can be edited/deleted;
- Item start changes an accepted Order or Payment;
- cross-Branch data is visible.

Do not repair with direct SQL. Open a defect and use a separately authorized forward correction.

## 7. Exit criteria

Software rehearsal can pass independently. Operational inventory acceptance requires actual material master, actual physical opening count, actual approved Recipes for activated MAKE items, actual BUY/supplier evidence, Staff training, and a reconciled rehearsal. Missing facts keep operational status `STAGE_D_OPERATIONAL_ACCEPTANCE_PARTIAL`.
