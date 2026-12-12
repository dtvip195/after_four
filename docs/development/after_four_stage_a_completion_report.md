# AFTER FOUR — Stage A First-Branch Launch Readiness Completion Report

**Document status:** ACTIVE

**Prepared:** 2026-12-12 (Asia/Tokyo)

**Implementation branch:** `feat/stage-a-launch-readiness`

**Starting `development` SHA:** `200eb44b4dcb19fb1cadbfd34cc0854094fd84b7`

**Executive verdict:** `STAGE_A_PARTIALLY_COMPLETE`

## 1. Executive Stage A verdict

The decision-light Stage A engineering work is implemented and verified. LR-A04 now recovers Draft Orders, Reconciliation Cases, and Refunds from authoritative backend state, including financial history older than 100 activity events. Catalog administration now exposes immutable Price creation provenance to the Owner review UI. Existing Platform Administration and Workforce lifecycle paths were exercised end to end in a disposable environment, and the stale bootstrap test was aligned with the current explicit token-validation flow.

Stage A is not complete and the First Branch is not launch-ready. The following mandatory exit conditions remain open:

- `LR-OD-01` / `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY` is not approved, and the actual AFTER FOUR Brand has no Product, Variant, Price, assortment, or published menu data.
- `LR-OD-06` and the production business-user MFA/action-step-up parameters remain unapproved and unimplemented as a real enrollment/assertion ceremony.
- `CORE-OD-03` and `CORE-OD-04` still require qualified Vietnamese tax/accounting input and an Owner decision.
- Business registration, tax/e-invoice operating determination, invoice-provider selection, and food-safety opening evidence remain externally blocked.
- Hardware work is a sourced recommendation only; procurement, installation, RF/power survey, and physical acceptance have not occurred.

No merge, deployment, Production action, purchase, provider activation, legal filing, Price publication, Root bootstrap, or real business-user provisioning was performed.

## 2. Repository baseline and evidence provenance

The branch was created from the exact verified local and remote `development` head:

- local `development`: `200eb44b4dcb19fb1cadbfd34cc0854094fd84b7`;
- `origin/development`: `200eb44b4dcb19fb1cadbfd34cc0854094fd84b7`;
- implementation branch: `feat/stage-a-launch-readiness`.

The controlling product sequence is the protected, untracked First-Branch Launch Readiness Plan. It and the protected Competitive Feature Gap Assessment were inspected but not modified or selected for commit. Their pre- and post-work SHA-256 values are checked during final branch verification.

Evidence used by this report comes from current source, current Development read-only queries, fresh disposable PostgreSQL 18.7 test runs, fresh browser runs, official-source research, and the canonical Owner Decision Baseline. Prior reports were treated as leads, not proof of current state.

### 2.1 Interrupted-execution recovery and reconciliation

Recovery began from `577bf8ad02e9af6afbe83f6fb090be0324897027`, which exactly matched the remote head of Draft PR #202. The working tree contained no staged or modified tracked implementation. Classification against `development` found:

- 49 paths already committed as Stage A work;
- zero complete or incomplete uncommitted Stage A paths left by the interrupted execution;
- zero unrelated or unknown-ownership paths;
- two protected, untracked research documents, preserved byte-for-byte and excluded from every commit.

The protected documents retained SHA-256 values `69b4fe5ac57f956594b6ed26011a5e5b55e76dbfbf5f718aaed472a79a613eb4` and `ae14c0519985c5a6dfe766f97d989dbe3761c4735c5aeb62aada060f62af86b0` respectively.

Two-axis recovery review then identified two hard implementation findings in the already committed LR-A04 slice: recovery lifecycle/action rules were duplicated in the Payments Application layer rather than owned by Domain policies, and the frontend accepted closed Case/Refund vocabulary as arbitrary strings. Both were corrected in commit `47ac98511907f82f8caf8107eabff5dd2dbdd2d5`. The same commit added a separate-process Rails boot proof for authoritative recovery. It contains nine source/test paths and no migration, schema, policy, or unrelated workstream change. Final review reported zero hard standards findings and zero blocking specification/security findings. A remaining low-severity maintainability smell is that TypeScript unions and runtime allowlists repeat the same closed vocabulary; removing that duplication was not necessary for safe Stage A recovery.

## 3. Workstream-by-workstream result

| Workstream | Prior state | Delivered result | Current status |
|---|---|---|---|
| `LR-A04` authoritative recovery | Partial; recovery stopped after one 100-event page | Full stable-cursor traversal; authoritative Draft detail; Case/Refund projection; unknown-outcome refresh; no duplicate Refund command | `VERIFIED_COMPLETE` for the authorized technical slice |
| `LR-A02` Catalog and Price | Lifecycle/UI existed; publication authority and actual launch data absent | Price actor/provenance classification is returned and shown in Owner review; existing publication guard is preserved | `PARTIALLY_COMPLETE — BLOCKED_OWNER_DECISION` |
| `LR-A03` business users and assurance | Provisioning/lifecycle foundations existed; real business MFA ceremony absent | Existing Root/Owner/Manager/Staff lifecycle verified end to end; stale test aligned with explicit bootstrap validation | `PARTIALLY_COMPLETE — BLOCKED_OWNER_DECISION` |
| `LR-A01` legal/tax/e-invoice | Unverified current-law package | Primary-source 2026 decision package prepared | `BLOCKED_EXTERNAL_DECISION` |
| `LR-A05` hardware/infrastructure | Physical inputs unverified | Sourced bounded topology, bill of materials, fallback procedures, cost range, and acceptance checklist prepared | `PARTIALLY_COMPLETE — PROCUREMENT_AND_PHYSICAL_ACCEPTANCE_BLOCKED` |

## 4. LR-A04 closure evidence

Orders remains the authority for Order detail. `GET /api/v1/branches/:branch_id/orders/:id` returns the persisted Order version and item lines used by `/pos?order=...` and `/orders?order=...` after reload or reopening.

Payments remains the authority for financial recovery. `GET /api/v1/branches/:branch_id/orders/:order_id/payment-recovery` reconstructs protected Reconciliation Case and Refund state from the existing append-only activity contract. It returns redacted evidence and only actions valid for the persisted state.

Reconciliation transition/action/intervention rules and Refund recovery action/intervention rules are owned by Payments Domain policies. The Application query validates and replays history through those policies, and the frontend rejects unknown Case status/classification/source/action and Refund status/method/outcome/action values rather than treating them as display strings.

The previous single-page defect was reproduced in a query spec: 100 irrelevant recent Payment Attempts hid an older Refund. The correction traverses every stable keyset page at the existing 100-event page size and retains only Reconciliation/Refund facts between pages. `ListPaymentActivity` enforces strict ordering and that every returned fact is after the supplied cursor, so inconsistent pagination fails closed.

Frontend behavior now:

- stores the authoritative Order identifier in a stable route;
- reloads persisted Order, Payment, Preparation, Case, and Refund state;
- refreshes after every command attempt, including network timeout;
- preserves the same idempotency key for an unknown outcome;
- does not send a duplicate Refund command after a timeout accepted by the server;
- shows persisted Case/Refund status, permitted actions, and intervention state;
- exposes no evidence digest, external reference, idempotency key, or secret.

Fresh E2E evidence covered Draft deep-link reload, timeout after Refund acceptance, duplicate replay, stale mutation rejection, Branch/role denial, responsive layouts, and existing Payment/Preparation flows. Detailed operator behavior and limits are recorded in [LR-A04 authoritative recovery](after_four_lr_a04_authoritative_recovery.md).

A focused request proof also boots a separate Rails OS process, supplies only the existing Session cookie and recovery path through child-process environment variables, calls the public recovery endpoint against the invocation-owned disposable database, and compares the recovered Order, Case, and Refund snapshot. The raw cookie is not placed in argv or emitted in stdout/stderr. This proves recovery across an application restart rather than only an Active Record reconnect.

## 5. Catalog and Price publication implementation

The Catalog administration read model now exposes the existing immutable `creation_provenance_status` alongside `created_by_actor_id` and `creation_request_id`. The frontend validates this closed value and displays:

- creator verification status;
- creator actor identifier when available;
- Price Version and creation request identifiers;
- submitted, published, and cancelled timestamps;
- publication-decision reference.

No lifecycle state, publication rule, Price amount, Product, Variant, or commercial authority was invented. `publish_price` remains fail closed behind `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY`.

Read-only Development evidence for Brand `ea0a3faf-37b4-4f0b-a95f-d9059e544263` and Branch `dc9eb49b-a7c4-4ec2-935c-97e04a120ae0` shows zero Categories, Products, Variants, Prices, assortments, and menus. Therefore no actual initial menu could be published or verified in the real AFTER FOUR Branch.

The exact fixture request IDs were investigated:

| Request ID | Historical record | Fixture record |
|---|---|---|
| `playwright-pagination-price-001` | published, creator unverified | submitted `c7ce7fd7-b257-4383-be18-0699f885579e`, actor-bound |
| `playwright-pagination-price-002` | published, creator unverified | submitted `24dc6323-9655-4838-bfc1-ad6d96fbd2b3`, actor-bound |

The submitted rows conclusively match `backend/script/catalog_e2e_seed.rb`, including request IDs, actor-bound creation envelope, extreme pagination amounts, and fixture identities. They were not cancelled. Although Catalog has a supported cancel transition, the shared Development environment has no real enrolled business-user MFA/assertion ceremony; manufacturing a test assurance there would bypass the approved security boundary. The safe result was preservation plus an explicit blocker. All 55 previously published Prices remain present and no published row was mutated.

## 6. Business-user provisioning and security behavior

The disposable real-API browser lifecycle verified:

- Platform Root bootstrap and sign-in through virtual WebAuthn;
- Brand, Organization, and Branch creation;
- equal Owner invitation, passkey activation, and sign-in;
- Owner governance and controlled support approval;
- Owner-issued Branch Manager invitation and account activation;
- delegated Staff invitation and account activation;
- Branch-scoped access;
- Staff suspension and immediate denial;
- Owner departure and removal safeguards.

The bootstrap test now follows the current security design: it opens `/platform/bootstrap`, enters the token in the password field, explicitly validates it with `/api/v1/platform/root/bootstrap/status`, and only then begins WebAuthn. It no longer assumes that a bearer token in a URL query is hydrated into UI state.

The accepted policy is preserved:

- Owner and every Branch Manager require MFA;
- ordinary Staff does not receive blanket Session MFA;
- a PIN cannot satisfy MFA or action-bound step-up;
- sensitive evidence must bind Session, exact action, target/request fingerprint, freshness, and replay/invalidation semantics;
- Platform Root is not a business User or Brand Owner credential.

The actual AFTER FOUR Organization currently has zero Users, active Role Assignments, Workforce invitations, User–Employee links, Branch Assignments, business Sessions, and MFA assurances. The browser test proves implemented lifecycle mechanics only; it does not provision the real Branch.

`LR-OD-06`, `POS-2A-B-OD-06`, and `POS-2A-B-OD-07` remain open. The browser has no Production business-user MFA enrollment/step-up initiation ceremony. Existing test assurance creation is test infrastructure and must not be used as launch authentication. No provider, factor fallback, numeric freshness window, recovery mechanism, or action matrix was selected by this work.

## 7. Legal, tax, and electronic-invoice finding

[Stage A Vietnam legal, tax, and electronic-invoice readiness](../research/after_four_stage_a_vietnam_legal_tax_einvoice_readiness_2026_12_12.md) records the verified 2026 official-source chain and a decision package for a qualified Vietnamese adviser.

The research establishes the current registration, household-business tax, accounting-record, e-invoice/cash-register-invoice, retention, and food-safety source baseline. It does not determine AFTER FOUR's final legal form, tax method/rate, invoice route, provider, issuance procedure, or opening eligibility because the actual registration, proprietor, revenue/channel facts, premises evidence, and professional conclusion are absent.

Workstream status is `PRIMARY_SOURCE_RESEARCH_COMPLETE — BLOCKED_EXTERNAL_DECISION`. `CORE-OD-03` and `CORE-OD-04` remain unresolved. No tax engine, ledger, invoice integration, declaration, registration, authority contact, or provider purchase was performed.

## 8. Hardware and infrastructure recommendation

[First-Branch hardware and infrastructure recommendation](../research/after_four_first_branch_hardware_infrastructure_recommendation_2026_12_12.md) defines a bounded one-counter/one-KDS topology:

- Apple-silicon Mac counter track, 24-inch monitor, and Touch ID keyboard candidate;
- Android KDS tablet candidate;
- ER605 gateway, SG2008P PoE switch, EAP610 AP, and MR600 backup-WAN candidate;
- two UPS units and a segmented wired/Wi-Fi topology;
- thermal printer, drawer, and roaming authenticator only after their governing legal/security/Cash decisions;
- outage, power, printer, KDS, browser, and authenticator fallback procedures;
- physical acceptance checklist and asset/configuration evidence.

Observed major-equipment planning range is VND 54,361,000–57,530,000, excluding installation, cabling, connectivity, conditional printer/drawer, and security keys. These are public observations, not supplier quotes.

`HW-OD-01` through `HW-OD-08` and `LR-OD-08` remain Owner decisions. Nothing was ordered, installed, activated, or accepted.

## 9. Architecture and bounded-context ownership

The change follows ADR-0011 dependency direction:

- Orders Domain/Application contracts own authoritative Order detail; the Orders Infrastructure reader maps persistence into those contracts; the presenter adapts them to HTTP.
- Payments Domain/Application owns Case/Refund recovery and validates existing financial state transitions; the existing Payment Activity port supplies protected facts; the controller/presenter only adapt requests and responses.
- Payments Domain policies own closed recovery transitions, permitted actions, and intervention state; the Application query orchestrates history replay without redefining those business rules.
- Catalog Infrastructure maps persisted Price provenance already governed by Catalog lifecycle rules; the frontend only renders the returned evidence.
- React routes, hooks, API decoders, and components remain Presentation concerns and do not become business authority.

No context directly manipulates another context's Infrastructure records. No speculative repository, empty layer, duplicate financial aggregate, duplicate Price authority, or new cross-context transaction was introduced.

Dependency map:

| Source authority | Consumer | Contract/effect | Open gate |
|---|---|---|---|
| Catalog Price/Menu | Orders and POS | eligible published effective Price | `LR-OD-01`, actual launch data |
| Identity + Workforce + Organization | all business APIs | live Session, role, employee, Branch, assurance | `LR-OD-06`, provider/ceremony |
| Orders | Payments and Preparation | exact Order/Branch scope and accepted commercial snapshot | no new Stage A decision |
| Payments activity | recovery UI | append-only Case/Refund projection | technically verified |
| Legal/provider determination | Catalog representation and future invoice adapter | tax display/rounding and statutory invoice route | `CORE-OD-03/04`, adviser/provider |
| Hardware/network | browser POS/KDS | target-device and failure acceptance | `LR-OD-08`, procurement/installation |

## 10. Database and migration changes

No migration or schema change was introduced or applied. Read-only `schema_migrations` evidence from `after_four_development` shows 71 versions, all applied, from `20261114044646` through `20261207003000`.

All mutation-capable automated tests used invocation-owned disposable PostgreSQL 18.7 databases and were destroyed by the test runner. The shared Development database was queried only inside read-only transactions. Production was not contacted.

The only dependency-lock change is `websocket-driver` `0.9.1` → `0.9.2`. A fresh Ruby advisory update reported two High-severity memory-exhaustion advisories against `0.9.1`; conservative dependency resolution changed only that gem, Rails `actioncable` already accepts `>= 0.6.1`, and Bundler Audit then passed.

## 11. Backend and frontend acceptance results

| Check | Fresh result |
|---|---|
| Complete backend RSpec, disposable PostgreSQL 18.7 | 1,237 examples, 0 failures; seed `3735`; 89.14% line / 66.32% branch |
| Focused Stage A backend suite | 158 examples, 0 failures |
| Recovery Domain/Application focused suite | 12 examples, 0 failures |
| Separate-process application restart recovery proof | 1 example, 0 failures; seed `3735` |
| POS critical-invariant frontend decoder suite | 5 passed |
| POS/Catalog real-API Playwright set | 18 passed, 1 Platform test intentionally skipped in that run |
| Platform Administration real-API lifecycle, separately enabled | 1 passed in 26.2s |
| TypeScript | passed |
| oxlint | passed |
| Vite production build | passed; 2,384 modules transformed |

The first complete RSpec attempt exposed a harness mismatch: disposable PostgreSQL was 18.7 while a nested subprocess resolved `pg_dump 14.9`, causing 72 migration/restore integration failures. Re-running the same suite with `/opt/homebrew/opt/postgresql@18/bin` first in `PATH` produced the authoritative 1,235/0 result. No application fix was made for the client-path issue.

During interrupted-work recovery, the first complete suite at seed `3735` produced three Payment activity/recovery authority failures out of 1,235 examples. Each failing example and the entire request file passed in isolation. A temporary diagnostic probe was added locally, never committed, and removed; the instrumented same-seed suite and the final uninstrumented same-seed suite passed. The probe observed only an expected cross-Branch denial and did not establish a root cause. This event is therefore retained as a nondeterministic authority-test flake, not claimed as fixed. The final 1,237-example result includes the Domain-policy regression coverage; the later replacement of a reconnect-only assertion with the separate-process restart assertion was verified by the focused request example shown above.

## 12. Security and regression evidence

| Check | Result |
|---|---|
| RuboCop | 1,140 files, 0 offenses |
| Packwerk validate | successful |
| Packwerk check | 1,123 files; no offenses or stale violations |
| Zeitwerk eager load | passed |
| Brakeman 8.1.1 | 0 errors, 0 security warnings |
| Bundler Audit after lock correction | no vulnerabilities found |
| Ruby syntax for every changed/new Ruby file | passed |
| `git diff --check` | passed |
| Frontend typecheck/lint/build | passed |

The initial Bundler Audit failure and the PostgreSQL client mismatch are retained here because a passing rerun must not erase material diagnostic evidence.

The old PR head and its exact `development` base both showed the same three CI job failures: SQL structure-dump representation drift under PostgreSQL 18.7, pre-existing documentation metadata errors, and a deployment-proof `POSTGRES_HOST` configuration error. Frontend and frontend-browser jobs passed on both. These are base-equivalent failures, not Stage A regressions; this recovery did not expand scope to rewrite unrelated baseline files or deployment configuration.

## 13. Owner decision register

| Decision | Current state | Needed outcome |
|---|---|---|
| `LR-OD-01` / `CATALOG_EXACT_PRICE_PUBLICATION_AUTHORITY` | `BLOCKED` | Approve the exact launch Price/Menu snapshot after provenance and qualified tax representation review |
| `CORE-OD-03` | `OWNER_INPUT_REQUIRED` | Qualified tax inclusion/display determination and explicit Owner decision |
| `CORE-OD-04` | `OWNER_INPUT_REQUIRED` | Qualified monetary precision/rounding boundary and explicit Owner decision |
| `LR-OD-06` | `PROPOSED_NOT_APPROVED` | Enumerate H1 action codes, authenticators, recovery, and custody |
| `POS-2A-B-OD-06` | `BLOCKED_OWNER_DECISION` | Select production business MFA factor/provider/fallback/recovery/invalidation parameters |
| `POS-2A-B-OD-07` | `BLOCKED_OWNER_DECISION` | Approve action matrix, canonical fingerprint, freshness, and replay/invalidation contract |
| `LR-OD-08`, `HW-OD-01`–`HW-OD-08` | `PROPOSED_NOT_APPROVED` | Select devices, topology, printer/drawer scope, installers, custodians, budget, and fallback authority |
| `LR-OD-11` | `NOT_STARTED` | Grant Final Operational Acceptance and, separately, Production Authorization only after evidence exists |

## 14. External dependency register

| Dependency | Required evidence | Status |
|---|---|---|
| Vietnamese legal/tax/accounting adviser | written applicability and operating determination | `BLOCKED_EXTERNAL_DECISION` |
| Business registration and tax facts | certificate, proprietor, registered activity/address, tax identifier, revenue/channel facts | `MISSING_OWNER_FACT` |
| E-invoice provider/process | approved route/provider, contract, test account, correction/outage rehearsal | `BLOCKED_EXTERNAL_DECISION` |
| Food-safety opening evidence | qualified exemption/certificate determination and premises/personnel evidence | `BLOCKED_EXTERNAL_DECISION` |
| Business MFA provider/device | selected factors, target-device ceremony, recovery/custody and security review | `BLOCKED_OWNER_DECISION` |
| Catalog launch data | exact approved Products/Variants/Prices and publication authority | `BLOCKED_OWNER_DECISION` |
| Hardware/installer | quotes, exact revisions, RF/power/site survey, installation and acceptance | `UNVERIFIED` |

## 15. Residual risks

- The real Branch cannot sell through the authoritative POS menu because it has no published launch Catalog/Price data.
- The two submitted Playwright Price fixtures remain in shared Development until a real authorized Owner session can execute the supported cancellation transition.
- Business-user MFA and action-bound step-up are enforced as fail-closed authorization evidence but lack a real Production enrollment/assertion ceremony.
- No provider-backed invoice, bank confirmation, printing, Cash Session, outage ledger, backup/restore, representative load, or target-device full-shift acceptance has occurred.
- Hardware prices and product availability can change; all observations require current supplier and installer confirmation.
- Current legal sources can change before opening and must be rechecked by a qualified professional.
- The seed-`3735` authority-test failure was not reproduced after isolated diagnosis or in two subsequent same-seed full-suite runs; because its cause was not proven, it remains a test-reliability risk rather than a resolved defect.

## 16. Explicit Stage B exclusions

This work did not start or activate:

- `LR-B01` Cash Session/shared-drawer custody;
- `LR-B02` paid cancellation/remake/closure consequence workflow;
- `LR-B03` actual bank account/QR settlement verification;
- `LR-B04` provider-aware Refund movement completion;
- split/partial tender, table merge/split, offline-first synchronization, or provider automation;
- general ledger, tax engine, statutory accounting module, or invoice engine;
- Production deployment, Final Operational Acceptance, or Production Authorization.

## 17. Final recommendation

Keep the Pull Request in Draft. The next workstream should be an evidence-only Stage A gate closure, not Stage B implementation:

1. obtain the Vietnamese adviser decision and record `CORE-OD-03/04`;
2. approve `LR-OD-01` and load/publish the exact authorized 28-Product/52-Variant launch snapshot through the real UI;
3. approve `LR-OD-06` and verify real Owner/Manager/Staff authentication on the selected target devices;
4. approve `LR-OD-08`, procure the bounded hardware, and execute the physical/network/power acceptance checklist;
5. run one full-shift first-branch rehearsal, then evaluate `LR-OD-11` separately.

Until those gates close, the correct final state is `STAGE_A_PARTIALLY_COMPLETE`; no normal first-branch sale or launch-readiness claim is supported.
