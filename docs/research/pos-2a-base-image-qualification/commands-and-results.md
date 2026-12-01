# POS-2A Base Image Qualification — Commands and Results

**Document status:** ACTIVE

Evidence result: `NOT_QUALIFIED`
Execution date: `2026-12-01`
All commands ran from the repository root unless an absolute path is shown.

## Post-merge checkpoint

| Command | Exit | Result |
|---|---:|---|
| `pwd` | 0 | Repository root was `/Users/tad/project/after_four`. |
| `git fetch origin --prune` | 0 | Remote refs refreshed without changing the worktree. |
| `git rev-parse development` | 0 | `92a639acac5cb13ef61d093f0ced3e1b4389fcfb` |
| `git rev-parse origin/development` | 0 | `92a639acac5cb13ef61d093f0ced3e1b4389fcfb` |
| `git merge-base --is-ancestor 9d50d9c10e350d4487d71115b99dda70a3b152eb development` | 0 | PR #156 merge commit is an ancestor. |
| `git merge-base --is-ancestor 45979c706266a556d291d73cfd57a1771f884f05 development` | 0 | PR #156 feature tip is an ancestor. |
| `git merge-base --is-ancestor 92a639acac5cb13ef61d093f0ced3e1b4389fcfb development` | 0 | PR #157 merge commit is the checkpoint. |
| `git merge-base --is-ancestor 8a8954971c0acee04b2d8a42cff7181ff8f30185 development` | 0 | PR #157 feature tip is an ancestor. |
| `git status --porcelain=v2 --branch` | 0 | Clean `development` before branch creation. |
| `git switch -c feat/pos-2a-base-image-qualification 92a639acac5cb13ef61d093f0ced3e1b4389fcfb` | 0 | Qualification branch created from the exact checkpoint. |

## Existing integration verification

| Command | Exit | Result |
|---|---:|---|
| `ruby -Itools/gate_c2/lib -Itools/gate_c2/test -e 'Dir["tools/gate_c2/test/**/*_test.rb"].sort.each { \|file\| require File.expand_path(file) }'` | 0 | 88 runs, 485 assertions, 0 failures, 0 errors, 0 skips. |
| `ruby -Itools/gate_c2/host_controls/lib -Itools/gate_c2/host_controls/test -e 'Dir["tools/gate_c2/host_controls/test/**/*_test.rb"].sort.each { \|file\| require File.expand_path(file) }'` | 0 | 17 runs, 144 assertions, 0 failures, 0 errors, 0 skips. |
| `ruby docs/research/pos-2a-gate-c2-successor/validate-canonical-evidence.rb` | 0 | Canonical successor evidence validation passed. |

The Docker-backed Gate C2 integration mode was not enabled because this work did not authorize Gate C2, a successor build, or disposable database proof execution.

## Tool and database identity

| Command | Exit | Result |
|---|---:|---|
| `/private/tmp/after-four-gate-c2-build9-execution.S1ks1x/grype-tool/grype version` | 0 | Grype `0.121.3`; binary SHA-256 `13904166719c73277fe6b1ebc2636063627b802302787f5831ad4a545a9b93ab`. |
| `/private/tmp/after-four-gate-c2-build9-execution.S1ks1x/syft-tool/syft version` | 0 | Syft `1.57.2`; binary SHA-256 `a55d46242c69903c31c10fdceb4579a9f712280b6994001949f8ef634558a99f`. |
| `/private/tmp/after-four-gate-c2-build9-execution.S1ks1x/grype-tool/grype config -c docs/research/pos-2a-base-image-qualification/grype-qualification-config.yaml --load` | 0 | Effective no-ignore/no-VEX config loaded. |
| `shasum -a 256 /private/tmp/after-four-gate-c2-build9-execution.S1ks1x/grype-db/6/vulnerability.db` | 0 | `3c6fe5266dd0b5da2544033d880a7d53bc9354cdb9570d30a4fc92fe21ef0083` before and after the cohort. |
| `shasum -a 256 docs/research/pos-2a-base-image-qualification/grype-db-status.json` | 0 | `0a37b87b9cb39f4a993e8a6411e870e0d72dde49ce02d4392ae3dd276649539c` |

The Grype environment was identical for every final scan:

```text
GRYPE_DB_CACHE_DIR=/private/tmp/after-four-gate-c2-build9-execution.S1ks1x/grype-db
GRYPE_DB_AUTO_UPDATE=false
GRYPE_DB_VALIDATE_BY_HASH_ON_START=true
GRYPE_DB_VALIDATE_AGE=true
GRYPE_DB_MAX_ALLOWED_BUILT_AGE=120h
GRYPE_CHECK_FOR_APP_UPDATE=false
```

`grype-qualification-config.yaml` explicitly sets `include-matcher-suppressions: true`, `match-upstream-kernel-headers: true`, `ignore: []`, no only-fixed/not-fixed filtering, an empty ignore-state selection, and no VEX. Enabling upstream kernel-header matching prevents Grype 0.121.3 from internally appending its four default kernel-header ignore rules; it is the conservative no-suppression setting.

## Immutable resolution and pull

| Candidate command | Exit | Immutable result |
|---|---:|---|
| `docker buildx imagetools inspect ruby:3.4.13-alpine3.23` | 0 | Index `sha256:241d398fb11457e766207d0ccbcd1577e59d57405c37a622bf4f12ca5ec795af`; arm64 `sha256:c0f9ce9ffde4eeab750c17761d3f33d02d1759a8b1ee383ed51da6deeb73123a`. |
| `docker buildx imagetools inspect ruby:3.4.13-alpine3.24` | 0 | Index `sha256:6da3ea1a535eac195b4c4c34007936dda0a3c97468199c28c599e265baa195e7`; arm64 `sha256:22089ffc84fe512dad018072f66cf9ada97ef2657815acd4153c5a7c7cf0e557`. |
| `docker buildx imagetools inspect ruby:3.4.13-slim-bookworm` | 0 | Index `sha256:b9ca1b2b1f19a50b4f496c5c3af813151dd03a19ee053c157c4ee569c1e581bb`; arm64 `sha256:c8081a1ad9be9839826e1f965ca46176e1ab8dd6458a313d0ce6183b3a2f775d`. |
| `docker buildx imagetools inspect ruby:3.4.13-slim-trixie` | 0 | Index `sha256:d1495ff8630c2f86d61f9bda1b8951851f90274aa840c7e62e97876f7c4b3130`; arm64 `sha256:b71c76968772c0faafb18b4b80c4bb27cb09b74ff0f1f686be7d6bcdeb348361`. |
| `docker buildx imagetools inspect registry.suse.com/bci/ruby:3.4` | 0 | Index `sha256:e708c49e3cab2f55a67f8ccc6fd5fa58b904386b3ad8dac8220f9a334b8ae88e`; arm64 `sha256:bdd39abb3c76dfb4c8e30e2b51d95cb00622a6a23281246addfe684943c6da14`. |
| `docker buildx imagetools inspect dhi.io/ruby:3.4.13` | 1 | `401 Unauthorized`; no digest accepted, no pull or scan. |

For each of the five resolved candidates, the following exact operation was run with its arm64 digest and exited 0:

```text
docker pull --platform linux/arm64 <REPOSITORY>@sha256:<PLATFORM_MANIFEST_DIGEST>
docker image inspect --format '{{json .}}' <REPOSITORY>@sha256:<PLATFORM_MANIFEST_DIGEST>
```

The local image ID, RepoDigest and registry/Syft image ID are recorded per candidate in `candidate-evidence-manifest.json`. No image, container, network or volume was removed from the shared daemon.

## Final SBOM and scan commands

For each candidate, with its exact platform digest, the final SBOM command was:

```text
/private/tmp/after-four-gate-c2-build9-execution.S1ks1x/syft-tool/syft \
  -c docs/research/pos-2a-base-image-qualification/syft-qualification-config.yaml \
  registry:<REPOSITORY>@sha256:<PLATFORM_MANIFEST_DIGEST> \
  -o syft-json=<CANDIDATE>.registry.syft.json \
  -o spdx-json=<CANDIDATE>.registry.spdx.json
```

All five invocations exited 0. Registry source selection was explicit so `source.metadata.manifestDigest`, `repoDigests`, OS and architecture bind to the immutable registry platform manifest rather than a daemon-reconstructed manifest.

The exact final scan command for each generated SBOM was:

```text
GRYPE_DB_CACHE_DIR=/private/tmp/after-four-gate-c2-build9-execution.S1ks1x/grype-db \
GRYPE_DB_AUTO_UPDATE=false \
GRYPE_DB_VALIDATE_BY_HASH_ON_START=true \
GRYPE_DB_VALIDATE_AGE=true \
GRYPE_DB_MAX_ALLOWED_BUILT_AGE=120h \
GRYPE_CHECK_FOR_APP_UPDATE=false \
/private/tmp/after-four-gate-c2-build9-execution.S1ks1x/grype-tool/grype \
  -c docs/research/pos-2a-base-image-qualification/grype-qualification-config.yaml \
  sbom:<CANDIDATE>.registry.syft.json \
  -o json=<CANDIDATE>.registry.grype.json
```

| Candidate | SBOM exit | Grype exit | Independent result |
|---|---:|---:|---|
| `ruby-3.4.13-alpine3.23` | 0 | 2 | 18 High, 0 Critical, 0 ignored |
| `ruby-3.4.13-alpine3.24` | 0 | 2 | 10 High, 0 Critical, 0 ignored |
| `ruby-3.4.13-slim-bookworm` | 0 | 2 | 58 High, 2 Critical, plus 1 ignored Critical |
| `ruby-3.4.13-slim-trixie` | 0 | 2 | 81 High, 0 Critical, 0 ignored |
| `suse-bci-ruby-3.4` | 0 | 2 | 109 High, 0 Critical, 0 ignored |

The first three final SBOMs ran from `2026-12-01T06:04:18Z` to `06:04:50Z`; their scans ran from `06:04:59Z` to `06:05:02Z`. The two additional official Ruby variants ran SBOM generation from `06:09:58Z` to `06:10:16Z` and scans from `06:10:23Z` to `06:10:36Z`. These are untrusted execution-host UTC wall-clock observations, not signed timestamps.

## Contract validation

Each command below used threshold `HIGH`, maximum DB age `432000`, the pinned tool hashes above, the exact platform manifest digest, DB identity, DB-status bytes, canonical v4 scan-configuration bytes, raw report and both SBOMs:

```text
tools/gate_c2/bin/validate-image-scan-evidence \
  <CANDIDATE>.evidence.json <EXACT_IMAGE_DIGEST> linux/arm64 <PLATFORM_MANIFEST_DIGEST> \
  HIGH 432000 <VERIFICATION_TIME> \
  grype 0.121.3 13904166719c73277fe6b1ebc2636063627b802302787f5831ad4a545a9b93ab \
  syft 1.57.2 a55d46242c69903c31c10fdceb4579a9f712280b6994001949f8ef634558a99f \
  sha256:3c6fe5266dd0b5da2544033d880a7d53bc9354cdb9570d30a4fc92fe21ef0083 \
  docs/research/pos-2a-base-image-qualification/grype-db-status.json \
  <CANDIDATE>.scan-configuration.json <CANDIDATE>.grype.json \
  <CANDIDATE>.syft.json <CANDIDATE>.spdx.json
```

| Candidate | Exit | Exact contract result |
|---|---:|---|
| Alpine 3.23 | 20 | `IMAGE_SCAN_REPORT_INVALID` — three Medium BusyBox matches carry Grype's empty fix-state string. |
| Alpine 3.24 | 20 | `IMAGE_SCAN_REPORT_INVALID` — same pinned-output fix-state gap. |
| Debian bookworm | 20 | `IMAGE_SCAN_SUPPRESSIONS_UNSUPPORTED` — the exposed ignored Critical `CVE-2023-45853` fails closed. |
| Debian trixie | 20 | `IMAGE_SCAN_THRESHOLD_EXCEEDED` — all prior bindings and semantics validated. |
| SUSE BCI | 20 | `IMAGE_SCAN_THRESHOLD_EXCEEDED` — all prior bindings and semantics validated. |

The Alpine contract gap was not normalized or used to claim acceptance; both Alpine candidates independently fail the High threshold first as qualification decisions. The full per-match details, including fixed versions where reported, are in each `*.high-critical-findings.json` artifact.
