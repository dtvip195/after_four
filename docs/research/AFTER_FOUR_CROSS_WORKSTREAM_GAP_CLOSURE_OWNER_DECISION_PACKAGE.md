# AFTER FOUR — Cross-Workstream Gap Closure & Owner Decision Package

**Document status:** ACTIVE

**Governance state:** NON-CANONICAL — REVIEW PACKAGE — NO AUTHORITY GRANTED

**Prepared:** 2026-11-28 (Asia/Tokyo)

**Development worktree:** development at c05b7ed8994e0fd4c39645db43ba6b0c85bdb165

**Observed upstream after concurrent integration:** origin/development at 8156146 (local development is two commits behind and was not updated because its worktree is dirty)

**POS delivery worktree:** feat/pos-2a-2f-delivery at 8c217654c99688ad79f6e077e4c410ca0c601b14

**Production readiness claimed:** No

## 1. Decision boundary

This package reconciles current Commercial and POS evidence and records five explicit Owner decisions supplied on 2026-11-28 in §6.1, including the later `ODP-ID-06B` high-risk recovery separation clarification. It does not create or broaden those decisions, accept evidence, approve a Recipe/BOM, authorize a CE-02 lane or CE-03 ballot, authorize supplier contact or procurement, grant Control or Operational Acceptance, authorize migration execution, or activate production behavior.

### 1.1 POS-2A B1 acceptance reconciliation

Two separate Owner decisions must not be collapsed:

- the repository-recorded `APPROVE_B1_WITH_CONDITIONS` authorized the exact non-activating B1 implementation scope; and
- the Owner-supplied later decision `APPROVE_WITH_RECORDED_EXCEPTIONS` accepted the resulting B1 technical evidence, limited to the exact authorized manifest, while recording that no external independent review occurred and static reachability evidence cannot guarantee all runtime behavior.

The exact `APPROVE_WITH_RECORDED_EXCEPTIONS` string was not found in the locally available repository records. This package therefore preserves it as an explicit Owner-provided decision fact from the 2026-11-28 instruction, but does not invent an authoritative file, package hash or broader gate status. The smallest required correction is to replace the earlier “not Control-Accepted” shorthand with the bounded status `OWNER_TECHNICAL_ACCEPTANCE_GRANTED_WITH_RECORDED_EXCEPTIONS — REPOSITORY_RECORD_RECONCILIATION_REQUIRED`.

Observed current hashes, recorded for reconciliation rather than represented as the Owner-accepted immutable bundle, are: B1 ballot `555b57159848183e1eb63984c97a01b1b3a0c96a25bd1260772853020ce3521d`; delivery evidence `96105710bae03da74b4289e412640d238a3f2676382c6375c6f5670d4e72e75e`; CA-16 evidence `889f29f3c15bbdfba8a78360e0347f9916091373fd82a60b56a359bb733d42f5`; and CA-16 script `f4f88d62bb18cfc6481d1a8258b24e304ef459c811712d6ef71cb548b50a494e`.

| Question | Evidence | Finding | Required action |
|---|---|---|---|
| Was B1 Owner acceptance granted? | Completed [B1 Owner ballot](../architecture/after_four_pos_milestone_2a_gate_b_owner_risk_acceptance_ballot.md) records `APPROVE_B1_WITH_CONDITIONS`; the 2026-11-28 Owner instruction supplies `APPROVE_WITH_RECORDED_EXCEPTIONS`. | Yes: implementation authorization and later bounded technical-evidence acceptance are distinct. Neither grants activation, Operational Acceptance or production authority. | Do not request a duplicate Owner decision. Reconcile the later decision into an authoritative record under a separately authorized documentation task. |
| Which exact evidence package was accepted? | Owner instruction limits acceptance to POS-2A B1 technical evidence and the exact 35-new-file plus `authorize_spec.rb` scope; the isolated worktree files `docs/research/after_four_pos_2a_2f_autonomous_delivery_evidence.md` and `docs/research/pos_2a_b1_r2_rollback_verification.md` contain the implementation results. | The scope is identifiable, but no repository record binds `APPROVE_WITH_RECORDED_EXCEPTIONS` to an immutable evidence-package digest. | Record the accepted commit/evidence files and their hashes without altering the decision or exceptions. Until then, treat the commit plus named evidence as the bounded attribution, not an immutable accepted bundle. |
| Which exact implementation scope was authorized? | Ballot §2 and Gate B package §9.1. | A 37-entry control set: 35 new files, protected `capability_identifier.rb` unchanged, and only specified cross-type regression additions to `authorize_spec.rb`. | Preserve this exact boundary. |
| Does current implementation match the accepted manifest? | Read-only comparison of `c05b7ed..8c21765`; CA-16 manifest. | Yes for the attributable B1 slice: all 35 new paths exist and changed; `authorize_spec.rb` changed; protected `capability_identifier.rb` stayed byte-identical at SHA-256 `85e069e2d59bc95cc608bbbbe054e66f99f7d7705873f191a823aa13fbbbd343`. | No B1 scope remediation identified. |
| Are there additions, omissions or out-of-scope changes? | `8c21765` changes 105 paths. Exact subtraction of the 35 additions and one permitted spec leaves 69 non-B1 paths. | No B1 omission was found. The 69 paths are later POS read-foundation/evidence/tooling work in the same commit and are outside the accepted B1 attribution; their presence must not expand B1 acceptance. | Continue manifest-specific attribution. Review later slices under their own gates. |
| What did “not Control-Accepted” mean? | Earlier §4/§8 wording; Owner-supplied later acceptance. | It was overbroad. Tests alone did not grant acceptance, but the Owner subsequently accepted the bounded technical evidence with exceptions. Runtime integration, activation, Operational Acceptance and production readiness remain incomplete or unauthorized. | Use the bounded technical-acceptance status above; never translate it into activation or production authority. |
| Is a new Owner decision required? | Existing implementation authorization and Owner-supplied technical acceptance. | No duplicate B1 acceptance decision is required. Missing repository provenance is a recording gap, not an undecided business question. | Perform only a future documentation reconciliation; retain both recorded exceptions verbatim. |

### 1.2 Git ancestry and synchronization safety

Locally available refs establish this ancestry; no fetch was performed:

```text
7efb60b (shared base with Security)
├── ... ── c05b7ed (local development)
│           └── 8c21765 (POS delivery)
│                └── 8156146 (merge commit; origin/development tree equals 8c21765)
└── ... ── 5b0779c (security-trust-foundation)
```

`c05b7ed` is the merge base and ancestor of both upstream-only commits. `8c21765` is the second parent of `8156146` and is contained in `origin/development`; the merge commit adds no tree delta over `8c21765`. Security commit `5b0779c` and local `development` share merge base `7efb60b`, but neither is an ancestor of the other.

| Upstream change | Identity | Local dirty overlap | Safety finding |
|---|---|---:|---|
| POS delivery commit | `8c217654c99688ad79f6e077e4c410ca0c601b14` — `POS 2A–2C: add non-activating authorization and POS read foundations` | 36 of 105 paths | All 35 B1 additions plus `authorize_spec.rb` overlap. Only 9 current files are byte-identical to upstream; 27 differ and require deliberate reconciliation. |
| Merge commit | `815614660c27504b3f834b9572d4e79503228d8f` — `Merge pull request #137 from dtvip195/feat/pos-2a-2f-delivery` | 0 additional tree paths | Metadata/history integration only relative to `8c21765`; it does not remove the dirty-overlap risk. |
| Security worktree | `5b0779cf3765ec6aa2cadf18c7cfadd648e5c1b9` — `feat(security): unify restore orchestration evidence` | Not evaluated as an upstream sync target | Diverged from `development` after `7efb60b`; it must be integrated as a separate reviewed change set, not presumed present upstream. |

The local dirty work would be endangered by an unreviewed synchronization: 27 overlapping paths contain bytes different from upstream. Safest future sequence, not executed here: (1) preserve and inventory every current change in an owner-reviewed, recoverable change set; (2) classify the 36 overlaps, retaining the 9 identical copies only as duplicates and three-way reconciling the 27 divergent files; (3) separate unrelated Commercial, Audit and documentation changes; (4) after the working tree is safely externalized, fast-forward `development` to `8156146`; (5) reapply only reviewed non-duplicate changes in bounded batches; and (6) rerun scope, test and status validation. Do not use an opaque stash or discard local files.

## 2. Unit-economics model reconciliation

### 2.1 Result

After the bounded model remediation in [unit_economics_model.rb](commercial_validation/unit_economics_model.rb) and the read-only CSV mapping in [costing_csv_reconciler.rb](commercial_validation/costing_csv_reconciler.rb):

- every canonical Product/Variant row can be represented without losing Product, Variant, MAKE/BUY, channel scope, Price scope, proposed selling-price input, public-candidate references, calculation/verification state, next action or blockers;
- calculable scenarios preserve purchase and preparation units, conversion rate, gross consumed quantity, waste, usable yield, allocation method, channel scope, cost role, price provenance and effective dates;
- packaging, freight, tax, discounts and other direct costs remain separately visible through role totals;
- missing inputs produce no cost result;
- public references, provisional estimates and scenario assumptions cannot be labeled verified actual; cost provenance and margin-scenario provenance are reported separately, so a proposed selling price cannot upgrade or downgrade the underlying cost evidence;
- a price outside its effective period is rejected; and
- the current 0/52 verified-actual baseline is unchanged.

A blocked reconciliation record is not a calculable scenario. None of the 52 current rows has the complete cost lines, conversion, yield/waste, packaging and accepted price evidence required to instantiate a valid calculation.

### 2.2 Reconciliation legend

- **A1 — available non-cost context:** Product, Variant, MAKE/BUY, Dine-in + Takeaway scope, first-Branch/first-Price-Version scope, proposed selling-price input, public candidate references/classification, remaining evidence classes, future eligibility, next action, blockers and current statuses.
- **M-MAKE — missing:** approved Recipe/BOM; accepted ingredient price/transaction evidence; unit conversion; measured yield/waste; batch output/allocation; channel packaging; qualified tax/accounting treatment.
- **M-BUY — missing:** accepted finished-product specification; accepted quotation or actual transaction; landed-cost components; saleable portions; measured loss; channel packaging; qualified tax/accounting treatment.
- **PUBLIC_CANDIDATE_ONLY:** repository references exist, but no accepted quotation or verified actual price is present.
- **REQUIRED_MISSING:** conversion, yield/waste and allocation fields are all blank.
- **BLOCKED:** MISSING_INPUT and NOT_CALCULABLE_MISSING_EVIDENCE; neither scenario-ready nor verified.

### 2.3 All 52 combinations

| # | Product / Variant | Mode | Available now | Missing | Price integrity | Conversion/allocation | Outcome |
|---:|---|---|---|---|---|---|---|
| 1 | Cà phê đen / Một cỡ | MAKE_IN_HOUSE | A1; proposed 23,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 2 | Cà phê sữa / Một cỡ | MAKE_IN_HOUSE | A1; proposed 29,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 3 | Bạc xỉu / Một cỡ | MAKE_IN_HOUSE | A1; proposed 33,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 4 | Cà phê muối / Một cỡ | MAKE_IN_HOUSE | A1; proposed 43,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 5 | Cà phê dừa / Một cỡ | MAKE_IN_HOUSE | A1; proposed 43,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 6 | Latte / Một cỡ | MAKE_IN_HOUSE | A1; proposed 43,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 7 | Trà đào cam sả / S | MAKE_IN_HOUSE | A1; proposed 33,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 8 | Trà đào cam sả / M | MAKE_IN_HOUSE | A1; proposed 39,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 9 | Trà đào cam sả / L | MAKE_IN_HOUSE | A1; proposed 45,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 10 | Trà vải / S | MAKE_IN_HOUSE | A1; proposed 33,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 11 | Trà vải / M | MAKE_IN_HOUSE | A1; proposed 39,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 12 | Trà vải / L | MAKE_IN_HOUSE | A1; proposed 45,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 13 | Trà chanh / S | MAKE_IN_HOUSE | A1; proposed 29,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 14 | Trà chanh / M | MAKE_IN_HOUSE | A1; proposed 35,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 15 | Trà chanh / L | MAKE_IN_HOUSE | A1; proposed 39,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 16 | Trà tắc mật ong / S | MAKE_IN_HOUSE | A1; proposed 29,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 17 | Trà tắc mật ong / M | MAKE_IN_HOUSE | A1; proposed 35,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 18 | Trà tắc mật ong / L | MAKE_IN_HOUSE | A1; proposed 39,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 19 | Trà chanh dây / S | MAKE_IN_HOUSE | A1; proposed 33,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 20 | Trà chanh dây / M | MAKE_IN_HOUSE | A1; proposed 39,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 21 | Trà chanh dây / L | MAKE_IN_HOUSE | A1; proposed 45,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 22 | Nước chanh / S | MAKE_IN_HOUSE | A1; proposed 29,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 23 | Nước chanh / M | MAKE_IN_HOUSE | A1; proposed 35,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 24 | Nước chanh / L | MAKE_IN_HOUSE | A1; proposed 39,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 25 | Chanh dây đá / S | MAKE_IN_HOUSE | A1; proposed 33,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 26 | Chanh dây đá / M | MAKE_IN_HOUSE | A1; proposed 39,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 27 | Chanh dây đá / L | MAKE_IN_HOUSE | A1; proposed 45,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 28 | Cam ép / S | MAKE_IN_HOUSE | A1; proposed 39,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 29 | Cam ép / M | MAKE_IN_HOUSE | A1; proposed 45,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 30 | Cam ép / L | MAKE_IN_HOUSE | A1; proposed 49,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 31 | Soda chanh / S | MAKE_IN_HOUSE | A1; proposed 29,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 32 | Soda chanh / M | MAKE_IN_HOUSE | A1; proposed 35,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 33 | Soda chanh / L | MAKE_IN_HOUSE | A1; proposed 39,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 34 | Bơ xay dừa non / S | MAKE_IN_HOUSE | A1; proposed 43,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 35 | Bơ xay dừa non / M | MAKE_IN_HOUSE | A1; proposed 46,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 36 | Bơ xay dừa non / L | MAKE_IN_HOUSE | A1; proposed 49,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 37 | Sinh tố xoài / S | MAKE_IN_HOUSE | A1; proposed 39,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 38 | Sinh tố xoài / M | MAKE_IN_HOUSE | A1; proposed 45,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 39 | Sinh tố xoài / L | MAKE_IN_HOUSE | A1; proposed 49,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 40 | Sinh tố dâu / S | MAKE_IN_HOUSE | A1; proposed 43,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 41 | Sinh tố dâu / M | MAKE_IN_HOUSE | A1; proposed 46,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 42 | Sinh tố dâu / L | MAKE_IN_HOUSE | A1; proposed 49,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 43 | Cà phê dừa đá xay / Một cỡ | MAKE_IN_HOUSE | A1; proposed 49,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 44 | Matcha latte / Một cỡ | MAKE_IN_HOUSE | A1; proposed 43,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 45 | Cacao sữa / Một cỡ | MAKE_IN_HOUSE | A1; proposed 39,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 46 | Sữa chua trái cây / Một cỡ | MAKE_IN_HOUSE | A1; proposed 43,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 47 | Bánh croissant / Một phần | BUY_FINISHED | A1; proposed 33,000 VND | M-BUY | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 48 | Cheesecake / Một phần | BUY_FINISHED | A1; proposed 43,000 VND | M-BUY | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 49 | Brownie chocolate / Một phần | BUY_FINISHED | A1; proposed 33,000 VND | M-BUY | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 50 | Muffin / Một cái | BUY_FINISHED | A1; proposed 29,000 VND | M-BUY | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 51 | Sandwich jambon phô mai / Một phần | MAKE_IN_HOUSE | A1; proposed 43,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |
| 52 | Khoai tây chiên / Một phần | MAKE_IN_HOUSE | A1; proposed 33,000 VND | M-MAKE | PUBLIC_CANDIDATE_ONLY | REQUIRED_MISSING | BLOCKED |

Inventory result: 52 unique combinations; 48 MAKE_IN_HOUSE; 4 BUY_FINISHED; 52 BLOCKED; 0 SCENARIO_ONLY; 0 CALCULABLE_VERIFIED; 0 verified actual costs.

## 3. Supplier reference integrity

All sources below were re-opened on 2026-11-28. Supplier statements remain claims until independently verified and admitted through CE-02. No supplier was contacted.

| Product | Provisional lead | Published facts | Supplier claims / non-independent assertions | Price class | Mismatch and delivery assessment | Alternative comparison |
|---|---|---|---|---|---|---|
| CRO | [Le Bordeaux Bakery](https://lebordeauxbakery.com/) | Site identifies a Da Nang wholesale bakery and lists Classic, Big and flavored croissants; special orders are requested 24 hours ahead. | Wholesale positioning, product quality and delivery language are the supplier's own statements. The 24-hour text is a pre-order request, not a delivery SLA. | PRICE_NOT_PUBLICLY_AVAILABLE | No SKU, weight, ingredient/allergen statement, pack, ready-to-serve confirmation, shelf life, MOQ, tax or Hội An delivery term. | [Nguyễn Sơn SKU 115516](https://nguyenson.vn/products/banh-croissant-dong-lanh) is an exact retail listing at 57,000 VND for 3 pieces/150 g with frozen storage at or below -5°C, but its frozen/finishing path and Hanoi-centered presence are weaker fits. |
| CHE | [Ember Foods New York cheesecake B2B](https://emberfoods.vn/tin-tuc-banh-ngot/nha-phan-phoi-banh-cheesecake-new-york-gia-si-b2b/) | Page describes New York cheesecake, cold delivery, 0–4°C storage and a 5–7 day period. | HACCP/GMP, volume, packaging, discount and delivery-capability statements are supplier claims; no independent certificate verification occurred. | PRICE_NOT_PUBLICLY_AVAILABLE | No exact SKU, pre-portioned slice, weight, formulation/allergens, pack, exact MOQ, quotation, or proof of cold-chain delivery to Hội An. | Saint-Honoré is a retail benchmark. Ember remains the stronger B2B-form lead, but neither establishes landed cost or an accepted Product specification. |
| BRO | [43 Factory / XLIII Hội An menu](https://43factory.coffee/en/menu-xliii-coffee-hoi-an/) | First-party Hội An menu lists Brownie; the site has a wholesale navigation entry. | The page does not state that this brownie is offered wholesale or identify formulation, pack or delivery terms. | PRICE_NOT_PUBLICLY_AVAILABLE | No SKU, price, weight, complete ingredients/allergens, no-added-nuts proof, shelf life, MOQ or delivery term. Local presence does not prove supply feasibility. | [Saigonese B03](https://saigonesebaguette.vn/products/brownie/) is an exact 20,000 VND retail reference, 22 g, but lists walnuts and conflicts with the approved no-added-nuts preference. [Saint-Honoré 2100144](https://hcm.sainthonore.com.vn/brownie-1p/) lists 60,000 VND retail and was out of stock; formulation evidence is absent. |

Transparent selection criteria, in order: fit to approved Product direction; attributable Product identity; B2B capability; Hội An/Da Nang logistics; cold-chain suitability where applicable; specification/traceability depth; MOQ; and price transparency. Locality alone never establishes specification fit. Published retail prices are retail benchmarks, not wholesale prices or verified actual costs. MUF remains DEFER.

## 4. POS-2A through POS-2F delivery reconciliation

The canonical roadmap names 2A Authorization, 2B Read Application/API, 2C Commercial Foundation, 2D Order Operations, 2E Payment Operations and 2F Preparation Operations. The frontend is a dependent 2G stream. Any earlier shorthand treating frontend integration as 2F is non-canonical and is not used here.

| Phase | Existing implementation | Test evidence at exact provenance | Missing implementation / dependency | Owner decision | Activation restriction | Status |
|---|---|---|---|---|---|---|
| POS-2A Authorization | Commit 8c21765 contains the non-activating B1 capability vocabulary, policy, typed evidence, AuthorizeBusinessOperation, Branch ancestry seam and fail-closed adapters. Development also has overlapping uncommitted copies that were preserved. | feat/pos-2a-2f-delivery at 8c21765: full 497 examples/0 failures; focused Identity/Organization/architecture specs are part of that suite; Packwerk clean. The Owner later supplied `APPROVE_WITH_RECORDED_EXCEPTIONS` for the exact B1 technical evidence scope. | Workforce eligibility persistence, Role Assignment/User–Employee persistence, real MFA evidence adapters, audit-backed mutations, composition and HTTP activation. The later technical-acceptance record still needs repository provenance reconciliation. | Succession/recovery, exceptional relink, business compensation semantics, temporary assignment policy and step-up/security policy. DB mechanism and coordinator placement are technical decisions, not Owner ballot questions. | No production composition, route, controller or policy activation; accepted technical evidence does not grant runtime, Operational or production authority. | IN_PROGRESS — B1 source implemented and technically accepted with recorded exceptions; not active |
| POS-2B Read Application/API | Commit 8c21765 contains Catalog list, Order list/detail, Payment status and Preparation status Application queries and Infrastructure readers. | Same 8c21765 suite covers exact Brand/Branch scope, cross-Branch not-found behavior, malformed/unavailable states and persistence readers. | Controllers, routes, serializers, composition wiring, trusted authorization and API contract exposure. Catalog results intentionally have no authoritative price. | No new business decision for internal query code; endpoint activation depends on 2A security decisions. | Source-only; no production route or caller. | IN_PROGRESS |
| POS-2C Commercial Foundation | Commit 8c21765 contains a typed effective-Variant-price seam that distinguishes unavailable price from unresolved policy. | Same 8c21765 suite includes ResolveEffectiveVariantPrice tests. | Price schema/adapter, Branch availability, Order Items, sold snapshots, authoritative quote/total, tax/service/rounding and approved Price data. | Monetary/tax package and Price publication authority genuinely block a safe commercial implementation. | No production price reader; no invented price or client total may become authority. | BLOCKED |
| POS-2D Order Operations | Existing development baseline contains create/confirm/hold/expire Domain/Application behavior; 8c21765 adds read models only. | The 497-example suite verifies existing Order behavior plus new reads. | Safe item/cart mutation, server quote, idempotent HTTP endpoints, repricing review, cancellation consequences and completion guards. | Commercial policy first; cancellation/resume outcomes only where still business-unresolved. | Current CreateDraft caller-supplied total cannot be exposed as trusted POS authority. | BLOCKED |
| POS-2E Payment Operations | Existing exact-balance settlement and late-success/mismatch containment remain; 8c21765 adds status reads and an invariant-preserving PaymentStatusSnapshot. | Same 8c21765 suite covers status query, persistence, cross-context scope adapter and existing Payment regressions. | Authorized HTTP mutation, trusted Order total, audit integration and production authorization. | Initial cash-only direction is already settled; refunds, review resolution, reversal and split tender can remain deferred. | No mutation endpoints; bank transfer remains excluded from initial POS exposure. | BLOCKED |
| POS-2F Preparation Operations | Existing Dispatch request/retry/recovery remains; 8c21765 adds status reads. | Same 8c21765 suite covers Preparation query/persistence and existing dispatch behavior. | Ticket/Ticket Item execution model, queue/mutation API, event version, cancellation consequences, audit producer and authorized UI. | Ticket execution/cancellation business outcomes only where canonical decisions remain open. | No route/controller/composition activation; settlement truth must remain authoritative. | BLOCKED |

### 4.1 Security and boundary findings

- TrustedAuthorizationContext remains the only actor authority; raw actor, role, capability, Organization or Branch identifiers cannot authorize.
- Non-Owner Branch access remains dual-evidence: Identity Role Assignment plus effective Workforce Branch eligibility.
- Cross-Branch Order, Payment and Preparation reads return safe not-found/fail-closed outcomes.
- Payment reaches Orders through an Orders Application contract, not a foreign Infrastructure join.
- No new Audit producer or Audit storage was introduced.
- The 8c21765 evidence document describes the earlier uncommitted state and should be read as historical preparation evidence. The current isolated worktree is clean and the 105-file change is committed.
- Commit 8c21765 was merged upstream by merge commit 8156146 while this review was in progress. The local development worktree was not pulled, switched, reset or otherwise changed to absorb that merge.
- Development remains at c05b7ed with concurrent uncommitted Identity/Organization copies and stale POS status prose. Those bytes were not overwritten.

## 5. Test and worktree provenance

| Check | Worktree / commit | Result |
|---|---|---|
| Commercial model synthetic tests | development / c05b7ed plus unstaged Commercial files | 14 runs, 44 assertions, 0 failures |
| Actual 52-row reconciler tests | development / c05b7ed plus unstaged Commercial files | 5 runs, 45 assertions, 0 failures |
| Existing 72-control Commercial validator | development / c05b7ed plus preserved concurrent Commercial changes | PASS |
| Complete backend RSpec | feat/pos-2a-2f-delivery / 8c217654c99688ad79f6e077e4c410ca0c601b14 | 497 examples, 0 failures; seed 12731; 95.99% line and 76.31% branch coverage |
| Packwerk validate/check | same clean 8c21765 worktree | passed; 357 files inspected; no offenses or stale violations |
| RuboCop | same clean 8c21765 worktree | 360 files; 0 offenses |
| Rails eager load | same clean 8c21765 worktree | passed |
| Brakeman | same clean 8c21765 worktree | 80 checks; 0 errors; 0 security warnings; non-fatal Ruby 3.4 scanner diagnostics observed |
| Git diff whitespace | development worktree | passed |

No test result in this package is represented as Control Acceptance, Operational Acceptance, external review or production evidence.

## 6. Consolidated non-canonical decision register

The register separates decision status from design/evidence, implementation, activation and production. `OWNER_APPROVED` never implies implementation or use. `PENDING_OWNER_DECISION` is not approval. `DEFERRED_PENDING_QUALIFIED_INPUT` is a specialized deferred status. `IMPLEMENTATION_REQUIRED`, `REVIEW_REQUIRED` and `NOT_AUTHORIZED` appear only in their applicable dimensions. New suffix IDs below are package-local governance handles, not ballot IDs or approvals.

#### POS authorization

| ID | Exact decision / provenance | Class | Decision status | Design or evidence | Implementation dependency | Activation gate | Production gate | External dependency | Default / Owner now |
|---|---|---|---|---|---|---|---|---|---|
| `ODP-B1-01` | Accept exact B1 technical evidence under `APPROVE_WITH_RECORDED_EXCEPTIONS`: exact 35-new-file plus narrow `authorize_spec.rb` attribution; no external independent review; static reachability cannot guarantee all runtime behavior. Owner supplied 2026-11-28; repository decision-record reconciliation remains open. | Technical acceptance | `OWNER_APPROVED` | Accepted bounded evidence; immutable package binding `REVIEW_REQUIRED` | B1 implemented at 8c21765; later persistence/composition `IMPLEMENTATION_REQUIRED` | `NOT_AUTHORIZED` — later exact runtime/control acceptance | Explicit Operational Acceptance and Production Authorization | Optional later independent review | Preserve exact acceptance; no Owner reconfirmation now. |

#### Identity and Workforce

| ID | Exact decision / provenance | Class | Decision status | Design or evidence | Implementation dependency | Activation gate | Production gate | External dependency | Default / Owner now |
|---|---|---|---|---|---|---|---|---|---|
| `ODP-ID-01` | Never rewrite historical User–Employee attribution; close erroneous link and create provenance-linked replacement. Owner supplied 2026-11-28; Gate A `POS-2A-03`. | Policy | `OWNER_APPROVED` | §6.2.1 proposed design `REVIEW_REQUIRED` | Link persistence/correction command/Audit `IMPLEMENTATION_REQUIRED` | Exact step-up, producer/events and Control Acceptance | Operational Acceptance and Production Authorization | Security/privacy review of evidence | No Owner action now. |
| `ODP-ID-02` | Partial cross-context assignment remains suspended/non-authoritative; controlled retry or authorized compensation; never grants Branch authority. Owner supplied 2026-11-28. | Policy | `OWNER_APPROVED` | §6.2.2 proposed design `REVIEW_REQUIRED` | Coordinator and context-owned commands `IMPLEMENTATION_REQUIRED` | Exact compensation, Audit, failure evidence and activation decision | Operational Acceptance and Production Authorization | Security/architecture review | No Owner action on policy now. |
| `ODP-ID-03` | Workforce supplies effective Branch eligibility; Identity supplies role/link authority; both are required and neither substitutes for the other. Canonical boundary approved 2026-11-26. | Policy/architecture boundary | `OWNER_APPROVED` | Logical boundary complete; physical design `REVIEW_REQUIRED` | Workforce/Identity persistence and contracts `IMPLEMENTATION_REQUIRED` | Trusted composition and complete evidence intersection | Operational Acceptance and Production Authorization | None for logical policy | No Owner action now. |
| `ODP-ID-04` | Select Branch Manager MFA provider, factor/fallback, recovery, lifetime, invalidation and limits. | Policy/security mechanism | `PENDING_OWNER_DECISION` | Provider/assurance evidence `REVIEW_REQUIRED` | Production MFA adapter `IMPLEMENTATION_REQUIRED` | Blocks manager activation | Production-parity assurance and Production Authorization | Qualified security/provider input | Default: phishing-resistant factor, no SMS default, fail closed. Owner input before activation, not current documentation. |
| `ODP-ID-05` | Select sensitive-action step-up matrix, freshness, binding and request fingerprints. | Policy/security | `PENDING_OWNER_DECISION` | Exact action/risk analysis `REVIEW_REQUIRED` | Step-up evaluator/adapters `IMPLEMENTATION_REQUIRED` | Blocks sensitive-action activation | Operational evidence and Production Authorization | Qualified security review | Default: distinct step-up for assignment, price publication, reversals, cash correction and sensitive Audit export. Owner input before activation. |
| `ODP-ID-06` | Exactly one Effective Owner; independent Recovery Controller controls recovery but receives no Owner/business authority; independent evidence, immutable Audit, notification and post-review required. Owner clarified 2026-11-28. | Policy | `OWNER_APPROVED` | §6.2.3 `REVIEW_READY_WITH_PENDING_OWNER_DECISIONS` | Recovery mechanism `IMPLEMENTATION_REQUIRED` after subdecisions | `NOT_AUTHORIZED` until all §6.2.3 gates pass | Operational recovery readiness and Production Authorization | Security/privacy/provider input | No policy reconfirmation; decide subitems below at their gates. |
| `ODP-ID-06A` | Controller appointment, revocation and eligibility renewal. | Operational governance | `PENDING_OWNER_DECISION` | Governance model `REVIEW_REQUIRED` | Appointment/credential controls `IMPLEMENTATION_REQUIRED` | Blocks recovery activation | Controller operations/readiness | Security/governance review | Default: predeclared expiring pool, strong step-up, immutable Audit. Needed before implementation authorization. |
| `ODP-ID-06B` | Controller count and separation by recovery class. Owner decision 2026-11-28: every high-risk recovery requires two independent Controllers, a separate Executor and a separate Post-recovery Reviewer; Executor and Reviewer are different humans and no Controller is silently substituted into either role. | Operational governance | `OWNER_APPROVED` | Exact actor topology recorded; Controller overlap with another role remains unresolved and fails closed | Ceremony guards/tests `IMPLEMENTATION_REQUIRED` | `NOT_AUTHORIZED`; operational feasibility, Audit and Control Acceptance required | Drill evidence and Production Authorization | Security/operations review | No policy reconfirmation; implement nothing until an exact manifest is authorized. |
| `ODP-ID-06C` | Approved proof classes and assurance threshold. | Evidence/security policy | `PENDING_OWNER_DECISION` | Qualified proof/privacy analysis `REVIEW_REQUIRED` | Evidence verifier `IMPLEMENTATION_REQUIRED` | Blocks all recovery activation | Provider/data-handling readiness | Qualified security/privacy/provider input | Default: at least two independent proof classes; never email/SMS alone. Defer until evidence review. |
| `ODP-ID-06D` | Temporary-unavailability threshold and attempt/authorization expiry. | Operational policy | `PENDING_OWNER_DECISION` | Operational/security measurements absent | Server-enforced timers `IMPLEMENTATION_REQUIRED` | Blocks recovery activation | Runbook/drill validation | Security/operations input | Default: class-specific windows, no emergency bypass. Can wait until implementation design. |
| `ODP-ID-06E` | Permanent incapacity/unreachability and successor-selection authority. | Governance/succession policy | `PENDING_OWNER_DECISION` | Qualified legal/governance basis absent | Succession workflow blocked | Blocks successor recovery | Legal/operational acceptance and Production Authorization | Qualified legal/governance input | Default: Controller never selects successor; require separate supported succession decision. Defer pending input. |
| `ODP-ID-06F` | No-eligible-Controller offline fallback. | Governance policy | `PENDING_OWNER_DECISION` | Offline governance design absent | No fallback implementation authorized | Blocks exceptional recovery when pool unavailable | Drill/continuity evidence | Qualified governance/legal input may be needed | Default: no automatic fallback; remain locked until separately approved process. Needed before activation, not current code. |
| `ODP-ID-06G` | Post-recovery restrictions, duration and release authority. | Security/operational policy | `PENDING_OWNER_DECISION` | Threat model exists; exact duration/authority absent | Restriction/release controls `IMPLEMENTATION_REQUIRED` | Blocks unrestricted recovered authority | Post-recovery drill and monitoring | Qualified security/operations input | Default: block recovery/Owner/Audit administration until independent review releases. Needed before activation. |
| `ODP-ID-06H` | Recovery-evidence retention, access, hold and disposal. | Privacy/operational governance | `PENDING_OWNER_DECISION` | Privacy/legal input absent | Evidence store/access `IMPLEMENTATION_REQUIRED` | Minimum handling rules block activation | Production retention/hold readiness | Qualified privacy/legal input | Default: minimum necessary, access controlled, hold aware, no indefinite default. Defer pending input. |
| `ODP-ID-06I` | Provider, credential and cryptographic mechanism. | Technical design/vendor selection | `PENDING_OWNER_DECISION` | Exact mechanism/provider review absent | Mechanism implementation blocked | Blocks recovery activation | Provider/key custody and production-parity evidence | Qualified security/provider input | Default: remain provider-neutral until reviewed. No Owner action now. |

#### Organization-Level Audit Foundation

| ID | Exact decision / provenance | Class | Decision status | Design or evidence | Implementation dependency | Activation gate | Production gate | External dependency | Default / Owner now |
|---|---|---|---|---|---|---|---|---|---|
| `ODP-AUD-01` | Preserve approved empty deny-by-default Slice 1, exact-signature function, stable-attempt identity, no Branch, human actor and separated duties; external independent review optional with accepted risk. `AUD-DEC-01`–`06` and `15`, 2026-11-27. | Policy/design baseline | `OWNER_APPROVED` | Internal finding closure still `REVIEW_REQUIRED` | Exact empty-slice manifest `IMPLEMENTATION_REQUIRED` and separately authorized | `NOT_AUTHORIZED`; no producer/runtime member | Operational/production database evidence and Production Authorization | Qualified internal review; optional external review | No Owner reconfirmation. |
| `ODP-AUD-02` | Select first producer provenance and exact immutable event/version allowlist. | Producer policy | `PENDING_OWNER_DECISION` | Exact producer/event packet absent | Catalog/producer adapter `IMPLEMENTATION_REQUIRED` | Blocks first runtime append | Producer operations and Production Authorization | Security/architecture review | Default: one named producer and deny unregistered tuples. Needed before producer implementation/activation. |
| `ODP-AUD-03` | Select event-specific failure class, actor/session proof, metadata limits and finite-time policy. | Producer policy | `PENDING_OWNER_DECISION` | Qualified event analysis `REVIEW_REQUIRED` | Enforcement/adapters `IMPLEMENTATION_REQUIRED` | Blocks first runtime append | Operational failure evidence and Production Authorization | Security/privacy input | Default: fail closed where Audit is mandatory; narrow metadata. Needed with first producer. |
| `ODP-AUD-04` | Historical umbrella for reader/export/hold/privacy governance; it grants no independent authority. Subitems 04A–04C are controlling. | Governance index | `DEFERRED` | See subitems | None from umbrella | None from umbrella | See subitems | See subitems | No Owner action on umbrella. |
| `ODP-AUD-04A` | Select Audit reader/search scope and investigation authority. | Policy/privacy | `DEFERRED` | `REVIEW_REQUIRED`; qualified privacy/security input absent | Reader capability/API `IMPLEMENTATION_REQUIRED` | Blocks reader activation | Production access review | Privacy/security input | Default deny all readers until named scope. Defer. |
| `ODP-AUD-04B` | Select export approval, recipients, custody and disclosure controls. | Policy/privacy | `DEFERRED` | `REVIEW_REQUIRED`; disclosure analysis absent | Export controls `IMPLEMENTATION_REQUIRED` | Blocks export activation | Production custody/incident readiness | Privacy/legal/security input | Default no export. Defer. |
| `ODP-AUD-04C` | Select retention, legal hold, correction/dispute, anonymization and backup-expiry policy. | Policy/privacy/legal | `DEFERRED` | `REVIEW_REQUIRED`; qualified conclusions absent | Retention/hold controls `IMPLEMENTATION_REQUIRED` | Minimum safe handling needed before production data | Blocks production readiness | Privacy/legal/operations input | Default no deletion/anonymization automation and no invented duration. Defer pending input. |

#### Commercial Validation and Unit Economics

| ID | Exact decision / provenance | Class | Decision status | Design or evidence | Implementation dependency | Activation gate | Production gate | External dependency | Default / Owner now |
|---|---|---|---|---|---|---|---|---|---|
| `ODP-COM-01` | Tax treatment and price tax representation remain unresolved. | Policy | `DEFERRED_PENDING_QUALIFIED_INPUT` | Qualified accounting/tax input absent | Tax calculation blocked; integer VND/no float/precision constraints only | Blocks authoritative taxed totals | Qualified treatment and Production Authorization | Accounting/tax professional input | Default: no executable tax rule. No Owner action until input. |
| `ODP-COM-02` | No service charge in the initial operational POS slice. Owner supplied 2026-11-28. | Policy | `OWNER_APPROVED` | Policy complete for initial slice | Ensure initial quote/order model excludes service charge | No service-charge activation | Any later service charge needs new decision and evidence | None for exclusion | No Owner action now. |
| `ODP-COM-03` | Exact VND rounding stage/tie rule remains unresolved. | Policy | `DEFERRED_PENDING_QUALIFIED_INPUT` | Qualified accounting/tax input absent | Authoritative rounding blocked; preserve precision | Blocks authoritative final total rule | Qualified treatment and Production Authorization | Accounting/tax professional input | Default: no invented rounding rule. No Owner action until input. |
| `ODP-COM-04` | Reject zero-price sale lines initially; free items/promotions require separate authorized authority/Audit workflow. Owner supplied 2026-11-28. | Policy | `OWNER_APPROVED` | Policy complete for initial slice | Zero-line rejection `IMPLEMENTATION_REQUIRED` under later authorization | Exact tests/control acceptance | Production Authorization | None for rejection policy | No Owner action now. |
| `ODP-COM-05` | Price-changing Modifiers excluded from initial slice. | Scope policy | `DEFERRED` | No approved modifier model | None for initial exclusion | Modifier activation unavailable | Later model/evidence/authorization | Product/operations evidence later | Default keep excluded. No Owner action. |
| `ODP-COM-06` | Select Price publication and effective-date authority. | Policy | `PENDING_OWNER_DECISION` | Exact workflow/risk packet incomplete | Publication workflow `IMPLEMENTATION_REQUIRED` | Blocks price-publication activation | Operational evidence and Production Authorization | Security/operations input | Default: Owner or narrow Brand capability with step-up/Audit. Needed before implementation/activation. |
| `ODP-COM-07` | Recipe/BOM approval and genuine costs require actual accepted evidence; current baseline remains 0/52 verified actual and 0/52 scenario-ready. | Evidence dependency | `EXTERNAL_EVIDENCE_REQUIRED` | CE-02 accepted evidence absent | Cost calculation/publication blocked | No costing activation | Production economics evidence | Supplier, physical and qualified inputs | Retain `MISSING_INPUT`; no Owner decision until evidence. |
| `ODP-COM-08` | `CE03-BUY-MUF-01` outcome is `DEFER`; all MUF downstream work remains unauthorized. Owner decision 2026-11-28. | Deferred policy outcome | `DEFERRED` | Specification/qualified constraints absent | No MUF implementation | No MUF activation | No MUF production use | Product/qualified evidence | Preserve defer; no Owner action. |
| `ODP-COM-09` | CRO/CHE/BRO supplier selection remains deferred until the Owner resumes supplier development. | Procurement policy | `DEFERRED` | Leads are provisional planning references only | No supplier integration/procurement | No contact/RFQ/purchase activation | Supplier readiness and Production Authorization | Supplier evidence/contact authority | Default retain provisional leads and unavailable prices. No Owner action now. |
| `ODP-COM-10` | Apply bounded CE-02/CE-03 discovery-governance remediation only; 72 controls, one named supplier/representative, contact cap, no lane/contact/evidence/write activation. Owner `APPROVE_BOUNDED_CANONICAL_GOVERNANCE_REMEDIATION`, 2026-11-28. | Documentation governance | `OWNER_APPROVED` | Canonical documentation amendment recorded; execution evidence absent | No execution implementation follows | All 72 ballots remain `NOT_AUTHORIZED` | No production authority | None for recorded governance; later evidence/contact authority separate | No Owner reconfirmation. |
| `ODP-COM-11` | CE-02 evidence acceptance is item- and scope-specific; no blanket submission/acceptance authority exists. | Evidence governance | `NOT_AUTHORIZED` | Actual attributable evidence and lane authority absent | No canonical write/costing dependency may consume unaccepted evidence | Blocks every evidence-dependent downstream use | Accepted evidence plus production gates | Supplier/physical/professional evidence as applicable | Default fail closed. Owner acts only on exact future evidence/authorization package. |
| `ODP-COM-12` | Phase 1 documentation/governance accepted documentation-only under `COMM-P1-ACCEPT-01`; Phase 2 evidence and Milestone A remain incomplete. Owner decision 2026-11-27. | Documentation acceptance | `OWNER_APPROVED` | Phase 1 documentation accepted; external evidence pending | No implementation authority | No activity/lane activation | No Milestone A or production completion | Phase 2 evidence | No Owner action on Phase 1 acceptance. |

#### Register counts and reconciliation

| Workstream | IDs | `OWNER_APPROVED` | `PENDING_OWNER_DECISION` | Deferred statuses | `EXTERNAL_EVIDENCE_REQUIRED` | `NOT_AUTHORIZED` |
|---|---:|---:|---:|---:|---:|---:|
| POS authorization | 1 | 1 | 0 | 0 | 0 | 0 |
| Identity / Workforce | 15 | 5 | 10 | 0 | 0 | 0 |
| Audit Foundation | 7 | 1 | 2 | 4 | 0 | 0 |
| Commercial | 12 | 4 | 1 | 5 | 1 | 1 |
| **Total** | **35** | **11** | **13** | **9** | **1** | **1** |

The nine deferred rows comprise seven `DEFERRED` and two `DEFERRED_PENDING_QUALIFIED_INPUT`. Counts use the primary decision dimension only; they do not imply implementation, review, activation or production status.

Reconciliation findings:

- No duplicate stable ID exists in the normalized register. Repeated references in §§6.1–6.2 are explanatory traceability, not independent status records.
- `ODP-COM-02` was incorrectly represented as deferred; the explicit no-initial-service-charge decision is now `OWNER_APPROVED`.
- `ODP-ID-03` and `ODP-AUD-01` used `ALREADY_APPROVED`; they are normalized to `OWNER_APPROVED` with their earlier provenance while implementation/activation remain separate.
- `ODP-B1-01` was represented by a composite recording-gap status; technical acceptance is now `OWNER_APPROVED`, while immutable repository recording remains `REVIEW_REQUIRED`.
- `ODP-AUD-04` previously bundled independent reader, export and retention/hold/privacy decisions. It is retained as a non-authorizing historical umbrella and split into 04A–04C.
- `ODP-ID-06` policy and `ODP-ID-06B` high-risk actor topology are approved, while eight other independent mechanics remain pending; §6.2.3 preserves this separation.
- No recommendation, implementation, test result, provisional supplier lead or governance documentation approval is treated as execution authority.

### 6.1 Detailed provenance for selected 2026-11-28 policy approvals

The normalized register above is the controlling consolidated view. These rows provide expanded rationale for five policy approvals supplied by the Owner; they are not additional decisions, newly invented ballots or signed artifacts.

| Decision | Approval date | Exact approved policy | Scope and rationale | Explicit exclusions | Implementation consequence | Remaining gates |
|---|---|---|---|---|---|---|
| `ODP-ID-01` | `2026-11-28` | Never rewrite historical User–Employee linkage attribution. End the erroneous linkage and create a new linkage with explicit correction provenance. Preserve attribution of all prior actions; never silently transfer them to another User. | Exceptional correction only. It preserves accountability while permitting a demonstrably wrong current link to be replaced. | No ordinary relinking, historical-row mutation, action reassignment, schema/migration, Audit implementation, runtime command or activation. | A correction workflow may be designed around closure plus replacement; every prior record continues to resolve to its original actor/link evidence. | Exact schema and manifest; approved step-up; Audit producer/event contract; concurrency tests; Control Acceptance; activation and production authorization. |
| `ODP-ID-02` | `2026-11-28` | A partial cross-context assignment remains pending/suspended and non-authoritative until every required step completes. Do not automatically delete evidence/recovery state. Permit controlled idempotent retry or explicitly authorized compensation. No partial state grants effective Branch authority. | Coordinated Identity/Workforce assignment only. It prevents distributed partial success from becoming privilege. | No shared Membership concept, cross-context Infrastructure access, automatic destructive cleanup, inferred compensation authority, schema/migration, runtime workflow or activation. | A composition-coordinated, fail-closed state machine may be designed; each context retains its own records and invariants. | Exact coordinator/state persistence design; participant command manifests; compensation authority; Audit events; failure/race tests; activation and production authorization. |
| `ODP-ID-06` | `2026-11-28` | Exactly one effective Organization-wide Owner exists at a time. An independent Recovery Controller may verify and control recovery but receives no Owner authority. Restoration requires independent identity evidence, immutable Audit evidence, appropriate notification and post-recovery review. Recovery never creates concurrent effective Owners and controller participation never becomes ordinary privilege escalation. | Owner continuity and lockout recovery when the single Effective Owner cannot safely use ordinary authority. It resolves the earlier “two active Owners” ambiguity without changing Gate A cardinality. | No second concurrent Owner, controller self-elevation, provider selection, email-only proof, automatic succession, Branch Manager recovery power, credential implementation, schema/migration, executable ceremony, activation or production use. | Security and operational review may evaluate §6.2.3. The Recovery Controller can authorize only a bounded recovery transition under later approved rules and cannot grant itself any business role. | Controller eligibility/count by recovery class; proof/assurance standards; permanent-incapacity authority; no-controller fallback; provider and cryptographic design; privacy/security review; Audit integration; drills; monitoring; Control Acceptance; activation and production authorization. |
| `ODP-ID-06B` | `2026-11-28` | Every high-risk Owner recovery requires two independent Recovery Controllers, one separate Executor and one separate Post-recovery Reviewer. Executor and Reviewer must be different human individuals; the Executor cannot review their own execution; neither Controller may be silently treated as Executor or Reviewer. | High-risk Owner recovery actor topology only. It makes execution and post-execution review independent without creating additional Controller roles. | No implementation, schema, ceremony execution, activation, production use or inferred Controller overlap with Executor/Reviewer. Whether a Controller may separately qualify for another role remains unresolved and fails closed until decided. | The exact A-IMP-1 manifest may encode two Controller slots, explicit Executor/Reviewer assignments, distinct-human guards, ordered post-execution review and negative tests. | Exact implementation authorization; Controller-overlap decision if needed; security/architecture review; Audit integration; drills; Control Acceptance; activation and Production Authorization. |
| `ODP-COM-04` | `2026-11-28` | Reject zero-price sale lines in the initial POS slice. Free items and promotions require a separately authorized workflow with appropriate authority and Audit. | Initial authoritative POS pricing only. It prevents unresolved promotional intent from being treated as a valid zero total. | No promotion/free-item implementation, price publication, costing, margin approval, Audit producer, route/controller, activation or production use. | Initial quote/order validation must fail closed on a zero-price sale line; later promotional workflows remain outside scope. | Exact implementation authorization and manifest; authoritative prices; tests; Audit contract for any later free-item flow; activation and production authorization. |

Rationale is explanatory and does not enlarge the exact decisions. Approval date for all four rows is `2026-11-28`.

### 6.2 Non-canonical Identity recovery and partial-assignment design

Everything in this subsection is `PROPOSED_TECHNICAL_DESIGN` unless it restates an `OWNER_APPROVED` policy above. It creates no implementation authority.

#### 6.2.1 Exceptional User–Employee correction

**Ownership and lifecycle.** The dedicated effective-dated User–Employee link remains Identity-owned under Gate A `POS-2A-03`; Workforce remains authoritative for the referenced Employee. A correction request identifies the current link, proposed Employee, Organization, reason and evidence. Before mutation, Identity obtains authoritative Employee identity/Organization facts through a narrow Workforce Application contract. It must not read or mutate Workforce Infrastructure.

The proposed correction is one Identity-local atomic transition at a single server-evaluated effective instant:

1. validate an active Owner's exact correction authority and fresh approved step-up;
2. validate the existing link, proposed User/Employee identities, same Organization, evidence completeness and absence of overlapping effective links in either direction;
3. close the erroneous link by setting its end boundary without changing its original User, Employee, start, creator or historical provenance;
4. create a successor link beginning at the same boundary and referencing the correction request and predecessor link; and
5. commit the required immutable Audit event with the link changes, or roll the entire transition back.

The old and new links remain distinct. Historical actions retain their originally recorded actor, Branch, role/capability and link/reference facts. Queries must resolve attribution at the action time; they must never reinterpret old events through the currently effective link.

**Provenance and controls.** The logical correction record needs a stable correction/request identifier, predecessor and successor references, reason code plus bounded narrative, approving Owner, executing actor, decision time, effective boundary, evidence references and Audit event reference. These are design requirements, not approved columns. Raw identity proofs or unrestricted documents do not belong in general Audit metadata.

Every command uses an idempotency key and canonical request fingerprint. Same key and fingerprint returns the original outcome; reuse with different content conflicts. Concurrent corrections lock the affected User, both Employee identities and relevant effective links in a deterministic order, then revalidate every guard. A stale or losing request denies without changing either link.

Missing, unavailable, conflicting, cross-Organization or insufficient Employee/approval/step-up/Audit evidence fails closed. The workflow must not close the old link unless the replacement and required Audit event can commit. There is no “repair later” authority grant and no partial correction may change effective authorization.

Required event families are correction requested, denied, completed and explicitly authorized compensation/reversal if such a workflow is later approved. Events preserve safe before/after link references, actor/approver, outcome, correlation and reason; they never rewrite earlier events.

#### 6.2.2 Partial cross-context assignment

**Participants and boundaries.** Identity owns User, the User–Employee link, Role Assignment, authorization evaluation and Session consequences. Workforce owns Employee and Employee Branch Assignment. Organization owns Branch ancestry. A composition-level Application coordinator may orchestrate only narrow context-owned Application commands. It does not own a shared Membership aggregate and neither context may update or lock the other's persistence records.

The proposed coordination state is durable, idempotent and non-authoritative. Its physical owner and schema remain unresolved and require a later exact authorization. Participant records created before completion must be explicitly pending/suspended or future-ineligible; authorization readers must exclude them.

**State and completion.** A request progresses conceptually through `REQUESTED → PENDING_PARTICIPANTS → READY_TO_COMPLETE → COMPLETED`, or to `SUSPENDED_RETRYABLE` / `SUSPENDED_COMPENSATION_REQUIRED`. These labels are logical design, not approved database values. Completion requires all of the following at one final revalidation point:

- current Owner approval and required step-up remain valid;
- Identity has the intended effective User–Employee link and Role Assignment;
- Workforce has the intended Employee Branch Assignment;
- User, Employee, Organization and Branch facts agree through their authoritative contracts;
- no conflicting or superseding assignment exists;
- all required participant and coordination Audit evidence is committed; and
- any required Session/MFA eligibility condition is satisfied.

Until completion, no participant result may be exposed as effective Branch authority. The authorization resolver continues to require the complete intersection of effective Identity role/link evidence and authoritative effective Workforce eligibility; `pending`, `suspended`, missing, stale, unavailable or conflicting state always denies.

**Retry, compensation and failure recovery.** Each participant command receives the stable workflow ID plus its own request fingerprint. A retry reads the recorded outcome, revalidates current authority and invariants, and performs only the still-missing idempotent step. Time, silence or receipt never converts a partial workflow into success. Automatic deletion is prohibited where it would erase decision, failure or recovery evidence.

Compensation is a distinct, explicitly authorized command, not an implied rollback. It may end or mark only the records owned by its context, preserves the original attempt and reasons, and cannot manufacture a cross-context atomicity claim. Privilege reduction fails closed immediately; privilege increase becomes effective only after final completion. Repeated failure remains suspended and alerts the named operational owner without granting access.

Required evidence includes stable workflow/participant IDs, exact Owner approval, actor and step-up evidence, authoritative input versions, participant outcomes, retry/compensation decisions, timestamps, safe errors and correlation. Audit must distinguish request, each context result, suspension, retry, compensation and completion. Exact event/version tuples and producer authority remain separately gated.

#### 6.2.3 Owner continuity and exceptional lockout recovery

**Policy/design status:** `OWNER_POLICY_APPROVED — DESIGN_REVIEW_READY_WITH_PENDING_OWNER_DECISIONS — NOT_IMPLEMENTED — NOT_ACTIVATABLE`. The prior “two active Owners” wording is superseded for this package by the clarified one-effective-Owner policy. Dual control means independent control over a recovery affecting the single Effective Owner; it never means two concurrent Owner assignments.

##### Definitions

| Term | Precise meaning |
|---|---|
| Effective Owner | The one User whose Organization-wide Owner Role Assignment is effective at the evaluation instant under Gate A `POS-2A-04`. A recovery candidate, Recovery Controller, suspended assignment or pending successor is not an Effective Owner. |
| Unavailable Owner | The Effective Owner cannot safely complete an ordinary authenticated Owner action within the applicable approved operating window. Unavailability must be evidenced; silence or loss of one channel is insufficient. It does not itself end or transfer Owner authority. |
| Recovery Controller | An independently verified, explicitly appointed recovery participant allowed to inspect bounded evidence, record a disposition and control progression under an approved ceremony. The Controller receives no Owner, Branch Manager, Workforce or business authority and cannot be the recovery candidate. |
| Recovery Executor | The explicitly eligible human who performs the exact authorized restoration operation. For high-risk recovery, this role is separate from the Post-recovery Reviewer and is not inferred from Controller status. |
| Post-recovery Reviewer | The explicitly eligible human who independently reviews committed restoration evidence after execution. For high-risk recovery, this human is not the Executor and cannot complete review before execution. |
| Recovery authorization | A time-bounded, attempt-specific disposition permitting only the named restoration operation against the named Organization, Owner/candidate and approved evidence set. It is not a Role Assignment, Session, general delegation or Production Authorization. |
| Technical restoration completion | The authorized technical restoration step and its required Audit/outbox evidence have committed successfully. It is the `RESTORED` milestone, not full high-risk workflow completion; it does not erase the attempt or finish post-recovery review. |
| High-risk workflow completion | The distinct assigned Post-recovery Reviewer has reviewed the already committed execution, recorded a successful disposition and advanced the attempt to `POST_RECOVERY_REVIEW_COMPLETE`. Missing, failed or incomplete review never satisfies this definition. |
| Restored Owner authority | Exactly one effective Owner assignment is present and the verified Owner can use only the restored, policy-permitted authentication path. No second Owner exists; temporary post-recovery restrictions remain until independently released. |

##### Recovery-class disposition

| Condition | Required disposition |
|---|---|
| Owner temporarily unavailable | Keep the existing Owner assignment unchanged. Prefer waiting and ordinary recovery. Start the governed ceremony only when an approved operating threshold and evidence support it; no successor is created. |
| Owner account compromised or suspected compromised | Revoke/suspend affected Sessions and authenticators through separately authorized containment; preserve the one Owner assignment unless an approved successor process applies. Restoration requires independent proof uncontaminated by the suspected channel. |
| Owner identity cannot be independently verified | Deny or expire the attempt. No recovery authorization, credential issue or Owner restoration is permitted. |
| Owner permanently unreachable or incapacitated | Treat as succession, not ordinary credential recovery. A successor requires separately approved authority and evidence; the Recovery Controller cannot choose or appoint the successor. Qualified legal/governance input may be required. |
| No eligible independent Recovery Controller available | Deny or expire the in-system attempt and preserve the lockout. No Owner, Branch Manager, Staff member, system process or candidate inherits controller authority. A future offline governance procedure requires a separate Owner decision and review. |

##### State model

| State | Meaning and invariant |
|---|---|
| `NORMAL` | No active recovery attempt; exactly zero or one effective Owner is observed, and normal authorization rules control. The approved steady state has exactly one. |
| `RECOVERY_REQUESTED` | A stable attempt exists with bounded Organization, affected Owner/candidate, recovery class and requester provenance. It grants no authority. |
| `IDENTITY_VERIFICATION_PENDING` | Approved independent identity/unavailability evidence is being collected and checked. No recovery token or Session is issued. |
| `INDEPENDENT_REVIEW_PENDING` | Evidence met the submission threshold and awaits an eligible Controller's conflict-checked disposition. |
| `RECOVERY_AUTHORIZED` | The class-required Controller disposition set is complete for the exact attempt; high-risk recovery requires two independent Controller dispositions plus explicit Executor and different-human Reviewer assignments. Cardinality and evidence remain subject to final revalidation. No Owner authority has yet changed. |
| `OWNER_AUTHORITY_RESTORATION_PENDING` | An eligible executor is applying only the authorized restoration with final locks/guards. No partial result authorizes. |
| `RESTORED` | The exact restoration committed with required Audit/outbox evidence and exactly one effective Owner remains. This is a recorded milestone, not the terminal review state. |
| `POST_RECOVERY_REVIEW_PENDING` | Restored authority operates under approved temporary restrictions while the explicitly assigned Reviewer, who is a different human from the Executor, checks the complete case after execution. Missing, failed or incomplete review cannot complete the workflow. |
| `POST_RECOVERY_REVIEW_COMPLETE` | Review completed with a recorded disposition; restrictions may be released only by the later approved authority and only if all findings are closed or accepted. |
| `DENIED` | Evidence, eligibility, independence, cardinality or authorization failed. No restoration may proceed under this attempt. |
| `EXPIRED` | The approved class-specific time bound elapsed before the permitted transition completed. No restoration may proceed; a new attempt requires new evidence. |
| `REVOKED` | A previously valid request/authorization was withdrawn or invalidated before completion, or restored access was contained after a material defect. The record remains immutable. |

Only one nonterminal recovery attempt per Organization may control restoration at a time. Concurrent requests are correlated and denied, superseded or queued under a later approved rule; they never race to create Owner authority.

##### Transition specification

Event labels below are proposed semantic labels, not an approved Audit catalog.

| From → to | Initiator | Independent actor/control | Evidence and authorization guard | Audit event and notification | Timeout, failure and retry |
|---|---|---|---|---|---|
| `NORMAL → RECOVERY_REQUESTED` | Affected Owner through a still-trusted path, or an eligible pre-authorized requester | System verifies no other controlling attempt and records requester identity separately from candidate | Organization/affected Owner identity, recovery class, reason, safe channel evidence and stable request fingerprint; initiation eligibility remains a pending Owner decision | `RECOVERY_REQUESTED`; notify affected Owner through every approved independent channel and recovery operations | Attempt receives class-specific expiry. Audit/outbox persistence failure means no request. Same key/fingerprint is idempotent; conflict denies. |
| `RECOVERY_REQUESTED → IDENTITY_VERIFICATION_PENDING` | Recovery workflow executor | Evidence collector/verifier is distinct from candidate | Request intact, unexpired and unrecalled; evidence plan names independent sources and privacy handling | `IDENTITY_VERIFICATION_STARTED`; notify case participants without disclosing proofs | Missing plan or controller availability suspends until expiry; retry may add evidence but cannot replace attempt identity. |
| `IDENTITY_VERIFICATION_PENDING → INDEPENDENT_REVIEW_PENDING` | Independent verifier | Integrity/provenance checks and anti-replay control | Required proof classes, source authenticity, freshness, affected Owner/unavailability and conflict checks pass; email alone never suffices | `IDENTITY_EVIDENCE_SUBMITTED`; notify eligible Controller and affected Owner channels | Conflicting or stale evidence blocks. Same evidence digest is idempotent; changed evidence is versioned, never overwritten. |
| `IDENTITY_VERIFICATION_PENDING → DENIED` | Independent verifier or policy engine | Denial reason reviewed under separation rules | Identity cannot be independently verified, source/provenance fails, conflict exists or prohibited proof is relied upon | `RECOVERY_DENIED`; notify requester, affected Owner channels and recovery operations with safe reason | Terminal for the attempt. Correction requires a new attempt; denial evidence remains. Audit failure leaves prior state pending and no denial side effect is claimed. |
| `INDEPENDENT_REVIEW_PENDING → RECOVERY_AUTHORIZED` | Eligible Recovery Controller(s) | Controller eligibility, appointment, independence, non-candidate status and assurance are reverified | Complete evidence set; exact restoration action; no concurrent effective-Owner creation; class-specific Controller count; for high-risk recovery two independent Controller dispositions plus explicit Executor and different-human Reviewer assignments; no Controller role is silently substituted | `RECOVERY_AUTHORIZED`; notify affected Owner channels, Executor, Reviewer and security/operations | Authorization is single-use and expires. Missing second Controller, Executor/Reviewer identity collision, unresolved role overlap, or Controller/Audit failure leaves review pending. Same disposition is idempotent; changed scope requires denial/new attempt. |
| `INDEPENDENT_REVIEW_PENDING → DENIED` | Recovery Controller | Conflict and evidence review | Evidence insufficient, controller conflict, succession authority absent, cardinality unsafe or recovery not necessary | `RECOVERY_DENIED`; same bounded notifications as above | Terminal; no authority. A different Controller cannot silently reverse it under the same attempt without a separately approved appeal rule. |
| `RECOVERY_AUTHORIZED → OWNER_AUTHORITY_RESTORATION_PENDING` | Assigned eligible Executor | Executor is distinct from candidate and from the assigned Reviewer; Controller overlap is rejected unless a later explicit policy and eligibility rule permits it | Authorization valid, unused and exact; final evidence digests match; Organization locked for recovery; current Owner assignment/cardinality and compromise containment rechecked | `RESTORATION_STARTED`; notify affected Owner channels, both Controllers, Reviewer and security/operations | Executor failure keeps authorization unused or records a retryable attempt according to later mechanism design. Expiry/revocation stops execution. |
| `OWNER_AUTHORITY_RESTORATION_PENDING → RESTORED` | Recovery executor | Transactional cardinality guard plus approved Audit append/outbox contract | Exact authorized credential/Session/assignment operation succeeds; compromised material revoked/rotated; exactly one effective Owner at commit; required restrictions installed | `OWNER_AUTHORITY_RESTORED`; commit notification outbox to affected Owner channels, Controller, reviewer and security/operations | Any guard, Audit or outbox persistence failure rolls back restoration. Retry is idempotent under the same authorization; ambiguous commit status must reconcile before retry. |
| `RESTORED → POST_RECOVERY_REVIEW_PENDING` | System as part of the same successful workflow | State transition is mandatory and cannot be skipped by executor/candidate | Restoration evidence references complete; temporary restrictions active | `POST_RECOVERY_REVIEW_REQUIRED`; notify assigned independent reviewer and all approved channels | This transition must be atomic with, or deterministically derived from, restoration. Failure prevents unrestricted use and raises a critical alert. |
| `POST_RECOVERY_REVIEW_PENDING → POST_RECOVERY_REVIEW_COMPLETE` | Assigned Post-recovery Reviewer | Reviewer is not candidate or Executor; review begins only after committed execution evidence exists; Controller overlap is rejected unless a later explicit policy and eligibility rule permits it | Necessity, identity evidence, separation, cardinality, revocations, notifications, Audit completeness and incident actions reviewed; findings disposition recorded | `POST_RECOVERY_REVIEW_COMPLETED`; notify Owner, both Controllers, Executor and security/operations | No automatic timeout releases restrictions. Missing, failed or incomplete review stays pending or enters separately authorized containment; retry appends review evidence without rewriting history. |
| Any nonterminal pre-restoration state → `EXPIRED` | System clock/policy evaluator | Server-authoritative expiry and attempt-version guard | Approved class-specific deadline elapsed; no restoration committed | `RECOVERY_EXPIRED`; notify requester, affected Owner channels, Controller if assigned and operations | Terminal. Cleanup never deletes evidence. New request uses a new identity and fresh proof. |
| Any pre-restoration state → `REVOKED` | Affected Owner through trusted path, eligible Controller, or separately authorized security authority | Revoker authority and conflict checked independently | Revocation reason, current attempt version and absence of committed restoration | `RECOVERY_REVOKED`; notify every case participant and affected Owner channel | Terminal before restoration. Concurrent executor must fail its version/cardinality guard. |
| `POST_RECOVERY_REVIEW_PENDING → REVOKED` | Separately authorized security containment actor | Independent reviewer/controller confirms material defect; candidate cannot self-contain to erase evidence | Evidence of compromise, invalid authorization or cardinality defect; safe containment plan | `RESTORED_AUTHORITY_CONTAINED`; notify all case channels and incident operations | Fail closed: revoke affected Sessions/authenticators and suspend use under separately authorized controls. It does not appoint another Owner. Audit failure prevents claiming containment completed. |

No transition may infer approval from elapsed time, receipt, silence, notification delivery or a Controller's general participation. Retries never change attempt scope, candidate or evidence history.

##### Recovery Controller eligibility and separation of duties

An eligible Controller must be explicitly appointed before use under a later Owner-approved governance record; have an independently verified identity and current controller credential; be outside the affected Owner account and recovery-candidate identity; have no ability to modify its own appointment, evidence, Audit history or eligibility; disclose and pass conflict checks; and possess only the narrow recovery-review capability. Controller status is not a Role Assignment, employment fact or Branch authorization.

The affected Owner/candidate, their active Session, a Branch Manager acting solely by role and anyone with a material undisclosed conflict are ineligible to be a Controller, Executor or Reviewer. High-risk recovery requires two independent Controller functions, an explicitly assigned Executor and an explicitly assigned Post-recovery Reviewer; Executor and Reviewer are different humans. Controller status supplies neither other role. Whether a Controller may separately satisfy another role's explicit eligibility remains unresolved, so overlap fails closed until an exact Owner decision establishes it. Workforce employment or Organization association may be evidence inputs but never confer controller, execution or review authority.

Owner-approved high-risk topology (`ODP-ID-06B`, 2026-11-28): two independently acting Controllers, one separate Executor and one separate Post-recovery Reviewer are required; Executor and Reviewer must be different human individuals, and execution can never review itself. This is two Controllers—not four Controllers. One eligible Controller remains the recorded same-Owner temporary-recovery policy. A Controller can never authorize itself as Owner under any class.

Controller identity and appointment are reverified at request, review and execution boundaries. Revocation immediately blocks new dispositions; an authorization issued before revocation cannot execute afterward unless a later approved rule explicitly permits and revalidates it. Suspected controller compromise revokes controller credentials, freezes affected attempts, preserves evidence, notifies other case participants and requires a different eligible Controller or expiry.

If no eligible Controller exists, the attempt remains non-authoritative and ends `DENIED` or `EXPIRED`. There is no system, Owner-candidate, Branch Manager, Workforce or “break glass” fallback. An offline governance path is `PENDING_OWNER_DECISION` and may require qualified legal/governance input.

##### Threat and abuse analysis

| Threat | Fail-closed control and evidence requirement |
|---|---|
| Stolen email access | Email is notification/contact evidence only. Require independent proof classes and out-of-band source verification; record source/provenance and failed-channel classification. |
| Compromised Owner Session | Session cannot authorize its own recovery. Revoke/contain it under approved controls; require proofs not derived solely from that Session and record revocation evidence. |
| Malicious Recovery Controller | Two independent Controller dispositions, no self-benefit, no direct credential issue, bounded single-use authorization, explicit Executor/Reviewer assignments, different-human execution/review, immutable events and conflict disclosure. Controller substitution into another role is never inferred. |
| Executor self-review or missing review | Executor and Reviewer identities must differ; review is accepted only after committed execution evidence exists. Missing, failed, premature or incomplete review leaves restrictions and the pending/containment state intact and cannot mark the workflow complete. |
| Controller/candidate or multi-controller collusion | Independent identity/appointment checks, distinct credentials/channels, two-controller threshold for recommended high-risk classes, post-review and anomaly monitoring. Any independence failure denies. |
| Social engineering | Scripted evidence criteria, no urgency override, no single-channel approval, class-specific delay/expiry, safe generic responses and reviewer training evidence. |
| Replay of old evidence | Attempt-bound evidence digests, freshness and issuer validation, single-use authorization, version guards and immutable prior-use history. Replay denies and emits a security event. |
| Concurrent recovery requests | One controlling attempt per Organization, deterministic lock/version check and stable idempotency. A second request cannot authorize or race restoration. |
| Recovery after controller revocation | Recheck controller eligibility immediately before authorization and execution. Revoked-controller authorization fails and the attempt is revoked/returned to review under a new eligible Controller only if policy permits. |
| Notification suppression | Commit notification outbox with sensitive transition; record each delivery attempt/outcome through approved channels. Delivery failure alerts and blocks unrestricted post-review release, but never converts a denied action to success. |
| Audit persistence failure | No sensitive state transition commits and no success is reported. Existing Audit Foundation is not assumed to supply this contract. |
| Timeout or abandoned request | Server-authoritative expiry; no implicit approval; preserve attempt/evidence, revoke unused authorization and require a new attempt with fresh evidence. |
| Concurrent Owner authority attempt | Database/application cardinality guard and locked final revalidation require exactly one effective Owner. Any operation that would create two denies and rolls back. |

##### Context and evidence contracts

- **Identity** owns the recovery state machine, User/authentication/Session effects, Owner Role Assignment cardinality and authorization resolution. Proposed recovery commands remain Identity Application responsibilities; no Controller becomes a Domain role by implication.
- **Workforce** owns Employee and Employee Branch Assignment. Identity may request a narrow attributable employment fact only when the approved recovery class requires it; missing/unavailable facts fail closed. Owner recovery does not move Employee ownership or create Branch eligibility.
- **Organization** owns Organization/Brand/Branch. Recovery uses a narrow Organization Application fact to bind the attempt and Owner assignment to the exact Organization; it does not edit Organization records.
- **Audit** must eventually expose a separately approved append/evidence contract. This design requires it but does not claim the current Audit Foundation implements it. No context directly writes another context's Infrastructure, and no shared Membership model is introduced.

Each attempt has an immutable stable identifier, Organization, affected Owner/candidate, class, request fingerprint and creation/expiry facts. Each event records event type/version, attempt ID, actor/controller/executor/reviewer identity and authority source, server time, outcome, prior-state/version reference, safe evidence digests/references, reason, correlation and notification-outbox reference. Raw secrets and unrestricted identity documents remain outside general Audit metadata.

Evidence references require source identity, collection authority, integrity digest, creation/observation time, custody/access record, scope and disposition. A reference is not proof acceptance. Actor and Controller identities remain distinct fields. Notification evidence records intended channel/reference, enqueue/attempt/delivery/failure status and time without storing message secrets.

Per-attempt sequence/version can establish the state-machine order committed by Identity. It does not prove a global order across contexts, external evidence sources or notification providers. Cross-context correlation uses the stable attempt ID and attributable participant results; no false distributed-transaction claim is made.

Review completion evidence records reviewer independence, reviewed event/evidence range, findings, restriction-release disposition, unresolved issues and completion time. Audit append or required outbox persistence failure rolls back the sensitive Identity transition; external delivery failure is recorded and handled by the state-specific rule rather than misreported as successful delivery.

##### Remaining Owner decisions and recommended defaults

These are non-authoritative design questions, not new ballot IDs:

| Pending decision | Recommended default | Consequence |
|---|---|---|
| Who may appoint/revoke Controllers and how eligibility is renewed | Owner appoints a pre-declared controller pool under strong step-up and immutable Audit; appointments expire and require periodic independent review. | Strong provenance; requires advance governance and creates lockout risk if not maintained. |
| Approved identity proof classes and assurance | Require at least two independent proof classes, neither solely email/SMS, with issuer/source validation and freshness. Select exact proofs only after security/privacy review. | Prevents single-channel takeover; may require provider/professional input and careful evidence handling. |
| Temporary-unavailability threshold and attempt expiry | Use class-specific, server-enforced windows; no emergency bypass. Select numeric values through operational/security review. | Avoids arbitrary permanent policy; design cannot activate until values are approved. |
| Permanent incapacity/unreachability and successor authority | Require a separately approved succession decision supported by qualified legal/governance evidence; Controller verifies process but cannot select successor. | Safest cardinality/authority boundary; may prolong lockout. |
| No-controller offline fallback | No automatic fallback. Establish a separately approved offline governance process with independent qualified review before use. | Prevents hidden privilege escalation; the Organization can remain locked until governance is available. |
| Post-recovery restrictions and release | Block Owner/Controller changes, recovery-policy changes, sensitive Audit administration/export and further recovery until an independent review explicitly releases restrictions. | Limits post-takeover damage; delays normal administration. Exact duration/release authority remains required. |
| Recovery evidence retention/access | Minimum necessary, access-controlled, hold-aware retention selected after privacy/legal input; no indefinite default. | Supports accountability without inventing a privacy policy. |
| Provider, credential and cryptographic mechanism | No selection until exact design, key custody, failure modes and qualified security review are available. | Keeps design provider-neutral; implementation remains blocked. |

##### Activation/readiness gates

| Gate | Current status | Exit evidence |
|---|---|---|
| Design complete | `REVIEW_READY_WITH_PENDING_OWNER_DECISIONS` | This state machine, threat model and contracts are documented; pending policy values/roles remain explicit. |
| Owner policy decisions complete | `NO` | Every pending decision above is recorded with exact scope; one-effective-Owner policy remains unchanged. |
| Implementation complete | `NO — NOT_AUTHORIZED` | Separately authorized exact source/schema/migration manifest implemented with context boundaries and rollback. |
| Independent technical review complete | `NO` | Qualified security/architecture review of selected mechanism, proofs, concurrency, Audit and provider dependencies; remediations retested. |
| Operational recovery readiness | `NO` | Named eligible Controllers/executors/reviewers, custody and notification setup, monitoring, incident/offline runbooks, training and successful disposable drills. |
| Activation authorized | `NO — NOT_AUTHORIZED` | Accepted Control evidence plus explicit bounded activation decision for the exact mechanism/environment. |
| Production readiness | `NO` | Production-parity evidence, privacy/legal disposition, provider/secret custody, backup/restore, monitoring/on-call, Operational Acceptance and explicit Production Authorization. |

#### 6.2.4 Authority and readiness separation

| Layer | Current finding |
|---|---|
| Owner-approved policy | `ODP-ID-01`, `ODP-ID-02`, `ODP-ID-06`, high-risk topology `ODP-ID-06B`, and `ODP-COM-04` are `OWNER_APPROVED` exactly as bounded in §6.1. |
| Proposed technical design | §§6.2.1–6.2.2 are reviewable proposals. ODP-ID-06 §6.2.3 is `REVIEW_READY_WITH_PENDING_OWNER_DECISIONS`; its logical states, transitions, fields and contracts are not approved physical schema or runtime behavior. |
| Existing implementation | B1 implements read-only policy/evidence types and non-activating evaluation. It has no link/Role Assignment/Employee Branch Assignment persistence, correction command, assignment coordinator, production MFA, Owner-recovery mechanism or approved Audit producer. |
| Missing implementation | Context-owned mutation use cases, coordinator, persistence, constraints, adapters, Audit integration, notifications, recovery ceremony, controllers/routes and operational tooling. None is authorized here. |
| Required evidence | Security/privacy review; exact manifests; invariant/race/idempotency/failure tests; Audit event/provenance evidence; recovery drills; operational runbooks; and qualified tax/rounding input where applicable. |
| Activation prerequisites | Approved MFA/step-up, producer/event contracts, trusted composition, fail-closed adapters, monitoring/notification, accepted control evidence and a separate activation decision. |
| Production prerequisites | Approved migrations and execution plan, environment/secrets custody, backup/restore and incident readiness, data provenance, operational acceptance and explicit Production Authorization. |

### 6.3 Decision-ready implementation authorization package

This subsection presents recommendations for decision only. It grants no implementation, Audit producer, Price publication, recovery, activation or production authority. Labels `A-IMP-1`, `B-IMP-1` and `C-IMP-1` are presentation bundles, not governance IDs or ballots. Each covered stable ID remains independently separable.

#### 6.3.1 Group A — Identity / Owner Recovery

Approved policy remains controlling: exactly one Effective Owner; a Recovery Controller receives no Owner/business authority; independent evidence, immutable Audit, notification and post-recovery review are mandatory; no concurrent Owner authority or control-bypassing fallback exists. Under `ODP-ID-06B`, high-risk recovery has two independent Controllers, one separate Executor and one separate Post-recovery Reviewer; Executor and Reviewer are different humans and execution cannot review itself.

| Decision point | Stable ID | Recommended default | Why safest/simplest | Approval consequence | Deferral consequence | First blocking milestone | Required input; decision type |
|---|---|---|---|---|---|---|---|
| Controller eligibility and appointment | `ODP-ID-06A` | Effective Owner appoints a predeclared, independently identified Controller pool under strong step-up and immutable Audit. Candidate, affected account, conflicted party and self-appointed Controller are ineligible. Appointment expires after 12 months unless renewed with fresh checks. | Establishes provenance before an incident and prevents ad hoc self-elevation. | Controller governance and credential design may enter exact implementation review. | Recovery implementation authorization remains blocked; other Identity work proceeds. | 2. Implementation authorization | Security/governance review; Owner policy. |
| Controller count by recovery class | `ODP-ID-06B` | `OWNER_APPROVED` 2026-11-28: one Controller for same-Owner temporary access restoration; every high-risk recovery uses two independent Controllers, one explicit Executor and one explicit Post-recovery Reviewer; Executor and Reviewer are different humans. No Controller is silently substituted into another role. | Narrow ordinary path; stronger independent execution/review checks where takeover impact is highest. | Exact topology guards, race tests and evidence requirements may enter review under the A-IMP-1 manifest. | Implementation and activation remain unavailable; Controller overlap with another role remains unresolved and fails closed. | 2 | Operational feasibility and security review; recorded Owner policy. |
| Independent identity proof | `ODP-ID-06C` | Require at least two independent proof classes: one pre-established offline/cryptographic recovery proof and one independently validated identity proof. Email/SMS possession is never sufficient. | Avoids single-channel account takeover without selecting a provider prematurely. | Evidence-verifier design may proceed after qualified review. | Proof handling and all recovery activation remain blocked. | 2 | Qualified security/privacy/provider input; Owner policy after review. |
| Separation and conflicts | `ODP-ID-06A`, `06B` | Candidate cannot verify, authorize, execute or review their recovery. Executor and Reviewer are different humans; review follows execution. Controllers disclose material personal, financial or reporting-line conflicts; a conflict makes that Controller ineligible. Controller overlap with Executor/Reviewer requires a later explicit decision and otherwise fails closed. | Prevents self-approval, self-review and correlated control failure. | Exact Controller/Executor/Reviewer guards can be designed. | High-risk ceremony implementation remains incomplete and unauthorized. | 2 | Governance/security review; recorded separation policy plus later overlap decision if needed. |
| Renewal, revocation and compromise | `ODP-ID-06A` | Reverify eligibility at request, authorization and execution. Effective Owner ordinarily revokes; suspected Controller compromise immediately freezes its attempts and requires a different eligible Controller. No Controller modifies its own appointment. | Stops stale or compromised authority at every sensitive boundary. | Revocation/version guards and incident paths become testable. | Controller credentials cannot be safely implemented. | 2 | Security/operations input; Owner policy. |
| No eligible Controller | `ODP-ID-06F` | No automatic or role-based fallback. Attempt denies/expires; separately governed offline recovery remains unavailable until explicitly approved. | Preserves the non-escalation boundary. | Fail-closed behavior and runbook boundary become explicit. | Exceptional recovery remains unavailable, but implementation of ordinary paths may proceed. | 5. Operational readiness | Legal/governance input may be required; later Owner policy. |
| Attempt expiry and retry | `ODP-ID-06D` | Recommended launch candidate: request expires after 24 hours; single-use recovery authorization expires after 30 minutes. Retry is idempotent for the same fingerprint; changed scope/evidence requires a new attempt. No urgency override. | Limits replay/exposure while keeping an operational window; values remain review candidates until approved. | Timer, replay and abandonment tests can be finalized. | Recovery cannot activate; provider-neutral design continues. | 5 | Operational/security validation; later Owner policy. |
| Restricted restored authority | `ODP-ID-06G` | Until independent review releases it, block Owner/controller changes, recovery-policy changes, sensitive Audit administration/export and further recovery; require fresh strong step-up for every permitted sensitive action. No time-only release. | Contains post-recovery takeover and forces evidence review. | Restriction/release controls and drills can be finalized. | Recovery remains non-activatable. | 5 | Security/operations review; later Owner policy. |
| Permanent incapacity/succession | `ODP-ID-06E` | Keep separate: Controller verifies process but never selects successor. Require a distinct succession decision supported by qualified legal/governance evidence. | Prevents a recovery control from becoming ownership-transfer authority. | Only a later supported decision permits successor design. | Ordinary same-Owner recovery is unaffected; succession remains unavailable. | 1 for succession design; no later than 7 for production continuity | Qualified legal/governance input; separate Owner decision. |

**Recorded `A-IMP-1` separation decision:** `ODP-ID-06B` is `OWNER_APPROVED` with the exact high-risk topology above. This records policy/design only; it does not authorize the manifest, implementation, schema, ceremony, activation or provider selection. `06A`, `06C` and `06I` retain their existing statuses; `06D`, `06F` and `06G` remain later activation decisions; `06E` and `06H` remain separate production/professional-input matters.

Recording the topology permits exact documentation and test planning only. Recovery implementation authorization still requires every other applicable A-IMP-1 component, exact Controller-overlap disposition if the implementation needs overlap, qualified review and a separate authorization. Deferral blocks only recovery implementation, not other Identity/Workforce work.

#### 6.3.2 Group B — Audit Foundation / first POS producer

The approved empty Organization-Level Audit Foundation is not reopened. The recommendation below concerns one future human producer only and does not claim current Audit infrastructure satisfies the contract.

**Recommended candidate tuple:** logical producer `identity.authorization_administration`; event `user_employee_link_correction_completed`; version `1`; stable attempt key equal to the immutable correction-request ID. These are proposed semantic identifiers for Owner review, not registered values or code constants.

| Decision point | Stable ID / canonical cross-reference | Recommended default | Why safest/simplest | Approval consequence | Deferral consequence | First blocking milestone | Required input; decision type |
|---|---|---|---|---|---|---|---|
| Producer identity and provenance | `ODP-AUD-02`; `AUD-DEC-07`, `11` | Permit only the Identity authorization-administration Application producer through trusted composition; no controller/client-supplied producer or direct table writer. | Reuses the approved modular-monolith trust boundary while keeping one producer. | Exact producer design/catalog packet may be prepared. | Empty foundation work continues; no producer implementation. | 2. First-producer implementation authorization | Focused security/architecture review; Owner producer/trust decision. |
| First event allowlist/version | `ODP-AUD-02`; `AUD-DEC-07` | Register exactly the candidate correction-completed event at version 1; no wildcard, legacy set, recovery event or price event. | One already approved business policy and one material mutation minimize scope. | Exact event schema/tests may be reviewed. | Catalog remains empty. | 2 | Identity correction design plus privacy/security review; Owner event decision. |
| Stable-attempt identity | `ODP-AUD-02`; preserves approved `AUD-DEC-03` | Use correction-request UUID as stable attempt key under Organization + producer; changed event/version or payload conflicts. | Aligns retries with one business attempt and prevents duplicate evidence. | Idempotency fixtures can be finalized. | First producer remains incomplete. | 2 | Technical/security review; implementation design, not new policy beyond approved idempotency scope. |
| Actor/producer separation | `ODP-AUD-03`; `AUD-DEC-09`, `11` | Human actor only for the first tuple, derived from `TrustedAuthorizationContext`; require safe Session and step-up references. System actor is prohibited for this tuple; producer identity remains separate from actor. | Prevents fabricated human/system attribution. | Actor proof contract becomes reviewable. | No producer activation. | 2 | Security/privacy review; Owner evidence policy. |
| Append failure/atomicity | `ODP-AUD-03`; `AUD-DEC-08` | `atomic_fail_closed`: correction mutation and required Audit append commit or roll back together; no success response before commit. | The event is authoritative evidence of a sensitive mutation. | Transaction and rollback design can proceed. | First producer implementation remains blocked. | 2 | Database/application security review; Owner failure-class decision. |
| Metadata allowlist | `ODP-AUD-03`; `AUD-DEC-10` | Flat exact keys only: predecessor-link reference, successor-link reference, bounded reason code, approval reference and step-up reference. Exclude names/contact data, raw proofs, secrets, free-form bodies and unrestricted before/after values. | Minimum evidence with low disclosure risk. | Schema/negative tests become specifiable. | Producer remains blocked; empty foundation unaffected. | 2 | Security/privacy review; Owner metadata-policy decision. |
| Finite time, retry and persistence | `ODP-AUD-03` | `occurred_at` is server-captured correction decision time in the same transaction; no caller/backdated timestamp. Retry returns the existing committed event; conflicting replay denies. Required append/outbox persistence failure rolls back. | Eliminates arbitrary skew policy for the first synchronous event and keeps evidence atomic. | Temporal/replay/failure tests can be finalized. | Producer remains unavailable. | 2 | Focused database/security review; technical design plus Owner acceptance of event policy. |

**Recommended combined decision `B-IMP-1`:** approve the exact single producer/event/version and its actor, failure, metadata and time policy (`ODP-AUD-02`, `ODP-AUD-03`; canonical `AUD-DEC-07`–`11`) for preparation of a later exact implementation authorization package. It does not authorize a catalog row, migration, producer adapter, append, or activation.

Partial approval consequences: approving the tuple alone permits catalog/schema review but no implementation; approving failure/metadata semantics without the tuple permits reusable design review but no registered event. Both decisions plus qualified review are required before implementation authorization. Deferral does not block the empty Audit Foundation.

#### 6.3.3 Group C — Commercial / Price publication authority

Approved constraints remain: immutable effective-dated Price Versions; revised Draft quotes require review; confirmation locks the sold snapshot; initial zero-price lines are rejected; initial service charge is absent; tax and exact VND rounding remain deferred.

| Decision point | Stable ID | Recommended default | Why safest/simplest | Approval consequence | Deferral consequence | First blocking milestone | Required input; decision type |
|---|---|---|---|---|---|---|---|
| Initial publisher | `ODP-COM-06` | Owner-only publication for the initial slice. | Avoids delegation, assignment and escalation complexity before operational evidence. | Exact Owner-only publication workflow may be designed for later authorization. | Read-only price modeling can continue; no publication implementation. | 2. Publication implementation authorization | Owner policy decision. |
| Later Brand delegation | `ODP-COM-06` | Explicitly defer. A future narrow Brand capability requires its own assignee, scope, step-up, Audit and revocation decision. | Keeps first release narrow without foreclosing delegation. | No delegated implementation enters initial scope. | No current work blocked. | Later 2/6 for delegated slice | Operational evidence and Owner decision later. |
| Effective history | `ODP-COM-06`; preserves `ODB-CAT-08` | Publish a new immutable version prospectively; never edit an effective version or backdate replacement/withdrawal. Reject overlap and stale expected-current-version writes. | Preserves commercial history and prevents retroactive price manipulation. | Concurrency/version design can be reviewed. | Publication implementation remains blocked. | 2 | Technical/database review; implementation design within approved immutability policy. |
| Step-up | `ODP-COM-06`, later `ODP-ID-05` | Require fresh action-bound Owner step-up for publish, replace and withdraw. Exact factor/freshness remains a later activation decision. | Sensitive commercial authority should not rely on an old Session. | Interface can require assurance evidence; activation waits for ID-05. | Implementation may remain inert; activation blocked. | 5/6. Operational readiness/activation | Qualified security input plus later Owner step-up decision. |
| Audit | `ODP-COM-06`, later `ODP-AUD-02/03` | Separate approved event versions for publish, replacement and withdrawal; fail closed atomically with each mutation; minimal metadata and stable publication-attempt ID. | Prevents one event from hiding distinct consequences and avoids unaudited price changes. | Audit contract can be prepared after first-producer governance matures. | Publication activation blocked; price modeling continues. | 5/6 | Audit producer/event Owner decisions and security/privacy review. |
| Quote and Order preservation | `ODP-COM-06`; preserves `ODB-CAT-09/10` | Quote carries exact Price Version ID and amount/components; confirmation revalidates it. A changed version forces explicit revised-quote review. Confirmed Order Item stores immutable Price Version ID and sold-price snapshot. | Prevents silent repricing and historical rewrite. | Quote/snapshot contract can be implemented under a separate manifest. | Authoritative confirmation remains blocked. | 2 for quote implementation; 6 for activation | Technical review; no new Product prices required. |

**Recommended combined decision `C-IMP-1`:** approve Owner-only initial publication, prospective immutable versions, stale/overlap rejection and exact quote/snapshot binding under `ODP-COM-06`, solely to prepare a future implementation authorization manifest. Keep Brand delegation deferred. This decision supplies no actual Product price, tax, rounding, costing, Audit producer, runtime publication or activation authority.

Partial approval is safe: Owner-only authority without quote/snapshot rules permits authority design only; quote/snapshot rules without publication authority permit inert Order contract work only. Both are needed before authoritative publication/confirmation implementation. Deferral blocks Price publication, not unit-economics reconciliation or other documentation.

#### 6.3.4 Later-gate decisions excluded from the first implementation package

| Gate | IDs/topics retained | Status |
|---|---|---|
| Before activation | `ODP-ID-04`, `ODP-ID-05`, `ODP-ID-06D`, `06F`, `06G`; recovery notification delivery/runbook; exact step-up assurance | Preserve `PENDING_OWNER_DECISION`; do not require for provider-neutral documentation or unrelated inert work. |
| Before production | `ODP-ID-06H`; `ODP-AUD-04A`–`04C`; privacy/retention/hold/correction; permanent-incapacity `ODP-ID-06E` | Preserve deferred/pending status and obtain applicable qualified privacy/legal/governance input. |
| External/deferred Commercial | `ODP-COM-01`, `03`, `07`–`09`, `11`; supplier evidence and CE-02 acceptance | Preserve current statuses, 0/52 verified/scenario-ready, deferred suppliers and MUF. |

### 6.4 Minimal Owner workload and recommended path

The 13 genuinely pending decisions are prioritized below. `ODP-ID-06B` is no longer pending; no other recommendation is converted into approval.

#### Required before implementation authorization

| ID | Recommended default | If accepted | If deferred | Current block |
|---|---|---|---|---|
| `ODP-ID-06A` | Predeclared, expiring Controller pool with strong appointment/revocation evidence. | Exact governance and credential design can be reviewed. | Recovery implementation remains undefined. | Recovery only; other Identity documentation can proceed. |
| `ODP-ID-06C` | At least two independent proof classes; never email/SMS alone. | Evidence-verifier design can be bounded after qualified review. | Recovery proof handling remains blocked. | Recovery only; provider-neutral threat work can proceed. |
| `ODP-ID-06I` | Remain provider-neutral until mechanism, custody and failure modes pass qualified review. | Exact implementation manifest may be prepared for later authorization. | No recovery mechanism can be implemented. | Recovery only. |
| `ODP-AUD-02` | One named producer and immutable approved event/version tuples; deny all others. | First-producer design/manifest may proceed. | Empty Audit Foundation work can proceed; producer integration cannot. | First producer, not empty slice. |
| `ODP-AUD-03` | Event-specific fail-closed semantics where Audit is mandatory; narrow metadata. | Producer contract and tests can be specified. | First producer remains blocked. | First producer only. |
| `ODP-COM-06` | Owner or narrowly delegated Brand-scoped publication with step-up and Audit. | Publication workflow design can proceed after exact scope authorization. | Internal price-model work can proceed; publication remains unavailable. | Price publication, not all Commercial documentation. |

#### Required before activation

| ID | Recommended default | If accepted | If deferred | Current block |
|---|---|---|---|---|
| `ODP-ID-04` | Phishing-resistant factor where feasible; no SMS default; fail-closed recovery. | Branch Manager MFA can be implemented/reviewed under a later manifest. | Manager activation remains blocked. | Activation only. |
| `ODP-ID-05` | Distinct action-bound step-up for assignment, publication, reversals, cash correction and sensitive Audit export. | Exact sensitive-action controls can be implemented/reviewed. | Those actions remain inactive. | Activation only. |
| `ODP-ID-06D` | Class-specific server windows with no urgency bypass. | Expiry/timer behavior becomes testable. | Recovery remains non-activatable. | Recovery activation only. |
| `ODP-ID-06F` | No automatic fallback when no Controller exists. | Fail-closed offline runbook scope becomes explicit. | Exceptional no-controller recovery remains unavailable. | Exceptional recovery only. |
| `ODP-ID-06G` | Restrict Owner/recovery/Audit administration until independent review releases. | Post-recovery containment can be implemented and drilled. | Recovered authority cannot be safely activated. | Recovery activation only. |

#### Required before production

| ID | Recommended default | If accepted | If deferred | Current block |
|---|---|---|---|---|
| `ODP-ID-06H` | Minimum-necessary, access-controlled, hold-aware evidence; no indefinite default. | Production evidence storage/operations can be reviewed. | Disposable design/testing may continue; production recovery evidence cannot. | Production recovery only. |

#### Deferred until external evidence or professional input

| ID | Recommended default | If accepted later | If deferred | Current block |
|---|---|---|---|---|
| `ODP-ID-06E` | Controller never selects successor; require a separate supported succession decision. | Permanent-incapacity recovery can be designed. | Ordinary same-Owner recovery work may proceed; succession stays unavailable. | Succession only. |
| `ODP-COM-01`, `ODP-COM-03` | No invented tax or rounding rule; integer VND, no floating point, preserve precision. | Authoritative total policy can be implemented after qualified input. | Non-total documentation/tooling can continue; final totals remain blocked. | Authoritative Commercial totals. |
| `ODP-AUD-04A`–`04C` | Deny readers/exports; no invented retention duration or automated deletion. | Named reader/export/retention slices can be designed after qualified input. | Empty foundation may proceed; production-data governance cannot. | Reader/export/production data. |
| `ODP-COM-07`, `ODP-COM-09`, `ODP-COM-11` | Preserve `MISSING_INPUT`, provisional leads and no evidence acceptance. | Exact accepted evidence may support later decisions. | 0/52 verified and no supplier execution remain. | Unit economics and supplier-dependent stages. |

#### No Owner action currently required

Do not reopen `ODP-B1-01`, `ODP-ID-01`–`03`, the approved policy portion of `ODP-ID-06`, `ODP-AUD-01`, `ODP-COM-02`, `ODP-COM-04`, `ODP-COM-08`, `ODP-COM-10` or `ODP-COM-12`. `ODP-COM-05` remains intentionally deferred and excluded from the first slice.

### 6.5 Gate dependency matrix

| Item(s) | Earliest blocking milestone | Independent work before block | Gate-closing evidence | Evidence acceptance authority |
|---|---|---|---|---|
| `ODP-ID-06A`, `06C`, `06I` | 2. Implementation authorization | State-machine, threat and provider-neutral contract refinement; preserve approved `06B` topology | Recorded Owner choices; qualified review; exact manifest | Owner for policy/selection; qualified security/privacy reviewer for technical evidence |
| `ODP-ID-06B` | 2. Implementation authorization | Exact actor-topology documentation and negative-path test planning | Approved topology encoded in a separately authorized implementation; Controller-overlap disposition if needed; qualified security/architecture review | Owner policy already recorded; qualified reviewers assess implementation evidence |
| `ODP-AUD-02`, `03` | 2. First-producer implementation authorization | Empty deny-by-default foundation review | Exact producer/event/failure packet and reviewed manifest | Owner for event/failure policy; qualified security/architecture review for design |
| `ODP-COM-06` | 2. Publication implementation authorization | Price model and read-only Commercial work | Exact authority/workflow/step-up/Audit manifest | Owner |
| `ODP-ID-04`, `05`, `06D`, `06F`, `06G` | 5. Operational readiness, no later than 6. Activation authorization | Inert interfaces, documentation and negative-path tests under separate authorization | Selected controls; executable evidence; drills; accepted Control review | Owner for policy/activation; qualified security reviewer for evidence |
| `ODP-ID-06H` | 7. Production readiness/authorization | Disposable recovery tests without production evidence retention | Privacy/legal disposition; access/retention/hold controls; operational evidence | Owner after qualified privacy/legal and operations input |
| `ODP-ID-06E` | 1. Design completion for succession only | Ordinary same-Owner recovery design | Supported succession authority and evidence rules | Owner after qualified legal/governance input |
| `ODP-COM-01`, `03` | 2. Authoritative-total implementation authorization | Unit model representation and missing-input reconciliation | Qualified tax/accounting opinion plus exact Owner policy | Owner after qualified professional input |
| `ODP-AUD-04A`, `04B` | 2. Reader/export implementation authorization | Empty-store and producer-independent design | Qualified privacy/security analysis and exact capability/custody decision | Owner after qualified reviewers |
| `ODP-AUD-04C` | 5. Operational readiness, mandatory by 7. Production | Empty infrastructure review | Retention/hold/correction/backup policy and operational evidence | Owner after privacy/legal/operations input |
| `ODP-COM-07`, `09`, `11` | 1. Evidence-dependent design completion for affected product; later gates remain blocked | Internal model/docs and provisional-source review | Separately authorized evidence, CE-02 disposition and exact Owner decisions | CE-02 designated acceptance authority plus Owner where decision required |
| `ODP-COM-08` | Deferred; no active milestone | Other Products remain independent | New exact MUF evidence and a future explicit Owner decision | Owner |
| Release, environment, migrations and operations | 7. Production readiness/authorization | Documentation and isolated implementation under earlier gates | Production-parity tests, secrets/custody, backup/restore, monitoring/on-call, migration/rollback and Operational Acceptance | Named operational/security evidence reviewers plus explicit Owner Production Authorization |

Milestones: 1 documentation/design completion; 2 implementation authorization; 3 implementation completion; 4 independent technical review; 5 operational readiness; 6 activation authorization; 7 production readiness and authorization. No earlier milestone implies a later one.

### 6.6 Cross-workstream readiness

Legend: `YES` means evidence-backed for that gate only; `PARTIAL` means a bounded subset exists; `NO` means incomplete or absent; `NOT_AUTHORIZED` is a governance state; `N/A` means the gate does not directly apply to that row.

| Scope | Docs | Source | Tests/static | Owner technical acceptance | Business/commercial evidence | Runtime auth + Audit | Activation | Production readiness | Production use |
|---|---|---|---|---|---|---|---|---|---|
| POS-2A | YES | PARTIAL — B1 only | YES — B1 at 8c21765 | `APPROVE_WITH_RECORDED_EXCEPTIONS` for exact B1; repository recording gap | N/A for B1 | NO | NOT_AUTHORIZED | NO | NOT_AUTHORIZED |
| POS-2B | PARTIAL | PARTIAL — source-only reads | YES for implemented reads at 8c21765 | NO | Catalog Price evidence absent | NO | NOT_AUTHORIZED | NO | NOT_AUTHORIZED |
| POS-2C | PARTIAL | PARTIAL — typed price seam only | YES for seam at 8c21765 | NO | NO — 0/52 verified actual; 0/52 scenario-ready | NO | NOT_AUTHORIZED | NO | NOT_AUTHORIZED |
| POS-2D | PARTIAL | PARTIAL — existing domain plus reads | YES for existing/implemented subset | NO | NO — trusted quote/total absent | NO | NOT_AUTHORIZED | NO | NOT_AUTHORIZED |
| POS-2E | PARTIAL | PARTIAL — existing settlement plus reads | YES for existing/implemented subset | NO | Depends on trusted Order total | NO | NOT_AUTHORIZED | NO | NOT_AUTHORIZED |
| POS-2F | PARTIAL | PARTIAL — dispatch plus reads | YES for existing/implemented subset | NO | Depends on accepted sellable items/workflow | NO | NOT_AUTHORIZED | NO | NOT_AUTHORIZED |
| Organization-Level Audit Foundation | YES — approved baseline plus reconciled design package | NO — documentation only | NO executable evidence accepted | `AUD-DEC-01`–`06`, `15` approved only within baseline | N/A for empty slice; producer evidence absent | NO runtime producer/appender | NOT_AUTHORIZED | NO | NOT_AUTHORIZED |
| Commercial | YES for Phase 1 governance; Phase 2 evidence pending | YES — model/reconciler tooling, not evidence | YES — documentation/tooling checks | Phase 1 accepted documentation-only | NO — 0/52 verified actual; 0/52 scenario-ready | N/A; POS integration absent | NOT_AUTHORIZED | NO | NOT_AUTHORIZED |
| Identity/Workforce authority and recovery | PARTIAL — policies and non-canonical designs documented | PARTIAL — B1 read-only policy core; no persistence/recovery | YES for B1 only; no recovery/assignment execution evidence | Policies `ODP-ID-01`–`03`, `06` approved; mechanics remain pending | N/A | NO — persistence, MFA, step-up, Audit and recovery absent | NOT_AUTHORIZED | NO | NOT_AUTHORIZED |

CRO/CHE/BRO supplier leads remain provisional planning references. MUF remains `DEFER`. No supplier contact, RFQ, sample, purchase, physical trial or evidence acceptance occurred. The POS frontend remains demo-only; no repository evidence reviewed here establishes an authorized production frontend.

## 7. Remaining external dependencies

- Accepted CRO/CHE/BRO supplier/manufacturer evidence; exact SKU and attributable technical documents.
- Physical Recipe/BOM trials, measured yield/waste, packaging fit and saleable-portion evidence.
- Accepted quotations, actual transactions, freight/tax evidence and receiving records.
- Qualified accounting/tax, food-safety or other professional input where applicable.
- Separately approved Audit integration and any Owner-required independent security review.
- Production infrastructure, operational readiness and explicit activation authorization.

## 8. Final disposition

- Unit-economics model and reconciliation tooling: IMPLEMENTED_AND_VERIFIED.
- All 52 canonical costing combinations: BLOCKED_WITH_EXACT_REASON; verified actual-cost baseline remains 0/52.
- CRO/CHE/BRO supplier leads: DOCUMENTED_PENDING_EXTERNAL_EVIDENCE; all prices unavailable except explicitly labeled retail alternatives.
- Normalized register: 35 unique governance records — 11 `OWNER_APPROVED`, 13 `PENDING_OWNER_DECISION`, nine deferred, one `EXTERNAL_EVIDENCE_REQUIRED`, and one `NOT_AUTHORIZED`; these are primary decision statuses, not readiness claims.
- Approved policies remain preserved without re-asking: B1 technical acceptance; `ODP-ID-01`–`03`, `06` and high-risk separation `06B`; Audit Foundation `ODP-AUD-01`; no-initial-service-charge `ODP-COM-02`; zero-price rejection `ODP-COM-04`; bounded governance remediation `ODP-COM-10`; and Phase 1 documentation acceptance `ODP-COM-12`.
- ODP-ID-06 design: `REVIEW_READY_WITH_PENDING_OWNER_DECISIONS — NOT_IMPLEMENTED — NOT_ACTIVATABLE`; `ODP-ID-06B` now fixes high-risk topology at two independent Controllers, one Executor and one different-human Post-recovery Reviewer. It preserves exactly one effective Owner and grants the Recovery Controller no Owner or business authority.
- Tax representation `ODP-COM-01` and exact VND rounding `ODP-COM-03`: `DEFERRED_PENDING_QUALIFIED_INPUT`; integer VND/no-floating-point/precision constraints are architectural safeguards, not final policy approval.
- POS B1: implemented and tested at 8c21765; Owner technical acceptance is `APPROVE_WITH_RECORDED_EXCEPTIONS` for the exact B1 scope, with authoritative repository recording still to reconcile. It is not active and has no Operational or production authority.
- POS source-only reads beyond B1: implemented and tested at 8c21765, but not separately accepted or active.
- POS commercial/order/payment/preparation APIs and frontend integration: blocked by the dependencies above.
- Whole project production readiness: NOT_CLAIMED.

## 9. Final Git and worktree state

| Worktree | Branch / HEAD | Tracking | State |
|---|---|---|---|
| /Users/tad/project/after_four | development / c05b7ed8994e0fd4c39645db43ba6b0c85bdb165 | origin/development at 8156146; local ahead 0, behind 2 | 0 staged, 15 unstaged tracked modifications, 51 untracked porcelain entries representing 56 individual files |
| /private/tmp/after_four_development | detached HEAD / 815614660c27504b3f834b9572d4e79503228d8f | no upstream | clean |
| /private/tmp/after_four_pos_delivery | feat/pos-2a-2f-delivery / 8c217654c99688ad79f6e077e4c410ca0c601b14 | no local upstream configured; matching origin branch exists; contained by origin/development | clean |
| /private/tmp/after_four_security_trust | feat/security-trust-foundation / 5b0779cf3765ec6aa2cadf18c7cfadd648e5c1b9 | no upstream configured; diverged from development after 7efb60b | clean |

No file was staged, committed, pushed, merged, reset, cleaned, stashed, discarded or branch-switched by this task. No migration or application/database command that mutates shared or production data was executed.
