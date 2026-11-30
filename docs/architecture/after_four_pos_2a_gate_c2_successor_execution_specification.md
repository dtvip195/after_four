# AFTER FOUR — POS-2A B2 Topology C Gate C2 successor execution specification

**Document status:** ACTIVE

**Date:** 2026-11-30

**Development baseline:** `c3e8be301df4aedca67c8c6d82ac5751a77a019d`

**Prepared source commit:** `f6c0b370439a4fca9f219646263d9f5c44229f1e`

**Current state:** `PREPARED — BUILD NOT AUTHORIZED — NOT BUILT — GATE C2 NOT AUTHORIZED — NOT EXECUTED — NO PASS`

This is the current technical specification and evidence-routing record for the Gate C2 successor. It is not an Owner decision and does not supersede historical evidence. The current mandate authorizes preparation only. Authorization B must precede one exact immutable build; Authorization C must later bind the actual successor candidate and execution manifest before any Gate container, database or proof action.

## Ownership and dependency direction

Gate tooling lives under [`tools/gate_c2/`](../../tools/gate_c2/) rather than a Rails Bounded Context. It is proof infrastructure: it may coordinate an authorized disposable environment, but it owns no Payment or Workforce business rule and changes no production transaction boundary. The opt-in test-helper seam leases only a pre-created, manifest-bound database; its default non-Gate behavior remains unchanged.

```mermaid
flowchart LR
  S[Canonical source commit] --> X[Reproducible build context]
  H[Historical V8 and Package B lineage] --> R[Build request]
  X --> R
  CC[Command and C01-C15 contracts] --> R
  R --> B{Authorization B}
  B --> I[Immutable successor image]
  I --> E[SBOM and build evidence]
  E --> M[Execution manifest]
  M --> C[Successor candidate]
  C --> D{Exact five-field Authorization C}
  D --> O[Host orchestrator]
  O --> P[Bounded disposable proof]
  P --> T[Verified transfer]
  T --> K[Independently verified cleanup]
  K --> V[Evidence-backed verdict]
```

No arrow may be skipped. In particular, source readiness is not build authority, a successful build is not execution authority, and unit/fake-host tests are not Gate evidence.

## Artifact inventory

| Artifact | Exact identity | Classification and validation |
|---|---|---|
| Current preparation mandate | attachment SHA-256 `a710c2400991394fecd793d4beaca147ea26d8c7c3b3c0f6bb517849903129c2` | Authorization A only; explicitly not a formal build or execution decision. |
| Development baseline | Git `c3e8be301df4aedca67c8c6d82ac5751a77a019d` | Canonical integrated starting point; local and `origin/development` matched before branch creation. |
| Successor source | Git `f6c0b370439a4fca9f219646263d9f5c44229f1e` | Remediated source plus future-build exception controls; build context materialized twice with equal canonical identities. |
| Source manifest | SHA-256 `fb51f4a2f1a0e2c818f742ea13182e7f41ebdeaf3f046d527d5a5811c3fe74f4`, 575 tracked files | Successor; produced by `prepare-build-context` from the exact source commit. |
| Build-context identity | SHA-256 `b7425ef66ef3f5cc91b1f41e9e82dc46c8a3c705f7d91e3ecb190d61d01accf3` | Successor; deterministic identity over commit, source manifest, Dockerfile and selected paths. No image was built. |
| Command contract | [`command-contract.json`](../research/pos-2a-gate-c2-successor/command-contract.json), SHA-256 `bb966283eb1bc5a3d0930953a5aedfe0454ef7f8eb352bfa23bae816576fd842` | Successor; JSON parses and exact runner tests pass. |
| Condition contract | [`condition-contract.json`](../research/pos-2a-gate-c2-successor/condition-contract.json), SHA-256 `b784be0905defe69e29ce49b8f4a492521600ed89d788d9a2192bdb2df0d2ad2` | Successor; complete C01–C15 machine traceability. |
| Build request | [`successor-build-request.json`](../research/pos-2a-gate-c2-successor/successor-build-request.json), SHA-256 `d7c13067262b740f51a122dc535eb43787017c8f7169c7b9e90533feed361453` | Exact proposed one-build package with absolute in-context Dockerfile and mandatory future host-control bindings; Authorization B missing. |
| Preparation manifest | [`preparation-manifest.json`](../research/pos-2a-gate-c2-successor/preparation-manifest.json), SHA-256 `80b48f9da205fa8888a7d1ac8ae86a436d076daebbb9837d16059514ac913f10` | Successor preparation index; null successor outputs are intentional because build is prohibited. |
| Historical V8 proposal | SHA-256 `a6f0306dbd7d5893784ae2ac194a37582a57ba68d42e8973bf410df571edeb2d` | Historical, noncanonical, no execution authority. |
| Package B ballots | pre-attestation `b29e86db316032a9e058f51ec60a1195e7459723db904e891464b9b27529a8dd`; post-attestation `d0095552185f2b5df071fc51b73a0369dd242f41a7d76348d18e356468d08e41` | Historical approved lineage; successor candidate must preserve both and select the post-attestation ballot as the runner lineage. |
| Historical immutable runner | `after-four-b2-topology-c-runner@sha256:51840070159d7b028ff26020879fd55a2a516f0729127e4c27b863899c57769f` | Historical base only; not executable for this successor. Upstream signed provenance remains unverified. |
| Historical candidate/manifest/SBOM | `7ac206...384a`; `440d16...249e`; `047478...bbb` | Re-hashed from machine-local preserved evidence; historical only. |
| PostgreSQL | `postgres@sha256:9f4fd4aa918f52ae3d6f3b687f1de90d8f867cd4d520021545a9a50c120eae3b`, version `18.7` | Exact local immutable identity accepted for disposable proof; upstream signed provenance unverified. |
| Successor image, SBOM, build evidence, candidate and manifest | Not available | Cannot exist until exact Authorization B is validated and the one-build workflow completes. Historical identities cannot fill these fields. |

## Completed remediation

The successor resolves all three confirmed incompatibilities without changing production Payment logic or granting database creation to task roles:

1. Schema generation uses `bin/rails db:schema:dump` with the exact generated `SCHEMA` path. `db:structure:dump` is absent from the allowlist.
2. `B2_DATABASE_PROOF_AUTHORIZED=1` is injected only for `database_specs` and `schema_equivalence`. Migration, dump and load commands cannot receive it.
3. A bootstrap-only credential creates an exact 24-database set before proof. Migration/runtime roles are distinct `NOSUPERUSER NOCREATEDB NOCREATEROLE`; actual negative `CREATE DATABASE` probes must fail without residue. Child RSpec processes receive only the migration credential. The pool is candidate-, manifest- and execution-bound, expiring and one-use; release is recorded but never makes a database reusable.

The runner and host CLIs validate exact decisions before side effects. Commands use argv, bounded output and process-group timeouts. The runner has a read-only root filesystem, UID/GID `10001:10001`, no Docker socket, no host bind, no added capability, no published port and only volume mounts on the task-only internal network. Bootstrap and runner secrets use separate volumes; the runner receives only the migration password. Secrets are staged through stdin, kept out of argv and redacted from captured output.

## Host lifecycle and evidence custody

The host orchestrator performs the ordered lifecycle required by the mandate: authorization; strict preflight; exact image verification; conflict-free resource creation; bounded database bootstrap; restricted runner execution; exact evidence-set finalization; actual copy to the manifest destination; per-artifact destination re-hash; ordered cleanup; and a new Docker inventory proving absence while preserving pre-existing resources.

Partial resource creation, command failure, timeout and `Interrupt` still enter cleanup. A cleanup command returning zero is not sufficient: C15 requires fresh absence inventory. C14 cannot pass on readiness; it requires the actual source set, destination, timestamp, manifest hash and destination verification from `EvidenceTransfer`.

Only `finalized/` with its exact `MANIFEST.sha256` may transfer. Missing, extra, nested, symlinked, overwritten or corrupted artifacts fail closed. After transfer and cleanup, the host writes a separate candidate/manifest-bound result plus companion SHA-256; it binds the transfer record, C15 and C01–C15 verification. Even a fully successful execution stops at `EVIDENCE_READY_FOR_INDEPENDENT_REVIEW`. The tooling cannot self-issue a final `PASS`; the required independent reviewer/coordinator must validate the checksummed result and provenance. No runtime evidence exists in the preparation state.

## C01–C15 traceability summary

The full contract—preconditions, stage, input identities, evidence schema, producer, timestamp rule, candidate/manifest binding, hash verification, failure semantics, cleanup implication, authorization and independent verification—is in the condition-contract artifact above.

| IDs | Control | Runtime producer | Independent verification |
|---|---|---|---|
| C01 | Exact immutable runner/PostgreSQL images | Host image inspection | Exact RepoDigest/platform/user/entrypoint comparison |
| C02–C06 | Unique internal task network, no ports, no extra attachments | Host resource ledger and container/network inspection | Fresh exact-set Docker inspection |
| C07–C10 | No default/external routes or egress; runner reaches only intended PostgreSQL | Runner, PostgreSQL and host probes | Network inspect plus positive/negative probe review |
| C11 | No socket, host mount, privilege or added runner capability | Host container inspection | Exact mount/capability/security/user comparison |
| C12–C13 | Least-privilege separate runtime/migration roles | Bootstrap catalog queries and negative `CREATE DATABASE` probes | Fresh `pg_roles`, database-owner, denial and zero-residue queries |
| C14 | Actual bounded checksum-verified transfer | Host `EvidenceTransfer` | Destination re-hash against source manifest |
| C15 | Complete credential/resource cleanup | Host cleanup ledger | Fresh post-cleanup inventories and pre-existing preservation |

## Requirement and authority matrix

| Requirement | Evidence now | Evidence still missing | Authoritative source | Repository-remediable? | New approval? |
|---|---|---|---|---|---|
| Current repository/source binding | Baseline, source commit and deterministic 553-file manifests | Merge identity if Owner merges the PR; build must remain bound to source commit unless re-prepared | Git + coordinator | Complete for prepared source | PR merge is Owner workflow; changed source requires new B package |
| V8 and Package B provenance | Exact V8 and both ballot hashes | Final candidate binding to these exact values | Coordinator-generated post-build package | Generator ready | Authorization B, then C |
| Runner command/environment remediation | Source and passing exact allowlist tests | Immutable image identity and in-image self-test | Authorized builder | Complete in source | B |
| Finite database inventory | Expiry, lease, release, exhaustion, duplicate and cross-candidate tests | Runtime catalog/inventory evidence | Host coordinator | Complete in source | C |
| Host preflight | Strict schema and validator | Fresh authorized host capture | Host coordinator | Complete in source | C |
| Immutable successor image | Dockerfile and reproducible context ready | RepoDigest, inspection and reproducibility evidence | Authorized builder | Build prohibited now | B |
| SBOM/build provenance/CVE status | Required output contract | Actual SBOM, provenance verification and honest CVE coverage | Authorized builder/security tools | Build prohibited now | B |
| Exact successor candidate/manifest | Strict finalizer and validator ready | Actual image/SBOM/build hashes plus exact Owner/coordinator decision ID and token | Coordinator + Owner | Cannot finalize before build | B then C |
| C01–C13 runtime evidence | Contracts and synthetic/fake-host tests | Fresh authorized runtime observations | Host/runner/PostgreSQL | No static substitute | C |
| C14 transfer | Actual transfer implementation and corruption tests | Authorized destination transfer result | Host coordinator | Implementation complete | C |
| C15 cleanup | Resource ledger, failure/interruption cleanup and absence verifier | Authorized post-run inventory | Host coordinator | Implementation complete | C |
| Final verdict | Preparation evidence supports BLOCKED/NOT EXECUTED only; host cannot self-issue PASS | Complete immutable runtime plus checksummed host result and independent review | Coordinator/reviewer | No | C, then independent review |

## Threat model and retained limitations

Primary threats are stale/reordered authorization, candidate substitution, privileged role fallback, credential leakage, unbounded database/resource creation, host-path or Docker-socket escape, egress, evidence mutation/overwrite, transfer corruption and residual resources. Strict canonical JSON/hash binding, exact manifests, `NOCREATEDB` roles, volume-only isolation, output redaction, one-use inventory, finalized evidence sets and fresh cleanup inventories address these threats within the prepared scope.

The following approved limitations remain visible and are never reported as passed controls:

- exact pre/post worktree fingerprint: `INDETERMINATE`;
- Docker default bridge change: `UNATTRIBUTED_CHANGE`;
- OS/image CVE analysis: incomplete until actual authorized build evidence records the available coverage;
- upstream signed provenance: unverified;
- authorization expiry, revocation and technical single-use: not implemented. The database pool itself expires and is one-use, but that does not add cryptographic expiry/revocation/single-use to the Owner decision.

## Exact Authorization B input now missing

The Owner/coordinator must author the following canonical compact JSON, exactly one line plus LF, with no additional fields. The current mandate is not this artifact.

```json
{"status":"GATE_C2_SUCCESSOR_BUILD_AUTHORIZED","request_id":"POS-2A-B2-TOPOLOGY-C-GATE-C2-SUCCESSOR-BUILD-3","build_request_sha256":"d7c13067262b740f51a122dc535eb43787017c8f7169c7b9e90533feed361453","source_commit":"f6c0b370439a4fca9f219646263d9f5c44229f1e","source_manifest_sha256":"fb51f4a2f1a0e2c818f742ea13182e7f41ebdeaf3f046d527d5a5811c3fe74f4","build_context_sha256":"b7425ef66ef3f5cc91b1f41e9e82dc46c8a3c705f7d91e3ecb190d61d01accf3"}
```

Its separately supplied SHA-256 and the exact materialized context path must validate through `validate-successor-build-decision`. That validator re-hashes the complete source manifest, file modes, file set, context identity and absolute in-context Dockerfile/build command before accepting the Owner decision. Authorization is limited to the exact one-build request; a failed preflight or changed source/context requires a fresh decision. It authorizes none of the operations excluded in the request.

## Exact Authorization C fields later required

After the authorized build produces actual immutable outputs and the coordinator finalizes the package, the Owner/coordinator must supply canonical compact JSON with exactly these five fields:

```json
{"status":"GATE_C2_EXECUTION_AUTHORIZED","decision_id":"<EXACT VALUE FROM FINAL SUCCESSOR CANDIDATE>","attestation_token":"<EXACT OWNER/COORDINATOR VALUE FROM FINAL SUCCESSOR CANDIDATE>","candidate_sha256":"<ACTUAL FINAL SUCCESSOR CANDIDATE SHA-256>","execution_manifest_sha256":"<ACTUAL FINAL SUCCESSOR MANIFEST SHA-256>"}
```

Those four exact successor values do not exist yet and must not be copied from historical evidence or invented during preparation. The finalizer accepts Owner/coordinator-supplied values but never generates them. Authorization C remains invalid until the decision bytes and separately supplied SHA-256 pass the strict validator.

## Operator and recovery boundary

Before Authorization B, the only valid next action is Owner/coordinator review of the exact build request and decision above. After B, re-run source/context hash validation, validate decision bytes, perform one exact build, capture all required evidence, independently review it, then finalize the candidate/manifest. Do not start proof containers.

After Authorization C, the host CLI must run from the exact clean source commit with contract files mode `0444` and secret files mode `0400`. Any mismatch stops before Docker/database effects. On failure, timeout or interruption, preserve the checksummed host result and destination evidence if valid, run cleanup, inventory residuals and report `FAIL` or `INDETERMINATE`; never retry with broader privileges or reuse a consumed database lease. On technical success, submit the runner manifest, post-cleanup host result and its SHA-256 to the required independent reviewer/coordinator; only that review may issue the final Gate verdict. Production, runtime activation and Milestone 2B remain out of scope.
