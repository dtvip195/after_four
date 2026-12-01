# AFTER FOUR POS-2A B2 / Topology C Gate C2 exception-closure report

**Document status:** ACTIVE

**Assessment state:** `TECHNICAL_CLOSURE_PREPARED — OWNER/COORDINATOR DECISIONS PENDING`

**Date:** 2026-11-30

**Authority boundary:** This report records preparation and review only. No successor image was built, no Gate C2 condition was executed, no evidence was transferred, no Docker resource was cleaned up, no Authorization B/C was issued, and no PASS is claimed.

## 1. Git and verified baseline

- Starting branch: `development`.
- Starting local HEAD and `origin/development`: `1d65c43fb58296fddd13785f228b9409b31c7a83`.
- Starting worktree: clean.
- Feature branch: `feat/pos-2a-gate-c2-final-technical-closure`.
- Technical-control source commit: `6a79245b6cb24a65b7830018ee39e392a19b647f`.
- Build source was deliberately advanced because the corrected host controls live inside selected `tools/gate_c2` build input. Two independent materializations each contained 577 files and produced source-manifest SHA-256 `8c41227ce96277026088c56cd21c22f8c598ee651cac89bc655a44b4f3cfc11e` and context-identity SHA-256 `dcca038aa04b73f86559ff72fc8819d35e849cb3b69407ca23f26b613a20c82a`.
- PR target: `development`. PR creation/merge is not evidence in this report; no merge is authorized.

Historical lineage remains unchanged: V8 `a6f0306dbd7d5893784ae2ac194a37582a57ba68d42e8973bf410df571edeb2d`, Package B pre-attestation ballot `b29e86db316032a9e058f51ec60a1195e7459723db904e891464b9b27529a8dd`, command contract `bb966283eb1bc5a3d0930953a5aedfe0454ef7f8eb352bfa23bae816576fd842`, condition contract `b784be0905defe69e29ce49b8f4a492521600ed89d788d9a2192bdb2df0d2ad2`, and Dockerfile `623bcb19ac957fd29e9b444d878a4191081a444ff0d9e8c93155018763186257`.

## 2. Outstanding exception register

| ID | Historical state and root cause | Action and evidence | Current status / closure | Remaining risk and authority | Blocks |
|---|---|---|---|---|---|
| `G2-EXC-01` | `AUTHORIZATION_EXPIRY_REVOCATION_SINGLE_USE: NOT_IMPLEMENTED_POLICY_LIMITATION`. Authorization B has an exact six-field canonical schema and Authorization C has an exact five-field schema, but neither has trusted-clock expiry or an authoritative revocation/atomic-consumption store. | Re-reviewed validators and trust boundary. No fields were silently added. A fail-closed v2 requires Owner policy for trusted time, state owner, atomic consume/revoke linearization, compatibility, and old-artifact treatment. | **Historical limitation retained; not technically closed.** Safe repository-only implementation is not possible without changing the accepted trust contract. | A copied valid artifact remains replayable within its bindings. Owner/coordinator must either accept this for the one exact build/run or authorize a v2 stateful contract. | Blocks B unless explicitly accepted; blocks C/final PASS if policy requires cryptographic lifecycle. |
| `G2-EXC-02` | `UPSTREAM_SIGNED_PROVENANCE: UNVERIFIED`. Exact PostgreSQL digest/platform are pinned, but no approved signer identity, issuer/trust root, or digest-bound upstream attestation is established. | Added a fail-closed capture contract binding exact platform-manifest digest, Cosign 3.1.6 binary digest, approved trust policy, and raw signature/attestation/verification-output bytes. It deliberately stops at `CAPTURED_PENDING_INDEPENDENT_CRYPTOGRAPHIC_REVIEW`; it cannot self-label evidence verified. | **Future capture/binding implemented/tested; cryptographic execution, independent review and policy remain pending.** | Owner/coordinator must approve trust inputs or explicitly retain the exception. Digest pinning and Official Image curation remain compensating controls only. | Blocks B if provenance is mandatory; otherwise remains a recorded build/final-review exception. |
| `G2-EXC-03` | Historical exact pre/post fingerprint is `INDETERMINATE` because it was never collected. | Added request-bound, double-snapshot fingerprinting for repository identity, source commit, index, tracked content/modes, untracked/ignored build paths, submodules, symlinks, materialized context and tool identities. Current readiness capture is `COMPLETE`, fingerprint `13653a3d6f720b2c5ea28d111d3915db0a0b70f1f6ce6d32fd6618088cc1516b`; it is not a substitute for immediate authorized-run pre/post captures. | **Future control implemented/tested; historical exception not closed.** | Historical mutation cannot be disproved. Owner must retain the historical status and require fresh matching captures for Build 3. | Fresh mismatch blocks build/evidence acceptance. Historical acceptance is an Owner decision. |
| `G2-EXC-04` | Docker default bridge is `UNATTRIBUTED_CHANGE`; no complete before/after snapshot or actor audit record exists. | Exact pre/post daemon/network capture now re-lists inventory after inspection and fails `DOCKER_NETWORK_MUTATED_DURING_CAPTURE` on an in-capture race; comparison still rejects added, removed or changed networks. No Docker network was mutated in this task. | **Future control implemented/tested; historical exception remains `UNATTRIBUTED_CHANGE`.** | Cause, actor, exact sequence and isolation impact cannot be reconstructed. An authorized future run must stop on capture failure or any network change. | Missing pre-baseline or any delta blocks future build evidence. Historical acceptance is required for B. |
| `G2-EXC-05` | Image-level CVE analysis was incomplete because no successor image exists. Source dependency evidence is not image evidence. | Upgraded evidence to v2: exact platform-manifest digest, Syft JSON used by Grype, companion SPDX 2.3 JSON, Grype report/source/descriptor, configuration, tool/DB identities, chronology and raw High/Critical counts are independently hashed and bound. The validator explicitly does not claim full SPDX schema validation or human security review. | **Executable future contract implemented/tested; actual status remains `PENDING_SUCCESSOR_IMAGE`.** | Actual package completeness, fix-state/ecosystem derivation and full SPDX/security review remain impossible until Build 3 exists. Owner must approve scanner assets, DB age, threshold and exception workflow. | Complete accepted evidence and review are required before C and final PASS. |

None of the five historical exceptions has been converted into a retrospective PASS. Machine-readable current/pending/historical classification is in [artifact-inventory.json](pos-2a-gate-c2-successor/artifact-inventory.json).

## 3. Security invariant matrix

| Invariant | Evidence location | New verification | Result / limitation |
|---|---|---|---|
| Proof flag only for `database_specs` and `schema_equivalence` | `tools/gate_c2/lib/after_four/gate_c2/command_runner.rb`; pure suite | 76-run pure suite | Preserved; not runtime Gate evidence. |
| Missing/malformed/stale authorization fails closed | build/execution decision validators and tests; Authorization B generator tests | Pure suite plus host-control suite | Preserved. Generator emits pending review bytes, never authority. No expiry/revocation/single-use. |
| Exact 24-database pool | database inventory/manifest contracts and tests | Pure suite | Preserved; no database proof executed. |
| Bootstrap credentials excluded from runner/RSpec | command plan, Docker contract, historical UID integration evidence | Static/pure revalidation only | Preserved; Docker integration was not rerun because daemon was unavailable. |
| Runtime/migration roles are `NOSUPERUSER NOCREATEDB NOCREATEROLE` | coordinator SQL/role tests | Pure revalidation; historical exact PostgreSQL integration separately recorded | Preserved; no new live PostgreSQL claim. |
| Provisioning/helper privileges remain least-privilege | volume provisioner and Docker command contracts | Pure suite | Preserved; no helper/container execution. |
| Inventory ownership and UID authorization | volume/inventory contracts | Pure suite; historical UID test only | Preserved; no new live UID test. |
| Complete manifested files, modes, hashes and context identity | `prepare-build-context`, `BuildContextBinding`, Build 3 context | Two 577-file materializations plus direct binding validation | PASS for preparation. |
| External Dockerfile, traversal and symlink escape rejected | build-context binding tests | Pure suite | Preserved. Fingerprint also rejects symlinked build inputs. |
| C01–C15 require actual runtime evidence | condition verifier/finalization tests | Pure suite | Preserved; C01–C15 were not run. |
| Transfer requires actual copy and destination checksum | evidence-transfer implementation/tests | Pure suite | Preserved; no transfer performed. |
| C15 requires cleanup results and post-cleanup absence inventory | cleanup verifier/host orchestrator tests | Pure suite and host failure-path integration | Preserved; no host cleanup performed. |
| Runner/host cannot issue final Gate PASS | condition/final status contracts | Pure suite | Preserved. |
| Successful tooling stops at `EVIDENCE_READY_FOR_INDEPENDENT_REVIEW` | host orchestrator/finalization contracts | Pure suite | Preserved; current status is weaker because no build exists. |
| New work does not weaken authorization or production logic | diff restricted to `tools/gate_c2` and research/contracts | Source review and scoped tests | No Rails production, Payment, transaction, migration, frontend or Milestone 2B change. |
| Future host state is bound and fail-closed | fingerprint/network/provenance/scan controls | 13 runs / 93 assertions | Implemented/tested. Network live capture pending authorized-run timing; image/provenance semantics remain pending real outputs and independent review. |

## 4. Test and verification report

### Newly executed

| Command / check | Result |
|---|---|
| Gate C2 pure suite: `ruby -Itools/gate_c2/lib -Itools/gate_c2/test -e 'Dir[...].each ...'` | Seed `28041`; 76 runs, 357 assertions, 0 failures/errors/skips. |
| Host-control suite: `ruby -Itools/gate_c2/host_controls/lib -Itools/gate_c2/host_controls/test -e 'Dir[...].each ...'` | Seed `37273`; 13 runs, 93 assertions, 0 failures/errors/skips. |
| `ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/integration/host_failure_paths_test.rb` | Seed `42226`; 2 runs, 28 assertions, 0 failures/errors/skips. Synthetic host failure paths only. |
| `ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/integration/runner_entrypoint_authorization_test.rb` | Seed `49849`; 1 run, 1 skip because its explicitly gated Docker environment was not enabled. |
| Packwerk | 438 files; no offenses and no stale violations. |
| Brakeman 8.1.1 | 0 errors, 0 security warnings. |
| Bundler Audit | `No vulnerabilities found`. |
| `prepare-build-context` twice from `6a79245…` | Both produced 577 files, identical source manifest `8c41227…` and context identity `dcca038…`; byte comparisons passed. |
| Direct `BuildContextBinding#validate_request!` against exact Build 3 materialization | PASS. No image build. |
| `capture-build-worktree-fingerprint` against request/context | Not rerun after documentation edits; a fresh capture is required immediately before any authorized build and again afterward. No readiness capture is substituted for those controls. |
| Docker baseline live capture | Not run: live capture belongs immediately around a future authorized build. Unit tests cover command/malformed/race/delta failures; no Docker network mutation was attempted. |
| JSON parse, SHA-256 recomputation, `git diff --check` | PASS. |

### Environment-limited check

`bundle exec rspec spec/integration/disposable_migration_database_gate_c2_spec.rb` did not execute examples: Rails failed during load with `PG::ConnectionBad`, connection refused at `127.0.0.1:55432` (0 examples, one load error). No database was created, no role was elevated and this is not runtime evidence.

### Historical evidence not rerun

The prior preparation report records exact PostgreSQL role/cleanup integration, runner UID/inventory isolation, installed entrypoint authorization and focused Rails pool integration. They remain historical. Docker-backed suites were not run because this mandate prohibits Docker network mutation and the integration environment was not enabled. No static or unit result is represented as C01–C15 evidence.

## 5. Canonical Authorization B review package

- Canonical build request: [successor-build-request.json](pos-2a-gate-c2-successor/successor-build-request.json)
- Exact request SHA-256: `22302fabfbb530118a9214e6313afc37cfddc6878b1ec657060d1b5b85285c8b`
- Package status: `PENDING_OWNER_COORDINATOR_DECISION`; authority: `NOT_AUTHORIZED`.
- Newline contract: compact UTF-8 JSON in the exact key order below, followed by exactly one LF byte (`0x0a`); no BOM or additional whitespace.

Exact proposed bytes, rendered as one line plus the required trailing LF:

```json
{"status":"GATE_C2_SUCCESSOR_BUILD_AUTHORIZED","request_id":"POS-2A-B2-TOPOLOGY-C-GATE-C2-SUCCESSOR-BUILD-3","build_request_sha256":"22302fabfbb530118a9214e6313afc37cfddc6878b1ec657060d1b5b85285c8b","source_commit":"6a79245b6cb24a65b7830018ee39e392a19b647f","source_manifest_sha256":"8c41227ce96277026088c56cd21c22f8c598ee651cac89bc655a44b4f3cfc11e","build_context_sha256":"dcca038aa04b73f86559ff72fc8819d35e849cb3b69407ca23f26b613a20c82a"}
```

Independently computed exact decision SHA-256: `c9aa4f2dd0e8305c0abe5d49c3a2877dfa2242b89baaf3240b2cd77bb19f0228`. Wrapper SHA-256: `c9278e9cfea450281bd4d043fde1e0b07088e32b809331cd2714314f17d5c478`.

The machine-readable wrapper is [authorization-b-review-package.json](pos-2a-gate-c2-successor/authorization-b-review-package.json). Its field is `recorded_exceptions_pending_decision`; it contains no `approved_exceptions` claim and states that Authorization B does not authorize Gate C2. The separate [Authorization C template](pos-2a-gate-c2-successor/authorization-c-template.json) is `NOT_READY`, contains no candidate identity, and cannot be inferred from B.

## 6. Exact Owner/coordinator decisions still required

| Decision ID | Current evidence / limitation | Recommended choice | Alternative | Consequence of accepting / declining | Exact scope | Required before |
|---|---|---|---|---|---|---|
| `C2-OWNER-01-LIFECYCLE` | B/C bind exact immutable inputs but have no trusted-clock expiry, authoritative revocation or atomic single-use store. | Accept `G2-EXC-01` only for this exact Build 3 request and require v2 before reusable authorization. | Require v2 now with trusted time, state owner, atomic consume/revoke linearization, compatibility and historical-artifact rules. | Accepting leaves copied valid bytes replayable only within the same bindings; declining blocks B pending trust-architecture expansion. | Request `POS-2A-B2-TOPOLOGY-C-GATE-C2-SUCCESSOR-BUILD-3` only. | Authorization B |
| `C2-OWNER-02-POSTGRES-PROVENANCE` | PostgreSQL digest/platform are pinned; signer, issuer, trust root and attestation are not approved or verified. | Approve exact identity/issuer/trust-root/predicate inputs and require the fail-closed evidence contract, otherwise retain `UNVERIFIED`. | Decline the exception and block B until verification succeeds. | Accepting an exception provides no cryptographic publisher assurance; declining blocks the build. | Exact PostgreSQL digest and `linux/arm64` child manifest only. | Authorization B / successor build |
| `C2-OWNER-03-HISTORICAL-RUNNER-CUSTODY` | Historical base-runner registry custody and signer identity remain unestablished. | Accept the historical internal-image custody limitation for this one successor build while retaining its exact digest and lineage bindings. | Require independently verifiable custody/signature evidence or commission a new lineage. | Accepting preserves an explicit supply-chain gap; declining blocks B for this lineage. | Historical base digest `sha256:518400…` only; no general trust grant. | Authorization B |
| `C2-OWNER-04-HISTORICAL-FINGERPRINT` | Historical pre/post fingerprint remains `INDETERMINATE`; future double-snapshot control is implemented. | Preserve the historical status and mandate fresh matching request-bound pre/post captures. | Reject this lineage because the historical state cannot be reconstructed. | Acceptance does not repair history; any future missing/mismatch still blocks evidence. Declining blocks B. | Historical limitation plus Build 3 fresh-capture requirement. | Authorization B / successor build |
| `C2-OWNER-05-HISTORICAL-DOCKER` | Historical bridge change remains `UNATTRIBUTED_CHANGE`; future capture detects inventory races and all deltas. | Preserve historical non-attribution and mandate successful matching pre/post baselines. | Reject this lineage or require a separate clean environment. | Acceptance does not identify the old actor; future ambiguity fails closed. Declining blocks B. | Historical limitation plus Build 3 Docker-daemon state only. | Authorization B / successor build |
| `C2-OWNER-06-SCAN-POLICY` | v2 binds Syft `1.57.2` JSON, SPDX 2.3 JSON, Grype `0.121.3` report, platform digest, tools and DB; no successor output exists. | Approve reviewed asset SHA-256 values, DB age ≤ five days, fail on unaccepted High/Critical, and separate finding-bound suppression/VEX decisions. | Approve a stricter or equivalently bound independently reviewed scanner contract. | Acceptance defines post-build review but does not accept future findings; declining prevents a valid C package. | Exact Build 3 image and produced evidence only. | Authorization B for procedure; Authorization C for actual evidence |
| `C2-OWNER-07-AUTHORIZATION-B` | Request, proposed decision bytes and hashes are deterministic; wrapper remains `NOT_AUTHORIZED`. | After independently resolving Decisions 01–06 and recomputing hashes, issue the exact six-field decision or explicitly decline. | Decline Authorization B. | Issuance permits one exact successor build only; decline leaves all build/Gate actions prohibited. | Exact request hash `22302fab…` and exact source/context bindings only. | Successor build |

No repository file is an issued decision. Authorization C remains impossible until the authorized build, immutable digest/platform, accepted SBOM/scan/provenance review, candidate and execution manifest actually exist.

## 7. Handoff and verdict

Repository preparation is technically complete for independent Authorization B review, subject to the seven exact decisions above and a successful live preflight in the future authorized environment. The smallest next step is Owner/coordinator resolution of `C2-OWNER-01` through `C2-OWNER-07` and independent recomputation of the exact request/proposed-decision hashes. If B is issued, the authorized operator must first capture fresh worktree and Docker network baselines; any failure or mismatch stops before build.

**Final verdict:** `TECHNICALLY_PREPARED — AUTHORIZATION B NOT GRANTED`

- `AUTHORIZATION B: NOT GRANTED`
- `SUCCESSOR IMAGE: NOT BUILT`
- `AUTHORIZATION C: NOT READY`
- `GATE C2: NOT EXECUTED — NO PASS`
