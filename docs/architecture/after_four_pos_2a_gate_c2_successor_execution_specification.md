# AFTER FOUR — POS-2A B2 Topology C Gate C2 successor execution specification

**Document status:** ACTIVE

**Date:** 2026-12-01

**Development baseline:** `e67e634290b493f9960025da7fc434d8cea1df4d`

**Cycle 10 implementation commit:** `ac6fd0b67a80a096edd66bd9a78bb7986ca12e27`

**Current state:** `BUILD 9 BLOCKED BEFORE AUTHORIZATION C — BUILD 10 NOT AUTHORIZED OR BUILT — GATE C2 NOT EXECUTED — NO PASS`

This is the current technical execution specification and evidence-routing record for the Gate C2 successor. It is not an authorization artifact, does not grant Authorization B or Authorization C, and does not approve or record a human Owner decision. Build 9 produced a successor image but failed mandatory post-build verification; its exact status remains `BUILD_SUCCEEDED_POST_BUILD_VERIFICATION_FAILED_AUTHORIZATION_C_NOT_ISSUED_GATE_NOT_EXECUTED`. No Build 10 image exists. Gate C2 has not executed and has no PASS. A fresh Authorization B must precede one exact Build 10; Authorization C must later bind an actual passing successor candidate, scan evidence and execution manifest before any Gate container, database or proof action.

Reviewers following the human-Owner path must use the canonical Owner package v2 and its bound null decision template. The existing delegated package, record and Build 9 Authorization B are preserved as historical execution evidence; none may be replayed for Build 10. A future delegated Build 10 path must use a fresh source/context/request/core binding and fresh B envelope after all Cycle 10 prerequisites pass. Historical values are retained only in the explicitly labelled historical section and must not be copied into a current decision or envelope.

The historical 2026-12-01 delegated assessment correctly stopped because the former contract could not represent delegated provenance and the V3 scanner contract was incompatible with real Grype 0.121.3 output. The delegated-authority chain then authorized and consumed one exact Build 9 B. Cycle 10 fixes the real Grype 0.121.3 shape, pins the BuildKit frontend and SBOM scanner, binds a captured builder identity and emits independently checkable network-delta details. These contract remediations do not satisfy the approved zero-High/Critical policy: the best measured supported standard base still has 10 High findings. Decisions 01–05 remain bounded historical acceptances with fresh controls; Decision 06 still requires pinned assets and a passing scan; Decision 07 was consumed for Build 9 and does not authorize Build 10. The human Owner package and its template remain 7/7 null and are not rewritten.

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

## Current canonical artifact routing

| Artifact | Exact identity | Classification and validation |
|---|---|---|
| Development baseline | Git `e67e634290b493f9960025da7fc434d8cea1df4d` | Delegated-authority implementation baseline. It is not the build-source identity. |
| Cycle 10 remediation source | Git `ac6fd0b67a80a096edd66bd9a78bb7986ca12e27` | Current tested implementation. No Build 10 source manifest, context, request or authorization has been frozen. |
| Executed Build 9 source | Git `0f883598b7cd969287cdf2971a7b4f9f89a97159` | Historical exact source; independently materialized, authorized once and built. It cannot be reused for Build 10. |
| Source manifest | SHA-256 `e38e741a2ede3c599d6df0eb17a1e6a8c0212804af67fc1b44993ad4f1d537c8`, 581 tracked files | Current manifest derived from the exact source commit. |
| Build-context identity | SHA-256 `f5db73967156cad30f141dacc80c2f58a01db13844f03858df9ed02608616dea` | Historical Build 9 deterministic identity. A Build 10 identity does not exist. |
| Current Build Dockerfile | SHA-256 `51eceaa7840be7b4bac7810a8f6bb1c14fbd26404668993afb0d44d9d93eec2d` | Cycle 10 pins `docker/dockerfile:1.7` by exact digest. Historical Build 9 used Dockerfile SHA-256 `06a6c265...67ef5`. |
| Command contract | [`command-contract.json`](../research/pos-2a-gate-c2-successor/command-contract.json), SHA-256 `5e100651935aa00b5567d48d1acd0ea361693e92e1ac776aa22a92434d9ba884` | Successor; delegated B/C artifact names and runner contract are current. |
| Condition contract | [`condition-contract.json`](../research/pos-2a-gate-c2-successor/condition-contract.json), SHA-256 `b784be0905defe69e29ce49b8f4a492521600ed89d788d9a2192bdb2df0d2ad2` | Successor; complete C01–C15 machine traceability. |
| Build request | [`successor-build-request.json`](../research/pos-2a-gate-c2-successor/successor-build-request.json), SHA-256 `dc2e0db565b7fc7ca7d9cf6d3daa7d3e417c439a8f322121db4e47b20a722179` | Historical exact Build 9 request. Its separately issued B was consumed; this package is not a Build 10 request. |
| Proposed Authorization B core | [`authorization-b-core.json`](../research/pos-2a-gate-c2-successor/authorization-b-core.json), SHA-256 `87e60ee758d24caf84ae5883dde233e4b6bbffed861dd7bac3579d82316345ae` | Historical exact Build 9 core. It cannot authorize a new build. |
| Authorization B review wrapper | [`authorization-b-review-package.json`](../research/pos-2a-gate-c2-successor/authorization-b-review-package.json), SHA-256 `6175409dfb8525789420bb88cd6b27036ae8afda256f399ba326c3a6e65a4eb9` | Historical pre-issuance wrapper; `NOT_AUTHORIZED` by itself. |
| Delegation | [`delegation.json`](../research/pos-2a-gate-c2-successor/delegation.json), SHA-256 `d975bf4c8884dbcf2bd8256f10c57b172f777dae7a472a8860ce186b590e607c` | Active exact-workstream delegation. Owner instruction is hash-bound but not digitally signed; local clock is unattested. |
| Delegated decision catalog | [`delegated-decision-package.json`](../research/pos-2a-gate-c2-successor/delegated-decision-package.json), SHA-256 `09b09d6f261ec4c6ea1c7ec7b3266eaed156493e3470a491c2dfab2b8c52e483` | Seven allowed-outcome catalogs; explicitly `NOT_AUTHORIZATION`. |
| Delegated decision record | [`delegated-decision-record.json`](../research/pos-2a-gate-c2-successor/delegated-decision-record.json), SHA-256 `f4284402316d4fa477e6c65a292f9e2fef8e7214c3ce1f62947ccfd874500011` | Seven final bounded decisions with exact Build 9 source/request/core bindings and immutable Build 4/5/6 failures. Decision 07 permits only separate Build 9 B issuance evaluation. |
| Scan asset manifest | [`scan-asset-manifest.json`](../research/pos-2a-gate-c2-successor/scan-asset-manifest.json), SHA-256 `9f7dfdc44b6ae9937b2b5752008254a8eec28d462136a64616dd4b2eab46d0a4` | Syft 1.57.2 and Grype 0.121.3 archives match their official release checksum manifests and exact extracted binary SHA-256 values; actual Grype database identity remains a mandatory post-build input. |
| Preparation manifest | [`preparation-manifest.json`](../research/pos-2a-gate-c2-successor/preparation-manifest.json), SHA-256 `cc3108a60e019131e2a7e1a80b146f2eaa4cd5a3963d3e011f38e31782c94405` | `DELEGATED_DECISIONS_COMPLETE_AUTHORIZATION_B_PENDING`; preserves Build 4/5/6 failures and consumed authorization hashes. |
| Owner decision package v2 | [`owner-coordinator-decision-package.json`](../research/pos-2a-gate-c2-successor/owner-coordinator-decision-package.json), SHA-256 `2604f3d315d9ad4b7a007eb6e5b0b0d38e77a2d3befcdf9602aebc4a4ea6298e` | Current Owner/coordinator decision source of truth; all seven decisions remain null; no authority. |
| Bound null decision template | [`owner-decision-record-template.json`](../research/pos-2a-gate-c2-successor/owner-decision-record-template.json), SHA-256 `a293eee6be307e45afdadf50086ce514400bf6b452e79b4ad8426a1e27192447` | Current evidence-bound recording template; every `owner_decision` is null; `NOT_AUTHORIZED`. |
| Authorization C template | [`authorization-c-template.json`](../research/pos-2a-gate-c2-successor/authorization-c-template.json), SHA-256 `683e6f4c5222c84471597d7c662905fcdf27a316cb73b765da42e47005e1de31` | Proposed five-field shape only; `NOT_READY` and `NOT_AUTHORIZED`. |
| PostgreSQL | `postgres@sha256:9f4fd4aa918f52ae3d6f3b687f1de90d8f867cd4d520021545a9a50c120eae3b`, version `18.7` | Exact disposable-proof input; upstream signed provenance remains unverified. |
| Build 9 image and build evidence | [`build-9-execution-evidence.json`](../research/pos-2a-gate-c2-successor/build-9-execution-evidence.json), image `after-four-b2-topology-c-successor@sha256:da62035ce0d7c327f9317e8b97a02fb64ab7d0be7144b079055341970a0b3bc0` | Historical failed post-build evidence only; B consumed, C not issued, no candidate finalization and no Gate execution. |
| Build 10 request, B, image, SBOM, candidate and execution manifest | Not available | Blocked before B by the zero-High/Critical prerequisite. Historical identities cannot fill these fields. |

## Historical and superseded identities

The identities below are preserved for provenance. They are not current routing targets and grant no authority.

| Historical artifact | Exact identity | Disposition |
|---|---|---|
| Pre-delegated Build 3 source | Git `099bc60f1c0764681bcfb45a4ba7267ea890267b` | Superseded by delegated-authority, lifecycle, host-boundary and V4 scan-contract source changes; never built. |
| Pre-delegated Build 3 source manifest and context | `061bcfd6ef74b98fac96960547072279f36689e7aa67794aa60311d18025500a`; `0d43b9b779686e102da9953233b307149680829e6d9be9d0790f2303b7df4c74` | Superseded deterministic identities; historical only. |
| Pre-delegated Build 3 request/core/wrapper | `00f828836eaa9f91639ec6723235eb4340fafd29bc1da86c2e16aa558a9cda4e`; `68d0d6bd3af27bcc1c7b9f83927f9e13122be6a6289ca31dec6ae641353cb06a`; `e6b92f7ba68763aa2caddc4be6a25c73f2b10ff377203ac0f590c57a4bad3510` | Superseded, unissued review material; must not be used for a current authorization. |
| Pre-delegated preparation manifest | `a7e041f5881ee54a5bae0667a552fb30f92c3b19b157c45e15d5b8ea4e7383ed` | Historical pre-delegated preparation index. |
| Failed Build 4 source/manifest/context | Git `0a7496159353fe0201dfd32057eef6b6b9442c5a`; `251bc35687648c98aa5f16daead395d383924a15320222dcefa9c6bb4a70e0f6`; `bffcfe36dd6c429a783babffe53d4bbe010d1f1b92965cabc7a5d4fcb01d6987` | Superseded by the minimal local-OCI named-context remediation; historical only. |
| Failed Build 4 request/core/wrapper | `fc6669eb3dcd3c43a571248f1d9183ccf66f8e4450c1a8ea1a922127ef90e558`; `81a92496cbda61db681bd70851d8dac7039497a8d16c13d7c97df9cd97de67da`; `42e0b483b8281f70f8a31decccd5c84007f0bbd8aeff5dabe3f981563d002c77` | Authorization B was issued and consumed exactly once. The build failed before image creation when BuildKit attempted an unauthorized registry lookup. None of these values may be reused. |
| Failed Build 4 authorization/build evidence | envelope `32f5a237394a8cc9d900b9f3af2230e85439956fe68cb9a44b8df0ec3cec2d30`; consumed ledger `b39a16b0aa921e698b091190e370c779c896e0baa8158a2a60c3ed65e796257d`; build log `a5fc0bae646a9922c10b271304a00fa293caf05d7b0f222b09447ba2aaded1f7` | Immutable failed-attempt evidence; result `FAILED_BEFORE_IMAGE_CREATION`, with zero worktree and Docker-network delta. |
| Pre-Build-5 preparation manifest | `001dc5963afe2efe530439e6b881fdb654c3809e61fcb15b163241571bd1a53b` | Historical Build 4 preparation index before the failed attempt. |
| Failed Build 5 source/manifest/context | Git `6d50a2dddc5b1e6f5dd54fbb89e9d682a4b2c6ec`; `1f3749c09caa848c92b7a4654d0fa03ccf946777fac9d59b8ef1f36062bacfae`; `f607abdd4e5e7cb5d45c860424c2835cac337e435af98b1aae42bef3a613560e` | Superseded by the minimal tested in-image load-path remediation; historical only. |
| Failed Build 5 request/core/wrapper | `59ebff7a64df68e4e116aba7eab9e4c8ae8a387bbf5f27d94f2131c50faa6a7b`; `6a1e249b3cc9721727eaed61a41d12e391725d7a335e5de8fba579d47138506d`; `bf40461ebbf505d465521525830d1ba7dcf769a0f77f322ff2650923a83bf053` | Authorization B was issued and consumed exactly once. The OCI input worked, then the build failed before image creation because the in-image test command lacked `/usr/local/lib`. None of these values may be reused. |
| Failed Build 5 authorization/build evidence | envelope `77c0a61c45388645dc99e75dd96da8e32d89552f087ea806b8d20fac5b53d703`; consumed ledger `f0f3bb2386b07557b00ce7f4a43298660af57637f8817ffea094d16659b7a050`; build log `6f616973cd4275e56ee8ec2d6538c9f9cb4b605e02df3bb53d0f874e7cdc3b4b` | Immutable failed-attempt evidence; request-bound worktree was unchanged, no image was created, and the Docker default bridge changed identity, so the network comparison is retained as FAIL rather than normalized. |
| Pre-Build-6 preparation manifest | `db0ef426f1023f61bb29329e1d9e4a1b137fa7e761978f34a9acdf853dc17a50` | Historical Build 5 preparation index before the failed attempt. |
| Failed Build 6 source/manifest/context | Git `773ccada25f2c98bed1cae68184403316f19f43d`; `aaabf1429087f0352ed2629dd117de94071f9eabd5b40a88216444b6ae246866`; `54fe3c17ded176fdc1d0b58d0cfc606bb949bf16b753188fa873f5b6d11a6ff6` | Superseded by the installed-runner-only image smoke test and network-none remediation; historical only. |
| Failed Build 6 request/core/wrapper | `8a97e27464a7ac663195685e3a71921055648ba0255c26b16e95d41cb016c8e8`; `0021319c6c98257a7d71d808fb4373d9886a8a9dabadeb36a8593060b87346ac`; `26e5a38bc7936c08c73ba55ca4a14d8a50315c15b5f299dfd0362454fb3ceaea` | Authorization B was issued and consumed exactly once. The build failed before image creation because the image attempted host-only tests without host-only executables. None of these values may be reused. |
| Failed Build 6 authorization/build evidence | envelope `90bb3f661d88c0cca77a101077abefe74070a4061a6d4c0e307265a263b23539`; consumed ledger `86712fa17357048d64a2dee53299d06f9eb836931894480fe9306ce6999abaa1`; build log `f8cbe212b75b294e9f72970fbf0c9605681c8f551484ed79df8b7bcb6c20feaf` | Immutable failed-attempt evidence; worktree unchanged, no image created, Docker default bridge changed identity, so network comparison remains FAIL. |
| Unissued intermediate Build 7 source | Git `4344cdc8e509b5193a3a82f64d59a1c4ed69ab43`; manifest `8a74ef37c840d9158aae608574748dc5f6741959e1d9803297ba0087cdb37039`; context `45d8d2eea9a99d4fc9900449e7ff109b348380918c7d04b534d0093e6fb9b96c` | Independently materialized, never authorized or built, then superseded before issuance by fail-closed `--network=none` hardening. |
| Unissued intermediate Build 8 source | Git `d2c5b9686aa0c918198d1b6e78753b41ae66a808`; manifest `ad72e10982c29995b57e0f71ab56599192b0d045126de0417e604d0bb2a2e1f5`; context `96abbaaa7a81c0946af7d658db5ee618fb8b8ddd499192ec0533849988918cac` | Independently materialized, never authorized or built, then superseded before issuance to synchronize the B-package validator with the exact network-none command. |
| Pre-Build-8 preparation manifest | `68a26bea9916262d8b8c6ba3f4913cd13b988059b2afc7299832a9a041f10968` | Historical Build 6 preparation index before the failed attempt. |
| Earlier preparation mandate | attachment SHA-256 `a710c2400991394fecd793d4beaca147ea26d8c7c3b3c0f6bb517849903129c2` | Authorization A-era preparation evidence only. |
| Earlier development baseline | Git `1d65c43fb58296fddd13785f228b9409b31c7a83` | Historical integrated starting point. |
| Pre-V3 source | Git `6a79245b6cb24a65b7830018ee39e392a19b647f` | `HISTORICAL_REPORTED_VALUES_ONLY`; superseded when selected V3 scan input changed. |
| Pre-V3 source manifest | `8c41227ce96277026088c56cd21c22f8c598ee651cac89bc655a44b4f3cfc11e` | Historical only. |
| Pre-V3 build context | `dcca038aa04b73f86559ff72fc8819d35e849cb3b69407ca23f26b613a20c82a` | Historical only. |
| Pre-V3 build request | `22302fabfbb530118a9214e6313afc37cfddc6878b1ec657060d1b5b85285c8b` | Superseded unissued review material; must not be used for a current decision. |
| Pre-V3 proposed B decision | `c9aa4f2dd0e8305c0abe5d49c3a2877dfa2242b89baaf3240b2cd77bb19f0228` | Superseded unissued proposed bytes. |
| Pre-V3 review wrapper | `c9278e9cfea450281bd4d043fde1e0b07088e32b809331cd2714314f17d5c478` | Superseded unissued review material. |
| Pre-V3 preparation manifest | `48d4a89cb3e682d154ec5a3f63987d65e3d6fd3f17fdfc1cb5064a1fcf0e14ac` | Historical preparation index. |
| Historical V8 proposal | SHA-256 `a6f0306dbd7d5893784ae2ac194a37582a57ba68d42e8973bf410df571edeb2d` | Historical, noncanonical, no execution authority. |
| Package B ballots | pre-attestation `b29e86db316032a9e058f51ec60a1195e7459723db904e891464b9b27529a8dd`; post-attestation `d0095552185f2b5df071fc51b73a0369dd242f41a7d76348d18e356468d08e41` | Historical approved lineage; successor candidate must preserve both and select the post-attestation ballot as the runner lineage. |
| Historical immutable runner | `after-four-b2-topology-c-runner@sha256:51840070159d7b028ff26020879fd55a2a516f0729127e4c27b863899c57769f` | Historical base only; not executable for this successor. Upstream signed provenance remains unverified. |
| Historical candidate/manifest/SBOM | `7ac206...384a`; `440d16...249e`; `047478...bbb` | Re-hashed from machine-local preserved evidence; historical only. |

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
| Current repository/source binding | Cycle 10 implementation commit plus historical Build 9 identities | Fresh Build 10 source commit, manifest and context after blocker resolution | Git + coordinator | Implementation complete; Build 10 identity absent | Fresh B package required |
| V8 and Package B provenance | Exact V8 and both ballot hashes | Final candidate binding to these exact values | Coordinator-generated post-build package | Generator ready | Authorization B, then C |
| Runner command/environment remediation | Source and passing exact allowlist tests | Immutable image identity and in-image self-test | Authorized builder | Complete in source | B |
| Finite database inventory | Expiry, lease, release, exhaustion, duplicate and cross-candidate tests | Runtime catalog/inventory evidence | Host coordinator | Complete in source | C |
| Host preflight | Strict schema and validator | Fresh authorized host capture | Host coordinator | Complete in source | C |
| Immutable successor image | Digest-pinned frontend/scanner contract ready; historical Build 9 image retained | Fresh Build 10 RepoDigest, inspection and reproducibility evidence | Authorized builder | Build 10 blocked before B by scan policy | Fresh B after blocker resolution |
| SBOM/build provenance/CVE status | Build 9 exact SBOM/Grype evidence plus Cycle 10 contract regression fixtures | Supported base/remediation with zero High/Critical, then fresh exact output | Authorized builder/security tools | Current measured alternatives fail policy | Fresh B then post-build review |
| Exact successor candidate/manifest | Strict finalizer and validator ready | Actual image/SBOM/build hashes plus exact delegated decision ID and token | Delegated finalizer input | Cannot finalize before build | B then C |
| C01–C13 runtime evidence | Contracts and synthetic/fake-host tests | Fresh authorized runtime observations | Host/runner/PostgreSQL | No static substitute | C |
| C14 transfer | Actual transfer implementation and corruption tests | Authorized destination transfer result | Host coordinator | Implementation complete | C |
| C15 cleanup | Resource ledger, failure/interruption cleanup and absence verifier | Authorized post-run inventory | Host coordinator | Implementation complete | C |
| Final verdict | Preparation evidence supports BLOCKED/NOT EXECUTED only; host cannot self-issue PASS | Complete immutable runtime plus checksummed host result and independent review | Coordinator/reviewer | No | C, then independent review |

## Threat model and retained limitations

Primary threats are stale/reordered authorization, candidate substitution, privileged role fallback, credential leakage, unbounded database/resource creation, host-path or Docker-socket escape, egress, evidence mutation/overwrite, transfer corruption and residual resources. Strict canonical JSON/hash binding, exact manifests, `NOCREATEDB` roles, volume-only isolation, output redaction, one-use inventory, finalized evidence sets and fresh cleanup inventories address these threats within the prepared scope.

The following approved limitations remain visible and are never reported as passed controls:

- exact pre/post worktree fingerprint: `INDETERMINATE`;
- Docker default bridge change: `UNATTRIBUTED_CHANGE`;
- Build 9 OS/image CVE analysis: complete for the pinned evidence and failing policy with 658 High, 91 Critical and one matcher-ignored Critical; applicability/reachability beyond available package evidence is not asserted;
- upstream signed provenance: unverified;
- authorization expiry, revocation and technical single-use: locally implemented with an atomic ledger and fail-closed validation, but the local clock is unattested and copied state cannot be made globally authoritative outside this controlled workspace.

## Historical Build 9 Authorization B core — consumed and not reusable

The human Owner decision sources of truth remain the Owner package v2 and its bound null template; all seven human `owner_decision` values remain null. The delegated path used the separate delegation and seven-decision record to issue and consume a Build 9 envelope. The compact six-field JSON below is the historical core carried by that envelope. This specification does not issue an envelope, and these bytes must not be reused for Build 10. Core validation alone is insufficient.

```json
{"status":"GATE_C2_SUCCESSOR_BUILD_AUTHORIZED","request_id":"POS-2A-B2-TOPOLOGY-C-GATE-C2-SUCCESSOR-BUILD-9","build_request_sha256":"dc2e0db565b7fc7ca7d9cf6d3daa7d3e417c439a8f322121db4e47b20a722179","source_commit":"0f883598b7cd969287cdf2971a7b4f9f89a97159","source_manifest_sha256":"e38e741a2ede3c599d6df0eb17a1e6a8c0212804af67fc1b44993ad4f1d537c8","build_context_sha256":"f5db73967156cad30f141dacc80c2f58a01db13844f03858df9ed02608616dea"}
```

The Build 9 core SHA-256 is `87e60ee758d24caf84ae5883dde233e4b6bbffed861dd7bac3579d82316345ae`; the historical review wrapper SHA-256 is `6175409dfb8525789420bb88cd6b27036ae8afda256f399ba326c3a6e65a4eb9`; the issued envelope SHA-256 is `f564723084d6af6e1c7d41ccb4e91e083a54167f9abeccc72b6059815cb89d6c`; and the consumed ledger SHA-256 is `21ad5c85e75ec73797726df03077c909eecb0454863759319c69f56a012b7a3e`. Cycle 10 adds a v2 request contract that also binds canonical builder identity bytes, immutable frontend/scanner digests and selected platform manifests. The public validator rejects missing or mutated identity bytes, expired/revoked/mismatched state, and consumed authorization. A valid future B remains limited to one exact build and never authorizes Gate C2 execution.

## Exact Authorization C fields later required

After an authorized build produces actual immutable outputs and the finalizer creates the package, delegated Authorization C issuance must carry canonical compact core JSON with exactly these five fields inside a separately validated delegated envelope:

```json
{"status":"GATE_C2_EXECUTION_AUTHORIZED","decision_id":"<EXACT VALUE FROM FINAL SUCCESSOR CANDIDATE>","attestation_token":"<EXACT OWNER/COORDINATOR VALUE FROM FINAL SUCCESSOR CANDIDATE>","candidate_sha256":"<ACTUAL FINAL SUCCESSOR CANDIDATE SHA-256>","execution_manifest_sha256":"<ACTUAL FINAL SUCCESSOR MANIFEST SHA-256>"}
```

Those exact successor values do not exist yet and must not be copied from historical evidence or invented during preparation. Authorization C remains invalid until the core and envelope bind the candidate, execution manifest, exact B, image digest, platform, platform manifest and validated scan evidence, and the live ledger reports `ISSUED`.

## Operator and recovery boundary

Before any Build 10 Authorization B, first resolve the zero-High/Critical blocker without suppression, VEX, exception or policy weakening. Then freeze and independently validate a fresh source commit, manifest, context, v2 request, canonical builder identity, delegated decision binding and B core. The ledger must preserve immutable consumed Build 4/5/6/9 entries. After a valid fresh B, capture pre-build controls, consume B exactly once for the exact build, capture all required evidence, and finalize a candidate only if every post-build condition passes. Do not start proof containers before separately issued Authorization C.

After Authorization C, the host CLI must run from the exact clean source commit with contract files mode `0444` and secret files mode `0400`. Any mismatch stops before Docker/database effects. On failure, timeout or interruption, preserve the checksummed host result and destination evidence if valid, run cleanup, inventory residuals and report `FAIL` or `INDETERMINATE`; never retry with broader privileges or reuse a consumed database lease. On technical success, submit the runner manifest, post-cleanup host result and its SHA-256 to the required independent reviewer/coordinator; only that review may issue the final Gate verdict. Production, runtime activation and Milestone 2B remain out of scope.
