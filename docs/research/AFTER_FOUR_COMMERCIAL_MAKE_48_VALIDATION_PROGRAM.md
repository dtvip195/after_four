# AFTER FOUR — MAKE-48 practical validation program

**Document status:** ACTIVE

**Decision date:** 2026-12-03

**Authority:** Autonomous Acting Product & Commercial Owner delegation

**Program state:** `PROTOCOL_READY__EXECUTION_NOT_AUTHORIZED`

**Actual runs:** 0

**Accepted runs:** 0

**Commercial Milestone A:** `NOT_COMPLETE`

## 1. Purpose and scope

This program extends the detailed R04/R05 and signature-Product protocol to every one of the 48 canonical MAKE Product/Variant combinations. It defines test order, records, measurements, repeatability, failure handling, Recipe versioning and cost handoff. It performs no test and supplies no physical evidence.

The controlling machine-readable artifacts are:

- the [48-row Validation Plan Register](AFTER_FOUR_COMMERCIAL_MAKE_48_VALIDATION_PLAN_REGISTER.csv), one exact plan per canonical MAKE key;
- the [eight-row Shared Component Candidate Register](AFTER_FOUR_COMMERCIAL_MAKE_SHARED_COMPONENT_CANDIDATE_REGISTER.csv), which records hypotheses only and approves zero reusable components;
- the [48-row Candidate Recipe Register](AFTER_FOUR_COMMERCIAL_MAKE_CANDIDATE_RECIPE_REGISTER.csv), which supplies the untested formula versions;
- the [R04/R05 Evidence Checklist](AFTER_FOUR_COMMERCIAL_R04_R05_TRIAL_EVIDENCE_CHECKLIST.csv), which remains the detailed evidence gate for the two salted-coffee tracks; and
- the [Signature Practical Test Protocol](after_four_commercial_v1_signature_practical_test_protocol.md), whose source-track, measurement and blank-record controls remain applicable.

## 2. Delegated validation decisions

### `AF-COM-DEC-VAL-01` — bounded repeatability

Every unchanged exact Product/Variant candidate requires at least three independently prepared conforming runs before bounded repeatability review. Cà phê muối is the explicit non-pooling case: it requires three separately prepared `CM-R04-01` runs plus three separately prepared `CM-R05-01` runs, six total, with independent records, inputs, equipment and conforming counts. `R03` is provenance only in that plan. An optional setup run is retained as nonconforming and never counted; for R04/R05 it is retained against its exact track. Failed, deviated, invalid and rejected runs remain immutable evidence and never disappear from the sequence.

Three conforming runs do not establish statistical assurance, sensory acceptance, an approved Recipe/BOM, a verified yield/waste standard or permission to record a canonical cost. Those outcomes require their own evidence and decisions.

### `AF-COM-DEC-VAL-02` — priority waves

The 48 exact plans have one unique priority rank and four waves:

| Wave | Rows | Internal purpose |
|---|---:|---|
| `WAVE_1_SIGNATURE_AND_MEASUREMENT_ANCHORS` | 8 | Establish signature, extraction/blending/batch, food and metrology methods before broad repetition. |
| `WAVE_2_BASE_PROCESS_AND_MEDIUM_SIZE_COVERAGE` | 18 | Cover remaining one-size workflows, signature edge sizes and M anchors for the other S/M/L families. |
| `WAVE_3_SMALL_SIZE_AND_HIGH_VARIABILITY_COVERAGE` | 13 | Exercise S and high-variability fresh/blended work without importing M results. |
| `WAVE_4_LARGE_SIZE_COMPLETION` | 9 | Complete the remaining L Variants only after earlier process evidence exists. |

The first eight ranked plans are Cà phê muối / Một cỡ, Trà đào cam sả / M, Bơ xay dừa non / M, Cà phê đen / Một cỡ, Nước chanh / M, Cà phê dừa đá xay / Một cỡ, Sandwich jambon phô mai / Một phần and Khoai tây chiên / Một phần. This is a planning order, not authorization to acquire, prepare or test anything.

Every row records all six required priority factors in `priority_factor_assessment`. The ranking uses them qualitatively because actual cost and operating evidence do not exist:

| Factor | Recorded basis | Fail-closed limitation |
|---|---|---|
| Menu importance | Signature, core beverage or standard menu coverage | Importance is a planning classification, not a sales result. |
| Ingredient overlap | Count of mapped candidate component hypotheses | Similarity does not approve component reuse. |
| Preparation complexity | Multi-stage/distinct process, component/equipment dependency or standard flow | Complexity is untested until physical execution. |
| Cost sensitivity | Perishable/dairy or multi-input exposure | No accepted cost exists; no numeric sensitivity is claimed. |
| Packaging dependency | Beverage fill/closure/leak/temperature, food hold/takeaway or fit/retention | All exact packages remain physically unvalidated. |
| Operational risk | Hot cook/hold, perishability/temperature/cross-contact, component control or standard measurement | This is internal test-sequencing risk, not safety or compliance certification. |

The unique rank is the delegated judgment across those six recorded factors. A later reorder needs attributable new availability, safety, equipment or evidence facts and a versioned decision; it never silently rewrites prior planning.

### `AF-COM-DEC-VAL-03` — shared-component hypotheses

Eight hypotheses expose possible leverage across phin coffee, black tea, green tea, sugar syrup, R16 lemonade, peach-tea assembly, fresh-citrus preparation and yogurt/dairy preparation. Every hypothesis remains `CANDIDATE_ONLY_NOT_APPROVED_FOR_REUSE`; the approved component ID is `NONE_APPROVED`.

Reuse requires, at minimum:

1. one exact versioned composition and method;
2. three independent component batches;
3. measured complete batch input, output and loss;
4. measured allocation to every consuming Product/Variant;
5. applicable time, temperature, storage and hold evidence;
6. functional/sensory applicability evidence for every consumer; and
7. an explicit reuse and Recipe approval decision.

Similarity of Ingredient name, public source track or preparation category is not reuse evidence. R04 and R05 foam systems remain separate. R12 and R13 remain separate. Green and jasmine tea are not silently interchangeable. Orange, lemon, lime and kumquat remain distinct. Smoothie and spoonable yogurt systems remain separate unless exact evidence proves applicability.

## 3. Test modes

The register assigns the smallest useful evidence mode rather than forcing one template onto every Product:

| Mode | Sample design | Minimum equipment classes | Mandatory additional evidence |
|---|---|---|---|
| `COMPONENT_PREPARATION_PLUS_FINAL_ASSEMBLY` | Three independent final portions, each with its component prepared independently; Cà phê muối instead uses separate R04 3 + R05 3. | Small-quantity scale, bench scale, graduated vessels, thermometer, timer, exact brew/filter and service vessels. | Component inputs/output/loss plus exact finished allocation; no shared batch may create false repeatability. |
| `BATCH_YIELD_AND_PORTION_ALLOCATION` | Three independently prepared complete batches. Per batch: Nước chanh S records three allocations, M records two and L records one; Sữa chua trái cây records three. The candidate batch is never enlarged or implicitly scaled to meet the sample plan. | Bench and small-quantity scales, small- and batch-volume measuring devices, thermometer, timer and tareable batch/portion vessels. | Complete batch balance, retained/rejected remainder and each measured allocation. |
| `RAW_TO_USABLE_YIELD_AND_PORTION` | Three independent raw-to-finished portions. | Bench scale, graduated vessels, timer, exact juicer and separate incoming/trim/pulp/juice vessels. | Incoming/peeled mass, juice/pulp output, waste and exact portion. |
| `SINGLE_SERVING_BLEND_AND_TRANSFER` | Three independently prepared complete portions. | Bench and small-quantity scales, graduated vessels, thermometer, timer and exact blender/transfer/service vessels. | Blender identity/settings, transfer residue and finished output. |
| `COOK_YIELD_AND_FINISHED_PORTION` | Three independently cooked complete portions. | Bench scale, food/oil thermometer where safe/applicable, timer and exact cook/hold/service vessels. | Exact frozen SKU/instruction, raw and finished mass, oil/loss, hold and reject evidence. |
| `ASSEMBLY_AND_FINISHED_PORTION` | Three independently assembled complete portions. | Bench scale, food thermometer where applicable, timer and exact assembly/warming/cutting/service tools. | Exact component identities/masses, assembly/warming and finished portion. |
| `SINGLE_SERVING_END_TO_END` | Three independently prepared complete portions. | Bench and small-quantity scales where required, graduated vessels, thermometer where applicable, timer and exact preparation/service vessels. | All exact inputs, process, final output and loss for one portion. |

## 4. Measurement and equipment contract

Each plan now identifies minimum tool classes, range and display-resolution capability. Common capability bounds are: small-quantity scale `0–500 g` with display resolution `≤0.1 g`; bench scale up to the stated `2 kg` or `5 kg` range with `≤1 g`; a food-contact `1–50 ml` measuring device with `≤1 ml` divisions for small Recipe quantities such as the 4 ml lime input; larger graduated vessels spanning the stated `50–1000 ml` or `50–3000 ml` range with `≤10 ml`; thermometer over the stated Product/mode range with `≤1 °C`; and timer with `≤1 s`. These are internal measurement-design minima, not accuracy, calibration, suitability or compliance claims. Before any run, record the exact equipment, vessel and measurement tools, including identity, range, resolution, condition, instructions and available check/calibration evidence. Mass substitution for a volume input requires separately accepted density/conversion evidence.

Candidate source units remain authoritative for first reproduction under the Unit Conversion Register. A plan containing `oz` requires a source-unit `0.5–6 oz` volume measure with `≤0.25 oz`; `tbsp/tsp` requires explicit tablespoon/teaspoon measures including the stated half/quarter increments; `cup` requires 1, 1/2, 1/3 and 1/4 cup measures with repeated fills recorded; and `°F` requires dual-display `32–212 °F` / `0–100 °C` capability with `≤1 °F` / `≤1 °C` resolution. These tools retain the source observation. They do not approve an automatic metric conversion, density assumption or canonical-unit rewrite.

Every run records, where applicable:

- gross, usable and actually consumed Ingredient quantities;
- dry-dose-to-filtered-output or raw-to-usable conversion;
- component/batch output and every finished allocation;
- retained output, residue, spill, trim, cook loss, hold loss, rejection and remake;
- ice, finished mass/volume and exact vessel/package identity;
- start/finish, active preparation and hold times under one declared boundary;
- input, process, output and hold temperature/time observations;
- packaging fill, headspace, closure, leakage/retention and handling observations; and
- tester, time, location, source/evidence references, deviations and disposition.

A blank is unknown, never zero. Nominal S/M/L targets are internal trial targets, not measured vessel or package capacities. Each Variant remains independent.

## 5. Conforming-run and repeatability contract

A run may be marked `CONFORMING_FOR_COMPARISON` only when:

- the exact candidate version and parent source are identified;
- every required input and exact Ingredient identity is recorded;
- applicable equipment/settings and evidence are recorded;
- output, loss, time, Variant and packaging fields are complete;
- the candidate formula was held constant; and
- no critical undeclared deviation occurred.

The three conforming runs are compared side by side. All observed variation is reported. No numerical tolerance or statistical assurance is invented. Unexplained material variation fails closed to investigation/repeat/revision and blocks Recipe approval.

## 6. Failed run, revision and cost handoff

Failed, deviated or invalid evidence is append-only. The reviewer records the reason, affected measurements and disposition; the run is excluded explicitly from the conforming count and a new run ID is issued. It is never overwritten, deleted, relabelled conforming or hidden by an average.

Any change to an Ingredient, quantity, process, equipment, target or package creates a new candidate version and resets the affected three-run set. A documentation correction that changes no trial meaning retains an attributable correction record; it does not rewrite raw evidence.

Cost recalculation is permitted only for the exact Product/Variant after all of the following are accepted and separately authorized for recording:

- approved Recipe/BOM;
- actual purchase/receipt evidence;
- purchase-to-use conversion;
- measured yield/waste and allocation; and
- exact Dine-in and Takeaway packaging evidence.

A conforming test, Recipe disposition, Recipe approval, canonical recording and cost calculation are separate events.

## 7. Blank run record template

Duplicate this record for each run. Blank cells remain blank until an authorized physical event supplies attributable evidence.

| Field | Value |
|---|---|
| Validation plan ID |  |
| Candidate Recipe ID and version |  |
| Immutable run ID / repeat number |  |
| Product / Variant |  |
| Test mode |  |
| Authorization reference and scope |  |
| Tester / observer / location / start and finish |  |
| Exact Ingredient identities, lots/expiry and evidence |  |
| Planned and actual input quantities/units |  |
| Equipment, vessel, tools, settings and check evidence |  |
| Component/batch inputs, output, loss and allocation |  |
| Finished mass/volume, ice, residue/loss/reject/remake |  |
| Preparation and hold time/temperature observations |  |
| Dine-in package/vessel result |  |
| Takeaway package/closure result |  |
| Sensory/functional observations |  |
| Deviations and affected fields |  |
| Evidence references/digests |  |
| Run state | `NOT_STARTED` |
| Reviewer disposition |  |

## 8. Current evidence and authorization boundary

All 48 plans are `PROTOCOL_READY__EXECUTION_NOT_AUTHORIZED`, with `actual_run_count=0`, `accepted_run_count=0` and `external_action_status=NOT_PERFORMED_NOT_AUTHORIZED`. The baseline three-per-plan design is 144 conforming run records; the additional separately counted R05 set for Cà phê muối makes 147 planned conforming run records in total, but none exists. Batch plans require three independently prepared batches, with the exact feasible allocation count stated per Product/Variant and all remaining output recorded. No Ingredient, package, equipment or Product has been acquired, prepared, tasted, measured or tested under this program.

Supplier contact, RFQ, procurement, spending, receipt, physical preparation/testing, professional engagement, evidence acceptance, Recipe approval and canonical recording remain separate actions. Every physical run requires `REQUIRES_EXTERNAL_AUTHORIZATION` after its exact prerequisites exist.

Costing remains 0/52 verified and 0/52 calculable. Commercial Milestone A remains `NOT_COMPLETE`.
