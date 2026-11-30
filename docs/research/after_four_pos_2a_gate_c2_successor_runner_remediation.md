# AFTER FOUR — POS-2A Gate C2 successor-runner remediation assessment

**Document status:** ACTIVE

**Date:** 2026-11-30

**Development baseline:** `6029c5196f112dd10c05407e08ff6ca63fd52867` (PR #146 merge)

**Assessment boundary:** Successor preparation implementation, synthetic/fake-host tests and a focused non-Gate disposable PostgreSQL test. The successor image was not built. Gate C2, its coordinator proof, Gate SQL/migrations and Gate evidence export were not executed.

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

The three incompatibilities and the host gaps are now remediated in prepared source under `tools/gate_c2/`. The successor uses the valid Rails schema task; scopes the proof flag to bounded proof commands; leases from an expiring candidate/manifest/execution-bound pool; preserves `NOCREATEDB`; validates strict build and execution decisions before side effects; implements isolated Docker orchestration; performs actual checksum-verified transfer; and independently verifies cleanup after success, failure, timeout and interruption.

The exact technical contract, artifact identities, C01–C15 matrix, threat model and operator boundary are in the [successor execution specification](../architecture/after_four_pos_2a_gate_c2_successor_execution_specification.md). Prepared source commit `1d87f1b94f7b50b98919447794a00fd7a1c5f454` materializes to source-manifest SHA-256 `55e1d740ac4bb1ac86aad819409e3d78f59bff9f27e7c4f8b4a17f238918aca6` and build-context identity `40f444ce6b73994e33bef9c413729b86fbd7048680550f3b03ff7219610676ca`. No image identity is claimed.

## Gate C2 requirement matrix

| Requirement | Evidence hiện có | Evidence còn thiếu | Nguồn có thẩm quyền | Remediation trong repository? | Approval mới? |
|---|---|---|---|---|---|
| Repository/source binding | Baseline `6029c5…`, source `1d87f1b…`, deterministic 553-file source manifest and context identity | None for preparation; a changed source requires a new package | Git + coordinator | Complete | B must bind these exact identities |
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

The coordinator preparation package is complete. The immediate missing input is the exact canonical six-field Authorization B JSON bound to build-request SHA-256 `4407bdbe1cc85d5b054736c1a121799e88287ef953c5635b64ca1adc477f1814`, as specified in the successor execution specification. The current mandate does not supply it, so the successor image, SBOM, build evidence, candidate and execution manifest do not exist.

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

## Verification completed on prepared source

- Pure successor contract/unit/integration/security suite: 63 runs, 289 assertions, 0 failures.
- Synthetic host failure-path integration: 2 runs, 28 assertions, 0 failures; invalid binding, command failure, transfer corruption and cleanup residuals cannot become PASS and produce checksummed non-PASS host results where applicable.
- Synthetic PostgreSQL 18.7 role-security integration: 1 run, 4 assertions, 0 failures; both runtime and migration roles were denied `CREATE DATABASE`.
- Synthetic isolated-network probe: no default route, both external probes blocked, and the temporary network was removed and verified absent.
- Focused Rails Gate-pool helper integration on disposable PostgreSQL 18.7: 2 examples, 0 failures.
- Full backend suite on disposable PostgreSQL 18.7 with matching PostgreSQL 18.7 client: 562 examples, 0 failures, randomized seed `14099`.
- An earlier full-suite attempt with host `pg_dump` 14.9 produced 14 version-mismatch failures against server 18.7; the environment mismatch was corrected by selecting the installed 18.7 client, not by modifying application or test behavior.
- Packwerk validation/dependency check: no offenses or stale violations.
- RuboCop: 442 files, no offenses.
- Brakeman 8.1.1: 0 errors, 0 security warnings.
- Bundler Audit: 0 vulnerabilities against ruby-advisory-db commit `c87703e7f2c64f8745ce032711308a17d10cda55`.
- Documentation verifier: 207 Markdown documents and 30 canonical declarations pass.
- Build-context materialization repeated twice with identical canonical source/context identities and no accepted symlinks.

These are preparation checks. They are not a successor image build, Gate C2 proof, C01–C15 runtime evidence or PASS verdict.

## Status and next step

`GATE_C2: BLOCKED — NOT EXECUTED — NO PASS`

The smallest valid next step is Owner/coordinator issuance of the exact Authorization B JSON for the immutable build request. Only after that one build and independent acceptance may the coordinator generate the exact successor candidate/manifest and the Owner issue Authorization C. A technically successful execution then still requires independent reviewer/coordinator validation of the checksummed post-cleanup host result before any final Gate verdict. Static review and synthetic tests are not Gate PASS evidence.
