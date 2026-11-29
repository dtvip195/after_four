# AFTER FOUR — POS-2A B2 remediated runner-build authorization chain

**Document status:** ARCHIVED

**Governance state:** `HISTORICAL_PROVENANCE — RUNNER_BUILD_COMPLETE — GATE_C2_EXECUTION_NOT_AUTHORIZED`

**Owner:** AFTER FOUR repository maintainers

**Reconciled:** 2026-11-30

**Repository baseline:** `815614660c27504b3f834b9572d4e79503228d8f`

This record closes a provenance gap between the detached B2 worktree, the build evidence and the Owner transcript. It preserves the exact authority boundary and does not import or activate the B2 specimen.

## Authorization sequence

| Time (Asia/Tokyo) | Event | Scope and result |
|---|---|---|
| 2026-11-30 00:15:06 | Initial Owner authorization | The Owner supplied `APPROVE_GATE_C2_REMEDIATED_RUNNER_IMAGE_BUILD` for candidate SHA-256 `4cb22959d078b425fa4de3dec485970c8823f3025b9c68fc0379bf73c6932958` and build-specification SHA-256 `3c387798f1e06e3247a9f3896d0e27e56128b119eef916bf1ea2d6c834cbde68`, limited to one exact image build and its specified evidence. |
| 2026-11-30, after initial authorization | Fail-closed preflight stop | The build did not start because the preflight did not satisfy the exact contract. The stop is preserved in `AFTER_FOUR_POS_2A_B2_GATE_C2_REMEDIATED_RUNNER_IMAGE_BUILD_PREFLIGHT_STOP_RECORD.md`, SHA-256 `dd9253c1a5d27b91d9eeb776c93ba2f45e84bd7d17a416b554cac35d1fa247dc`. Initial approval was not reused after the failed attempt. |
| 2026-11-30 00:34:21 | Readiness reverified | Docker Engine and `desktop-linux` context were operational; the Buildx builder and BuildKit were running; the exact target image and future evidence root were absent; candidate/specification hashes, Git HEAD, empty staged state and worktree fingerprint were unchanged. |
| 2026-11-30 00:38:12 | Explicit Owner reauthorization | The Owner again supplied the exact build token and hashes, target `after-four-b2-topology-c-runner:gate-c2-remediated-build-1`, platform `linux/arm64`, verified-readiness basis, one-build limit and recorded CVE-analysis exception. This is the authority used for the successful build. |
| 2026-11-30, after reauthorization | Exact runner image build | The build completed successfully and produced build evidence, an SBOM, image verification, a final execution manifest and a final authorization candidate. Build success authorized no container proof or Gate C2 execution. |
| 2026-11-30 final state | Gate C2 remained pending | No Owner message supplying `APPROVE_GATE_C2_TOPOLOGY_C_REMEDIATED_EXECUTION` bound to the final candidate and manifest was found. State remains `GATE_C2_EXECUTION_NOT_AUTHORIZED — PENDING_EXACT_OWNER_DECISION`. |

## Source provenance

- Exact Owner transcript: `/Users/tad/.codex/sessions/2026/11/27/rollout-2026-11-27T09-10-08-01a21a56-888c-7930-9d75-c65c3715dd62.jsonl`; explicit reauthorization event timestamp `2026-11-29T15:38:12.346Z` (`2026-11-30 00:38:12` Asia/Tokyo). The complete session collection is hashed in the consolidation checkpoint.
- Detached specimen: `/Users/tad/project/after_four_baseline_8156146`, preserved as binary patches and file archives under the consolidation checkpoint.
- Build evidence: `/Users/tad/.codex/evidence/after_four_pos_2a_b2_gate_c2_remediated_runner_build_8156146_20261130_91d3e7b5c2a8`.
- Evidence decision record SHA-256: `97cb0421caacca01830c5b4c8b1b4581870cf8289f92435c18defe562c362f6a`.
- Evidence manifest: `BUILD_EVIDENCE_MANIFEST.sha256` in the build-evidence directory.

## Immutable build and final-candidate identities

| Artifact | Identity |
|---|---|
| Authorized build candidate | `4cb22959d078b425fa4de3dec485970c8823f3025b9c68fc0379bf73c6932958` |
| Exact build specification | `3c387798f1e06e3247a9f3896d0e27e56128b119eef916bf1ea2d6c834cbde68` |
| Built runner image | `after-four-b2-topology-c-runner@sha256:51840070159d7b028ff26020879fd55a2a516f0729127e4c27b863899c57769f` |
| Runner SBOM | `0474782bbe6ce1a7ff20a75cb98d0e1bf013e07ae52635e7ca70aa08e9372bbb` |
| SBOM binding | `a3ca24fd3ecaf29fbfd27141cebbdaa2088fce06b0f5b70bff827c161c1d5aa4` |
| Final execution manifest | `440d1680c3f2f9b05897dcaa2e8f1c339d9650b5d487778e7ecf47b187ab249e` |
| Final authorization candidate | `7ac2065458148f58b0ea99810ac67b01cdbd64777b0a1c0529613674e0d1384a` |

## Preserved exception and exclusions

`OS_IMAGE_CVE_ANALYSIS: NOT_RUN_TOOL_UNAVAILABLE_ACCEPTED_EXCEPTION`

This was not a clean vulnerability result. The authorization did not include starting runner or PostgreSQL containers, creating proof networks/volumes/credentials, accessing a database, executing SQL/DDL/DML, running migrations or database tests, performing Gate C2, activating runtime behavior, deploying, or using production/shared infrastructure.

The successful build is complete and consumed its one-build authorization. Any future Gate C2 execution requires the exact later decision protocol in the final candidate; silence, readiness, the image's existence and this consolidation do not supply it.
