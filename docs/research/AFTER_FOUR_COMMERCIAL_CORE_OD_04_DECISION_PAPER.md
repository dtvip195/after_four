# AFTER FOUR — CORE-OD-04 precision, rounding and publication decision paper

**Document status:** PROPOSED

**Decision state:** `OUT_OF_CURRENT_SCOPE — OWNER_DECISION_NOT_RECORDED`

**Prepared:** 2026-12-01

**Authority:** Decision preparation only; no tax/legal conclusion, calculation-result approval, publication or implementation authority

**2026-12-02 scope notice:** The current Owner decision excludes professional accounting/tax/invoice conclusions and formal customer-publication policy from current application and Commercial Milestone A scope. This paper is preserved as historical decision preparation. It is not a current prerequisite for internal management calculations, which use the exact-decimal, evidence-classified semantics in the [Commercial Program Executive Report](AFTER_FOUR_COMMERCIAL_PROGRAM_EXECUTIVE_REPORT.md). Nothing here is completed or approved; a future explicit scope expansion is required to reopen it.

## 1. Decision requested and current boundary

`CORE-OD-04` must eventually establish precision, rounding mode, rounding boundary, aggregation sequence, residual allocation, correction/refund reuse and publication rules. `CORE-OD-03` must separately establish the applicable tax/invoice facts and legally required sequence. Neither decision is currently approved.

The current Commercial V1 baseline contains integer-VND proposed selling-price inputs for 52 exact Product/Variant combinations. It contains no accepted tax basis, Recipe/BOM cost, BUY landed cost, packaging cost, unit-cost result or gross margin. Integer display does not prove a general rounding rule.

The [official-source research note](AFTER_FOUR_COMMERCIAL_OFFICIAL_TAX_PACKAGING_AND_PROFESSIONAL_QUALIFICATION_RESEARCH.md) confirms that VND is the accounting monetary unit and that the express accounting-law rounding permission it identified concerns abbreviated units in financial-statement preparation/public disclosure. It does not establish POS line, tax, payment, refund or internal cost rounding. Current VAT and e-invoice treatment is date- and fact-specific and requires qualified review of the actual entity, Product/channel and transaction facts.

### 1.1 Official-source revalidation at 2026-12-01

The research note's [dated source ledger](AFTER_FOUR_COMMERCIAL_OFFICIAL_TAX_PACKAGING_AND_PROFESSIONAL_QUALIFICATION_RESEARCH.md#9-owner-decision-closure-revalidation-2026-12-01) records:

- Accounting Law 88/2015/QH13 was issued 2015-11-20 and effective 2017-01-01; its Article 10 supports VND as the accounting unit and financial-statement abbreviated-unit/publication rounding, not a universal transaction rule.
- VAT Law 48/2024/QH15 is effective from 2025-07-01; the 2026 consolidated VAT and implementing texts are official current-source references, but entity, taxpayer, Product/channel and transaction facts remain missing.
- Decree 254/2026/NĐ-CP and Circular 91/2026/TT-BTC were issued 2026-06-30 and effective 2026-07-01. Exact invoice/correction treatment is fact-, invoice-type- and date-specific; a payment Refund label does not establish the invoice/VAT correction route.
- No official source reviewed establishes one universal POS, costing, tax, tender, correction, Refund or publication rounding rule.

These are source findings, not a qualified tax/accounting conclusion. Vietnamese official text controls; exact current applicability must be checked again against the fact pack at engagement and decision time.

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

| Option | Calculation effect | Cost and gross-margin effect | Operational implications | Auditability | Reversibility | Required professional confirmation | Required Owner authorization | Campaign disposition |
|---|---|---|---|---|---|---|---|---|
| A — universal integer rounding | Round every intermediate, cost, line, tax and allocation to integer VND immediately. | Repeated rounding can change component totals, unit cost, residuals and margin; loss of measurement/conversion precision can compound across batch allocation. | Superficially simple, but each operation must still define order and correction behavior; framework defaults may differ. | Low: drift is difficult to explain unless every lost fraction and sequence is retained. | Low for already-recorded transactions unless original unrounded bases and policy versions were retained. | Must confirm every statutory tax/invoice/accounting boundary; no current official source establishes universal intermediate rounding. | Explicit approval of every affected boundary, mode, sequence and historical rule. | **Not recommended.** |
| B — boundary-specific fixed point | Preserve accepted source scales and high-precision decimal intermediates; round only at separately approved boundaries; retain basis, result, residual and policy version. | Costs and margins retain evidence precision until the comparable approved output boundary; residual allocation is deterministic and reproducible. | Requires an explicit versioned policy table, decimal arithmetic, stable allocation identity and replay controls. | High when inputs/scales/intermediates/boundaries/residuals and versions are persisted. | High for future policy versions; historical records remain under their original version and are not silently recalculated. | Must confirm legal tax/invoice boundaries, accounting posting/publication treatment and the relation to `CORE-OD-03`. | Explicit choice of scales, modes, boundaries, aggregation, residuals, negative/correction handling, display/publication and effective date. | **Recommended after accepted QPI-01/02. Not approved now.** |
| C — defer every calculation | Keep unit-cost and margin outputs blank until the complete tax/rounding policy and evidence chain are approved. | No supported cost or margin output; avoids policy-driven distortion while evidence is incomplete. | Blocks calculation/publication but keeps intake, validation and source reconciliation available. | High for the claim “no result”; supplies no evidence that a future method is correct. | High; exit requires a later approved policy and complete inputs. | QPI-01/02 remain necessary to leave the deferred state. | Later approval of the complete bounded policy. | **Historical pre-re-baseline behavior for statutory/customer-publication scope; not a current management-costing prerequisite.** |

No option changes the statutory rule applicable to a transaction. A policy must conform to the controlling law and accepted professional analysis for the actual entity, Product/channel, transaction and effective date.

## 4. Historical future-scope recommendation

If the Owner later explicitly expands statutory accounting, tax, invoice or customer-publication scope, and subject to qualified `CORE-OD-03/04` analysis and explicit Owner approval, Option B is the preserved recommendation for that future scope:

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

## 5. Future-scope unit-economics and publication notes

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

For any future statutory/customer-publication use, “comparable selling amount” remains unresolved: tax-inclusive/exclusive treatment and any other included/excluded amount must be decided under `CORE-OD-03/04`. This does not govern the current internal-management formula, which uses evidence-backed net sales and COGS as defined in the Executive Report. Yield/loss must be applied exactly once. A batch input already measured net of loss must not receive a second waste multiplier; channel packaging, freight, tax and discounts must not be double counted.

## 6. Evidence and calculation acceptance criteria

For current internal management costing, a combination becomes calculable only when every mandatory factual field is supported by accepted, current, scope-matched evidence and the management formula version exists. Estimated, public-candidate, stale, rejected, quarantined or provisional values never produce a verified result. A future statutory/customer-publication result additionally requires the applicable future-scope policy version. A calculation record must contain exact Product/Variant/channel/Branch scope, source references, formula version, inputs/scales, intermediate values where required, output, independent reproduction and reviewer/date; any future rounded boundary or residual must also retain its governing policy version.

The read-only audit must reject key drift, sourcing drift, blank mandatory inputs, scope mismatch, unsupported results, missing provenance, unapproved policy, and any publication-ready status before all gates close.

## 7. Reconciled 52-combination result

- 52/52 exact Product/Variant keys reconcile.
- 48 are `MAKE_IN_HOUSE`; four are `BUY_FINISHED`.
- 52/52 are `BLOCKED_EXTERNAL_EVIDENCE` because required factual cost evidence is missing. The former `CORE_OD_04_UNRESOLVED_NO_PUBLICATION` gate is superseded by `MANAGEMENT_REPORTING_SCOPE_NO_ACCOUNTING_TAX_GATE` for current management calculations.
- 0/52 have verified actual cost.
- 0/52 are calculable.
- 0 unit costs, gross-margin amounts or gross-margin percentages are populated.

## 8. Dormant future-scope decision and engagement path

This path is not a current Commercial action. If the Owner later explicitly expands scope:

1. Owner supplies/resumes the exact `CORE-OD-03` seller/tax/invoice facts and worked transaction examples.
2. Under separately approved `CE03-QPI-01` and `CE03-QPI-02`, appropriately qualified reviewers analyze the exact current legal/accounting and calculation questions.
3. CE-02 accepts/rejects/quarantines the resulting conclusions with full provenance.
4. Owner selects or defers every independent `CORE-OD-03/04` dimension explicitly.
5. A separate exact-manifest authority records the decision and updates validation fixtures.
6. Only then may an evidence-complete affected combination be calculated, independently reproduced and considered for publication.

The consolidated [Owner decision closure and evidence-intake packet](AFTER_FOUR_COMMERCIAL_OWNER_DECISION_CLOSURE_AND_EVIDENCE_INTAKE_PACKET.md#11-core-od-04-priority-track) records the exact future Owner dimensions and response boundary without making or requesting a premature decision.

No provider is selected or engaged, no funding is approved, and no Owner decision is requested as ready today because the prerequisite factual and qualified packages remain incomplete.
