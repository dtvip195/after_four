# AFTER FOUR — Internal management reporting policy

**Document status:** ACTIVE

**Decision date:** 2026-12-03

**Authority:** Autonomous Acting Product & Commercial Owner delegation

**Implementation state:** `INTERNAL_ANALYTICAL_MODEL_COMPLETE__APPLICATION_RUNTIME_NOT_AUTHORIZED_OR_CHANGED`

**Actual AFTER FOUR period datasets supplied:** 0

**Commercial Milestone A:** `NOT_COMPLETE`

## 1. Scope and non-scope

This policy completes the internal management-reporting semantics and executable read-only analytical model for Commercial Workstream 03. It does not add a POS screen, database table, API, production job, accounting ledger, tax engine, invoice workflow or actual business report. The model at [management_reporting_period_model.rb](commercial_validation/management_reporting_period_model.rb) accepts attributable inputs; the repository currently supplies no actual AFTER FOUR period dataset.

Every output remains for internal management use. Estimated net operating profit is not formal accounting profit, audited profit, statutory profit or after-tax profit. A passing test proves only model behavior against explicitly synthetic fixtures.

## 2. Delegated reporting decisions

### `AF-COM-DEC-RPT-01` — period and time boundary

Reports use a half-open interval `[period_start, period_end)` and the enforced `+07:00` reporting offset for the current Việt Nam operating context and policy version. An event at the start is included; an event at the end is excluded. Local dimensions are:

| Time bucket | Local hour |
|---|---|
| `BREAKFAST` | 05:00–09:59 |
| `MIDDAY` | 10:00–13:59 |
| `AFTERNOON` | 14:00–17:59 |
| `EVENING` | 18:00–22:59 |
| `OVERNIGHT` | 23:00–04:59 |

Daily and monthly comparisons derive from the same event timestamp and offset. A future timezone-policy change creates a new policy version; it does not rewrite a historical report.

### `AF-COM-DEC-RPT-02` — sales, cancellation and receipt separation

Gross sales, discounts, successful Refunds and explicit cancellation reversals are separate inputs. Net sales is:

`gross sales - discounts - refunds - explicit cancellation reversals`

A cancellation that never reached recognition contributes zero money. A cancellation after recognition requires an explicit full reversal; cancellation count or status alone never reduces revenue. Completed and cancelled Order counts are terminal-outcome counts. Average Order value is `net sales / completed Order count` and is unavailable when that denominator is zero.

Receipts remain separate cash-flow observations. `CASH` and `BANK_TRANSFER` are mandatory reporting dimensions; another method may appear only when explicitly configured for that report. Configuration does not authorize the payment method in the POS or real operation. Corrections reference the original receipt, match Order and method, retain their own evidence and cannot make the base receipt negative at any chronological step. Same-time corrections use immutable receipt ID as the deterministic tie-breaker. The reconciliation difference is:

`net receipts across configured methods - net sales`

It is an exception signal, not profit.

### `AF-COM-DEC-RPT-03` — dimensions and historical reproducibility

The model reports Product quantity mix, Dine-in/Takeaway mix, time-of-day, daily and monthly comparisons. All dimensions derive from the same strict Order and financial-adjustment observations so grouping cannot duplicate the base transaction. Each result retains:

- exact period and offset;
- policy version;
- dataset evidence reference;
- an immutable, inspectable per-input classification and evidence-reference map;
- limitations; and
- deterministic SHA-256 digest of the normalized inputs.

Refunds, cancellation reversals and receipt corrections create new attributable observations with their own immutable IDs, event times, classifications and evidence. They do not silently overwrite or restate the source Order, receipt or historical report assumptions. An adjustment must not predate its source Order. A current-period adjustment may include prior attributable adjustments and reference its preserved source Order from an earlier period; cumulative deduction validation uses that history without counting prior events again in the current-period metrics.

### `AF-COM-DEC-RPT-04` — COGS, profit and assurance state

COGS is the sum of separately supplied Ingredient, packaging and BUY-finished cost components, each with its own classification and evidence reference. An irrelevant component is an explicit evidenced zero, not a blank silently treated as zero. A missing cost component makes COGS, gross profit and margins unavailable. Operating expenses are separately classified.

Gross profit is `net sales - COGS`. Estimated net operating profit is `gross profit - operating expenses`. Rates divide by net sales, use decimal half-up rounding to six fractional places for this internal analytical contract, and remain unavailable when net sales is zero. This is not an approved VND publication-rounding rule. Any provisional input forces `INTERNAL_MANAGEMENT_ESTIMATE`; any required missing input takes precedence and forces `MISSING_INPUT`. Synthetic fixtures force `SYNTHETIC_TEST_RESULT` only when no required input is missing and require `SYNTHETIC-*` evidence labels. Synthetic data cannot be mixed into a verified-period input.

## 3. Exact input contracts

### Order observation

Each Order observation has an immutable ID, event time, terminal reporting status, channel, Product quantities, gross sales, discounts, three direct-cost fields, exact per-field classifications and exact evidence references. Supported statuses are:

- `COMPLETED`;
- `CANCELLED_UNRECOGNIZED`; and
- `CANCELLED_AFTER_RECOGNITION`.

An unrecognized cancellation must contribute zero revenue, receipt and cost amounts. A recognized cancellation must have a separate explicit adjustment that fully reverses its net sale. Partial post-completion customer compensation remains a Refund on a completed Order; it is not relabelled as a cancellation.

### Revenue-adjustment observation

Each Refund or `CANCELLATION_REVERSAL` has an immutable adjustment ID, source Order ID, its own event time, non-negative amount, classification and evidence reference. Its reporting day, month and time bucket come from the adjustment event, while channel attribution comes from the preserved source Order. Historical source Orders and preceding adjustments may be supplied only as reference observations and are not recounted in the current period.

### Receipt observation

Each receipt has an immutable ID, Order, time, configured method, direction, non-negative amount, classification and evidence. Directions are base `RECEIPT`, `CORRECTION_INCREASE` and `CORRECTION_DECREASE`. Every correction points to one earlier base receipt with the same Order and method. An earlier-period base and its preceding correction history may be included as reference observations for a current-period correction; they establish the running balance but are not recounted as current receipts.

### Input assurance classifications

| Classification | Meaning |
|---|---|
| `VERIFIED_INTERNAL_SOURCE` | Attributable internal source accepted for this reporting input; not an external assurance conclusion. |
| `PROVISIONAL_ESTIMATE` | Explicit estimate; every dependent result remains an internal management estimate. |
| `MISSING_INPUT` | Required value is `nil`, evidence is `NONE_ACCEPTED`, and dependent output is unavailable rather than zero. |
| `SYNTHETIC_TEST_FIXTURE` | Software-test data only, with a `SYNTHETIC-*` reference; never an AFTER FOUR result. |

A `COMPLETE_VERIFIED_PERIOD` dataset requires its own attributable, non-synthetic evidence reference even when the period contains zero Orders. `NONE_ACCEPTED` and `SYNTHETIC-*` cannot label a verified period. The period evidence reference and policy version are immutable result fields.

Every calculation also requires an explicit history-completeness contract. A verified period must declare `COMPLETE_THROUGH_PERIOD_START` with an attributable, non-synthetic evidence reference covering all earlier adjustments and receipt corrections needed for current-period cumulative validation. Synthetic tests use `SYNTHETIC_COMPLETE_HISTORY`; a missing dataset uses `MISSING_INPUT`. The history status and evidence reference are retained in immutable provenance and the input digest. Omitting completeness evidence fails construction rather than assuming no prior activity.

## 4. Current implemented metrics

The period model implements and tests:

- gross sales, discounts, Refunds, cancellation reversals and net sales;
- completed/cancelled counts and average Order value;
- Product quantity mix, channel mix and time-of-day analysis;
- daily and monthly comparisons;
- cash, bank-transfer and explicitly configured other receipt methods;
- independently timed Refund/cancellation-reversal events, receipt corrections and reconciliation difference;
- Ingredient, packaging, BUY-finished and total COGS;
- gross profit and gross margin;
- operating expenses, estimated net operating profit and estimated operating margin;
- missing/provisional/synthetic propagation;
- half-open period and timezone boundaries;
- historical policy/evidence identity, inspectable immutable provenance and normalized input digest; and
- defensive copying and deep immutability.

## 5. Current evidence and authorization boundary

There is no actual operating dataset, actual report, actual unit cost, actual margin or verified management result in this repository. Tests use clearly labelled synthetic Orders, receipts, corrections, costs and expenses. They do not establish Product mix, sales, payment behavior, COGS or profit for AFTER FOUR.

Application/runtime implementation, operational data collection, payment-method activation, report access/release, correction authority and period close/reopen workflow belong to separately authorized application and operational-control work. This document authorizes none of them.

Costing remains 0/52 verified and 0/52 calculable. Commercial Milestone A remains `NOT_COMPLETE`.
