# AFTER FOUR Gate C2 successor preparation

**Document status:** ACTIVE

**Current state:** `BUILD_9_BLOCKED_BEFORE_AUTHORIZATION_C — BUILD_10_NOT_AUTHORIZED — GATE_NOT_EXECUTED — NO_PASS`

This directory contains the successor runner and host-orchestration contracts prepared under Authorization A. Repository presence is not Authorization B to build an immutable image and is not Authorization C to run Gate C2.

Build 9 is immutable historical evidence with status `BUILD_SUCCEEDED_POST_BUILD_VERIFICATION_FAILED_AUTHORIZATION_C_NOT_ISSUED_GATE_NOT_EXECUTED`. Cycle 10 remediates contract-level defects but does not create a Build 10 request, Authorization B, image, candidate or Authorization C. The approved zero-High/Critical scan policy remains a prerequisite; current base-image measurements do not satisfy it without a forbidden suppression, VEX statement, exception or policy relaxation.

The implementation is outside Rails bounded contexts because it is proof infrastructure, not production domain behavior. It does not modify Payment logic, transaction guarantees, production services or Milestone 2B.

## Security invariants

- The exact five-field Authorization C core and delegated provenance envelope are validated before any host, Docker or database side effect.
- The historical immutable runner and its ballots are provenance only; they do not authorize a successor.
- Migration/runtime roles remain `NOCREATEDB`; bootstrap performs actual negative `CREATE DATABASE` probes before proof.
- A bootstrap-only role pre-creates an exact 24-database manifest-bound inventory. RSpec receives only the migration credential through a separate runner-secret volume; bootstrap/runtime secrets never enter the runner.
- `B2_DATABASE_PROOF_AUTHORIZED=1` exists only in the bounded database-proof command environments.
- Evidence transfer requires an actual copy plus source/destination checksum verification.
- Cleanup requires independent absence checks; a zero exit code alone is insufficient.
- A final `PASS` also requires nonempty runtime evidence for every condition C01–C15; unit and synthetic preparation tests cannot populate those results.
- Expiry, revocation input and single-consumption are enforced by a local atomic ledger. The ledger is not globally authoritative and cannot prevent replay in another copied workspace.

## Commands

Pure contract tests, safe before build or execution authorization:

```bash
ruby -Itools/gate_c2/lib -Itools/gate_c2/test \
  -e 'Dir["tools/gate_c2/test/*_test.rb"].sort.each { |file| require_relative file }'
```

Future-build host-control tests, also safe before build authorization:

```bash
ruby -Itools/gate_c2/host_controls/lib -Itools/gate_c2/host_controls/test \
  -e 'Dir["tools/gate_c2/host_controls/test/*_test.rb"].sort.each { |file| require File.expand_path(file) }'
```

The host controls are separate from the authorization-controlled runner. They can capture a request-bound worktree fingerprint, capture and compare exact Docker network baselines, prepare (but never issue) canonical Authorization B review bytes, and validate post-build image-scan evidence. The worktree control records relevant ignored paths but requires the materialized context to come from the exact Git commit; it rejects dirty tracked/index state, untracked build inputs, symlinks, incomplete metadata and mutation during collection. The Docker control is read-only, binds every capture to the exact build-request SHA-256 and `PRE_BUILD`/`POST_BUILD` phase plus timestamp, and fails closed on an added, deleted, replaced or reconfigured network or changed daemon identity. Delta evidence includes canonical before/after hashes and remains `UNEXPLAINED` unless a separate authoritative actor record proves attribution. Its capture command requires an available daemon and never repairs or resets networking.

`prepare-authorization-b-review-package` emits `PENDING_DELEGATED_AUTHORIZATION_B_ISSUANCE` and `NOT_AUTHORIZED`. Its proposed six-field core bytes end with exactly one LF (`0x0a`), and the SHA-256 covers those exact bytes. The output remains review material until the delegated-authority CLI validates the delegation, seven decisions, exact request/context and lifecycle, issues an envelope and records it in the local authorization ledger.

`validate-image-scan-evidence` requires externally supplied expected image digest, platform, platform-manifest digest, approved threshold, maximum database age and verification time plus exact Grype DB-status bytes, the raw Grype JSON report, its Syft JSON input, and the companion SPDX 2.3 JSON SBOM. V4 binds Syft image-source RepoDigest, platform-manifest digest, OS and architecture to those expected candidate inputs, independently derives match-level severity, exact fix-state, artifact-type and artifact-language counts, and supports only the pinned Grype `0.121.3` report contract. That version's actual image report carries the Syft image metadata object in `source.target`, can serialize an unset `configuration.ignore` as `null`, and can omit an empty `ignoredMatches` through `omitempty`. Omission is accepted only with the exact omission classification; an explicit empty array is distinguished from omission, while nonempty ignored matches, any active ignore, nonempty string `ignore-wontfix`, or VEX inputs fail closed. Unsupported versions, malformed fields, unknown values, unlinked SBOM package IDs, descriptor/DB-status disagreement, stale databases, and byte/hash mismatches are rejected. Higher-level `disputed`, `application`, `os`, `runtime`, and `base_image` classifications are deliberately absent because the pinned outputs cannot derive all of them without an approved mapping or additional evidence. Its SPDX check remains only a marker/shape check; full official-schema validation and package-completeness review remain separate post-build requirements.

Runner self-check, after an authorized image exists:

```bash
after-four-gate-c2-runner self-check
```

`validate-package` and `run-proof` use fixed paths inside the future immutable container. Neither command creates or issues an authorization. Both independently fail closed when the exact package, delegated provenance, consumed Authorization C state or scan binding is absent or invalid.

The Dockerfile is a build specification only. Do not invoke it until the exact successor build request has a validated and consumed delegated Authorization B. Do not invoke `run-proof` until the resulting immutable candidate and execution manifest have the exact delegated Authorization C core, envelope and consumed state.

`prepare-build-context` materializes only tracked `.dockerignore`, `backend/` and `tools/gate_c2/` files from an exact commit. It rejects symlinks and path traversal, emits a per-file SHA-256/mode manifest and a canonical build-context identity, and never builds an image. Preparing this context does not consume or imply Authorization B.

The successor host provisions the pinned PostgreSQL 18 data volume at the exact `PGDATA` path for UID/GID `999:999` before startup and verifies mode `0700`. It provisions a non-listable work-volume root plus a private runner home, then stages the bounded inventory as `10001:10001` mode `0600`. The helpers accept no arbitrary command and add only `CHOWN`; PostgreSQL and the runner still execute with all capabilities dropped.

`capture-build-toolchain-identity` emits canonical compact JSON for the exact Docker client/server, Docker Desktop platform, buildx, selected builder, BuildKit node, worker IDs/labels and supported platforms. A v2 build request binds the SHA-256 of those exact bytes. Both delegated Authorization B issuance and the public B validator require those bytes and reject a missing, mutated or noncanonical identity.

`BuildContextBinding` constructs an absolute Dockerfile path from `BUILD_CONTEXT_IDENTITY.json`, verifies its SHA-256, and rejects absolute substitutes, traversal and symlink escape. The current Dockerfile pins `docker/dockerfile:1.7` to its exact multi-platform digest, and the v2 build command pins the BuildKit Syft scanner generator to its exact digest. A v2 request additionally binds both selected `linux/arm64` platform manifests, the scanner/Syft/Grype versions and executable hashes, and the captured builder identity. Mutable frontend or scanner references and unsupported request versions fail closed. The exact digest proves content identity only; no signer, publisher trust root or upstream signature is claimed.

The historical base is supplied as the named `gate-c2-historical-base` context from a digest-selected local OCI layout. This preserves the exact historical index while avoiding an invalid registry lookup for the machine-local image name. Authorization B validation checks the OCI layout marker, index descriptor, exact `linux/arm64` manifest and every config/layer blob referenced by that manifest. The request must bind `--build-context ...=oci-layout://...@sha256:<index>`; mutable-tag and registry substitutions are rejected.

The exact build command also fixes Dockerfile `RUN` networking to `none`. Frontend and SBOM-scanner resolution are separately digest-pinned; this is not described as a fully offline build. The successor build otherwise uses the bound local context, local OCI base and vendored backend dependencies; an attempted registry or package-network fallback must fail rather than mutate or depend on Docker's default bridge.
