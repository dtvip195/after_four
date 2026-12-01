# POS-2A Gate C2 provenance and image-CVE research

**Document status:** ACTIVE

**Research state:** `RESEARCH_COMPLETE — CONTROLS_PROPOSED — VERIFICATION_PENDING_AUTHORIZED_BUILD`

**Research date:** 2026-11-30

**Scope:** Primary-source research for the exact external inputs and future successor image. No image was pulled or built, no registry signature was queried, and no candidate image was scanned.

## 1. Exact inputs and current assurance

| Input | Repository identity | Immutable identity | Platform | Current assurance |
|---|---|---|---|---|
| PostgreSQL | `docker.io/library/postgres` (Docker Official Image) | `sha256:9f4fd4aa918f52ae3d6f3b687f1de90d8f867cd4d520021545a9a50c120eae3b` | `linux/arm64` | Repository contract pins the digest and platform. Upstream signature/provenance has not been independently verified. |
| Historical base runner | `after-four-b2-topology-c-runner` (no registry host in the canonical reference) | `sha256:51840070159d7b028ff26020879fd55a2a516f0729127e4c27b863899c57769f` | `linux/arm64` | Internal historical image identity only. Registry custody, signer identity and upstream attestation are not established by the current package. |
| Successor runner | `after-four-b2-topology-c-successor` | Not built | Intended `linux/arm64` | `PENDING_SUCCESSOR_IMAGE`; no image, RepoDigest, SBOM or image-level CVE result exists. |

Docker identifies `postgres` as a Docker Official Image, and the official tag catalogue lists PostgreSQL 18.7 with multi-architecture support. The Docker Library source-of-truth entry maps 18.7 to `docker-library/postgres`, a Git commit and architecture set including `arm64v8` ([Docker Hub Postgres](https://hub.docker.com/_/postgres), [official-images `library/postgres`](https://github.com/docker-library/official-images/blob/master/library/postgres)). Docker Library explicitly distinguishes this packaging project from an image published by the PostgreSQL upstream project ([docker-library/postgres](https://github.com/docker-library/postgres)). Therefore “Docker Official Image” must not be restated as “cryptographically signed by PostgreSQL upstream.”

The Official Images program documents curated review, source repository/commit metadata, repeatability expectations and source-download signature/checksum guidance ([Docker Official Images README](https://github.com/docker-library/official-images/blob/master/README.md), [Docker Official Images documentation](https://docs.docker.com/docker-hub/repos/manage/trusted-content/official-images/)). These are useful trusted-source controls, but they are not evidence that the exact manifest digest above has a presently verified signature or SLSA provenance attestation.

## 2. Signature and provenance conclusion

Docker documents Docker Content Trust as tag-oriented signing and warns that DCT/Notary v1 is being retired; explicit digest operations can proceed without tag signature enforcement ([Docker Content Trust](https://docs.docker.com/engine/security/trust/)). Docker's Official Images documentation likewise directs consumers to plan migration to alternatives such as Sigstore or Notation ([Docker Official Images documentation](https://docs.docker.com/docker-hub/repos/manage/trusted-content/official-images/)). No primary source found in this review establishes a stable signer identity, issuer and signature/provenance policy for the exact PostgreSQL digest.

Cosign can verify a digest-bound container signature using either a pinned public key or an exact keyless certificate identity and OIDC issuer. Cosign's default claim checking verifies that the signed payload digest matches the image; disabling claim checking would weaken this control and is prohibited for this package ([Sigstore signature verification](https://docs.sigstore.dev/cosign/verifying/verify/)).

The version-pinned Cosign `3.1.6` command reference confirms that `verify` defaults to JSON output and `--check-claims=true`, supports `--key` or `--trusted-root`, and requires an exact identity (or identity regexp) plus issuer (or issuer regexp) for keyless verification. It also exposes `--insecure-ignore-sct` and `--insecure-ignore-tlog`; both are prohibited for this evidence package because they remove required transparency checks ([Cosign 3.1.6 `verify` reference](https://github.com/sigstore/cosign/blob/v3.1.6/doc/cosign_verify.md)). The corresponding `verify-attestation` command supports an explicit predicate `--type`, including `slsaprovenance1`, `spdxjson` and a reviewed custom URI, and optional CUE/Rego policy evaluation ([Cosign 3.1.6 `verify-attestation` reference](https://github.com/sigstore/cosign/blob/v3.1.6/doc/cosign_verify-attestation.md)).

Cosign `3.1.6` does **not** document a `--platform` option for either verification command. Platform binding must therefore be established before Cosign invocation by resolving and recording the exact `linux/arm64` platform-manifest digest, then passing the fully qualified platform manifest reference to Cosign. Verification of a multi-architecture index digest alone must not be represented as verification of its `linux/arm64` child manifest.

The minimum keyless command shape, still blocked on Owner/coordinator-approved values and the exact platform digest, is:

```text
PLATFORM_IMAGE_REF=<registry/repository@sha256:EXACT_LINUX_ARM64_MANIFEST_DIGEST>

cosign verify \
  --certificate-identity '<APPROVED_EXACT_IDENTITY>' \
  --certificate-oidc-issuer '<APPROVED_EXACT_ISSUER>' \
  --trusted-root '<PINNED_TRUSTED_ROOT_JSON>' \
  --check-claims=true --output json "$PLATFORM_IMAGE_REF"

cosign verify-attestation \
  --certificate-identity '<APPROVED_EXACT_IDENTITY>' \
  --certificate-oidc-issuer '<APPROVED_EXACT_ISSUER>' \
  --trusted-root '<PINNED_TRUSTED_ROOT_JSON>' \
  --check-claims=true --type '<APPROVED_PREDICATE_TYPE>' \
  --output json "$PLATFORM_IMAGE_REF"
```

An approved pinned public-key flow may replace the keyless identity/issuer flow, but the evidence must say which trust model was used. Missing trusted material, missing or mismatched identity/issuer, subject-digest mismatch, missing required predicate, signature failure, SCT/tlog failure, or nonzero verifier exit must fail closed. Neither insecure registry flags nor either `--insecure-ignore-*` flag is permitted.

### Required future verification contract

Upstream provenance may be marked verified only when all of the following are captured:

1. Fully qualified image reference and exact manifest digest.
2. Exact platform and platform-manifest digest, not merely a mutable tag.
3. Verification mechanism (`cosign`, Notation or another reviewed verifier) and exact tool version/binary digest.
4. Pinned trust root plus exact signer identity and issuer, approved by Owner/coordinator.
5. Raw signature/provenance bundle bytes and SHA-256.
6. Verification output binding subject digest, platform and predicate type.
7. Registry endpoint, transparency-log mode and network/trust-store assumptions.
8. Fail-closed result for missing evidence, wrong signer/issuer, digest mismatch, invalid signature, unavailable trust root or unverifiable transparency evidence.

Until an Owner/coordinator approves the trusted identity/root and an authorized environment verifies the exact digest, `UPSTREAM_SIGNED_PROVENANCE` remains `UNVERIFIED`. Digest pinning, Official Image curation and source-repository metadata remain compensating controls, not closure of that exception.

## 3. Reproducible successor SBOM and CVE contract

Syft supports container-image SBOM generation and explicit output formats including SPDX, CycloneDX and Syft JSON ([Syft SBOM generation](https://oss.anchore.com/docs/guides/sbom/)). Grype consumes an SBOM or scans an image, emits machine-readable JSON, records database metadata and normally rejects a vulnerability database older than five days ([Grype architecture](https://oss.anchore.com/docs/architecture/grype/), [Grype vulnerability database](https://oss.anchore.com/docs/guides/vulnerability/database/), [Grype CLI](https://oss.anchore.com/docs/reference/grype/cli/)). VEX may express reviewed exploitability decisions, but it must not silently delete findings ([Anchore glossary](https://oss.anchore.com/docs/about/glossary/)).

Observed official release candidates on the research date are Syft `1.57.2`, Grype `0.121.3` and Cosign `3.1.6` ([Syft releases](https://github.com/anchore/syft/releases), [Grype releases](https://github.com/anchore/grype/releases), [Cosign releases](https://github.com/sigstore/cosign/releases)). These observations are not authorization to download them. The authorized build procedure must pin reviewed release assets by version and SHA-256 (or pinned verified container digest) before use.

### Version-pinned contract findings

| Tool | Verified contract | Gate C2 implication |
|---|---|---|
| Syft `1.57.2` | `--platform` selects the image OS/architecture, and repeated `-o`/`--output` values can emit both `syft-json=<file>` and `spdx-json=<file>`. Syft describes `spdx-json` as conforming to the SPDX 2.3 JSON Schema ([Syft configuration](https://github.com/anchore/syft/wiki/configuration), [Syft output formats](https://github.com/anchore/syft/wiki/output-formats)). | Generate two immutable artifacts from the same invocation: Syft JSON for Grype input and SPDX JSON for standards-oriented evidence. Record both hashes and the exact image/platform input. |
| Grype `0.121.3` | The exact tagged CLI help documents `sbom:path/to/syft.json` and piping Syft JSON, not SPDX JSON ([Grype 0.121.3 root command](https://github.com/anchore/grype/blob/v0.121.3/cmd/grype/cli/commands/root.go)). | The earlier `grype "sbom:successor.spdx.json"` proposal is not a validated contract and must not be used. Grype must consume the separately retained Syft JSON artifact. |
| Grype `0.121.3` JSON | The tagged output model contains `matches`, optional `ignoredMatches`/`alertsByPackage`, `source`, `distro`, and `descriptor`; `descriptor` contains `name`, `version`, optional `configuration`, `db`, and `timestamp` ([document model](https://github.com/anchore/grype/blob/v0.121.3/grype/presenter/models/document.go), [descriptor model](https://github.com/anchore/grype/blob/v0.121.3/grype/presenter/models/descriptor.go)). For SBOM input, `source.type` is `sbom-file` and `source.target` is the path, not intrinsically the SBOM SHA-256 or candidate digest ([source model](https://github.com/anchore/grype/blob/v0.121.3/grype/presenter/models/source.go)). | `source.target` alone is insufficient candidate linkage. The evidence manifest must independently hash and bind the exact Syft JSON, SPDX JSON, Grype JSON, image RepoDigest, platform-manifest digest and invocation/configuration. |
| Grype `0.121.3` DB | `grype db status -o json` is an exact supported command. Its JSON contains `schemaVersion`, optional `from`, `built`, `path`, required `valid`, and optional `error`; the command returns the underlying status error after emitting output ([DB status command](https://github.com/anchore/grype/blob/v0.121.3/cmd/grype/cli/commands/db_status.go), [provider-status JSON model](https://github.com/anchore/grype/blob/v0.121.3/grype/vulnerability/provider.go)). The tagged implementation defaults to age and checksum validation with a maximum built age of five days, but those controls are configurable ([DB curator](https://github.com/anchore/grype/blob/v0.121.3/grype/db/v6/installation/curator.go)). | Require zero exit, `valid=true`, an acceptable `built` age and approved `schemaVersion`/`from`. Because status JSON does not expose the validated checksum, separately capture a cryptographic identity for the exact DB bytes/archive and the effective configuration. A path or timestamp is not a DB identity. |
| Cosign `3.1.6` | `verify`/`verify-attestation` require explicit trust material; keyless verification requires identity and issuer constraints, claim checking defaults true, and attestation predicate type can be selected. No verification `--platform` flag is documented ([signature reference](https://github.com/sigstore/cosign/blob/v3.1.6/doc/cosign_verify.md), [attestation reference](https://github.com/sigstore/cosign/blob/v3.1.6/doc/cosign_verify-attestation.md)). | Resolve the platform child digest separately, verify that digest reference, pin trust material and identity/issuer, select the required predicate type, preserve raw JSON, and reject insecure bypass flags. |

Syft's conformance statement does not make the repository's lightweight marker/shape checks a full SPDX validator. Full format validation requires the official SPDX 2.3 JSON Schema, whose top-level and nested required fields and `additionalProperties` constraints extend well beyond a few marker checks ([official SPDX 2.3 JSON Schema](https://github.com/spdx/spdx-spec/blob/v2.3/schemas/spdx-schema.json)). Schema validity also does not prove that the document describes the intended candidate: candidate/platform provenance and the relationship between the two Syft outputs still require independent binding and post-build review.

### Post-merge derivability audit for `ImageScanContract`

The following conclusions are based only on the tagged Grype `v0.121.3` and Syft `v1.57.2` data models. They define what the repository validator can derive from real outputs without inventing classifications.

| Requested evidence value | Exact source path and enum | Deterministic conclusion |
|---|---|---|
| Severity counts | For each reported finding, `matches[].vulnerability.severity`; the Grype severity vocabulary is `unknown`, `negligible`, `low`, `medium`, `high`, `critical` ([JSON vulnerability metadata](https://github.com/anchore/grype/blob/v0.121.3/grype/presenter/models/vulnerability_metadata.go), [severity enum](https://github.com/anchore/grype/blob/v0.121.3/grype/vulnerability/severity.go)). | `high` and `critical` can be counted deterministically at **match level** after case normalization. This is not a unique-CVE count: a match is one vulnerability/package pairing, keyed internally by vulnerability ID, namespace and package ID ([match model](https://github.com/anchore/grype/blob/v0.121.3/grype/match/match.go)). Missing or out-of-vocabulary severity must fail closed rather than disappear from totals. |
| Fixed/unfixed disposition | `matches[].vulnerability.fix.state`; exact values are `unknown`, `fixed`, `not-fixed`, `wont-fix` ([JSON fix model](https://github.com/anchore/grype/blob/v0.121.3/grype/presenter/models/vulnerability.go), [fix-state enum](https://github.com/anchore/grype/blob/v0.121.3/grype/vulnerability/fix.go)). | Exact per-state counts are deterministic. A single `unfixed` aggregate is **not** tool-defined: policy must explicitly say whether it means only `not-fixed`, or also `wont-fix` and `unknown`. Do not infer state from `fix.versions`; reject an empty or unknown state. |
| Disputed disposition | No `disputed` field is serialized in the Grype JSON `Vulnerability`/`VulnerabilityMetadata` models. The internal vulnerability `Status` field is not copied into the JSON presenter ([internal vulnerability model](https://github.com/anchore/grype/blob/v0.121.3/grype/vulnerability/vulnerability.go), [JSON vulnerability model](https://github.com/anchore/grype/blob/v0.121.3/grype/presenter/models/vulnerability.go)). | Cannot be derived reliably from this report. A repository `findings.disputed` value, including zero, is unsupported unless a separately specified, candidate-bound source and normalization rule is added. |
| Package ecosystem | Grype exposes `matches[].artifact.type` and `.language`; Syft JSON exposes `artifacts[].type` and `.language`. Syft defines `type` as package ecosystem and publishes exact package-type and language enums ([Grype package model](https://github.com/anchore/grype/blob/v0.121.3/grype/presenter/models/package.go), [Syft JSON package model](https://github.com/anchore/syft/blob/v1.57.2/syft/format/syftjson/model/package.go), [package-type enum](https://github.com/anchore/syft/blob/v1.57.2/syft/pkg/type.go), [language enum](https://github.com/anchore/syft/blob/v1.57.2/syft/pkg/language.go)). | Counts by exact `artifact.type` or exact `artifact.language` are deterministic. They are the safe evidence units. |
| `application` versus `os` | Neither model emits an `application`/`os` category. Syft describes `type` as ecosystem, not this binary grouping ([Syft package model](https://github.com/anchore/syft/blob/v1.57.2/syft/pkg/package.go)). | Derivable only after the repository approves a complete, versioned mapping from every allowed Syft package type to a category, with unknown/new types failing closed. Path, PURL or nonempty language heuristics are insufficient. |
| `runtime` | No package-level runtime-component boolean/category exists. `language` identifies a package's programming language; it does not establish that the package is the interpreter/runtime itself. | Cannot be derived reliably without an approved inventory/mapping of runtime package identities and versions. |
| `base_image` | Syft image source metadata describes only the scanned image (`manifestDigest`, layers, repo digests, architecture and OS). Package locations can identify a layer filesystem digest, but no tagged model field marks the base-image boundary or assigns a package to a base image ([image metadata](https://github.com/anchore/syft/blob/v1.57.2/syft/source/image_metadata.go), [location model](https://github.com/anchore/syft/blob/v1.57.2/syft/file/location.go)). | Cannot be derived from the final-image Syft/Grype JSON alone. It requires separately bound base-image identity/lineage and an approved layer-attribution algorithm; otherwise even zero is unsupported. |

Consequently, the former V2 `findings` keys `critical` and `high` were derivable, but its caller-supplied `unfixed`, `disputed`, `application`, `os`, `runtime` and `base_image` counts were not all deterministically defined by the pinned tool outputs. V3 instead derives exact Grype match counts by `vulnerability.severity`, `vulnerability.fix.state`, `artifact.type` and `artifact.language`, and rejects unsupported values or mismatches. Syft `artifacts[]` supplies the package-ID cross-check; those inventory records are not counted as vulnerability findings. Higher-level aggregation remains blocked until its mapping or external evidence source is approved.

#### Descriptor database identity and freshness

Grype constructs `descriptor.db.status` from `ProviderStatus` and `descriptor.db.providers` from database provenance. The exact status fields are `schemaVersion`, optional `from`, `built`, `path`, required `valid`, and optional `error`; each provider entry contains optional `captured` and `input` values ([Grype report construction](https://github.com/anchore/grype/blob/v0.121.3/cmd/grype/cli/commands/root.go), [provider status/provenance model](https://github.com/anchore/grype/blob/v0.121.3/grype/vulnerability/provider.go)). Therefore:

- database freshness can be derived from `descriptor.db.status.built` relative to the bound scan/verification time, provided `valid=true` and age validation remains enabled;
- `providers.*.captured` is provider input capture time, not a substitute for the database `built` timestamp;
- `providers.*.input` is an upstream input digest, not necessarily the SHA-256 identity of the installed database/archive;
- `path`, `from`, `schemaVersion` and timestamps are metadata, not a cryptographic database identity; and
- the repository must bind its separately calculated database SHA-256 to the same scan environment and compare descriptor status/provider values with the separately captured `grype db status -o json` result.

The effective configuration is material because Grype exposes `db.validate-age`, `db.max-allowed-built-age` and `db.validate-by-hash-on-start`; defaults enable age/hash validation and use five days, but configuration can change them ([Grype database options](https://github.com/anchore/grype/blob/v0.121.3/cmd/grype/cli/options/database.go)). A caller-provided `vulnerability_database.updated_at` that is not proven equal to `descriptor.db.status.built` is not a deterministic freshness input.

#### Suppression and `ignoredMatches`

Grype first separates remaining and ignored matches. JSON `matches` contains only remaining findings; `ignoredMatches[]` embeds the same match fields plus `appliedIgnoreRules[]`, whose possible recorded criteria include vulnerability, namespace, `fix-state`, package selectors, VEX status/justification, match type and reason ([ignore processing](https://github.com/anchore/grype/blob/v0.121.3/grype/match/ignore.go), [ignored-match JSON model](https://github.com/anchore/grype/blob/v0.121.3/grype/presenter/models/ignore.go), [document construction](https://github.com/anchore/grype/blob/v0.121.3/grype/presenter/models/document.go)). The JSON presenter serializes the document directly; `--show-suppressed` affects table output only, not whether JSON carries `ignoredMatches` ([presenter selection](https://github.com/anchore/grype/blob/v0.121.3/internal/format/presenter.go), [JSON presenter](https://github.com/anchore/grype/blob/v0.121.3/grype/presenter/json/presenter.go), [CLI options](https://github.com/anchore/grype/blob/v0.121.3/cmd/grype/cli/options/grype.go)).

An absent/empty `ignoredMatches` array alone still does not prove that no suppression occurred: internal matcher suppressions are omitted unless `include-matcher-suppressions=true`, and configured ignore/VEX rules that matched nothing remain invisible in that array. For the repository's no-suppression policy, the scan must set `descriptor.configuration.include-matcher-suppressions=true`, require `ignoredMatches` absent or empty, and independently reject active suppression controls in the effective configuration. The exact serialized Grype option paths include `descriptor.configuration.ignore`, `.only-fixed`, `.only-notfixed`, `.ignore-wontfix` (the JSON tag used by the `--ignore-states` option), `.vex-documents` and `.vex-add` ([tagged option model](https://github.com/anchore/grype/blob/v0.121.3/cmd/grype/cli/options/grype.go)). Severity/fix/ecosystem derivation must state whether it operates on `matches` only or on both collections; with suppressions unsupported, any nonempty `ignoredMatches` must block acceptance rather than be excluded from totals.

### Required post-build sequence

The placeholders below are deliberately unresolved until the authorized build produces the exact immutable image:

```text
IMAGE_REF=<registry/repository@sha256:ACTUAL_SUCCESSOR_REPODIGEST>
PLATFORM=linux/arm64
SYFT_SBOM=successor.syft.json
SPDX_SBOM=successor.spdx.json
REPORT=successor.grype.json

syft "$IMAGE_REF" --platform "$PLATFORM" \
  -o "syft-json=$SYFT_SBOM" -o "spdx-json=$SPDX_SBOM"
grype "sbom:$SYFT_SBOM" -o json > "$REPORT"
syft version
grype version -o json
grype db status -o json > grype-db-status.json
sha256sum grype-db-status.json scan-configuration.json "$SYFT_SBOM" "$SPDX_SBOM" "$REPORT"

tools/gate_c2/bin/validate-image-scan-evidence \
  image-scan-evidence.json "$IMAGE_REF" "$PLATFORM" '<PLATFORM_MANIFEST_DIGEST>' HIGH 432000 \
  '<VERIFICATION_TIME_ISO8601>' grype 0.121.3 '<GRYPE_BINARY_SHA256>' \
  syft 1.57.2 '<SYFT_BINARY_SHA256>' '<GRYPE_DATABASE_SHA256_IDENTITY>' \
  grype-db-status.json scan-configuration.json "$REPORT" "$SYFT_SBOM" "$SPDX_SBOM"
```

The scan-generation commands above match the version-pinned documented input formats. The V3 validator interface binds the exact Syft JSON used by Grype, the companion SPDX artifact, the Grype report, the canonical DB-status bytes and the configured `sbom-file` source path. The invocation remains a recommended pending policy, not an issued Owner decision. It rejects nonempty suppressions and active suppression controls until a separately authorized suppression-artifact verifier exists. Store the effective configuration rather than relying on user defaults. The evidence manifest must bind:

- successor RepoDigest and platform-manifest digest;
- platform/architecture;
- Syft and Grype versions plus verified tool binary/image digests;
- vulnerability database schema, build timestamp, provider list and archive checksum/identity;
- complete scan configuration and environment-variable allowlist;
- raw Syft JSON, SPDX JSON and Grype report SHA-256 values, including the exact Syft JSON path/hash used as the Grype input;
- exact match-level counts by severity, fix state, artifact type and artifact language;
- scan start/end timestamps and completion status;
- every suppression, VEX statement or exception as a separate reviewed artifact with owner, rationale and expiry/review date.

The prepared validator is intentionally not represented as a complete Grype/SPDX semantic verifier before real successor output exists. It checks approved external tool/database identities, canonical configuration binding, report/SBOM bytes, chronology, DB status/provider metadata, no-suppression controls, Syft image-source RepoDigest/platform-manifest/OS/architecture binding, Syft package-ID linkage, SPDX marker/shape, and exact match-level severity/fix-state/artifact counts. The post-build reviewer must additionally validate the SPDX JSON against the complete official schema; verify the full effective scanner configuration and environment allowlist; establish that the Syft and SPDX documents came from the same completed candidate-bound invocation; and assess any higher-level category or exception policy the Owner approves. Any missing field needed by policy, mismatch, unsupported schema or unbound artifact blocks Authorization C.

### What can and cannot be validated before the successor exists

The documented flags, output-model field names, default DB age/checksum behavior, required trust/identity controls, prohibition on insecure bypasses, and the need for separate Syft/SPDX artifacts can be validated now from version-tagged primary sources. Release versions and release-asset checksum manifests can also be selected now, subject to Owner/coordinator approval.

The following cannot be validated before an authorized successor image and real tool outputs exist: the exact RepoDigest/platform-manifest relationship; SBOM package completeness; cross-format equivalence beyond shared candidate provenance; actual Grype `source` and `descriptor` values; actual DB status values and exact DB byte identity in the authorized environment; vulnerability counts/fix states/ecosystems; full SPDX schema success on the produced document; signature existence; signer/issuer match; transparency evidence; attestation predicate content; and any policy result. Static review or synthetic fixtures cannot turn any of those into a Gate C2 pass.

### Classification and policy

Do not claim application/OS/runtime/base-image groupings until a complete versioned mapping or additional candidate-bound source is approved. Configuration/secret scanning is a separate control and must not be represented as CVE coverage. “Unfixed,” “disputed,” “not applicable,” and “unreachable” are policy concepts, not deletion criteria; they must not be synthesized from fields that the pinned JSON models do not emit.

Recommended default threshold: fail build-evidence acceptance on any `Critical` or `High` finding unless the Owner/coordinator accepts an exact finding-bound exception after security review. Database age greater than five days, incomplete SBOM generation, scanner error, unknown target digest/platform, report/SBOM digest mismatch or unrecorded suppression must fail closed. `Medium` and lower findings remain visible and require normal triage; an unfixed finding does not automatically become acceptable.

Actual image status is `PENDING_SUCCESSOR_IMAGE`. Source dependency evidence cannot substitute for this scan.

## 4. Environment and evidence limitations

- The local Docker daemon was unavailable during this research, so no new local image inspection was performed.
- `cosign`, `syft`, `grype` and `trivy` were not found on the current command path.
- No registry signature/attestation lookup was performed because trusted signer/root policy is unresolved and network lookup alone would not establish authorization-quality evidence.
- No base-runner registry host or external custody contract is present in the canonical reference.
- No successor image exists, so SBOM and image-level CVE evidence cannot exist yet.

## 5. Owner/coordinator decisions required

1. **Upstream provenance policy:** approve the trusted registry, signer identity, issuer/trust root, acceptable predicate types and fail-closed network/transparency behavior. Recommended default: retain `UNVERIFIED` unless exact digest-bound verification succeeds; do not accept repository badges or digest pinning as a signature substitute.
2. **Historical base-runner custody:** either supply independently verifiable registry/signature/provenance evidence for the exact base digest or explicitly accept the historical internal-image exception for the one successor build. Recommended default: require the existing immutable digest plus all currently recorded build evidence, while preserving signed provenance as unverified.
3. **Image vulnerability policy:** approve pinned scanner versions/assets, maximum database age, severity threshold and exception workflow. Recommended default: Syft SPDX JSON plus Grype JSON, database no older than five days, fail on unaccepted High/Critical findings, and never suppress without a separate finding-bound decision.

None of these decisions authorizes the successor build or Gate C2 execution.
