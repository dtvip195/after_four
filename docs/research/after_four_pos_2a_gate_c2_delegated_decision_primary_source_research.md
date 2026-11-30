# POS-2A Gate C2 delegated-decision primary-source research

**Document status:** `ACTIVE`

**Research status:** `RESEARCH_COMPLETE — NO_OWNER_DECISION — NO_AUTHORIZATION`

**Research date:** 2026-12-01

**Scope:** Decision support for `C2-OWNER-01`, `C2-OWNER-02`, `C2-OWNER-03`, and `C2-OWNER-06`. This note records primary-source facts and bounded security analysis. It does not choose an outcome, issue Authorization B or C, query a registry, verify an image, run a scanner, or execute Gate C2.

## Method and evidence classes

- **Normative fact** means a requirement or defined semantic from an IETF, NIST, OCI, SPDX, SLSA, or similar specification.
- **Implementation fact** means behavior visible in the exact tagged Syft `v1.57.2` or Grype `v0.121.3` source, or a factual property of the current repository artifacts.
- **Authoritative upstream fact** means a statement by Docker, Anchore, Sigstore, or the relevant upstream project that is informative but not a repository Owner decision.
- **Security judgement** is an inference or recommended control. It is explicitly non-canonical until the Owner/coordinator decides it.

The active repository package still records all seven decisions as pending and contains no issued Authorization B. Decisions 01–06 must be recorded before Decision 07 can proceed ([decision package](pos-2a-gate-c2-successor/owner-coordinator-decision-package.json), [worksheet](pos-2a-gate-c2-successor/owner-decision-worksheet.md)).

## Decision 01 — authorization lifecycle, replay, expiry, revocation, and single use

### Primary-source findings

- **Normative fact:** NIST defines replay resistance as making recorded-message replay impractical and identifies nonces/challenges and timeliness data as mechanisms for freshness. Expired sessions must terminate; accepting the same static value repeatedly is not replay-resistant ([NIST SP 800-63B-4, replay resistance and reauthentication](https://pages.nist.gov/800-63-4/sp800-63b.html)).
- **Normative fact:** OAuth authorization codes are required to be short-lived and single-use; a second redemption attempt is rejected and can trigger revocation of tokens already issued from that code ([RFC 6749 §4.1.2 and §4.1.3](https://www.rfc-editor.org/rfc/rfc6749.html#section-4.1.2)). This is a close security analogue, not a claim that Gate C2 uses OAuth.
- **Normative fact:** JWT defines `exp` as the time after which a token must not be accepted, `nbf` as the earliest acceptance time, and `jti` as a unique identifier that can help prevent replay. Those claims describe data; they do not by themselves create a trusted clock, revocation authority, or atomic use ledger ([RFC 7519 §§4.1.4–4.1.7](https://www.rfc-editor.org/rfc/rfc7519.html#section-4.1.4)).
- **Normative fact:** OAuth token introspection provides an authoritative `active` state for a token, illustrating that revocation/current-validity decisions require a state owner or equivalent trusted mechanism rather than signature verification alone ([RFC 7662](https://www.rfc-editor.org/rfc/rfc7662.html)).
- **Normative fact:** DPoP replay protection uses unique `jti` values, time bounds, endpoint/method binding, and optionally server nonces. Strict single-use requires tracking identifiers and rejecting duplicates; the RFC explicitly notes the difficulty when multiple servers lack shared state ([RFC 9449 §§4.2, 4.3, 11.1](https://www.rfc-editor.org/rfc/rfc9449.html#section-11.1)).
- **Implementation fact:** Current Authorization B and C bytes are strongly bound to immutable request/candidate inputs, but their schemas have no trusted-clock fields, authoritative revocation query, or atomic consume record. The repository itself records this limitation ([successor execution specification](../architecture/after_four_pos_2a_gate_c2_successor_execution_specification.md), [Gate C2 README](../../tools/gate_c2/README.md)). Exact binding limits substitution; it does not prevent a copied valid artifact from being reused against the same bindings.

### Security judgement and options

1. **Bounded exception option:** accept replay exposure only for the exact Build 3 request, preserve `G2-EXC-01`, prohibit procedural reuse, and make no claim of cryptographic single use. This is risk acceptance, not remediation.
2. **Stateful v2 option:** require `issued_at`/`not_before`/`expires_at`, a trusted-clock rule, a unique authorization identifier, an authoritative state owner, and atomic `ACTIVE → CONSUMED` or `ACTIVE → REVOKED` transitions. Define concurrency linearization, failure/availability behavior, audit evidence, retry semantics, and treatment of historical v1 bytes before Authorization B.
3. **Fail-closed option:** decline or defer Authorization B. Static hashes and request binding should not be described as expiry, revocation, or single-use controls.

## Decision 02 — PostgreSQL Docker Official Image digest and provenance

### Primary-source findings

- **Authoritative upstream fact:** Docker Hub labels `postgres` a Docker Official Image, identifies the maintainer as the PostgreSQL Docker Community, lists supported architectures including `arm64v8`, and links the Official Images metadata/source repositories ([Docker Hub `postgres`](https://hub.docker.com/_/postgres)). Docker describes Official Images as a curated, documented, regularly updated collection ([Docker trusted content](https://docs.docker.com/docker-hub/image-library/trusted-content/), [Official Images project](https://github.com/docker-library/official-images/blob/master/README.md)).
- **Normative fact:** An OCI descriptor digest is a content identifier: recomputing it verifies the bytes addressed by the descriptor. The OCI specification does not define that digest as publisher identity, custody proof, signature, or provenance ([OCI image descriptor specification](https://github.com/opencontainers/image-spec/blob/main/descriptor.md)).
- **Normative fact:** An OCI image index carries independent child descriptors with `digest` plus `platform.os`, `platform.architecture`, and optional `variant`. A multi-platform index digest is therefore not the same identity as its `linux/arm64` child manifest ([OCI image index schema](https://github.com/opencontainers/image-spec/blob/main/schema/image-index-schema.json)).
- **Normative fact:** SLSA defines provenance as verifiable information describing where, when, and how an artifact was produced and tracing build output to source ([SLSA v1.2 provenance](https://slsa.dev/spec/v1.2/provenance)). A bare digest is necessary content identity but is not that provenance record.
- **Authoritative upstream fact:** Docker documents Docker Content Trust as signature-based tag trust and separately warns about its retirement/migration. A digest reference can identify content without establishing that an approved signer signed it ([Docker Content Trust](https://docs.docker.com/engine/security/trust/)).
- **Implementation fact:** The repository pins `docker.io/library/postgres@sha256:9f4fd4aa918f52ae3d6f3b687f1de90d8f867cd4d520021545a9a50c120eae3b` and intends `linux/arm64`, but contains no approved signer identity, issuer, trust-root digest, platform-child digest, signature/attestation bundle, or verifier output. The current Official Images files are useful source metadata but do not prove the historical/exact supplied digest's signer or attestation.
- **Implementation fact:** This research performed no registry lookup. Consequently it cannot establish that the supplied digest is currently retrievable, resolve its index to an exact `linux/arm64` child, enumerate referrers, or verify a signature/attestation.

### Security judgement and options

1. **Preserve `UNVERIFIED`:** treat digest pinning and Official Image curation as compensating controls only. This is the only evidence-backed status before registry/trust verification.
2. **Explicit one-build exception:** accept the absence of cryptographic publisher provenance for exactly the pinned digest and future resolved `linux/arm64` child; record that the exception gives no signer assurance.
3. **Require verification:** block Authorization B until the Owner approves verifier version/digest, signer identity, issuer, trust root, predicate type, transparency behavior, and exact child manifest, followed by captured fail-closed verification evidence. The policy must reject wrong/missing signer, issuer, subject digest, platform child, predicate, trust root, and transparency evidence.

## Decision 03 — historical internal runner custody

### Primary-source findings

- **Normative fact:** OCI digest verification proves that retrieved bytes match a content identifier. It does not state who created, published, possessed, or transferred those bytes ([OCI descriptor digest semantics](https://github.com/opencontainers/image-spec/blob/main/descriptor.md#digests)).
- **Normative fact:** SLSA provenance is specifically the verifiable record that connects an artifact to its production process and source. Provenance authenticity depends on verification under an identified producer/trust model, not merely on a matching artifact hash ([SLSA build provenance](https://slsa.dev/spec/v1.2/build-provenance), [SLSA artifact verification](https://slsa.dev/spec/v1.2/verifying-artifacts)).
- **Implementation fact:** The historical runner is recorded only as `after-four-b2-topology-c-runner@sha256:51840070159d7b028ff26020879fd55a2a516f0729127e4c27b863899c57769f`. The canonical reference has no registry host, publisher/signer identity, independently verifiable custody events, or upstream attestation. Repository lineage notes cannot independently recreate missing third-party custody evidence after the fact.

### Security judgement and options

1. **Scoped historical exception:** accept this exact digest only as a lineage input for the one successor build, retaining the custody gap and all immutable lineage bindings. Do not generalize trust to an image name, publisher, or future digest.
2. **Require verifiable custody:** request independently held registry logs, signature/provenance bundles, builder identity and source/build records that bind this exact digest. Self-authored retrospective statements should not be treated as contemporaneous custody evidence.
3. **New lineage:** decline this historical lineage and separately authorize a clean rebuild path whose source, builder, materials, outputs, signing and custody are captured prospectively.

## Decision 06 — pinned Syft/Grype scan policy

### Tool identity and candidate/SBOM linkage

- **Authoritative upstream fact:** Syft `v1.57.2` and Grype `v0.121.3` have versioned release pages with release assets/checksum material. Naming a version does not identify the exact binary bytes used; the selected OS/architecture asset or immutable tool image still needs an approved digest ([Syft v1.57.2 release](https://github.com/anchore/syft/releases/tag/v1.57.2), [Grype v0.121.3 release](https://github.com/anchore/grype/releases/tag/v0.121.3)).
- **Implementation fact:** Syft `v1.57.2` Syft JSON contains `artifacts`, `source`, `descriptor`, and `schema`; the image source metadata includes manifest digest, repo digests, layers, architecture and OS ([Syft JSON document](https://github.com/anchore/syft/blob/v1.57.2/syft/format/syftjson/model/document.go), [image metadata](https://github.com/anchore/syft/blob/v1.57.2/syft/source/image_metadata.go)). These fields can bind an SBOM to the exact candidate/platform when the repository independently checks all of them.
- **Implementation fact:** Grype `v0.121.3` documents `sbom:path/to/syft.json` as the file-input scheme. Its JSON `source.type` becomes `sbom-file` and `source.target` is the path, not an SBOM hash or image digest ([Grype root command](https://github.com/anchore/grype/blob/v0.121.3/cmd/grype/cli/commands/root.go), [Grype source model](https://github.com/anchore/grype/blob/v0.121.3/grype/presenter/models/source.go)). Therefore candidate binding requires the separately hashed Syft JSON plus validation of the Syft image-source fields; Grype's path alone is insufficient.
- **Implementation fact:** The repository v3 contract now binds the candidate RepoDigest/platform child, Syft JSON, SPDX JSON, Grype JSON, canonical DB-status bytes, tool binary hashes, configuration and chronology, and checks each Grype match artifact ID against the Syft artifact IDs ([current `ImageScanContract`](../../tools/gate_c2/host_controls/lib/after_four/gate_c2/host_controls/image_scan_contract.rb)). This is static contract behavior; it is not evidence that a successor scan completed.

### SBOM shape versus completeness

- **Normative fact:** The official SPDX 2.3 JSON Schema defines document shape and required fields. Passing schema validation establishes syntactic/schema conformance, not that every package present in the image was discovered ([SPDX 2.3 JSON Schema](https://github.com/spdx/spdx-spec/blob/v2.3/schemas/spdx-schema.json)).
- **Implementation fact:** Syft's effective catalog is configuration-dependent: scope can be `squashed` or `all-layers`; paths can be excluded; default/select catalogers and archive-search behavior can be changed ([Syft configuration](https://github.com/anchore/syft/wiki/configuration)). Syft's package model records discovered artifacts; it has no field that proves undiscovered packages do not exist ([Syft package model](https://github.com/anchore/syft/blob/v1.57.2/syft/pkg/package.go)).
- **Security judgement:** “SBOM complete” cannot be inferred from nonempty artifacts, valid SPDX, or successful scanner exit. Acceptance should bind and review the full effective configuration, cataloger selection, scope, exclusions, warnings/errors and expected package/runtime inventory; unexplained omissions remain a review blocker.

### Database identity and freshness

- **Implementation fact:** Grype `v0.121.3` defaults to database age and checksum validation with a maximum built age of five days, but all are configuration values ([DB curator](https://github.com/anchore/grype/blob/v0.121.3/grype/db/v6/installation/curator.go), [database options](https://github.com/anchore/grype/blob/v0.121.3/cmd/grype/cli/options/database.go)). A five-day policy is therefore compatible with defaults but still needs explicit binding.
- **Implementation fact:** `grype db status -o json` emits `schemaVersion`, optional `from`, optional `built`, optional `path`, required `valid`, and optional `error`, then returns the underlying status error ([DB status command](https://github.com/anchore/grype/blob/v0.121.3/cmd/grype/cli/commands/db_status.go), [provider status model](https://github.com/anchore/grype/blob/v0.121.3/grype/vulnerability/provider.go)). Grype report `descriptor.db.providers` maps provider names to `captured` and `input` provenance values.
- **Security judgement:** require zero exit, `valid=true`, an acceptable `built` age relative to bound scan/verification time, exact schema/provider comparison, and a separately calculated SHA-256 for the installed DB/archive. `path`, `from`, timestamps and a provider input digest are metadata, not necessarily the installed DB's byte identity.

### Severity, fix state, suppressions, and VEX

- **Implementation fact:** A Grype JSON finding is a vulnerability/package match. Severity is at `matches[].vulnerability.severity`; the known vocabulary is `unknown`, `negligible`, `low`, `medium`, `high`, `critical` ([JSON vulnerability metadata](https://github.com/anchore/grype/blob/v0.121.3/grype/presenter/models/vulnerability_metadata.go), [severity enum](https://github.com/anchore/grype/blob/v0.121.3/grype/vulnerability/severity.go)). Counts are match-level, not unique-CVE counts.
- **Implementation fact:** Fix state is `matches[].vulnerability.fix.state` with exact values `unknown`, `fixed`, `not-fixed`, `wont-fix` ([JSON vulnerability model](https://github.com/anchore/grype/blob/v0.121.3/grype/presenter/models/vulnerability.go), [fix-state enum](https://github.com/anchore/grype/blob/v0.121.3/grype/vulnerability/fix.go)). An aggregate “unfixed” is policy-defined and should not replace the exact four-state evidence.
- **Implementation fact:** Ignore processing splits findings into `matches` and `ignoredMatches`; ignored entries retain applied rules. Internal matcher suppressions are omitted unless `include-matcher-suppressions=true`. Other controls include explicit ignore rules, `only-fixed`, `only-notfixed`, `ignore-states` (serialized under the tagged JSON name `ignore-wontfix`), VEX documents and `vex-add` ([ignore implementation](https://github.com/anchore/grype/blob/v0.121.3/grype/match/ignore.go), [CLI option model](https://github.com/anchore/grype/blob/v0.121.3/cmd/grype/cli/options/grype.go), [ignored-match JSON model](https://github.com/anchore/grype/blob/v0.121.3/grype/presenter/models/ignore.go)). Empty `ignoredMatches` alone does not prove that no suppression was configured or hidden.
- **Implementation fact:** Grype's VEX statuses are `not_affected`, `affected`, `fixed`, and `under_investigation`. `fixed`/`not_affected` move matches to ignored results; `affected`/`under_investigation` can augment results ([VEX status model](https://github.com/anchore/grype/blob/v0.121.3/grype/vex/status/status.go), [VEX processor](https://github.com/anchore/grype/blob/v0.121.3/grype/vex/processor.go)). VEX is therefore outcome-changing evidence, not a harmless annotation.
- **Security judgement:** for a no-suppression baseline, bind `include-matcher-suppressions=true`, require all ignore/only/VEX inputs empty or false, normalize an omitted `ignoredMatches` to empty and reject every nonempty value, and derive all exact severity/fix/ecosystem counts from raw `matches`. Any future suppression/VEX acceptance needs a separate artifact bound to finding ID/namespace, package ID/version/type, candidate digest, VEX status/justification, issuer/authority, evidence, issue/expiry/review time, and raw document hash. It must not silently delete the original finding or approve unrelated findings.

### Pre-execution v3 compatibility findings

Two exact tagged-source mismatches should be remediated and tested with representative Grype-shaped JSON before the scan policy is considered executable:

1. **`ignore-wontfix` type mismatch.** Grype's `IgnoreStates` option is a `string` serialized as `descriptor.configuration.ignore-wontfix`; its no-value default is therefore `""`. The repository v3 validator currently requires boolean `false`. A genuine default/no-ignore Grype descriptor can fail this check even though no state suppression is active ([Grype option model](https://github.com/anchore/grype/blob/v0.121.3/cmd/grype/cli/options/grype.go), [current validator](../../tools/gate_c2/host_controls/lib/after_four/gate_c2/host_controls/image_scan_contract.rb)).
2. **Clean `ignoredMatches` omission.** Grype declares `ignoredMatches` with `omitempty` and initializes the presenter collection as nil when there are no ignored matches. A clean JSON report may therefore omit the key, while the v3 validator currently requires it through `report.fetch("ignoredMatches")` and only accepts `[]` ([Grype document model](https://github.com/anchore/grype/blob/v0.121.3/grype/presenter/models/document.go), [current validator](../../tools/gate_c2/host_controls/lib/after_four/gate_c2/host_controls/image_scan_contract.rb)). The validator should normalize absent to an empty collection while still rejecting every nonempty collection.

These are repository-remediable compatibility defects, not reasons to weaken the no-suppression policy. Static unit fixtures that always include `ignoredMatches: []` and use boolean `ignore-wontfix` do not establish compatibility with actual Grype `0.121.3` output.

### Campaign disposition of the compatibility findings

The defects are not remediated in this campaign because `ImageScanContract` and its tests are selected build-context inputs. Changing them would alter the exact source/manifest/context while the mandate prohibits rebinding the request or proposed Authorization B bytes merely to make a decision pass. Decision 06 therefore requires an implementation-compatible alternative under newly recomputed bindings, and Decision 07 must defer for the current request.

The required future remediation remains narrow: normalize an omitted `ignoredMatches` to an empty clean collection while rejecting every nonempty value; expect the tagged empty-string `ignore-wontfix` default while rejecting every nonempty ignore-state selection; and add representative tagged-shape fixtures. This required change must not weaken the no-suppression policy. No source, build context, image, scan, Authorization C or Gate evidence was changed or created here.

### Policy options

1. **Recommended bounded policy:** approve only reviewed Syft `1.57.2` and Grype `0.121.3` asset hashes; DB age no greater than five days; fail on every unaccepted High/Critical match; retain lower severities and all exact fix-state/ecosystem counts; reject all suppressions/VEX until a finding-bound authority verifier exists; fail closed on malformed, incomplete, stale, mismatched, unlinked or unknown-enum evidence.
2. **Stricter policy:** lower the threshold or require an additional independently reviewed scanner/SBOM implementation while preserving at least the same candidate/platform/tool/DB/raw-artifact bindings.
3. **Defer/decline:** no accepted post-build review policy means Authorization C and final PASS remain unavailable. Approving the policy does not pre-approve any future finding or prove SBOM completeness.

## Concise implications for the seven-decision campaign

| Decision | Evidence-backed implication | Options that remain honest |
|---|---|---|
| `C2-OWNER-01` | Exact hash binding narrows replay scope but supplies no expiry, revocation or atomic single use. | Accept the exact-request limitation; require stateful v2; decline/defer. |
| `C2-OWNER-02` | Docker Official Image status plus digest pinning does not prove the exact platform child was signed by an approved identity. No registry verification was performed. | Preserve unverified; accept a one-build exception; require cryptographic verification; decline/defer. |
| `C2-OWNER-03` | The historical digest identifies content only; registry custody, publisher and provenance are absent. | Scoped lineage exception; require independent custody evidence; authorize a new lineage; decline/defer. |
| `C2-OWNER-06` | The v3 static contract materially improves deterministic binding, but tool assets, actual DB/candidate outputs, full SPDX validation, completeness review and security disposition do not yet exist. | Approve the bounded pinned policy; require stricter/equivalent policy; decline/defer. |

No primary source reviewed here changes the repository authority boundary: the Owner/coordinator must author the decisions, and a decision record still does not itself issue Authorization B or C.
