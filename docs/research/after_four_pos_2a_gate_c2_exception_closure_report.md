# AFTER FOUR POS-2A B2 / Topology C Gate C2 exception-closure report

**Status:** `READY_FOR_AUTHORIZATION_B_REVIEW_WITH_RECORDED_EXCEPTIONS`

**Date:** 2026-11-30

**Authority boundary:** This report records preparation and review only. No successor image was built, no Gate C2 condition was executed, no evidence was transferred, no Docker resource was cleaned up, no Authorization B/C was issued, and no PASS is claimed.

## 1. Git and verified baseline

- Starting branch: `development`.
- Starting local HEAD and `origin/development`: `c3e8be301df4aedca67c8c6d82ac5751a77a019d`.
- Starting worktree: clean.
- Feature branch: `feat/pos-2a-gate-c2-exception-closure`.
- Technical-control commits: `bb2f3a8087644fc3e53f98680e295f79ee1942f4`, `7d5c8230db095156b60dccd2a60dcca4b294d3fc`, `05070d5e1b872aa6886b9747536099713c4ea3fc`, `f1fd21222786aaaa78b59b2606e8a1c262db4cef`, `e4b1131b586b6c0adf7cc750e80d522ec4f44ddf`, `f6c0b370439a4fca9f219646263d9f5c44229f1e`.
- Build source was deliberately advanced from historical `59b64127ff34c8cd709f895ad48d761546ce0e7b` because the new host controls live inside the selected `tools/gate_c2` build source. The new deterministic materialization contains 575 files and binds source-manifest SHA-256 `fb51f4a2f1a0e2c818f742ea13182e7f41ebdeaf3f046d527d5a5811c3fe74f4` and context-identity SHA-256 `b7425ef66ef3f5cc91b1f41e9e82dc46c8a3c705f7d91e3ecb190d61d01accf3`.
- PR target: `development`. PR creation/merge is not evidence in this report; no merge is authorized.

Historical lineage remains unchanged: V8 `a6f0306dbd7d5893784ae2ac194a37582a57ba68d42e8973bf410df571edeb2d`, Package B pre-attestation ballot `b29e86db316032a9e058f51ec60a1195e7459723db904e891464b9b27529a8dd`, command contract `bb966283eb1bc5a3d0930953a5aedfe0454ef7f8eb352bfa23bae816576fd842`, condition contract `b784be0905defe69e29ce49b8f4a492521600ed89d788d9a2192bdb2df0d2ad2`, and Dockerfile `623bcb19ac957fd29e9b444d878a4191081a444ff0d9e8c93155018763186257`.

## 2. Outstanding exception register

| ID | Historical state and root cause | Action and evidence | Current status / closure | Remaining risk and authority | Blocks |
|---|---|---|---|---|---|
| `G2-EXC-01` | `AUTHORIZATION_EXPIRY_REVOCATION_SINGLE_USE: NOT_IMPLEMENTED_POLICY_LIMITATION`. Authorization B has an exact six-field canonical schema and Authorization C has an exact five-field schema, but neither has trusted-clock expiry or an authoritative revocation/atomic-consumption store. | Re-reviewed validators and trust boundary. No fields were silently added. A fail-closed v2 requires Owner policy for trusted time, state owner, atomic consume/revoke linearization, compatibility, and old-artifact treatment. | **Historical limitation retained; not technically closed.** Safe repository-only implementation is not possible without changing the accepted trust contract. | A copied valid artifact remains replayable within its bindings. Owner/coordinator must either accept this for the one exact build/run or authorize a v2 stateful contract. | Blocks B unless explicitly accepted; blocks C/final PASS if policy requires cryptographic lifecycle. |
| `G2-EXC-02` | `UPSTREAM_SIGNED_PROVENANCE: UNVERIFIED`. Exact PostgreSQL digest/platform are pinned, but no approved signer identity, issuer/trust root, or digest-bound upstream attestation is established. | Primary-source research and a future Cosign/Notation fail-closed verification contract are in [the provenance/CVE report](after_four_pos_2a_gate_c2_provenance_and_cve_research.md). Digest pinning and Docker Official Image curation are classified only as compensating controls. | **Not closed; explicit risk decision required.** | Authentic upstream signer/provenance assurance remains unavailable. Owner/coordinator must approve a trust policy or retain the exception. | Blocks B if provenance is mandatory; otherwise remains a recorded build/final-review exception. |
| `G2-EXC-03` | Historical exact pre/post fingerprint is `INDETERMINATE` because it was never collected. | Added request-bound, double-snapshot fingerprinting for repository identity, source commit, index, tracked content/modes, untracked/ignored build paths, submodules, symlinks, materialized context and tool identities. Current readiness capture is `COMPLETE`, fingerprint `13653a3d6f720b2c5ea28d111d3915db0a0b70f1f6ce6d32fd6618088cc1516b`; it is not a substitute for immediate authorized-run pre/post captures. | **Future control implemented/tested; historical exception not closed.** | Historical mutation cannot be disproved. Owner must retain the historical status and require fresh matching captures for Build 3. | Fresh mismatch blocks build/evidence acceptance. Historical acceptance is an Owner decision. |
| `G2-EXC-04` | Docker default bridge is `UNATTRIBUTED_CHANGE`; no complete before/after snapshot or actor audit record exists. | Read-only log review found generic `/networks/create` calls with Docker client user-agent and timestamps, but no request body/network identity/actor sufficient to attribute the bridge change. Current daemon is unavailable, and current baseline capture fails closed with exit 30. Added exact pre/post daemon/network capture and comparison; tests cover added, removed and changed networks. | **Future control implemented/tested; historical exception remains `UNATTRIBUTED_CHANGE`.** | Cause, actor, exact sequence and isolation impact cannot be reconstructed. Owner must accept the historical gap; an authorized future run must stop on any network change. | Missing pre-baseline or any delta blocks the future build evidence. Historical acceptance is required for B. |
| `G2-EXC-05` | Image-level CVE analysis was incomplete because no successor image exists. Source dependency evidence is not image evidence. | Added a `PENDING_SUCCESSOR_IMAGE` template and validator for approved tool/DB identities, canonical candidate/platform configuration, chronology, exact report/SBOM bytes and raw High/Critical counts. Full Grype source-descriptor linkage, full SPDX conformance and derivation of fix-state/ecosystem categories require the actual authorized outputs and independent post-build review; they are not claimed complete. | **Partially prepared; actual status remains `PENDING_SUCCESSOR_IMAGE`.** | OS/runtime/base-image findings and full semantic linkage remain unknown until Build 3 exists. Owner must approve scanner assets, DB age, threshold and exception workflow. | Does not permit pre-build scanning; complete accepted evidence and semantic review are required before C and final PASS. |

None of the five historical exceptions has been converted into a retrospective PASS. Two now have future-run controls, one has a post-build validation contract, and two remain policy/provenance decisions.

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
| Complete manifested files, modes, hashes and context identity | `prepare-build-context`, `BuildContextBinding`, Build 3 context | Two 575-file materializations plus direct binding validation | PASS for preparation. |
| External Dockerfile, traversal and symlink escape rejected | build-context binding tests | Pure suite | Preserved. Fingerprint also rejects symlinked build inputs. |
| C01–C15 require actual runtime evidence | condition verifier/finalization tests | Pure suite | Preserved; C01–C15 were not run. |
| Transfer requires actual copy and destination checksum | evidence-transfer implementation/tests | Pure suite | Preserved; no transfer performed. |
| C15 requires cleanup results and post-cleanup absence inventory | cleanup verifier/host orchestrator tests | Pure suite and host failure-path integration | Preserved; no host cleanup performed. |
| Runner/host cannot issue final Gate PASS | condition/final status contracts | Pure suite | Preserved. |
| Successful tooling stops at `EVIDENCE_READY_FOR_INDEPENDENT_REVIEW` | host orchestrator/finalization contracts | Pure suite | Preserved; current status is weaker because no build exists. |
| New work does not weaken authorization or production logic | diff restricted to `tools/gate_c2` and research/contracts | Source review and scoped tests | No Rails production, Payment, transaction, migration, frontend or Milestone 2B change. |
| Future host state is bound and fail-closed | new fingerprint/network controls | 11 runs / 78 assertions plus live fingerprint | Implemented/tested. Network live capture pending daemon availability and authorized-run timing. Image semantics remain separately pending successor output. |

## 4. Test and verification report

### Newly executed

| Command / check | Result |
|---|---|
| Host-control TDD RED: `ruby ... evidence_contracts_test.rb` | Seed `5900`; 4 runs, 15 assertions, **2 expected failures** before schema enforcement. |
| `ruby -Itools/gate_c2/lib -Itools/gate_c2/test -e 'Dir[...].each ...'` | Latest run seed `18299`; 76 runs, 354 assertions, 0 failures/errors/skips. |
| `ruby -Itools/gate_c2/host_controls/lib -Itools/gate_c2/host_controls/test -e 'Dir[...].each ...'` | Latest run seed `30105`; 11 runs, 78 assertions, 0 failures/errors/skips. |
| `ruby -Itools/gate_c2/lib -Itools/gate_c2/test tools/gate_c2/integration/host_failure_paths_test.rb` | Latest run seed `49870`; 2 runs, 28 assertions, 0 failures/errors/skips. Synthetic host failure paths only. |
| `ruby -c` for all five new CLI entrypoints | 5 × `Syntax OK`. |
| `prepare-build-context` twice from `f6c0b37…` | Both produced 575 files, identical source manifest `fb51f4…` and context identity `b7425e…`; byte comparisons passed. |
| Direct `BuildContextBinding#validate_request!` against exact Build 3 materialization | PASS. No image build. |
| `capture-build-worktree-fingerprint` against request/context | `COMPLETE`; no staged/unstaged/untracked selected input, no submodule/symlink; 15,906 ignored paths recorded; request binding `d7c130…`, fingerprint `13653a…`. |
| `capture-docker-network-baseline` | Fail-closed exit 30, `DOCKER_COMMAND_FAILED`, because daemon unavailable. No network mutation attempted. |
| JSON parse, SHA-256 recomputation, `git diff --check` | PASS. |

### Historical evidence not rerun

The prior preparation report records exact PostgreSQL role/cleanup integration, runner UID/inventory isolation, installed entrypoint authorization, focused Rails pool integration, Packwerk, backend tests, Brakeman and Bundler Audit. They remain historical. Docker-backed suites were not rerun because the daemon was unavailable and the new code does not change runner/database behavior. No static or unit result is represented as C01–C15 evidence.

## 5. Canonical Authorization B review package

- Canonical build request: [successor-build-request.json](pos-2a-gate-c2-successor/successor-build-request.json)
- Exact request SHA-256: `d7c13067262b740f51a122dc535eb43787017c8f7169c7b9e90533feed361453`
- Package status: `PENDING_OWNER_COORDINATOR_DECISION`; authority: `NOT_AUTHORIZED`.
- Newline contract: compact UTF-8 JSON in the exact key order below, followed by exactly one LF byte (`0x0a`); no BOM or additional whitespace.

Exact proposed bytes, rendered as one line plus the required trailing LF:

```json
{"status":"GATE_C2_SUCCESSOR_BUILD_AUTHORIZED","request_id":"POS-2A-B2-TOPOLOGY-C-GATE-C2-SUCCESSOR-BUILD-3","build_request_sha256":"d7c13067262b740f51a122dc535eb43787017c8f7169c7b9e90533feed361453","source_commit":"f6c0b370439a4fca9f219646263d9f5c44229f1e","source_manifest_sha256":"fb51f4a2f1a0e2c818f742ea13182e7f41ebdeaf3f046d527d5a5811c3fe74f4","build_context_sha256":"b7425ef66ef3f5cc91b1f41e9e82dc46c8a3c705f7d91e3ecb190d61d01accf3"}
```

Independently computed exact decision SHA-256: `422d6f38007b9bf7c497488e4a0bf3616ed0e64cf8df0e6a66c19b957f0f5ede`.

The machine-readable wrapper is [authorization-b-review-package.json](pos-2a-gate-c2-successor/authorization-b-review-package.json). It carries all five exception strings and states that Authorization B does not authorize Gate C2. The separate [Authorization C template](pos-2a-gate-c2-successor/authorization-c-template.json) is `NOT_READY`, contains no candidate identity, and cannot be inferred from B.

## 6. Exact Owner/coordinator decisions still required

### Decision 1 — Authorization lifecycle policy

- **Question:** For this one exact Build 3 request, accept `G2-EXC-01` with exact byte/hash/binding validation but without cryptographic expiry, revocation or atomic single-use, or require a separately authorized v2 trust architecture before any build?
- **Recommended option:** accept the limitation only for this exact one-build request, keep it visibly open, prohibit reuse by procedure, and require a v2 design before any reusable/long-lived authorization. This is risk acceptance, not cryptographic enforcement.
- **Alternative:** require v2 now, defining trusted clock, authoritative state owner, atomic consume/revoke transaction, concurrency/replay semantics, fail-closed availability, migration and treatment of existing artifacts.
- **Consequence/risk:** acceptance leaves a valid copied decision replayable within its exact immutable bindings; requiring v2 blocks B and expands the trust architecture.
- **Review:** current validators/tests, this exception row, and the exact B bytes.

### Decision 2 — Upstream provenance

- **Question:** Supply and approve an exact registry/signer/issuer/trust-root/predicate policy for digest-bound verification, or explicitly retain `G2-EXC-02` for Build 3 using digest pinning and Official Image curation only as compensating controls?
- **Recommended option:** retain `UNVERIFIED` unless exact digest/platform-bound verification succeeds; never equate a badge or digest pin with a signature.
- **Alternative:** block B until approved signer/root evidence is independently reproducible.
- **Consequence/risk:** retained exception cannot prove that the exact image was published by an approved cryptographic identity.
- **Review:** [provenance/CVE research](after_four_pos_2a_gate_c2_provenance_and_cve_research.md) and PostgreSQL digest in the request.

### Decision 3 — Historical integrity gaps and mandatory future controls

- **Question:** Preserve `G2-EXC-03=INDETERMINATE` and `G2-EXC-04=UNATTRIBUTED_CHANGE` historically while requiring matching worktree and Docker-network captures for Build 3, or block B because the historical run cannot be reconstructed?
- **Recommended option:** preserve both historical states without attribution, accept them only as historical gaps, and make complete matching pre/post controls mandatory for the fresh build.
- **Alternative:** block B permanently for this lineage and commission a new lineage under a separate authorization.
- **Consequence/risk:** acceptance does not repair the old evidence; it prevents recurrence only for Build 3. Any missing/different future capture must stop evidence acceptance.
- **Review:** fingerprint evidence/test results, Docker logs showing only generic client calls, and the network-control tests.

### Decision 4 — Image vulnerability policy

- **Question:** Approve the exact Syft/Grype assets/digests, maximum DB age, severity threshold and finding-bound exception process for `G2-EXC-05`.
- **Recommended option:** reviewed Syft `1.57.2` and Grype `0.121.3` assets pinned by SHA-256 (or verified image digest), database no older than five days, fail on any unaccepted High/Critical, and require a separate authority artifact for every suppression/VEX disposition.
- **Alternatives:** stricter Critical-only/no-exception policy, or another independently reviewed scanner contract with equivalent bindings.
- **Consequence/risk:** Build 3 may expose currently unknown OS/runtime/base-image findings. Current preparation does not replace independent validation of the actual Grype source descriptor, SPDX document or non-threshold category/fix-state derivation; stale DB or unreviewed classification can create false assurance.
- **Review:** [image-scan template](pos-2a-gate-c2-successor/image-scan-evidence-template.json), validator tests and provenance/CVE research.

### Decision 5 — Issue or decline Authorization B

After resolving Decisions 1–4, the Owner/coordinator must independently recompute the request and proposed-decision hashes and either author the exact six-field artifact or decline it. No repository file in this campaign is an issued decision. Authorization C remains impossible until the authorized build, immutable digest/platform, SBOM/scan/provenance review, candidate and execution manifest actually exist.

## 7. Handoff and verdict

Repository preparation is ready for Authorization B review, subject to the four explicit policy/risk decisions and a live Docker daemon at the authorized-run preflight. The smallest next step is independent Owner/coordinator review of the exact Build 3 request, exception decisions and proposed B bytes. If B is issued, the authorized operator must first recapture the worktree and Docker network baselines; any failure or mismatch stops before build.

**Final verdict:** `READY_FOR_AUTHORIZATION_B_REVIEW_WITH_RECORDED_EXCEPTIONS`

**Gate C2:** `NOT EXECUTED — NO PASS`.
