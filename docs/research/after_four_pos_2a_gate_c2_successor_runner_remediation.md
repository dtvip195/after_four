# AFTER FOUR — POS-2A Gate C2 successor-runner remediation assessment

**Document status:** SUPERSEDED

**State:** `HISTORICAL_BUILD_3_REMEDIATION_ASSESSMENT`

**Current routing:** Use the [ACTIVE execution specification](../architecture/after_four_pos_2a_gate_c2_successor_execution_specification.md). Build 3 identities below are superseded, unissued historical evidence and must not be used for delegated Authorization B or C.

**Date:** 2026-11-30

**Development baseline:** `4af5805d8e1e960885c191bb51056060daa41f74`

**Assessment boundary:** Successor preparation implementation, synthetic/fake-host tests and a focused non-Gate disposable PostgreSQL test. The successor image was not built. Gate C2, its coordinator proof, Gate SQL/migrations and Gate evidence export were not executed.

**Current routing:** The canonical Owner/coordinator decision source is [`owner-coordinator-decision-package.json`](pos-2a-gate-c2-successor/owner-coordinator-decision-package.json), SHA-256 `2604f3d315d9ad4b7a007eb6e5b0b0d38e77a2d3befcdf9602aebc4a4ea6298e`. Its bound [`owner-decision-record-template.json`](pos-2a-gate-c2-successor/owner-decision-record-template.json), SHA-256 `a293eee6be307e45afdadf50086ce514400bf6b452e79b4ad8426a1e27192447`, keeps all seven decisions null. Neither artifact grants Authorization B or C.

## Authority and provenance reconciliation

The V8 amendment bundle validates at SHA-256 `a6f0306dbd7d5893784ae2ac194a37582a57ba68d42e8973bf410df571edeb2d`. It is explicitly noncanonical, all 21 choices are unselected, and it grants no Gate C1, Gate C2, Package B execution or implementation authority.

The Package B ballot lineage has two distinct identities: pre-attestation approved ballot `b29e86db316032a9e058f51ec60a1195e7459723db904e891464b9b27529a8dd` and post-attestation ballot `d0095552185f2b5df071fc51b73a0369dd242f41a7d76348d18e356468d08e41`. The historical runner manifest binds the latter. Neither substitutes for a current candidate-bound Gate C2 decision.

The immutable runner is `after-four-b2-topology-c-runner@sha256:51840070159d7b028ff26020879fd55a2a516f0729127e4c27b863899c57769f`. Its final authorization candidate is `7ac2065458148f58b0ea99810ac67b01cdbd64777b0a1c0529613674e0d1384a`, and its execution manifest is `440d1680c3f2f9b05897dcaa2e8f1c339d9650b5d487778e7ecf47b187ab249e`. Those artifacts remain historical and unmodified.

The V8, Owner static-review and runner-build checksum manifests validate. The older disposable-proof manifest cannot be revalidated completely because two absolute-path inputs under the removed recovery specimen no longer exist. Its surviving report remains historical evidence, not a current executable binding.

## Confirmed runner incompatibilities

Static extraction of the immutable image, without starting a container, produced one deterministic validator result:

```text
RUNNER_TASK_UNAVAILABLE
B2_PROOF_FLAG_MISSING
DISPOSABLE_DB_PRIVILEGE_MISMATCH
```

The corresponding causes and minimum successor changes are:

| Finding | Exact cause | Minimum successor remediation | Security boundary |
|---|---|---|---|
| Rails task unavailable | `CommandRunner::COMMANDS["schema_dump"]` calls `bin/rails db:structure:dump`. | Use Rails 8's supported SQL-schema path (`bin/rails db:schema:dump` with the bound `SCHEMA` output path) and test the exact command allowlist. | Do not bypass schema generation or reuse checked-in structure as generated proof. |
| B2 authorization absent | The command environment allowlist omits `B2_DATABASE_PROOF_AUTHORIZED`, and `run_database_spec_group` never sets it. Current integrated RSpec excludes `:b2_database` before lifecycle unless the value is exactly `1`. | Allow only the exact key and set it to `1` only for the bounded database-spec command; add a unit assertion that migration/schema commands do not receive it. | Preserve fail-closed default and exact value; do not remove the RSpec gate. |
| `NOCREATEDB` mismatch | Both task roles correctly use `NOCREATEDB`, while `DisposableMigrationDatabase` issues `CREATE DATABASE` and `DROP DATABASE`. | Bootstrap must pre-create a manifest-bound, finite one-use database pool as database superuser, owned by the migration role. The proof helper leases only declared names, never creates/drops a database, and the host/coordinator removes the pool during bounded cleanup. Size the pool from a precomputed exact proof inventory; exhaustion or reuse fails closed. | Do not grant `CREATEDB`, use bootstrap credentials in RSpec, add a security-definer allocator, or weaken role separation. |

These changes cannot repair the existing image in place. They change coordinator/backend source, manifest schema, build context, image digest, SBOM and candidate binding. A successor runner must therefore receive a new preparation/build authorization and, after immutable artifacts exist, a separate exact execution decision.

## Successor preparation completion

The three original incompatibilities and all five independent-review blockers are now remediated in prepared source under `tools/gate_c2/`. The successor uses the valid Rails schema task; scopes the proof flag to bounded proof commands; leases from an expiring candidate/manifest/execution-bound pool; preserves `NOCREATEDB`; pre-owns and verifies the exact PostgreSQL 18 `PGDATA`; installs runner libraries at the executable's canonical load path; stages the inventory as `10001:10001` mode `0600`; binds the build to an absolute Dockerfile whose complete materialized context is re-hashed; keeps executable Rails specs under `spec/integration`; validates strict build and execution decisions before side effects; performs actual checksum-verified transfer; and independently verifies cleanup after success, failure, timeout and interruption.

The exact technical contract, current artifact identities, C01–C15 matrix, threat model and operator boundary are in the [successor execution specification](../architecture/after_four_pos_2a_gate_c2_successor_execution_specification.md). The remediation closure originally advanced prepared source to `6a79245b6cb24a65b7830018ee39e392a19b647f`, source-manifest SHA-256 `8c41227ce96277026088c56cd21c22f8c598ee651cac89bc655a44b4f3cfc11e` and build-context identity `dcca038aa04b73f86559ff72fc8819d35e849cb3b69407ca23f26b613a20c82a`; those values are now historical and superseded, not current routing.

The current source is `099bc60f1c0764681bcfb45a4ba7267ea890267b`, with source-manifest SHA-256 `061bcfd6ef74b98fac96960547072279f36689e7aa67794aa60311d18025500a` and build-context identity `0d43b9b779686e102da9953233b307149680829e6d9be9d0790f2303b7df4c74`. The current build request SHA-256 is `00f828836eaa9f91639ec6723235eb4340fafd29bc1da86c2e16aa558a9cda4e`; the proposed B decision SHA-256 is `68d0d6bd3af27bcc1c7b9f83927f9e13122be6a6289ca31dec6ae641353cb06a`; and the review-wrapper SHA-256 is `e6b92f7ba68763aa2caddc4be6a25c73f2b10ff377203ac0f590c57a4bad3510`. These are review identities only. No image identity or authorization is claimed.

## Gate C2 requirement matrix

| Requirement | Evidence hiện có | Evidence còn thiếu | Nguồn có thẩm quyền | Remediation trong repository? | Approval mới? |
|---|---|---|---|---|---|
| Repository/source binding | Baseline `4af5805d…`, source `099bc60f…`, deterministic 577-file source manifest and context identity | None for preparation; authorized-run fingerprints must be freshly captured | Git + coordinator | Complete | B must bind these exact current identities |
| V8 and Package B lineage | Exact V8 and both ballot hashes are carried in build/finalization contracts | Actual post-build candidate binding | Coordinator package | Generator complete | B, then C |
| Authorization B schema | Strict canonical six-field validator and exact build request | Owner/coordinator-authored decision bytes and separate SHA-256 | Owner/coordinator | Complete | Yes: B |
| Immutable successor build | Dockerfile, context materializer, exact command and output inventory | RepoDigest, inspection, SBOM, provenance/build evidence and honest CVE coverage | Authorized builder | Source complete; build prohibited | Yes: B |
| Authorization C schema | Strict canonical five-field validator, candidate/manifest binding before side effects | Actual final candidate/manifest values, decision ID, token, decision bytes and SHA-256 | Owner/coordinator after accepted build | Complete | Yes: C |
| Supported Rails task | Exact allowlist uses `bin/rails db:schema:dump` with bound `SCHEMA` | In-image and runtime result | Successor runner | Complete | B then C |
| B2 proof authorization flag | Exact `=1` only for database proof/equivalence; forbidden for migration/dump/load | Runtime command evidence | Successor runner | Complete | C |
| `NOCREATEDB` proof compatibility | Exact 24-database pool, one-use leases, expiry, ownership checks and synthetic PostgreSQL denial test | Authorized bootstrap/catalog/denial evidence | Host coordinator + PostgreSQL | Complete | C |
| Secret separation | Distinct bootstrap and runner volumes; runner receives only migration password | Fresh container/mount inspection and cleanup evidence | Host coordinator | Complete | C |
| C01 exact images | Digest/platform/user/entrypoint validators | Fresh successor image and PostgreSQL inspection | Authorized builder + host coordinator | Complete after build output exists | B then C |
| C02–C06 network/ports/attachments | Internal isolated network contract, exact-member and no-port inspection code; synthetic isolation probe passed | Candidate-bound runtime inspection | Host coordinator | Complete | C |
| C07–C10 routes/egress/intended DB | Runner and PostgreSQL route/egress probes; exact two-member network; intended endpoint check | Candidate-bound probe artifacts | Runner + host coordinator | Complete | C |
| C11 runner restrictions | Read-only root, non-privileged, no added caps/socket/bind and exact user checks | Fresh container inspection | Host coordinator | Complete | C |
| C12–C13 least privilege | Catalog role/owner checks and actual negative `CREATE DATABASE` probes with zero-residue check | Candidate-bound PostgreSQL observations | Host coordinator + PostgreSQL | Complete | C |
| C14 transfer | Actual copy, exact finalized set, source/destination re-hash and corruption tests | Authorized destination transfer record | Host coordinator | Complete | C |
| C15 cleanup | Append-only resource ledger, failure/interruption cleanup, fresh absence verifier and checksummed post-cleanup host result | Authorized post-run inventory | Host coordinator | Complete | C |
| Final verdict | Preparation supports only `BLOCKED — NOT EXECUTED — NO PASS`; successful tooling stops at `EVIDENCE_READY_FOR_INDEPENDENT_REVIEW` | Complete build/runtime evidence, checksummed host result and independent review | Coordinator/reviewer | No static substitute | B, C, then independent review |

## Exact missing Owner/coordinator input

The coordinator review package is complete but explicitly pending. All seven entries in the current Owner package v2 and bound decision template remain null. The current build-request SHA-256 is `00f828836eaa9f91639ec6723235eb4340fafd29bc1da86c2e16aa558a9cda4e`, and the exact proposed six-field decision SHA-256 is `68d0d6bd3af27bcc1c7b9f83927f9e13122be6a6289ca31dec6ae641353cb06a`. Those bytes are not issued Authorization B. The Owner/coordinator must explicitly resolve Decisions 01–06, then Decision 07, and separately issue or decline the exact decision. The successor image, SBOM, build evidence, candidate and execution manifest do not exist.

After an authorized build produces immutable identities, the Owner must provide strict JSON containing exactly these five keys and no others:

```json
{
  "status": "GATE_C2_EXECUTION_AUTHORIZED",
  "decision_id": "<successor decision id from the bound candidate>",
  "attestation_token": "<exact successor canonical token>",
  "candidate_sha256": "<exact successor candidate SHA-256>",
  "execution_manifest_sha256": "<exact successor manifest SHA-256>"
}
```

The actual values must come from the finalized successor candidate and manifest and the JSON must be Owner-authored. The current five-field contract implements no expiry, revocation or single-use field; none may be claimed unless a separately approved successor contract adds and enforces it.

## Verification completed on remediated source

- Pure successor contract/unit/security suite: latest final run is recorded in the closure report; no Gate runtime claim.
- Host failure-path integration: 2 runs, 28 assertions, 0 failures, seed `6173`.
- Exact pinned PostgreSQL 18.7 fresh-volume/role/cleanup integration: 2 runs, 22 assertions, 0 failures, seed `31246`; both runtime and migration roles were actually denied `CREATE DATABASE`.
- Runner UID/inventory/bootstrap-isolation integration: 1 run, 8 assertions, 0 failures, seed `3524`; UID/GID `10001:10001` performed a real lease while UID/GID `10002:10002` could not read the inventory and the separately populated bootstrap volume was not mounted.
- Actual installed runner entrypoint authorization integration: 1 run, 3 assertions, 0 failures, seed `10306`; a complete package reached authorization validation and rejected a stale Owner decision.
- Focused relocated Rails Gate-pool integration on task-owned disposable PostgreSQL 18.7: 2 examples, 0 failures, seed `59247`.
- Packwerk validation/dependency check: no offenses or stale violations.
- Focused RuboCop was attempted against Gate tooling using the backend Rails configuration; it reported 1,218 mostly pre-existing/inapplicable style offenses because that configuration is not scoped to `tools/gate_c2/`. No clean RuboCop result is claimed for the tool tree.
- `git diff --check`, zero executable `_spec.rb` files under `backend/spec/support`, stale-path search, secret-pattern scan and task-resource residue checks passed.
- Build-context materialization repeated twice with identical 577-file canonical source/context identities. The build-binding validator re-hashed every listed file and mode, rejected unlisted/symlink/traversal inputs in tests, and accepted the exact request context. No image was built.

The prior 562-example backend result, Brakeman result, Bundler Audit result and documentation counts remain historical preparation evidence and were not rerun for this remediation.

These are preparation checks. They are not a successor image build, Gate C2 proof, C01–C15 runtime evidence or PASS verdict.

## Status and next step

`GATE_C2: BLOCKED — NOT EXECUTED — NO PASS`

The smallest valid next step is Owner/coordinator resolution of the explicit decisions in the current package; this document does not claim readiness or issue Authorization B. Only after a separately issued valid Authorization B, one exact build and independent acceptance may the coordinator generate the exact successor candidate/manifest and the Owner issue Authorization C. A technically successful execution then still requires independent reviewer/coordinator validation of the checksummed post-cleanup host result before any final Gate verdict. Static review and synthetic tests are not Gate PASS evidence.
