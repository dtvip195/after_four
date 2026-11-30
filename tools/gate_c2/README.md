# AFTER FOUR Gate C2 successor preparation

**Document status:** ACTIVE

**Preparation state:** `PREPARED_SOURCE — NOT_BUILT — NOT_EXECUTED — NO_PASS`

This directory contains the successor runner and host-orchestration contracts prepared under Authorization A. Repository presence is not Authorization B to build an immutable image and is not Authorization C to run Gate C2.

The implementation is outside Rails bounded contexts because it is proof infrastructure, not production domain behavior. It does not modify Payment logic, transaction guarantees, production services or Milestone 2B.

## Security invariants

- The exact five-field Owner/coordinator decision is validated before any host, Docker or database side effect.
- The historical immutable runner and its ballots are provenance only; they do not authorize a successor.
- Migration/runtime roles remain `NOCREATEDB`; bootstrap performs actual negative `CREATE DATABASE` probes before proof.
- A bootstrap-only role pre-creates an exact 24-database manifest-bound inventory. RSpec receives only the migration credential through a separate runner-secret volume; bootstrap/runtime secrets never enter the runner.
- `B2_DATABASE_PROOF_AUTHORIZED=1` exists only in the bounded database-proof command environments.
- Evidence transfer requires an actual copy plus source/destination checksum verification.
- Cleanup requires independent absence checks; a zero exit code alone is insufficient.
- A final `PASS` also requires nonempty runtime evidence for every condition C01–C15; unit and synthetic preparation tests cannot populate those results.
- The policy has no cryptographic expiry, revocation or single-use enforcement. This remains a recorded limitation.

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

The host controls are separate from the authorization-controlled runner. They can capture a request-bound worktree fingerprint, capture and compare exact Docker network baselines, prepare (but never issue) canonical Authorization B review bytes, and validate post-build image-scan evidence. The worktree control records relevant ignored paths but requires the materialized context to come from the exact Git commit; it rejects dirty tracked/index state, untracked build inputs, symlinks, incomplete metadata and mutation during collection. The Docker control is read-only, binds every capture to the exact build-request SHA-256 and `PRE_BUILD`/`POST_BUILD` phase plus timestamp, and fails closed on any added, removed or changed network. Its capture command requires an available daemon and never repairs or resets networking.

`prepare-authorization-b-review-package` emits `PENDING_OWNER_COORDINATOR_DECISION` and `NOT_AUTHORIZED`. Its proposed decision bytes end with exactly one LF (`0x0a`), and the SHA-256 covers those exact bytes. The output is review material only and does not authorize a build or Gate C2.

`validate-image-scan-evidence` requires externally supplied expected image digest, platform, platform-manifest digest, approved threshold, maximum database age and verification time plus exact Grype DB-status bytes, the raw Grype JSON report, its Syft JSON input, and the companion SPDX 2.3 JSON SBOM. V3 binds Syft image-source RepoDigest, platform-manifest digest, OS and architecture to those expected candidate inputs, and independently derives match-level severity, exact fix-state, artifact-type and artifact-language counts. It rejects unknown values, unlinked SBOM package IDs, descriptor/DB-status disagreement, configured or observed suppressions, stale databases, and byte/hash mismatches. Higher-level `disputed`, `application`, `os`, `runtime`, and `base_image` classifications are deliberately absent because the pinned outputs cannot derive all of them without an approved mapping or additional evidence. Its SPDX check remains only a marker/shape check; full official-schema validation, package-completeness review and human security review remain separate post-build requirements. The repository template remains `PENDING_SUCCESSOR_IMAGE` until an authorized build produces the exact candidate.

Runner self-check, after an authorized image exists:

```bash
after-four-gate-c2-runner self-check
```

`validate-package` and `run-proof` use fixed paths inside the future immutable container. Neither command creates an Owner decision. Both fail closed when the exact package/decision is absent or invalid.

The Dockerfile is a build specification only. Do not invoke it until the exact successor build request has Authorization B. Do not invoke `run-proof` until the resulting immutable candidate and execution manifest have the exact Authorization C decision.

`prepare-build-context` materializes only tracked `.dockerignore`, `backend/` and `tools/gate_c2/` files from an exact commit. It rejects symlinks and path traversal, emits a per-file SHA-256/mode manifest and a canonical build-context identity, and never builds an image. Preparing this context does not consume or imply Authorization B.

The successor host provisions the pinned PostgreSQL 18 data volume at the exact `PGDATA` path for UID/GID `999:999` before startup and verifies mode `0700`. It provisions a non-listable work-volume root plus a private runner home, then stages the bounded inventory as `10001:10001` mode `0600`. The helpers accept no arbitrary command and add only `CHOWN`; PostgreSQL and the runner still execute with all capabilities dropped.

`BuildContextBinding` constructs an absolute Dockerfile path from `BUILD_CONTEXT_IDENTITY.json`, verifies its SHA-256, and rejects absolute substitutes, traversal and symlink escape. An authorized request must use that exact absolute Dockerfile and context pair; the current preparation is not build authorization.
