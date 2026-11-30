# POS-2A Gate C2 provenance and image-CVE research

**Status:** `RESEARCH_COMPLETE — CONTROLS_PROPOSED — VERIFICATION_PENDING_AUTHORIZED_BUILD`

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

### Required post-build sequence

The placeholders below are deliberately unresolved until the authorized build produces the exact immutable image:

```text
IMAGE_REF=<registry/repository@sha256:ACTUAL_SUCCESSOR_REPODIGEST>
PLATFORM=linux/arm64
SBOM=successor.spdx.json
REPORT=successor.grype.json

syft "$IMAGE_REF" --platform "$PLATFORM" -o "spdx-json=$SBOM"
grype "sbom:$SBOM" -o json > "$REPORT"
syft version
grype version -o json
grype db status -o json
sha256sum "$SBOM" "$REPORT"

tools/gate_c2/bin/validate-image-scan-evidence \
  image-scan-evidence.json "$IMAGE_REF" "$PLATFORM" HIGH 432000 \
  '<VERIFICATION_TIME_ISO8601>' grype 0.121.3 '<GRYPE_BINARY_SHA256>' \
  syft 1.57.2 '<SYFT_BINARY_SHA256>' '<GRYPE_DATABASE_SHA256_IDENTITY>' \
  scan-configuration.json "$REPORT" "$SBOM"
```

The validation command above is the recommended pending policy, not an issued Owner decision. It rejects nonempty suppressions until a separately authorized suppression-artifact verifier exists. Before execution, confirm the exact pinned versions support these flags; store the effective configuration rather than relying on user defaults. The evidence manifest must bind:

- successor RepoDigest and platform-manifest digest;
- platform/architecture;
- Syft and Grype versions plus verified tool binary/image digests;
- vulnerability database schema, build timestamp, provider list and archive checksum/identity;
- complete scan configuration and environment-variable allowlist;
- raw SBOM/report SHA-256 values;
- counts by severity, fix state and ecosystem;
- scan start/end timestamps and completion status;
- every suppression, VEX statement or exception as a separate reviewed artifact with owner, rationale and expiry/review date.

The prepared validator is intentionally not represented as a complete Grype/SPDX semantic verifier before real successor output exists. It checks approved external tool/database identities, canonical configuration binding, report/SBOM bytes, chronology, SPDX marker/shape and raw High/Critical counts. The post-build reviewer must additionally verify the actual Grype source/descriptor linkage to the supplied SBOM, full SPDX conformance and candidate provenance, and independently derive the fix-state and ecosystem/category counts from the exact raw artifacts. Any mismatch or unsupported schema blocks Authorization C.

### Classification and policy

Report application dependencies, OS packages, language/runtime components and base-image findings separately. Configuration/secret scanning is a separate control and must not be represented as CVE coverage. “Unfixed,” “disputed,” “not applicable,” and “unreachable” are dispositions, not deletion criteria.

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
