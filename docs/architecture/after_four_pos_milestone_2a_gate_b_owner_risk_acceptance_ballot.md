# AFTER FOUR — POS Milestone 2A Gate B B1 Owner Risk Acceptance Ballot

**Document status:** ACTIVE

**Prepared:** 2026-11-27

**Repository branch:** `development`

**Repository HEAD:** `7efb60b028de02126e8fc01762203f385005019e`

**Process revision:** `POS-2A-B1-OWNER-RISK-ACCEPTANCE-2026-11-27-R2`

**Ballot status:** `OWNER_DECISION_RECORDED`

**Owner decision:** `APPROVE_B1_WITH_CONDITIONS`

**Authority granted by this Owner-attested ballot:** Exact `POS-2A-B1` implementation with the recorded conditions; no production activation, deployment, production use, Control Acceptance, Operational Acceptance, B2, or later-slice authority

**Independent review status:** `NOT_PERFORMED — NOT_REQUIRED_AS_B1_PREREQUISITE`

## 1. Purpose and decision boundary

This ballot lets the Project Owner decide whether to authorize the exact, non-activating `POS-2A-B1` implementation slice through an Owner-led risk-acceptance process. The process distinguishes:

- repository evidence inspection;
- Codex-assisted internal review, which is not independent review;
- automated test and static-analysis evidence produced after an authorized implementation;
- the Owner's review and explicit risk decision; and
- external independent review when available or when the Owner specifically requires it.

The absence of universal external review is itself a recorded risk. It does not weaken any control in §5 or turn documentation, generated code, a test double, a passing test, or an `ALLOW_IN_POLICY` result into production authority.

This document is a completed Owner decision instrument. It records `APPROVE_B1_WITH_CONDITIONS` and authorizes only the exact, non-activating `POS-2A-B1` implementation scope under the conditions in §10. It does not record implementation start, perform Control Acceptance, grant deployment or production-use authority, authorize B2 or a later slice, or amend the eleven binding [Gate A Owner decisions](after_four_pos_milestone_2a_gate_a_owner_decision.md).

## 2. Exact B1 scope

The proposed B1 scope is only the 37 individually named controlled entries in [Gate B package §9.1](after_four_pos_milestone_2a_gate_b_implementation_authorization_package.md#91-source-manifest), interpreted with that package's §§5.1–5.3 and 9.2 exclusions. The 37-entry control set is not a requirement that all 37 paths appear in the Git diff. Its required disposition is 35 new files and two existing regression-boundary paths:

- `backend/app/contexts/identity/application/contracts/capability_identifier.rb` is protected and must not be modified; and
- `backend/spec/domains/identity/application/authorize_spec.rb` may receive only the specified cross-type regression coverage.

B1 may add the Organization Branch-ancestry Application contract and persistence Seam, including the Organization-owned `ActiveRecordBranchAncestryReader` production Adapter, and the Identity-owned `OrganizationBranchScopeAdapter` production Adapter that consumes the Organization Application contract. These two production Adapters may exist in B1 source but must not be registered, invoked, or consumed by a production authorization path. They are distinct from the deferred `EmployeeBranchScope` evidence Interface, whose implementations remain spec-local/test-only. B1 may also add the closed POS capability and authorization policy/evidence model; a non-activating `AuthorizeBusinessOperation`; and the exact unit, contract, Adapter, architecture, and regression specs in §9.1.

Production Adapters for the deferred `RoleAssignmentReader`, `UserEmployeeLinkReader`, `EmployeeBranchScope`, and `SessionMfaAssurance` Interfaces are prohibited in B1. Only explicit spec-local/test-only implementations of those four Interfaces are permitted.

B1 includes no schema, migration, `structure.sql`, package dependency, production Adapter for any of the four deferred evidence Interfaces, composition-root registration, controller, route, Pundit business policy, job, callback, initializer activation, frontend, Audit producer, assignment/link mutation, MFA provider, action-level step-up, cash/payment behavior change, bank-transfer capability, deployment, or production use. No wildcard or context-wide authority is granted by a future Owner approval.

## 3. Revision and evidence identity

### 3.1 Historical R1 baseline

`POS-2A-B1-EXTERNAL-REVIEW-2026-11-27-R1` remains the historical review-preparation baseline at `development` / `7efb60b028de02126e8fc01762203f385005019e`. Its recorded core-file SHA-256 values are:

| R1 file | SHA-256 |
|---|---|
| [Gate B package](after_four_pos_milestone_2a_gate_b_implementation_authorization_package.md) | `2fe9167724f1212dd51aff89250f5f56c77a694b6f86c6baeb8895d079a5dfaa` |
| [Repository evidence](../research/pos_milestone_2a_gate_b_repository_evidence.md) | `14d44435c59a5632c3c3b8e218741cc1982d490cc70f70c170e093aefbc4d3a9` |
| [POS status](after_four_pos_business_features_status.md) | `4899f967e29d8333105a423c8a52293627dabbc0523209c7a020154ab2ee9600` |

These digests identify the historical R1 bytes. The links resolve to the current working documents, which may carry R2 changes and therefore must not be expected to match the historical R1 package/status digests.

The three R1 reviewer assignments remain optional future-review instructions, not completed reviews: Architecture/DDD (`git:12e244847bf67686d1e1fa6150e6ed4b041c1011:docs/research/pos_2a_b1_architecture_ddd_independent_review_assignment.md`), Identity authorization/security (`git:12e244847bf67686d1e1fa6150e6ed4b041c1011:docs/research/pos_2a_b1_identity_security_independent_review_assignment.md`), and Organization contract (`git:12e244847bf67686d1e1fa6150e6ed4b041c1011:docs/research/pos_2a_b1_organization_contract_independent_review_assignment.md`).

### 3.2 R2 process identity

`POS-2A-B1-OWNER-RISK-ACCEPTANCE-2026-11-27-R2` identifies this Owner-led decision process. R2 is not R1, does not change the recorded identity of the historical R1 bytes, and has no declared content hash or frozen bundle digest in this ballot. The current package and status carry R2 changes and therefore no longer match their R1 digests. A later integrity record must calculate and record fresh hashes if R2 is packaged as an immutable review bundle; R1 hashes must not be reused for changed content.

This bounded remediation remains part of that R2 process. The ballot is the only decision document modified by this remediation; the Gate B package, POS status, and repository evidence appendix are unchanged. The final ballot digest is intentionally recorded outside the ballot because embedding its own digest would change the bytes being identified.

## 4. Comprehensive B1 risk register

All likelihoods describe the proposed future implementation, not the absent current runtime. `UNKNOWN` is used where implementation evidence does not yet exist. “Blocks B1” means blocks implementation authorization or Control Acceptance when the stated control fails; a non-negotiable boundary failure cannot be converted into accepted residual risk.

| Category | Risk records | Highest recorded impact | Current disposition |
|---|---:|---|---|
| Architecture and boundaries | 6 | `CRITICAL` | Unaccepted; implementation evidence required |
| Identity and authorization | 9 | `CRITICAL` | Unaccepted; non-waivable controls apply |
| Organization contract | 6 | `CRITICAL` | Unaccepted; provider/consumer evidence required |
| Delivery and operations | 5 | `CRITICAL` | Unaccepted; exact scope and rollback evidence required |
| **Total** | **26** | `CRITICAL` | **No risk is accepted by this blank ballot** |

### 4.1 Architecture and boundary risks

| Risk ID | Description | Likelihood | Impact | Evidence currently available | Remains unverified | Mitigation | Required internal acceptance evidence | Owner acceptance required | Blocks B1 |
|---|---|---|---|---|---|---|---|---|---|
| `B1-ARCH-01` | `AuthorizeBusinessOperation` may be shallow, leak policy, or place an Interface at the wrong Seam. | `UNKNOWN` | `HIGH` | Package §§5–6; ADR-0011; existing ancestry pattern | Implemented depth, locality, deletion cost | Keep one narrow Application Module; Domain owns matrix; ports require demonstrated variation | Diff review, dependency spec, focused use-case specs, documented deletion-test analysis | `YES` | `YES_IF_CONTROL_FAILS` |
| `B1-ARCH-02` | Cross-context dependency direction may import foreign Infrastructure or duplicate Organization/Workforce rules. | `UNKNOWN` | `CRITICAL` | ADR-0011/0012; package §§6–7; current package files | Actual constants and require graph | Organization publishes Application evidence; Identity maps through owned Adapters; no Workforce source in B1 | Source graph, architecture specs, Packwerk checks, package-diff inspection | `NO—CONTROL_REQUIRED` | `YES` |
| `B1-ARCH-03` | Packwerk declarations or checks may not enforce the intended boundary. | `UNKNOWN` | `HIGH` | Current strict packages and `i1_dependency_spec.rb` | Future Packwerk result and autoload behavior | No B1 package change; add negative architecture guards; inspect full diff | Successful `bin/packwerk validate` and `bin/packwerk check`, with recorded output | `YES` | `YES_IF_FAILED` |
| `B1-ARCH-04` | The nominally inert Module or allow result may become reachable from production. | `UNKNOWN` | `CRITICAL` | Current bounded search finds no B1 names; package §5.1.1; evidence §§14, 20, 22 | Future call graph, eager load, dynamic registration, result consumers | Permit the two Branch-ancestry/Branch-scope production Adapters as source only; prohibit their production authorization-path invocation or consumption; apply negative reachability tests and complete post-diff source/load-path inspection | CA-06, CA-08, CA-09 evidence; no production authorization construction, receipt, serialization, caching, or consumption | `NO—CONTROL_REQUIRED` | `YES` |
| `B1-ARCH-05` | Spec-local Adapters or results for deferred evidence Interfaces may load in production and be mistaken for real evidence. | `UNKNOWN` | `CRITICAL` | Production Adapters are excluded for `RoleAssignmentReader`, `UserEmployeeLinkReader`, `EmployeeBranchScope`, and `SessionMfaAssurance`; package §§5.1.1 and 6.3. This exclusion does not apply to the permitted `ActiveRecordBranchAncestryReader` or `OrganizationBranchScopeAdapter`. | Future spec-support placement and production require graph | Keep implementations of the four deferred Interfaces inside specs or test-only support; prohibit production requires and registrations | Test-support require inspection, eager-load evidence, negative architecture spec | `NO—CONTROL_REQUIRED` | `YES` |
| `B1-ARCH-06` | Composition-root or generic-container wiring may activate B1 unintentionally. | `UNKNOWN` | `CRITICAL` | `IdentityComposition` currently has self-session use cases only; the two permitted production Adapters are not authorization-path wiring authority | Future composition, initializer, middleware, feature-flag and container changes | Keep all production composition unchanged; reject registration or dynamic lookup of the Module, its results, or either permitted Adapter for production authorization | Exact diff plus searches of composition/load roots and negative assertions | `NO—CONTROL_REQUIRED` | `YES` |

### 4.2 Identity and authorization risks

| Risk ID | Description | Likelihood | Impact | Evidence currently available | Remains unverified | Mitigation | Required internal acceptance evidence | Owner acceptance required | Blocks B1 |
|---|---|---|---|---|---|---|---|---|---|
| `B1-ID-01` | Caller-supplied identity, Organization, Branch, role, capability, or assurance may be treated as authoritative. | `UNKNOWN` | `CRITICAL` | Privately issued `TrustedAuthorizationContext`; current forged-context specs | Future request construction and evaluation path | Accept only trusted server-issued actor context and typed code-owned facts | Forged/client-shaped input tests and source review of constructors/call signature | `NO—CONTROL_REQUIRED` | `YES` |
| `B1-ID-02` | POS and self-session capability types may be confused, coerced, or share a registry. | `UNKNOWN` | `CRITICAL` | Closed one-value `CapabilityIdentifier`; package §6.2.1 | Future `PosCapability` implementation and equality behavior | Separate closed type; private construction; no string, wildcard, prefix, duck-type, or conversion path | CA-02 and CA-03 source/spec evidence | `NO—CONTROL_REQUIRED` | `YES` |
| `B1-ID-03` | Existing self-session authorization behavior may regress. | `UNKNOWN` | `HIGH` | Existing `Authorize` uses singleton identity; existing focused spec | Full regression after test-only modification | Do not modify production `CapabilityIdentifier`, `AuthorizationRequest`, or `Authorize`; add rejection cases | Existing and expanded `authorize_spec.rb` plus applicable Identity regressions | `NO—CONTROL_REQUIRED` | `YES` |
| `B1-ID-04` | The 11-capability role/scope/assurance matrix may omit or broaden a case. | `UNKNOWN` | `CRITICAL` | Gate A catalog and package §4.2 table | Implemented exhaustive mapping | Generate/table-drive every approved combination; reject unknown values | CA-04 and CA-05 results mapped to every catalog row and denial class | `NO—CONTROL_REQUIRED` | `YES` |
| `B1-ID-05` | Owner rules may incorrectly require Employee evidence or bypass Domain/resource rules; non-Owner rules may be weakened. | `UNKNOWN` | `CRITICAL` | Gate A §§POS-2A-03–05; package §§4.2 and 6.2 | Future evaluation ordering | Owner requires effective Organization authority but not Employee; non-Owner requires exact role/link/eligibility; business Module still checks resource/Domain rules | Owner/no-Employee and non-Owner triple-predicate tests; owning-rule boundary inspection | `NO—CONTROL_REQUIRED` | `YES` |
| `B1-ID-06` | Branch scope may be confused across role, Workforce eligibility, Session Organization, or owning resource. | `UNKNOWN` | `CRITICAL` | Typed Branch evidence design and ancestry contract | Actual equality checks and non-disclosure | Require the exact resolved Branch and matching Organization at every relevant predicate; deny mismatch | Cross-Branch/cross-Organization/provider-consumer tests and fail-closed use-case specs | `NO—CONTROL_REQUIRED` | `YES` |
| `B1-ID-07` | Missing, stale, ambiguous, inconsistent, malformed, conflicting, or unavailable evidence may authorize. | `UNKNOWN` | `CRITICAL` | Closed result-state design; current Brand ancestry pattern | Future readers, clock behavior, result mapping | Explicit closed states, current decision time, no positive cache, default denial | Full denial matrix, boundary-time tests, malformed-double tests, dependency-failure tests | `NO—CONTROL_REQUIRED` | `YES` |
| `B1-ID-08` | Abstract or test Session-MFA evidence may be represented as implemented production MFA. | `UNKNOWN` | `CRITICAL` | Implementations of the `SessionMfaAssurance` Interface are test-only and provider-free by design | Provider truth, factor strength, production issuance | B1 remains non-activating; label all MFA results as policy-test facts; no production `SessionMfaAssurance` Adapter | CA-07, CA-08 and explicit test-fixture classification | `NO—CONTROL_REQUIRED` | `YES` |
| `B1-ID-09` | B1 may silently decide or downgrade unresolved action-level step-up requirements. | `UNKNOWN` | `CRITICAL` | Package §§4.2, 6.3, 16; OD-07 open | Future sensitive-action design | No action/capability/fingerprint input on Session-MFA port; step-up stays `NOT_IMPLEMENTED/NOT_ACTIVATABLE` | Contract inspection and tests rejecting action-level assurance semantics | `NO—CONTROL_REQUIRED` | `YES` |

### 4.3 Organization contract risks

| Risk ID | Description | Likelihood | Impact | Evidence currently available | Remains unverified | Mitigation | Required internal acceptance evidence | Owner acceptance required | Blocks B1 |
|---|---|---|---|---|---|---|---|---|---|
| `B1-ORG-01` | Branch ancestry may return malformed, mismatched, partial, duplicate, or ambiguous facts. | `UNKNOWN` | `CRITICAL` | Current FK/PK schema; existing Brand reader pattern; package §6.1 | Future Branch query and mapping | Typed exact row shape, left-join anomaly detection, equality validation, closed `inconsistent` state | Provider and consumer specs for each anomaly | `NO—CONTROL_REQUIRED` | `YES` |
| `B1-ORG-02` | Missing Brand or Organization ancestry may collapse into Branch `not_found` or success. | `UNKNOWN` | `CRITICAL` | Non-null restrictive FKs; package/evidence classification tables | Corruption/test-double mapping | Distinguish absent Branch from missing parent and never emit partial ancestry | Missing-parent provider/consumer tests | `NO—CONTROL_REQUIRED` | `YES` |
| `B1-ORG-03` | Cross-Organization Branch existence or identifiers may be disclosed. | `UNKNOWN` | `CRITICAL` | Identity-owned Adapter and non-disclosure design | Future error/result Presentation and logging | Provider returns typed ancestry; Identity compares trusted Organization and emits sanitized denial | Cross-Organization tests; result/error/log inspection | `NO—CONTROL_REQUIRED` | `YES` |
| `B1-ORG-04` | `invalid`, `not_found`, `inconsistent`, `unavailable`, and unexpected failures may be misclassified. | `UNKNOWN` | `HIGH` | Existing closed Brand result conventions | Future Branch result mapping | Exhaustive state mapping; unknown states fail closed; unexpected defects sanitized | Table-driven provider and consumer contract tests | `NO—CONTROL_REQUIRED` | `YES` |
| `B1-ORG-05` | A statement-consistent join may be overstated as proving relational or future cross-context integrity. | `MEDIUM` | `HIGH` | ADR-0010; current constraints; package §6.1 explicitly limits claim | Future comments, docs, and implementation assumptions | Attribute integrity to FK/PK/non-null controls; keep Employee/assignment integrity out of B1 | Source/spec review and assertion that no future assignment integrity is inferred | `YES` | `YES_IF_SCOPE_EXPANDS` |
| `B1-ORG-06` | Timeout, connection failure, or unexpected Adapter/query defects may leak details or authorize. | `UNKNOWN` | `CRITICAL` | Existing reader allowlist and sanitized query error pattern | Actual rescue boundary and failure references | Narrow availability allowlist; opaque safe reference; sanitized unexpected failure; denial | Timeout/connection/unexpected-error provider and consumer tests | `NO—CONTROL_REQUIRED` | `YES` |

### 4.4 Delivery and operational risks

| Risk ID | Description | Likelihood | Impact | Evidence currently available | Remains unverified | Mitigation | Required internal acceptance evidence | Owner acceptance required | Blocks B1 |
|---|---|---|---|---|---|---|---|---|---|
| `B1-DEL-01` | Implementation may exceed or omit part of the exact 37-path manifest. | `UNKNOWN` | `HIGH` | Package §9.1 and evidence §19 reconcile 37 paths | Future implementation diff | Permit only exact paths and stated per-row responsibility; stop on required unlisted change | CA-01 and CA-17 path/diff reconciliation | `NO—CONTROL_REQUIRED` | `YES` |
| `B1-DEL-02` | Focused tests may miss regressions or give false confidence. | `UNKNOWN` | `HIGH` | Detailed planned test surfaces; current tests exist but were not run for this ballot | Implemented behavior and full regression results | Run focused, architecture, applicable Identity and full applicable backend suites; inspect assertions, not counts alone | CA-02–CA-16 command logs and result review | `YES` | `YES_IF_FAILED_OR_INCOMPLETE` |
| `B1-DEL-03` | Rollback may leave activation, requires, constants, or changed existing behavior behind. | `UNKNOWN` | `HIGH` | B1 has no data/schema/runtime wiring by design | Actual revert and post-rollback behavior | Revert the exact authorized diff; retain no production references; rerun baseline checks | CA-16 rollback rehearsal/inspection and post-rollback diff/test evidence | `YES` | `YES_IF_NOT_REVERSIBLE` |
| `B1-DEL-04` | B1 may create premature coupling to later persistence, migration, Workforce, MFA, or Audit choices. | `UNKNOWN` | `HIGH` | B2–B7 excluded; seven decisions open; no migration path frozen | Future interfaces and naming pressure | Keep deferred evidence behind inward-owned ports and test doubles; prohibit speculative persistence/package changes | Manifest review, dependency specs, absence of schema/package/Audit changes | `YES` | `YES_IF_LATER_SCOPE_IS_REQUIRED` |
| `B1-DEL-05` | Routes, policies, jobs, callbacks, initializers, middleware, feature flags, or generic containers may activate B1 accidentally. | `UNKNOWN` | `CRITICAL` | Current B1 names absent in bounded backend search | Future full load graph and dynamic paths | Negative production-reachability assertions and complete diff/search/eager-load inspection | CA-06, CA-08, CA-09 and CA-17 evidence | `NO—CONTROL_REQUIRED` | `YES` |

## 5. Fourteen non-negotiable safety boundaries

Every boundary below is mandatory. Failure is a B1 blocker and cannot be accepted as residual risk under this ballot.

1. No client-supplied User, Organization, Branch, role, or capability is authoritative identity evidence.
2. `TrustedAuthorizationContext` remains the authority for the authenticated actor.
3. Existing self-session `CapabilityIdentifier` and `Authorize` behavior remains unchanged.
4. POS capabilities remain a separate closed type.
5. Unknown or unavailable authorization evidence fails closed.
6. Owner authorization does not bypass owning Domain business rules.
7. Non-Owner Branch access requires valid role and effective Employee Branch eligibility.
8. Branch Manager Session MFA remains required according to Gate A.
9. Action-level step-up remains unimplemented and unauthorized until separately decided.
10. Test-only Adapters and results must not become production authorization evidence.
11. No assignment/link mutation producer exists until the independent Audit workstream has approved the exact producer contract.
12. No schema or migration change occurs without a separate exact authorization.
13. B1 changes no cash or Payment behavior.
14. No bank-transfer capability is activated.

## 6. Internal Control Acceptance checklist

This checklist is evaluated only after a separately authorized B1 implementation. No item has been executed or passed by preparation of this ballot. Every row is mandatory; a failure returns the implementation to remediation and keeps `CONTROL_ACCEPTANCE_NOT_STARTED` or, after formal assessment begins, prevents Control Acceptance.

| ID | Criterion | Exact evidence required | Test or inspection method | Pass condition | Failure consequence |
|---|---|---|---|---|---|
| `B1-CA-01` | Exact 37-entry controlled manifest | Final disposition of all package §9.1 entries: 35 new files; protected `capability_identifier.rb` unchanged and absent from the diff; existing `authorize_spec.rb` changed only for specified cross-type regressions | Compare Git diff/status and filesystem paths to §9.1; inspect every diff and each controlled entry, without requiring the protected unchanged path to appear in the diff | Exactly the authorized 35 new files and permitted `authorize_spec.rb` additions are attributable to B1; the protected source is unchanged; no wildcard, unlisted path, or other existing-file change occurs | Stop; remediate manifest or obtain a new Owner authorization |
| `B1-CA-02` | Closed `PosCapability` | Source plus focused spec for exactly 11 singleton values, private construction, unknown denial, immutability, no wildcard/prefix | Source review and focused RSpec | Only the 11 Gate A values resolve; arbitrary values cannot construct authority | Block B1; redesign and retest |
| `B1-CA-03` | Cross-type regression | Expanded `authorize_spec.rb` and POS policy specs covering both type directions and implicit/duck-typed inputs | Focused RSpec and production-source diff inspection | Self-session rejects all POS objects; POS policy rejects self-session values; production self-session source is unchanged | Block B1; restore boundary and rerun Identity regressions |
| `B1-CA-04` | Exhaustive role × capability × scope × Session-MFA matrix | Table-driven cases for all 11 capabilities and every package §4.2 scenario, including Owner, Branch Manager, Staff and denial variants | Focused policy/use-case RSpec; compare generated case inventory to §4.2 | No missing/duplicate case; results exactly match Gate A/package matrix | Block B1; correct matrix and coverage |
| `B1-CA-05` | Result-state distinction | Tests and API-free contracts distinguishing `ALLOW_IN_POLICY`, `DENY`, and `NOT_IMPLEMENTED/NOT_ACTIVATABLE` | Source/spec inspection | No policy allow is represented as runtime permission or activation | Block B1; remove activation implication |
| `B1-CA-06` | Negative production authorization reachability | Architecture spec plus complete reference search, production eager-load/load-path inspection, and result-consumer search; source presence of the two permitted production Adapters is classified separately | Run named architecture spec; inspect composition, routes, policies, jobs, callbacks, initializers, middleware, flags, containers, serializers/caches/commands | Neither permitted production Adapter nor any B1 Module/result is constructed, registered, invoked, received, serialized, cached, or consumed by a production authorization path; Adapter source presence alone is not failure | Block B1; remove authorization reachability and retest |
| `B1-CA-07` | No production Adapter for four deferred evidence Interfaces | Source graph for `RoleAssignmentReader`, `UserEmployeeLinkReader`, `EmployeeBranchScope`, and `SessionMfaAssurance`; explicit classification of `ActiveRecordBranchAncestryReader` and `OrganizationBranchScopeAdapter` as permitted and outside this prohibition | Reference search, constant/source inspection, architecture spec | Implementations of the four deferred Interfaces exist only as explicit spec-local/test-only Adapters; the permitted Organization ancestry and Identity Branch-scope production Adapters are not misclassified as deferred `EmployeeBranchScope` implementations | Block B1; remove any production Adapter for a deferred Interface |
| `B1-CA-08` | No production composition registration | Final `IdentityComposition` and all other composition/container diffs plus negative assertions | Diff and repository/load-root search | No B1 Module/result/deferred Adapter is registered or dynamically discoverable; the two permitted production Adapters may exist in source but are not registered for or wired into the production authorization path | Block B1; remove registration |
| `B1-CA-09` | No production caller/result consumer | Call/reference graph including both permitted production Adapters, indirect factories, dynamic lookup, serializers, caches and commands | Static search, architecture spec, eager-load inspection, manual diff review | No production path can invoke either permitted Adapter as part of business authorization, invoke the Module, or consume an allow result | Block B1; remove path |
| `B1-CA-10` | Branch ancestry provider/consumer contracts | Organization query/reader specs and Identity Adapter specs for every package §6.1 row | Focused provider and consumer RSpec | Typed evidence only; no Active Record leakage; provider and consumer agree on every state | Block B1; remediate contract |
| `B1-CA-11` | Missing/inconsistent/invalid/unavailable handling | Tests for absent Branch, missing parents, malformed/mismatched/ambiguous facts, timeout/connection and safe references | Focused RSpec using persistence fixtures and controlled doubles | Every case maps to the specified closed state; no partial success or raw error | Block B1; remediate mapping |
| `B1-CA-12` | Fail-closed behavior | Use-case cases for missing, stale, future, ended, cross-scope, ambiguous, conflicting, malformed and unavailable evidence | Focused application RSpec | Every uncertainty denies; no foreign-existence disclosure | Block B1; remediate evaluation |
| `B1-CA-13` | Packwerk/dependency boundaries | Exact outputs from `bin/packwerk validate`, `bin/packwerk check`, architecture specs and package diff | Execute and record commands; inspect violations | Commands succeed and no foreign Infrastructure, Presentation-rule, or undeclared dependency appears | Block B1; remediate dependencies |
| `B1-CA-14` | Existing Identity regressions | Current authentication, Session, authorization, policy and request spec results, including modified `authorize_spec.rb` | Run the applicable focused Identity suite and record command/output | All applicable existing examples pass with no weakened assertion | Block B1; restore behavior |
| `B1-CA-15` | Full applicable backend regression | Complete applicable backend RSpec command, environment, exit status and failure list | Run full backend suite in the approved test environment | Command exits successfully with zero failures; exclusions, if any, require explicit Owner approval | Block B1; investigate and remediate |
| `B1-CA-16` | Rollback verification | Documented inverse diff/revert plan, clean post-rollback path comparison, focused and regression evidence after rehearsal or equivalent controlled verification | Inspect/rehearse rollback in a disposable authorized branch/environment; rerun relevant checks | All B1 additions/test changes are removable without data/schema action and existing behavior returns to baseline | Block B1; make rollback credible before acceptance |
| `B1-CA-17` | Final Git scope | Final branch/HEAD, complete status, staged/unstaged/untracked inventory, diff statistics, diff check, and 37-entry manifest comparison | Read-only Git inspection and `git diff --check`; classify 35 new files, the protected unchanged source, and the narrowly modifiable existing spec independently | B1 attribution contains exactly 35 authorized new files plus only the specified cross-type regression additions to `authorize_spec.rb`; `capability_identifier.rb` is unchanged; no unlisted, unrelated, Audit, Commercial, schema, package, runtime-entry, or frontend change is attributed to B1 | Stop; separate or remove out-of-scope work without overwriting concurrent work |

Passing the checklist supplies internal technical evidence only. The Owner must separately record Control Acceptance; test success does not grant deployment, production use, Operational Acceptance, or permission for a later slice.

## 7. Seven unresolved Gate B decisions

The classifications below preserve each decision without resolving it. They rely on B1 remaining non-activating, read-only with respect to deferred evidence sources, schema-free, and mutation-free. Any scope expansion can change the classification and requires a new ballot.

| Decision | Topic | Current B1 classification | Deferred classification | Reason and later gate |
|---|---|---|---|---|
| `POS-2A-B-OD-01` | Temporary-assignment maximum duration | `NOT_REQUIRED_FOR_B1` | `REQUIRED_BEFORE_LATER_SLICE` | B1 has no Workforce assignment persistence or production provider; required before B2 schema/assignment work. |
| `POS-2A-B-OD-02` | Owner succession, recovery, emergency replacement, and lockout prevention | `NOT_REQUIRED_FOR_B1` | `REQUIRED_BEFORE_LATER_SLICE` | B1 evaluates test evidence and creates no Role Assignment; required before B3 persistence/mutations. |
| `POS-2A-B-OD-03` | Exceptional User–Employee correction/relink semantics | `NOT_REQUIRED_FOR_B1` | `REQUIRED_BEFORE_LATER_SLICE` | B1 has no link persistence or mutation; required before B3/B5. |
| `POS-2A-B-OD-04` | Cross-context workflow ownership and durable state | `NOT_REQUIRED_FOR_B1` | `REQUIRED_BEFORE_LATER_SLICE` | B1 has no workflow or mutation; required before B5 and no path may be invented meanwhile. |
| `POS-2A-B-OD-05` | Database enforcement for cross-context Organization consistency | `NOT_REQUIRED_FOR_B1` | `REQUIRED_BEFORE_LATER_SLICE` | B1 adds no assignment relation or migration; required before B2/B3 schema authorization. |
| `POS-2A-B-OD-06` | MFA provider, fallback, numeric parameters, device, recovery, and invalidation policy | `NOT_REQUIRED_FOR_B1` | `REQUIRED_BEFORE_LATER_SLICE` | B1 has only a test-only Session-MFA abstraction; required before B6 or any manager activation. |
| `POS-2A-B-OD-07` | Action-level step-up matrix and canonical request fingerprints | `NOT_REQUIRED_FOR_B1` | `REQUIRED_BEFORE_LATER_SLICE` | B1 excludes action-level assurance and activation; required before sensitive B6/B7 operations. |

None of these classifications authorizes a later slice. If implementation reveals that B1 cannot be completed without resolving one of them, that decision becomes `BLOCKS_B1`; work must stop and return to the Owner rather than resolving it in code.

## 8. Rollback approach

B1 is designed as an inert code-and-test slice with no database, data, package, route, policy, composition, job, callback, initializer, frontend, Audit, cash, or Payment change. If later authorized and implemented, rollback must:

1. identify the exact authorized B1 diff and preserve unrelated concurrent work;
2. remove only the 35 new B1 production/test files and the authorized cross-type regression additions to `authorize_spec.rb`;
3. confirm the protected production `CapabilityIdentifier`, `AuthorizationRequest`, `Authorize`, `IdentityComposition`, routes, policies, package files, and `structure.sql` remain at their pre-B1 behavior/content;
4. repeat the manifest, reachability, test-support isolation, dependency, focused Identity, applicable backend regression, whitespace, and Git-scope checks; and
5. record any divergence or failed check as a rollback failure requiring remediation.

There is no data rollback because B1 permits no schema or production data change. If the implementation creates data, runtime registration, an external side effect, or an irreversible dependency, it has exceeded this ballot and B1 must stop before acceptance.

## 9. Consequences of proceeding without external independent review

If the Owner approves B1 without external review:

- architecture, authorization, multi-tenant, and contract conclusions rely on repository evidence, Codex-assisted internal analysis, automated checks, and the Owner's judgment rather than an independent party;
- correlated blind spots, confirmation bias, mistaken assumptions, and tool-generated errors may remain undetected;
- no independent qualification, conflict declaration, adversarial assessment, certification, assurance opinion, or legal/privacy conclusion exists;
- passing internal checks reduces specific known risks but does not prove the absence of vulnerabilities or architecture defects;
- the Owner assumes the explicitly recorded residual technical risk but cannot accept away any §5 boundary, legal obligation, or separately governed Audit prerequisite;
- a later independent review may reject the design or require remediation, rework, or rollback; and
- external review remains available through the preserved R1 assignments and becomes mandatory whenever the Owner expressly requires it for B1 or a later slice.

Owner risk acceptance is not independent verification and must never be described as such.

## 10. Recorded Owner decision

The Owner selected exactly one option after reviewing the R1 evidence, this R2 process ballot, the risks, boundaries, unresolved decisions, rollback, and consequences above. The available options were:

- `APPROVE_B1_WITH_RECORDED_RISKS`
- `APPROVE_B1_WITH_CONDITIONS`
- `REQUEST_REMEDIATION`
- `DEFER_B1`
- `REJECT_B1`

### 10.1 Completed Owner decision record

| Field | Owner entry |
|---|---|
| Selected option | `APPROVE_B1_WITH_CONDITIONS` |
| Conditions | Recorded in §10.2 |
| Risks explicitly accepted | Recorded in §10.3 |
| Risks not accepted / blockers | Recorded in §10.4 |
| External review specifically required | No, not as a prerequisite for B1. The Owner retains the right to require it later. |
| Decision rationale | Recorded in §10.5 |
| Owner name | Thanh Dat |
| Decision date and timezone | 2026-11-27 — `Asia/Ho_Chi_Minh (UTC+7)` |
| Signature or attestation | I approve POS-2A B1 with conditions under ballot R2, and accept the recorded residual risks and conditions. |

### 10.2 Conditions

1. Authorization is limited strictly to the 37-entry B1 controlled manifest, with 35 new files, one protected unchanged source file, and one narrowly modifiable existing spec.
2. `CapabilityIdentifier`, `AuthorizationRequest`, and existing `Authorize` production behavior must remain unchanged.
3. The two permitted production Adapters may exist as source only. They must not be registered, invoked, or consumed by a production authorization path.
4. The four deferred evidence Interfaces must have spec-local/test-only implementations only.
5. No production authorization activation, composition-root wiring, controller, route, business policy, or frontend integration is authorized.
6. No schema, migration, Audit producer, assignment/link mutation, MFA provider, action-level step-up, cash/payment behavior change, or bank-transfer activation is authorized.
7. All 17 B1 Control Acceptance criteria must pass with recorded evidence before the Owner considers Control Acceptance.
8. Any manifest expansion, unresolved decision becoming necessary, or non-negotiable control failure requires work to stop and return to the Owner.
9. Rollback must remain possible without database or production data changes.
10. This authorization does not grant deployment, production use, Operational Acceptance, or authorization for B2 or any later slice.

### 10.3 Risks explicitly accepted

`B1-ARCH-01`, `B1-ARCH-03`, `B1-ORG-05`, `B1-DEL-02`, `B1-DEL-03`, and `B1-DEL-04`, subject to the mandatory controls and remediation requirements in this ballot.

The residual risk of proceeding without external independent review is also accepted. This does not represent independent verification or waive any mandatory control.

### 10.4 Risks not accepted and blockers

- Any failure of the 14 non-negotiable safety boundaries.
- Any production authorization reachability or activation.
- Any client-supplied authority evidence.
- Any cross-context dependency or persistence-boundary violation.
- Any production implementation of the four deferred evidence Interfaces.
- Any Audit prerequisite violation.
- Any unlisted path or unauthorized scope expansion.
- Any failed mandatory Control Acceptance criterion.

### 10.5 Decision rationale

The B1 scope is sufficiently bounded, non-activating, reversible, and supported by an explicit risk register and mandatory internal Control Acceptance plan. The Owner accepts the recorded residual risks to continue product development without making external review a universal prerequisite. All security, authorization, architecture, Audit, and implementation boundaries remain binding.

All required fields are complete, and this section records the official Owner decision. The decision authorizes only the exact B1 scope subject to §10.2. It cannot waive §5, resolve §7, authorize later slices, or constitute Control or Operational Acceptance.

## 11. Current status and declarations

No external independent review has occurred. The assignment documents contain instructions only. No application test, RSpec suite, Packwerk command, Rails runner, migration, database command, build, security tool, or rollback rehearsal was executed in preparing this ballot. No B1 implementation or runtime change has occurred.

`OWNER_RISK_ACCEPTANCE_RECORDED`

`GATE_A_APPROVED`

`GATE_B_B1_AUTHORIZED_WITH_CONDITIONS`

`IMPLEMENTATION_NOT_STARTED`

`CONTROL_ACCEPTANCE_NOT_STARTED`

`OPERATIONAL_ACCEPTANCE_NOT_STARTED`

## 12. Post-decision implementation and Control Acceptance addendum — 2026-11-28

This addendum does not amend or broaden `APPROVE_B1_WITH_CONDITIONS`. It records the later, separate Owner decision `APPROVE_WITH_RECORDED_EXCEPTIONS` for the exact B1-attributable technical evidence.

- Implementation attribution: the 35 authorized new B1 paths plus the permitted `authorize_spec.rb` regression additions in commit `8c217654c99688ad79f6e077e4c410ca0c601b14`; protected `capability_identifier.rb` remained unchanged.
- Evidence inventory: gap-closure `SHA256SUMS` SHA-256 `46a8d925de7bb704ab709b83a0cd2164cc4fd95c45a3db6b16e15e9098836b90`.
- Internal technical result: B1-CA-01 through B1-CA-17 reported passing and ready for Owner decision.
- Owner decision: `APPROVE_WITH_RECORDED_EXCEPTIONS`, supplied 2026-11-28.
- Recorded exceptions: no external independent review occurred; static reachability evidence cannot guarantee every runtime behavior.
- Non-authority: no composition, route, runtime activation, Operational Acceptance, deployment, production use, B2 or later-slice authority is granted.

The exact Owner attestation originated in the project conversation. No separate signed repository artifact or durable final 17/17 review matrix was located; this addendum records that provenance limitation explicitly.
