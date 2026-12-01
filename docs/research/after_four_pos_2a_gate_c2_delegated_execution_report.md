# AFTER FOUR POS-2A Gate C2 delegated execution report

**Document status:** ACTIVE

**Date:** 2026-12-01

**Branch:** `feat/pos-2a-gate-c2-delegated-authority`

**Pull request:** [#156](https://github.com/dtvip195/after_four/pull/156), target `development`, not merged

**Development baseline:** `e67e634290b493f9960025da7fc434d8cea1df4d`

**Final status:** `BLOCKED`

## Outcome

The delegated-authority contract, all seven decisions, and the five public seams were implemented and tested. A single-use Authorization B for Build 9 was validly issued and consumed. The exact authorized successor image built successfully and its repository digest is `after-four-b2-topology-c-successor@sha256:da62035ce0d7c327f9317e8b97a02fb64ab7d0be7144b079055341970a0b3bc0`.

Authorization C was not issued and Gate C2 was not executed. Three mandatory post-build controls failed: the fresh Docker network baseline changed, the actual scan exceeded the approved High threshold, and the v4 image-scan validator does not accept two shapes emitted by the actual Grype 0.121.3 scan. No suppression, VEX, exception, threshold reduction, or authority bypass was applied.

## Authority and decisions

The Owner instruction is hash-bound as `c804bb2f4cf8bdda62dc745f961b799d32a20190e389f6c6c52c027fb4c8cc69`; the delegation is `d975bf4c8884dbcf2bd8256f10c57b172f777dae7a472a8860ce186b590e607c`. This establishes repository-enforced delegated scope, not a digital signature, external identity proof, trusted timestamp, or globally authoritative replay registry.

The seven decisions in record `f4284402316d4fa477e6c65a292f9e2fef8e7214c3ce1f62947ccfd874500011` remain:

| Decision | Outcome | Build 9 consequence |
|---|---|---|
| 01 lifecycle | `APPROVE_LOCAL_ENFORCEABLE_LIFECYCLE` | Single-use B was issued and consumed in the local atomic ledger. |
| 02 PostgreSQL provenance | `REQUIRE_VERIFIED_UPSTREAM_PROVENANCE` | No runtime proof was permitted because C was not issued. |
| 03 runner custody | `ACCEPT_EXACT_DIGEST_WITH_FRESH_SUCCESSOR_EVIDENCE` | Exact historical base OCI bytes were used; historical custody was not rewritten. |
| 04 worktree fingerprint | `ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS` | Fresh pre/post fingerprints were byte-identical. |
| 05 Docker baseline | `ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS` | Fresh zero-delta precondition failed; default bridge identity changed. |
| 06 scan policy | `APPROVE_RECOMMENDED_SCAN_POLICY_WITH_PINNED_ASSETS_REQUIRED` | Actual result failed threshold and no-suppression requirements. |
| 07 Authorization B | `PROCEED_TO_SEPARATE_AUTHORIZATION_B_ISSUANCE` | Separate Build 9 B was issued and consumed; this did not imply C. |

The human Owner package v2 (`2604f3d315d9ad4b7a007eb6e5b0b0d38e77a2d3befcdf9602aebc4a4ea6298e`) and null template (`a293eee6be307e45afdadf50086ce514400bf6b452e79b4ad8426a1e27192447`) were not populated or altered.

## Five public seams

| Seam | Public API | Integration result |
|---|---|---|
| Delegated authority | `tools/gate_c2/bin/after-four-gate-c2-delegated-authority validate-delegation|validate-decisions|issue-b|consume-b|issue-c` | Versioned delegation, decision, issuance, expiry/revocation and local consumption validation is connected. |
| Authorization B | `tools/gate_c2/bin/validate-successor-build-decision BUILD_REQUEST EXPECTED_REQUEST_SHA256 BUILD_CONTEXT CORE_DECISION EXPECTED_CORE_SHA256 DELEGATED_AUTHORITY_DIRECTORY AUTHORIZATION_STATE VALIDATION_TIME EXPECTED_STATE` | Preserves the six-field core and requires the delegated envelope plus ledger state. |
| Image scan | `AfterFour::GateC2::HostControls::ImageScanContract.validate_complete!(evidence, ...)` and `tools/gate_c2/bin/validate-image-scan-evidence` | Connected to C issuance; actual Build 9 evidence was rejected, not normalized. |
| Authorization C | `after-four-gate-c2-delegated-authority issue-c CONFIG_JSON` and `ExecutionPackage#authorization(...)` | Requires exact candidate, manifest, scan, B, delegation, decisions and state. No C artifact was created. |
| Finalizer/host/runner | `finalize-successor-package CONFIG_JSON`; `after-four-gate-c2-host validate|run`; `after-four-gate-c2-runner validate-package|run-proof` | B is required by the finalizer; C is checked before host adapter construction and independently inside the runner. None was invoked past the failed post-build boundary. |

## Exact identities

| Artifact | SHA-256 / identity |
|---|---|
| Source commit | `0f883598b7cd969287cdf2971a7b4f9f89a97159` |
| Source manifest | `e38e741a2ede3c599d6df0eb17a1e6a8c0212804af67fc1b44993ad4f1d537c8` |
| Build context | `f5db73967156cad30f141dacc80c2f58a01db13844f03858df9ed02608616dea` |
| Dockerfile | `06a6c265393294611f729339093831380692b338b125f145174bff2ef4667ef5` |
| Build request | `dc2e0db565b7fc7ca7d9cf6d3daa7d3e417c439a8f322121db4e47b20a722179` |
| Authorization B core | `87e60ee758d24caf84ae5883dde233e4b6bbffed861dd7bac3579d82316345ae` |
| Authorization B envelope | `f564723084d6af6e1c7d41ccb4e91e083a54167f9abeccc72b6059815cb89d6c` |
| Consumed B state | `21ad5c85e75ec73797726df03077c909eecb0454863759319c69f56a012b7a3e` |
| Successor RepoDigest | `after-four-b2-topology-c-successor@sha256:da62035ce0d7c327f9317e8b97a02fb64ab7d0be7144b079055341970a0b3bc0` |
| Docker scan platform manifest | `sha256:53de57d0fc9fe610ec95702cac87c55d515a7d26ed0c3faf58613fd1a5e8c7c0` |
| BuildKit OCI platform manifest | `sha256:b9d476c28b86fca349b58fa9226457b18aa38a11fd77ded1805cf2faa2c96d6b` |
| Build log | `ed55e879b5da852ff6d892b505881e01708c072f86e8793d90407b53d5bbe595` |
| Syft JSON | `ed41eef190d2efe7ee509438a912aa275ce677d0cf9ddcd3ac4dbe999b1e6005` |
| SPDX JSON | `ea345aa71988e2d8ac80089a508fd2cfe91fa63467cf356ec1b1ae92b9af17eb` |
| Strict Grype JSON | `37142ceaec3ee3601cf8a4185a81c8c078ce6ff58e49c39d57c86a4f525bdc74` |
| Installed Grype DB bytes | `3c6fe5266dd0b5da2544033d880a7d53bc9354cdb9570d30a4fc92fe21ef0083` |

`--network=none` restricted Dockerfile `RUN` networking but did not prevent BuildKit from resolving `docker/dockerfile:1.7` and `docker/buildkit-syft-scanner:stable-1`. The log therefore does not support a claim that every build frontend/scanner input was immutable or offline.

## Verification and failures

| Command/check | Exit | Result |
|---|---:|---|
| delegated `validate-delegation` | 0 | `DELEGATION_VALID` |
| delegated `validate-decisions` | 0 | 7 decisions valid |
| `validate-successor-build-decision ... CONSUMED` | 0 | Exact Build 9 B valid and consumed |
| authorized `docker buildx build ... --network=none --provenance=true --sbom=true` | 0 | Image built and loaded |
| byte comparison of fresh worktree fingerprints | 0 | Same SHA-256 `08ba08…` |
| `verify-docker-network-baseline PRE POST` | 20 | `DOCKER_NETWORK_BASELINE_CHANGED`; bridge `20f630…` became `aad150…` |
| Syft 1.57.2 dual JSON/SPDX generation | 0 | 619 Syft artifacts; SPDX 2.3 emitted |
| Grype 0.121.3 strict scan | 0 | 3,445 matches; one nonempty `ignoredMatches` item retained |
| independent `HIGH` threshold check | 20 | 658 High + 91 Critical = 749 blocking matches |
| `validate-image-scan-evidence ...` | 20 | `IMAGE_SCAN_REPORT_INVALID` before later suppression/threshold rejection |
| official SPDX v2.3 schema with `jsonschema` 4.25.1 | 0 | 0 schema errors |
| canonical evidence validator | 0 | 21 JSON files, 46 inventory hashes, exact B/C bindings, null human package/template and seven delegated decisions validated |
| Gate C2 pure contract suite, seed 12345 | 0 | 85 runs, 459 assertions, 0 failures/errors/skips |
| host-control suite, seed 12345 | 0 | 14 runs, 122 assertions, 0 failures/errors/skips |
| historical assessment regression, seed 12345 | 0 | 5 runs, 20 assertions, 0 failures/errors/skips |
| Owner null-record suite, seed 12345 | 0 | 13 runs, 96 assertions, 0 failures/errors/skips |
| ACTIVE stale-identity audit | 0 | 116 ACTIVE documents, 68 superseded identities, 0 unclassified references |
| `git diff --check` | 0 | No whitespace errors |

The strict Grype invocation enabled upstream-kernel-header matching to avoid Grype's default kernel-header ignore rules, enabled matcher-suppression reporting, used no user ignore/VEX document, and retained all actual results. Grype still emitted one matcher-suppressed Critical finding (`CVE-2023-45853`) and 749 unsuppressed High/Critical matches. The approved no-suppression and High threshold therefore both fail.

The actual Grype report also retained Syft's image source as `source.type=image` with an object `target`, while v4 requires `source.type=sbom-file` and a string target. With explicit upstream-kernel-header matching, Grype serialized `ignore` as `null`, while v4 requires `[]`. This is a real contract gap; it is not used to excuse the independent finding threshold or network failures.

The complete raw local evidence remains under the Build 9 disposable evidence root recorded during execution; the repository stores the compact hash manifest rather than the 1.1 GB OCI archive and large scanner outputs.

The repository-wide documentation verifier exits 1 only for the same three pre-existing lifecycle findings: the exception-closure report, post-merge revalidation report and provenance/CVE research lack `Document status`. The new execution report has one valid `ACTIVE` declaration and no missing local link or anchor. Those historical/canonical evidence files were not rewritten as incidental cleanup.

## Gate result

Candidate finalization was not performed because its inputs were not acceptable. Authorization C is `NOT_ISSUED`. Conditions C01–C15 are all `NOT_EXECUTED`; none is `PASS`, `FAIL`, or skipped-as-pass. No database, proof network, proof volume, runtime credential, or Gate proof was created.

The smallest valid next step is a newly bound remediation cycle that (1) makes the approved network-delta control reliable without weakening it, (2) patches the image/base packages until the exact scan meets the High threshold with no ignored match, (3) aligns the v4 validator with genuine Grype 0.121.3 output without hiding suppression, and (4) immutably binds the BuildKit frontend/SBOM scanner inputs. Those source changes require new source/manifest/context/request identities and a new single-use Authorization B; Build 9 authorization cannot be replayed.

`BLOCKED`
