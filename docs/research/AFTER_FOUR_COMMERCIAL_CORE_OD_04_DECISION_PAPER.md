# AFTER FOUR — CORE-OD-04 precision, rounding and publication decision paper

**Document status:** PROPOSED

**Decision state:** `BLOCKED_PROFESSIONAL_REVIEW — OWNER_DECISION_NOT_RECORDED`

**Prepared:** 2026-12-01

**Authority:** Decision preparation only; no tax/legal conclusion, calculation-result approval, publication or implementation authority

## 1. Decision requested and current boundary

`CORE-OD-04` must eventually establish precision, rounding mode, rounding boundary, aggregation sequence, residual allocation, correction/refund reuse and publication rules. `CORE-OD-03` must separately establish the applicable tax/invoice facts and legally required sequence. Neither decision is currently approved.

The current Commercial V1 baseline contains integer-VND proposed selling-price inputs for 52 exact Product/Variant combinations. It contains no accepted tax basis, Recipe/BOM cost, BUY landed cost, packaging cost, unit-cost result or gross margin. Integer display does not prove a general rounding rule.

The [official-source research note](AFTER_FOUR_COMMERCIAL_OFFICIAL_TAX_PACKAGING_AND_PROFESSIONAL_QUALIFICATION_RESEARCH.md) confirms that VND is the accounting monetary unit and that the express accounting-law rounding permission it identified concerns abbreviated units in financial-statement preparation/public disclosure. It does not establish POS line, tax, payment, refund or internal cost rounding. Current VAT and e-invoice treatment is date- and fact-specific and requires qualified review of the actual entity, Product/channel and transaction facts.

## 2. Exact unresolved questions

1. Which legal entity, taxpayer method, Product/service classification, channel, invoice type and transaction date govern `CORE-OD-03`?
2. At which boundaries are tax, discount, cost, payment, correction and invoice amounts calculated and rounded?
3. What fixed-point scale is retained for prices, measured quantities, conversions, yield, waste, allocations and tax intermediates?
4. Which rounding mode applies at each approved boundary, and how are ties treated?
5. Does aggregation occur by component, line, tax-rate group, Order/invoice, Cash Session, Branch/day or reporting period?
6. How are discounts and indivisible residual VND allocated reproducibly?
7. How are void, return, partial/full Refund, correction, invoice adjustment and replacement distinguished while preserving original allocations?
8. Which persisted value is the customer display, payable, invoice, accounting, costing and management-reporting value?
9. Which values may be published, by whom, after which reconciliation and evidence checks?

## 3. Options and consequences

| Option | Description | Consequences | Campaign disposition |
|---|---|---|---|
| A — universal integer rounding | Round every intermediate, cost, line, tax and allocation to integer VND as it is calculated. | Simple presentation but risks accumulated drift, loss of quantity/conversion precision, irreproducible allocation and conflict with later tax/invoice requirements. | **Not recommended.** No official source supports it as a universal rule. |
| B — boundary-specific fixed point | Preserve evidenced source scales and high-precision fixed-point intermediates; round only at separately approved legal/business boundaries; persist rounded result, residual and policy version. | Reproducible, supports audit and later correction; requires explicit boundary/rule configuration and professional review. | **Recommended for Owner review after QPI-01/02.** Not approved now. |
| C — defer every calculation | Keep all results blank until every tax and rounding decision is final. | Maximum fail-closed safety but prevents even clearly labeled internal provisional arithmetic after evidence arrives. | Current effective behavior; retain until a bounded policy is approved. |

## 4. Recommended documentation-only default

Subject to qualified `CORE-OD-03/04` analysis and explicit Owner approval, Option B is the recommended design baseline:

- Use decimal/fixed-point arithmetic; never binary floating point for monetary calculation.
- Preserve each accepted source price, quantity, unit, conversion, yield, loss, effective date and scale.
- Do not round a rate or measured quantity merely because the customer-facing proposed price is integer VND.
- Do not apply tax until `CORE-OD-03` establishes classification, base, sequence, boundary and effective rule.
- Make each approved rounded target authoritative and persist the unrounded basis, rounded result, residual allocation and policy version required for replay.
- For a positive indivisible allocation across eligible positive components, use largest fractional remainder with stable component identity as the tie-breaker.
- Do not apply that ordinary method across mixed-sign sale/return/correction components; separate them under their approved policies or fail closed.
- Refund/correction arithmetic reuses the original persisted sold amount and allocations rather than current Catalog, Price, tax or Promotion configuration.
- Customer display, payable amount, invoice, accounting record, internal cost and public financial-statement representation remain distinct until a qualified conclusion shows they may coincide.
- No result is publication-ready while `CORE-OD-03/04`, evidence or independent arithmetic verification is incomplete.

This recommendation is internal analysis, not a decision or professional conclusion.

## 5. Unit-economics formulas awaiting an approved basis

For an accepted MAKE Recipe/BOM:

```text
ingredient usable unit cost
  = accepted landed purchase cost / evidenced usable purchase quantity

batch direct ingredient cost
  = sum(ingredient usable unit cost × evidenced actual batch input quantity)

MAKE Product cost per sale before channel packaging
  = batch direct ingredient cost / evidenced saleable batch portions

MAKE direct cost per sale
  = MAKE Product cost per sale before channel packaging
  + evidenced channel-packaging cost per sale
  + other accepted direct per-sale cost on the approved basis
```

For an accepted BUY Product:

```text
usable saleable portions
  = portions received - evidenced rejected/damaged/expired/unsaleable portions

BUY Product cost per sale before channel packaging
  = accepted landed purchase cost / usable saleable portions

BUY direct cost per sale
  = BUY Product cost per sale before channel packaging
  + evidenced channel-packaging cost per sale
  + other accepted direct per-sale cost on the approved basis
```

For either method:

```text
gross margin amount
  = approved comparable selling amount - approved comparable direct cost per sale

gross margin percentage
  = gross margin amount / approved comparable selling amount × 100
```

“Comparable selling amount” remains unresolved: tax-inclusive/exclusive treatment and any other included/excluded amount must be decided under `CORE-OD-03/04`. Yield/loss must be applied exactly once. A batch input already measured net of loss must not receive a second waste multiplier; channel packaging, freight, tax and discounts must not be double counted.

## 6. Evidence and calculation acceptance criteria

A combination becomes calculable only when every mandatory field is supported by accepted, current, scope-matched evidence and the applicable calculation-policy version exists. Estimated, public-candidate, stale, rejected, quarantined or provisional values never produce a verified result. A calculation record must contain exact Product/Variant/channel/Branch scope, source references, formula version, inputs/scales, intermediate values where required, rounded boundaries, residuals, output, independent reproduction and reviewer/date.

The read-only audit must reject key drift, sourcing drift, blank mandatory inputs, scope mismatch, unsupported results, missing provenance, unapproved policy, and any publication-ready status before all gates close.

## 7. Current 52-combination result

- 52/52 exact Product/Variant keys reconcile.
- 48 are `MAKE_IN_HOUSE`; four are `BUY_FINISHED`.
- 52/52 are `BLOCKED_EXTERNAL_EVIDENCE` and `CORE_OD_04_UNRESOLVED_NO_PUBLICATION`.
- 0/52 have verified actual cost.
- 0/52 are calculable.
- 0 unit costs, gross-margin amounts or gross-margin percentages are populated.

## 8. Decision and engagement path

1. Owner voluntarily supplies/resumes the exact `CORE-OD-03` seller/tax/invoice facts and worked transaction examples.
2. Under separately approved `CE03-QPI-01` and `CE03-QPI-02`, appropriately qualified reviewers analyze the exact current legal/accounting and calculation questions.
3. CE-02 accepts/rejects/quarantines the resulting conclusions with full provenance.
4. Owner selects or defers every independent `CORE-OD-03/04` dimension explicitly.
5. A separate exact-manifest authority records the decision and updates validation fixtures.
6. Only then may an evidence-complete affected combination be calculated, independently reproduced and considered for publication.

No provider is selected or engaged, no funding is approved, and no Owner decision is requested as ready today because the prerequisite factual and qualified packages remain incomplete.
