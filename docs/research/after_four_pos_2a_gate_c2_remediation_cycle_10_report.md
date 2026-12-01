# AFTER FOUR POS-2A — Gate C2 remediation cycle 10 report

**Document status:** ACTIVE

**Final classification:** `BLOCKED`

**Date:** 2026-12-01

**Development baseline:** `e67e634290b493f9960025da7fc434d8cea1df4d`

**Remediation branch:** `feat/pos-2a-gate-c2-build-10-remediation`

**Implementation commit:** `ac6fd0b67a80a096edd66bd9a78bb7986ca12e27`

**PR:** [#157](https://github.com/dtvip195/after_four/pull/157), target `development`; never merge autonomously.

This report records Cycle 10 investigation and repository remediation. It is not Authorization B or C. No Build 10 request, authorization, image, candidate or execution manifest was created. No Gate container, database or proof action ran. Build 9 remains immutable historical evidence with exact status `BUILD_SUCCEEDED_POST_BUILD_VERIFICATION_FAILED_AUTHORIZATION_C_NOT_ISSUED_GATE_NOT_EXECUTED`.

## 1. Baseline and branch

The read-only checkpoint matched the reported state before any edit:

- repository: verified `<REPOSITORY_ROOT>` worktree;
- local and remote `development`: `e67e634290b493f9960025da7fc434d8cea1df4d`;
- prior feature and PR #156 head: `45979c706266a556d291d73cfd57a1771f884f05`;
- PR #156: [OPEN](https://github.com/dtvip195/after_four/pull/156), target `development`, merge state `UNSTABLE`;
- working tree and index: clean;
- new branch was created from exact `development`, then fast-forwarded to the unchanged PR #156 head because Cycle 10 depends on that unmerged delegated-authority implementation. PR #156 was not modified.

PR #156 checks were re-read: frontend succeeds; documentation and backend fail. The documentation failures are the three inherited lifecycle findings already present on the baseline. The backend failure is inherited `db:schema:dump` normalization of `structure.sql`; PR #156 changes no backend file. Cycle 10 does not edit `backend/structure.sql` or any backend/production code.

## 2. Root-cause analysis

### 2.1 Image vulnerabilities

The exact Build 9 Grype report SHA-256 is `37142ceaec3ee3601cf8a4185a81c8c078ce6ff58e49c39d57c86a4f525bdc74`. With Grype `0.121.3`, binary SHA-256 `13904166719c73277fe6b1ebc2636063627b802302787f5831ad4a545a9b93ab`, and database built `2026-11-30T06:29:54Z`, it contains:

| Classification | Exact result |
|---|---:|
| High | 658 |
| Critical | 91 |
| High + Critical | 749 |
| Unique High/Critical CVEs | 408 |
| Ignored/matcher-suppressed Critical | 1 (`CVE-2023-45853`) |
| Fixed / not-fixed / wont-fix | 12 / 441 / 296 |
| Package type | 749 `deb`; zero application-Gem High/Critical |

All 749 have the primary dpkg evidence layer `sha256:5c4c041f8ca30cdf6d078832e903f5bd1205cd435d8961e3438086a4a3480703`. The largest group is `linux-libc-dev` `6.1.192-2`: 241 High and 34 Critical. Curl/libcurl and OpenEXR package families each contribute repeated package-level matches. The report does not establish direct-versus-transitive business reachability or runtime exploitability; no such claim is invented.

Scanning the exact official full Ruby base reproduces the same 658 High and 91 Critical. Supported alternatives were inspected by immutable index and `linux/arm64` manifest and scanned with the same Syft `1.57.2`, Grype `0.121.3` and database:

| Base | Index digest | arm64 manifest | High | Critical |
|---|---|---|---:|---:|
| `ruby:3.4.13` | `sha256:9d047dfb...e0afba` | `sha256:b2cc7e13...ff154` | 658 | 91 |
| `ruby:3.4.13-slim-bookworm` | `sha256:b9ca1b2b...e581bb` | `sha256:c8081a1a...2f775d` | 58 | 2 |
| `ruby:3.4.13-alpine3.23` | `sha256:241d398f...c795af` | `sha256:c0f9ce9f...73123a` | 18 | 0 |
| `ruby:3.4.13-alpine3.24` | `sha256:6da3ea1a...a195e7` | `sha256:22089ffc...0e557` | 10 | 0 |
| `ghcr.io/ruby/ruby:3.4-noble` | `sha256:3fee2043...25239c` | `sha256:73b9439e...272ef` | 317 | 18 |

The best measured base, Alpine 3.24, still has five unique High CVEs duplicated across `libcrypto3` and `libssl3` `3.5.9-r1`, with scanner fix state `unknown`. No measured supported standard base satisfies the delegated zero-High/Critical policy. No suppression, VEX, exception or policy weakening was introduced. This is the hard pre-Authorization-B blocker.

### 2.2 Grype 0.121.3 contract

Build 9 did not fail because its raw JSON was malformed. The V4 validator assumed an older shape:

- actual Grype `0.121.3` image reports use `source.type = image` and copy the Syft image metadata object into `source.target`;
- an unset ignore list can be JSON `null`;
- an empty `ignoredMatches` can be omitted by `omitempty`, while an explicit empty array and a nonempty array are materially different;
- Build 9 has one actual nonempty ignored match.

The remediated contract supports only version `0.121.3`, requires the image target to equal the exact Syft source metadata, classifies omitted versus explicit-empty versus nonempty ignored matches, rejects malformed/wrong types and unsupported versions, and never accepts a nonempty ignored list. The old exact Build 9 command now reaches the correct policy result: exit `20`, `IMAGE_SCAN_SUPPRESSIONS_UNSUPPORTED`, instead of the misleading `IMAGE_SCAN_REPORT_INVALID`.

Regression fixtures record the actual pinned empty-directory output and exact Build 9 nonclean output projections, plus an explicitly labelled derived clean image-contract case. The actual clean-directory output itself contains four default matcher-ignore rules and is correctly not presented as candidate PASS evidence.

### 2.3 BuildKit and scanner identities

Build 9 was not offline. `--network=none` constrained Dockerfile `RUN`, but the build log resolved mutable `docker/dockerfile:1.7` and `docker/buildkit-syft-scanner:stable-1` references. Cycle 10 adds a versioned v2 build-request contract with:

- frontend index `docker/dockerfile:1.7@sha256:a57df69d0ea827fb7266491f2813635de6f17269be881f696fbfdf2d83dda33e`;
- frontend arm64 manifest `sha256:c8678869a83fab70232869ba24acc1c0be661f4d65135c0eeacb6a8e78420fdd`;
- SBOM scanner index `docker/buildkit-syft-scanner@sha256:873a7458c3c8ac8e32c7b796c10e1600b07b963d2aa000a72a2d97aaaa2d6315`;
- scanner arm64 manifest `sha256:eecdb89c2cd84b80868ea748063edb7225576994dbeac439c6b831092eeb4bff`;
- scanner module `v1.12.1`, embedded Syft `v1.51.0`, external Syft `1.57.2` and Grype `0.121.3` with exact executable hashes;
- canonical captured Docker/buildx/BuildKit/builder bytes, required by both B issuance and the independent public B validator.

The captured toolchain artifact SHA-256 is `9eed5aa8edc6a1bcb10de94100959fc192d82617c35d3ba061590fedcaf8e976`: Docker client/server `29.8.0`, Docker Desktop `4.91.0 (239619)`, buildx `0.37.0`, selected `desktop-linux` Docker driver and BuildKit `v0.33.0`. Buildx `0.37.0` emitted an identical current-builder row twice; the capture deduplicates only identical parsed rows and still rejects multiple distinct current builders.

These digests prove exact content identity. No signer, publisher trust root, signature or upstream provenance was verified or claimed.

### 2.4 Docker network zero-delta

Build 9 replaced the default bridge between the exact snapshots:

- before ID `20f6303ba15bcefbabf36ee1a32b47b87bdd10a4b637fe188e2a5706aa69a6ed`, created `2026-12-01T04:11:44.9474595Z`;
- after ID `aad150c527bbc19cc1170a616fcb5590a00f6dff419ff7a62cca0ad932564621`, created `2026-12-01T04:27:21.530212708Z`.

Builder activity and the replacement are temporally close, but retained daemon events do not prove the actor or cause. The finding remains `UNEXPLAINED`. Cycle 10 classifies daemon identity, added, deleted, replaced and configuration changes, checks unique IDs/names, and emits stable canonical before/after hashes. Revalidating Build 9 exits `20` with `NETWORK_REPLACED`, `bridge`, attribution `UNEXPLAINED`, before hash `eccc39747e65c7642e872a0f0f24c2030c39d6db30248c29ed1e5c1e197aa68e` and after hash `99f643880215951321a7bf37f00f249ed9b114b1cec38ec78042f84fdbdf15bb`.

No network was excluded, deleted, recreated or reconfigured to force equality.

## 3. Decisions and authority

Delegation SHA-256 remains `d975bf4c8884dbcf2bd8256f10c57b172f777dae7a472a8860ce186b590e607c`; delegated decision record SHA-256 remains `f4284402316d4fa477e6c65a292f9e2fef8e7214c3ce1f62947ccfd874500011`.

| Decision | Cycle 10 reassessment |
|---|---|
| 01 `ACCEPT_WITH_RECORDED_LIMITATION` | Local lifecycle/ledger limitation unchanged. |
| 02 `ACCEPT_UNVERIFIED_PROVENANCE_EXCEPTION` | Unchanged; no new signature/trust-root claim. |
| 03 `ACCEPT_HISTORICAL_CUSTODY_EXCEPTION` | Historical lineage only; not broadened. |
| 04 `ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS` | Fresh exact worktree control still mandatory. |
| 05 `ACCEPT_HISTORICAL_LIMITATION_WITH_FRESH_CONTROLS` | Fresh zero-unexplained-network-delta still mandatory. |
| 06 `APPROVE_RECOMMENDED_SCAN_POLICY_WITH_PINNED_ASSETS_REQUIRED` | Not satisfied: every measured supported base has High/Critical findings. |
| 07 `PROCEED_TO_SEPARATE_AUTHORIZATION_B_ISSUANCE` | Consumed for Build 9; not authorization for Build 10. |

The Owner package v2 and null template are unchanged. All seven human Owner decisions remain null. The delegation is hash-bound, not digitally signed; the local clock is unattested and the ledger is not a global replay registry. No Owner identity, signature, timestamp or independent verification was fabricated.

## 4. Files changed

The implementation commit changes only `tools/gate_c2/`:

- strict Grype `0.121.3` report compatibility and actual-output regression fixtures;
- canonical network delta classification and detailed fail-closed output;
- digest-pinned Dockerfile frontend and SBOM generator;
- v2 request/package binding for frontend, scanner, selected manifests, Syft/Grype and canonical builder identity;
- `capture-build-toolchain-identity` and tests;
- public B issuance/validation paths require the v2 toolchain artifact while preserving historical v1 validation;
- active tool README corrected to the post-Build-9 state.

Documentation/evidence changes update only the active execution specification, the Cycle 10 report/manifest/toolchain artifact and the canonical artifact inventory. Build 9 raw/history files, delegated records, Owner package/template, build source logic and all production code are unchanged.

There is no dependency version change in application or production code. Changing to a measured base with remaining High findings would not satisfy policy, so no base migration was committed.

## 5. Verification and exact exit codes

| Command | Exit | Result |
|---|---:|---|
| `ruby -Itools/gate_c2/host_controls/lib -Itools/gate_c2/host_controls/test -e 'Dir["tools/gate_c2/host_controls/test/**/*_test.rb"].sort.each { |file| require File.expand_path(file) }'` | 0 | 17 runs, 144 assertions, 0 failures/errors/skips |
| `ruby -Itools/gate_c2/lib -Itools/gate_c2/test -e 'Dir["tools/gate_c2/test/**/*_test.rb"].sort.each { |file| require File.expand_path(file) }'` | 0 | 88 runs, 485 assertions, 0 failures/errors/skips |
| `tools/gate_c2/bin/validate-image-scan-evidence ...exact Build 9 paths and identities...` | 20 | `IMAGE_SCAN_SUPPRESSIONS_UNSUPPORTED` — expected policy rejection |
| `tools/gate_c2/bin/verify-docker-network-baseline <Build9-pre.json> <Build9-post.json>` | 20 | `NETWORK_REPLACED`, bridge, `UNEXPLAINED` — expected zero-delta rejection |
| `tools/gate_c2/bin/capture-build-toolchain-identity` | 0 | Canonical exact Docker/buildx/BuildKit identity captured |
| `docker image inspect after-four-b2-topology-c-successor:gate-c2-successor-build-10` | 1 | Expected `No such image`; confirms no local Build 10 image tag |
| `ruby docs/research/pos-2a-gate-c2-successor/validate-canonical-evidence.rb` | 0 | Final inventory and canonical B/C/Owner/delegated bindings pass |
| `ruby script/verify_documentation.rb` | 1 | Only the three inherited missing-`Document status` findings remain: exception-closure, post-merge-revalidation and provenance/CVE research reports; the new/modified documents add no lifecycle failure |
| ACTIVE stale-identity audit over `docs/**/*.md` | 0 | 117 ACTIVE documents, 68 superseded identities, zero unclassified stale ACTIVE reference |
| Relative-link check for both modified Markdown documents | 0 | Two files checked, zero missing target |
| `git diff --check` | 0 | No whitespace error |

Read-only image inspection and scanning used exact digest-selected sources. It did not build or pull a Build 10 image into the Docker image store. No Docker container, network, volume or database was created for Cycle 10.

Application/database tests were not run because this remediation changes only proof tooling and documentation, and the mandate prohibits Gate/database execution. Docker-backed Gate integration tests were not run. No unit/static result is represented as C01–C15 evidence.

## 6. Build 10, Authorization C and Gate status

| Artifact/action | Status |
|---|---|
| Fresh source/manifest/context | Not frozen; null |
| Build 10 request | Not created; null |
| Authorization B core/envelope/consumed state | Not created or issued; null |
| Build 10 image/log/SBOM/scan evidence | Not built; null |
| Candidate/execution manifest | Not finalized; null |
| Authorization C | Not issued; null |
| Gate C2 C01–C15 | `NOT_EXECUTED` |
| Cleanup | Not applicable; no Cycle 10 execution resources were created |

## 7. Final classification

`BLOCKED`

The prerequisite unavailable is a supported digest-pinned base/remediation that measures zero High and zero Critical under the same pinned scanner, database and no-suppression policy. Because Decision 06 is unsatisfied, issuing B or building merely to obtain a new result would cross the approved security boundary.

The smallest valid next step is to obtain or construct a supported, reproducible base that measures zero High/Critical with the same pinned Grype/database/policy. Then freeze a fresh source commit, source manifest, context, toolchain identity, v2 Build 10 request, delegated decision binding and Authorization B; independently validate B before any build.

Machine-readable evidence is [`build-10-remediation-evidence.json`](pos-2a-gate-c2-successor/build-10-remediation-evidence.json). The captured builder bytes are [`build-10-remediation-toolchain-identity.json`](pos-2a-gate-c2-successor/build-10-remediation-toolchain-identity.json).
