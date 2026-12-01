# AFTER FOUR — Commercial Workstream 03 external dependency closure plan

**Document status:** ACTIVE

**Prepared:** 2026-12-01

**Integrated baseline:** `development` / `4f571d66c6915c54086225a86791129ce829ae6a`

**Planning branch:** `commercial/workstream-03-external-dependency-closure`

**Closure state:** `INTERNAL_PLANNING_COMPLETE — EXTERNAL_EXECUTION_NOT_AUTHORIZED`

**Milestone A:** `NOT_COMPLETE`

## 1. Purpose and authority boundary

This plan continues Commercial Workstream 03 after PR #168 integration. It converts every requested external dependency family into an exact, actionable record without manufacturing the external fact or granting execution authority. The machine-readable [closure register](AFTER_FOUR_COMMERCIAL_EXTERNAL_DEPENDENCY_CLOSURE_REGISTER.csv) is the controlling row inventory for this plan.

Nothing here authorizes supplier contact, RFQ, purchase, payment, receipt, packaging acquisition, physical inspection, trial, professional engagement, independent review, evidence acceptance, canonical recording, cost calculation, price publication or production action. Every CE-03 control remains `NOT_AUTHORIZED` and `PENDING_OWNER_DECISION`. A plan row is neither a ballot outcome nor evidence.

## 2. Dependency inventory

| Group | Register rows | Current state | Internal closure now |
|---|---:|---|---|
| R04/R05 trials | 2 | Both tracks lack exact physical readiness, authority and real run evidence. | None; protocols and validation are complete. |
| MAKE Recipe/BOM evidence | 1 aggregate controlling 48 combinations | 48/48 remain unapproved and non-calculable. | None; each exact combination is already represented in the readiness matrix. |
| BUY procurement chains | 4 Product-scoped rows | All specifications, contact/procurement evidence and receiving chains remain incomplete. | None; Product-specific stage controls already exist. |
| Packaging evidence | 3 separate acquisition, fit and commercial rows | No physical fit or actual packaging cost is proven. | None; recording-only controls exist but remain unauthorized. |
| Qualified professional conclusions | 9 exact QPI rows | No engagement or accepted qualified conclusion exists. | None without the stated factual prerequisite and commissioning authority. |
| Independent reviews | 2 exact E03/E04 rows | Upstream baselines are not closed and no independent reviewer is authorized. | None before upstream closure. |
| Unit cost and gross margin verification | 1 aggregate controlling 52 combinations | 0/52 verified and 0/52 calculable. | Revalidation/calculation begins only after accepted-evidence and policy triggers. |

The 22 register rows are the counting unit. The MAKE and ECON rows aggregate exact per-combination detail already governed by the [52-combination readiness matrix](AFTER_FOUR_COMMERCIAL_52_COMBINATION_COSTING_READINESS_MATRIX.csv); aggregation does not allow cross-Product, cross-Variant or cross-channel evidence reuse.

## 3. Required closure sequence

```text
exact factual prerequisite
  -> exact CE-03 activity/engagement authorization
  -> attributable real-world activity by the named responsible role
  -> immutable original and complete CE-02 intake provenance
  -> separate CE-02 disposition for the exact claim/scope
  -> separate business/Recipe/commercial decision where applicable
  -> separate exact-manifest recording authorization
  -> read-only cross-artifact audit and affected-row reassessment
  -> independently reproduced unit economics or bounded review output
```

No arrow is reversible or implied. Receipt is not acceptance; acceptance is not a business decision; a decision is not recording; recording is not calculation/publication; an internal validation is not an independent review.

## 4. Evidence and acceptance rules

For every row, the closure register records required evidence, acceptance criteria, responsible party, prerequisites, current authorization, next actionable step, independent internal-work state, canonical destination and blocking effect. These common controls also apply:

- An accepted evidence item must carry exact Product, Variant, channel, Branch and run/transaction scope, using an explicit documented not-applicable value only where the dimension genuinely does not apply.
- Accepted evidence requires provider/attester authority, event and receipt dates, timezone, original location, SHA-256 digest, original/normalized state, version/supersession, limitations/conflicts, confidentiality, reviewer/date and disposition rationale.
- Normalized evidence records its method and retains the original. Supersession is reciprocal, scoped and append-only.
- The current CE-03 baseline authorizes no canonical recording. A fabricated ID or an existing-but-pending recording control fails closed.
- Public candidates, synthetic fixtures and planning assumptions never become supplier, purchase, measurement, Recipe, professional or review evidence.
- R04 and R05 remain independent. BUY Products remain independent. Packaging applicability remains Product/Variant/channel-specific.

## 5. Authorization-ready versus execution-ready

`NOT_AUTHORIZED_PENDING_OWNER_DECISION` means a control definition exists but its exact people, scope, limits, dates and prerequisites are not an authorization. `BLOCKED_MISSING_ACCEPTED_EVIDENCE` means even a calculation proposal cannot be presented as verified. No dependency row is execution-ready today.

The next actionable step in each register row is deliberately the earliest safe step. Where facts are absent, it is to wait for or receive those facts—not to contact, buy, test, engage or infer them. Where upstream evidence is absent, the downstream CE-03 ballot must not be presented as ready.

## 6. Internal-work closure

The following internally achievable work is complete:

- exact 22-row dependency decomposition across all seven requested groups;
- evidence, acceptance, responsibility, prerequisite, authorization, destination and blocker mapping;
- explicit earliest-safe next steps and no-current-internal-step classification;
- exact 52-combination readiness reconciliation and fail-closed unit-economics model;
- complete CE-02 intake/provenance and CE-03 activity/decision/recording boundaries;
- automated schema, row-identity, completeness and non-authorization validation for this register;
- documentation and repository integrity validation.

Future internal work is trigger-driven only: validate newly submitted evidence, synchronize an authorized decision, apply an exact recording manifest, recalculate an affected combination, or prepare the exact immutable baseline for a genuinely independent review. None may be performed before its stated trigger.

## 7. Stop and escalation conditions

Stop the affected row on missing authority, expired or ambiguous scope, provider/attester mismatch, absent original/digest, incomplete required scope, conflict, nonreciprocal supersession, Product/Variant/channel drift, R04/R05 mixing, unsupported conversion/allocation, unapproved Recipe, quote/transaction/receipt substitution, fabricated professional independence, or any unrelated canonical diff.

Escalation does not authorize continuation. Record the conflict or missing input, preserve the original state, and return to the exact responsible decision-maker identified in the register.

## 8. Final status

**`COMPLETE_WITH_EXTERNAL_DEPENDENCIES`**

All currently achievable internal planning, control design and validation is complete. The 22 rows remain external-triggered, not execution-ready. No commercial evidence or assurance was created by this plan; unit costs and margins remain blank; Milestone A remains not complete.
