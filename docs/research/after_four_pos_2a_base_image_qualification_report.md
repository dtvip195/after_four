# AFTER FOUR POS-2A — Base Image Qualification Report

**Document status:** ACTIVE

Qualification result: `NOT_QUALIFIED`
Scope: `BASE IMAGE QUALIFICATION ONLY`
Date: `2026-12-01`
Post-merge checkpoint: `92a639acac5cb13ef61d093f0ced3e1b4389fcfb`
Feature branch: `feat/pos-2a-base-image-qualification`

## Decision

No evaluated base image qualifies. Five supported, immutable `linux/arm64` Ruby 3.4.13 candidates were resolved, pulled, SBOMed and scanned in one pinned cohort. Every scanned candidate contains prohibited High or Critical findings. A sixth candidate, Docker Hardened Images Ruby 3.4.13, is `BLOCKED_INSUFFICIENT_EVIDENCE` because its registry requires authentication and no immutable manifest, SBOM or raw scan could be independently obtained.

This result does not authorize a Build 10 request, Authorization B, Authorization C, a successor build or Gate C2. Build 9 remains `BUILD_SUCCEEDED_POST_BUILD_VERIFICATION_FAILED_AUTHORIZATION_C_NOT_ISSUED_GATE_NOT_EXECUTED`; Cycle 10 remains `BLOCKED_BEFORE_AUTHORIZATION_B_ZERO_HIGH_CRITICAL_UNMET`.

## Post-merge integrity

Local `development` and `origin/development` both resolved to `92a639acac5cb13ef61d093f0ced3e1b4389fcfb` after fetch. PR #156 merge `9d50d9c10e350d4487d71115b99dda70a3b152eb` and feature tip `45979c706266a556d291d73cfd57a1771f884f05` are ancestors. PR #157 merge/checkpoint `92a639acac5cb13ef61d093f0ced3e1b4389fcfb` and feature tip `8a8954971c0acee04b2d8a42cff7181ff8f30185` are ancestors. The index and worktree were clean before the qualification branch was created.

The canonical validator passed. Delegation bytes still hash to `d975bf4c8884dbcf2bd8256f10c57b172f777dae7a472a8860ce186b590e607c`; the delegated decision record still hashes to `f4284402316d4fa477e6c65a292f9e2fef8e7214c3ce1f62947ccfd874500011`.

## Qualification cohort

| Control | Exact value |
|---|---|
| Platform | `linux/arm64` |
| Severity policy | Fail closed at `HIGH`; qualification requires 0 High and 0 Critical |
| Grype | `0.121.3`; binary SHA-256 `13904166719c73277fe6b1ebc2636063627b802302787f5831ad4a545a9b93ab` |
| Syft | `1.57.2`; binary SHA-256 `a55d46242c69903c31c10fdceb4579a9f712280b6994001949f8ef634558a99f` |
| Grype DB | `sha256:3c6fe5266dd0b5da2544033d880a7d53bc9354cdb9570d30a4fc92fe21ef0083`; schema `v6.1.10`; built `2026-11-30T06:29:54Z` |
| DB freshness | Maximum 432000 seconds; status valid; DB hash identical before and after scans |
| Grype config | [`grype-qualification-config.yaml`](pos-2a-base-image-qualification/grype-qualification-config.yaml), SHA-256 `d02c80e0473e778a28c2fb74b97afe3cb45c27628e157590d0298cbf6dc7b06e` |
| Syft config | [`syft-qualification-config.yaml`](pos-2a-base-image-qualification/syft-qualification-config.yaml), SHA-256 `d1501a1bfb4f529ca8c62efc4cabdda7ea306e6fe63be9562245b571d60f1d55` |
| Evidence contract | `after-four-gate-c2-image-scan-evidence-v4` through `tools/gate_c2/bin/validate-image-scan-evidence` |
| SBOM formats | Syft JSON and SPDX JSON 2.3 |
| Network statement | Online registry resolution, pull and registry-source SBOM generation; vulnerability matching used the pinned offline DB |

The Grype configuration exposes matcher suppressions, disables only-fixed and only-not-fixed filtering, selects no ignore states, has an empty ignore list and no VEX inputs. `match-upstream-kernel-headers: true` prevents Grype 0.121.3 from adding its four default kernel-header ignore rules. No finding was removed to improve a result.

Registry-source SBOM generation was explicit. This matters because a daemon source can reconstruct a Docker-schema manifest with a digest different from the registry platform manifest. Each published Syft SBOM instead binds `repoDigests`, `manifestDigest`, OS and architecture to the exact immutable registry candidate.

## Candidate comparison

| Candidate | Immutable index / arm64 digest | Distribution support | High | Critical | Ignored H/C | Contract result | Classification |
|---|---|---|---:|---:|---:|---|---|
| Ruby Alpine 3.23 | `241d398f…95af` / `c0f9ce9f…123a` | Alpine 3.23 main/community through `2027-11-01` | 18 | 0 | 0 | `IMAGE_SCAN_REPORT_INVALID` | `NOT_QUALIFIED` |
| Ruby Alpine 3.24 | `6da3ea1a…95e7` / `22089ffc…e557` | Alpine 3.24 main/community through `2028-06-01` | 10 | 0 | 0 | `IMAGE_SCAN_REPORT_INVALID` | `NOT_QUALIFIED` |
| Ruby slim-bookworm | `b9ca1b2b…81bb` / `c8081a1a…775d` | Debian 12 arm64 LTS through `2028-06-30` | 58 | 2 | 1 Critical | `IMAGE_SCAN_SUPPRESSIONS_UNSUPPORTED` | `NOT_QUALIFIED` |
| Ruby slim-trixie | `d1495ff8…3130` / `b71c7696…8361` | Debian 13 stable/LTS through `2030-06-30` | 81 | 0 | 0 | `IMAGE_SCAN_THRESHOLD_EXCEEDED` | `NOT_QUALIFIED` |
| SUSE BCI Ruby 3.4 | `e708c49e…e88e` / `bdd39abb…da14` | SUSE L3 through `2028-03-31` | 109 | 0 | 0 | `IMAGE_SCAN_THRESHOLD_EXCEEDED` | `NOT_QUALIFIED` |
| Docker Hardened Ruby 3.4.13 | not independently resolved | Publisher catalog reports active Ruby 3.4 support | — | — | — | registry `401 Unauthorized` | `BLOCKED_INSUFFICIENT_EVIDENCE` |

All matched High/Critical findings in the five scanned candidates are OS-package types (`apk`, `deb` or `rpm`); application/gem High/Critical count is zero. This classification does not make the OS findings acceptable.

## Vulnerability diagnosis

The two Alpine candidates fail on OpenSSL packages. Alpine 3.23 contains 18 High matches across `libcrypto3` and `libssl3`; eight matches report `3.5.9-r1` as a fixed package version, while ten have an unknown fix state. Alpine 3.24 already contains `3.5.9-r1` but still has ten High matches across the same packages with no fixed version reported by this DB. A supported package update therefore does not establish zero findings for either immutable candidate.

The Alpine raw reports also contain three Medium BusyBox-family matches whose Grype fix-state string is empty. The v4 contract rejects that non-enumerated value as `IMAGE_SCAN_REPORT_INVALID`. The evidence was not rewritten and the contract was not relaxed. Both candidates are nevertheless definitively `NOT_QUALIFIED` because their independently counted High findings are nonzero.

Debian bookworm has 58 High and two Critical matches. The matched Critical `CVE-2026-5450` affects `libc-bin` and `libc6` at `2.36-9+deb12u14`, with `wont-fix` and no fixed version. With matcher suppressions exposed, Grype also emits an ignored Critical `CVE-2023-45853` for `zlib1g` `1:1.2.13.dfsg-1`; the no-suppression contract correctly fails closed. Debian trixie's 81 High matches all report `wont-fix` and no fixed version in the pinned DB.

SUSE BCI has 109 High matches across its RPM inventory, all reported `not-fixed` with no fixed version. The image's publisher labels establish Ruby 3.4.13, release status, L3 support and its support-until date, but those facts cannot override the raw scanner result.

Every High/Critical match is retained with package name, installed version, fixed versions, ID, severity, package type, match type and base-image origin in the candidate `*.high-critical-findings.json` files. Raw reports remain authoritative for the full scanner record.

## Support, maintenance and provenance

- The [Docker Official Ruby image](https://hub.docker.com/_/ruby/) publishes the evaluated Ruby 3.4.13 variants; OCI annotations bind each platform manifest to Docker Library Ruby source revision `5987de907860fc09fa7161c88276e0744babf8c6`.
- [Alpine's release lifecycle](https://www.alpinelinux.org/releases/) lists the 3.23 and 3.24 maintenance windows.
- [Debian's release lifecycle](https://www.debian.org/releases/) lists trixie as stable and bookworm as oldstable/LTS; arm64 is included in [Bookworm LTS](https://www.debian.org/News/2026/20260712).
- The [SUSE BCI Ruby 3.4 registry record](https://registry.suse.com/repositories/bci-ruby-34) and [SUSE container guide](https://documentation.suse.com/container/all/html/Container-guide/index.html) document publisher maintenance and update practices.
- [Docker Hardened Images Ruby](https://hub.docker.com/hardened-images/catalog/dhi/ruby) could not be evaluated without registry access. Catalog claims and publisher VEX were not substituted for raw evidence.

Digest resolution, official registry location and OCI source metadata were independently checked. No cryptographic publisher signature was verified for the five scanned candidates. The report therefore makes no signature, trusted-custody or attested-publisher claim. Hash-binding this work to Owner instructions likewise does not prove a digital signature, trusted timestamp or independently authenticated identity.

Chainguard's public Ruby `latest` was Ruby 4.0 and the tested 3.4/3.4.13 tags were unavailable. Red Hat UBI Ruby 3.4 repository candidates were unavailable. AWS Lambda Ruby 3.4 was excluded before scanning because its Lambda-specific entrypoint/runtime contract is not a drop-in base for the existing Rails server. These exclusions are routing decisions, not qualification results.

## Evidence and reproducibility

- Machine manifest: [`candidate-evidence-manifest.json`](pos-2a-base-image-qualification/candidate-evidence-manifest.json)
- Commands and exit codes: [`commands-and-results.md`](pos-2a-base-image-qualification/commands-and-results.md)
- DB status: [`grype-db-status.json`](pos-2a-base-image-qualification/grype-db-status.json)
- Raw reports, Syft SBOMs, SPDX SBOMs, v4 evidence, canonical scan configurations and normalized High/Critical details: [`candidates/`](pos-2a-base-image-qualification/candidates/)
- Hash inventory: [`hash-inventory.sha256`](pos-2a-base-image-qualification/hash-inventory.sha256)

Docker `29.8.0`, Docker Desktop `4.91.0 (239619)`, Buildx `0.37.0` and an arm64 daemon were used for manifest resolution, pulls and inspection. No container, network or volume was created. Exact pulled images were left in the shared daemon; no destructive cleanup was performed.

The TDD skill was applied by preserving the already-confirmed public image-scan seam and running its existing positive and fail-closed regression suite before evidence production. No production or qualification-tool code changed, so no new test seam or speculative wrapper was introduced. The real candidate reports exercised immutable digest/platform binding, scanner and DB identity, SBOM/report hashes, omitted ignored-match handling, nonempty ignored-match rejection and High/Critical threshold rejection.

## Smallest valid next step

Wait for or identify a newly published, supported, immutable Ruby 3.4.13 base digest containing publisher security updates, then repeat the complete registry-bound qualification with the same fail-closed policy and a fresh pinned DB. If Docker Hardened Images is to be considered, provide authorized registry access and evaluate its exact bytes with Syft/Grype; publisher dashboard or VEX claims alone remain insufficient.

Do not lower severity, ignore findings, add VEX, reuse Build 9 authorization, create Build 10 or execute Gate C2.
