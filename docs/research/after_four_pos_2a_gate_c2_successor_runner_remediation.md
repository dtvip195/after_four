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

The exact technical contract, artifact identities, C01–C15 matrix, threat model and operator boundary are in the [successor execution specification](../architecture/after_four_pos_2a_gate_c2_successor_execution_specification.md). Prepared source commit `bfd67650f0e273228e25279ae1687b871b58a361` materializes to source-manifest SHA-256 `1bbb555b03d8a64e4a0484214c2c198491f5165b84ad26ac1d2f91feddc8e407` and build-context identity `8cc80da369d1460e79d8348d384db03a64febbfb724cdc116d432e0b3a8cda18`. No image identity is claimed.

## Gate C2 requirement matrix

| Requirement | Existing evidence | Missing evidence | Authoritative source | Repository-remediable now? | New approval required? |
|---|---|---|---|---|---|
| Current repository binding | Historical manifest binds `8156146...`; integrated baseline is `6935afe...`. | Successor source inventory and baseline hash. | Coordinator package + Owner | Design only | Yes |
| V8 / Package B provenance | V8 and both ballot identities are traceable. | Explicit successor manifest selection of the post-attestation ballot plus preservation of pre-attestation lineage. | Coordinator/Owner | Yes, in successor package | Yes |
| Exact decision schema | Five-key strict JSON validator exists. | Actual Owner-authored decision bound to successor candidate and manifest. | Owner | No | Yes |
| Candidate/validator compatibility | Current candidate states “Canonical attestation token” and “Final execution manifest”; validator requires exact literals “Canonical attestation” and “Execution manifest SHA-256”. | Newly generated candidate passing validator unit tests. | Coordinator package | Yes, successor only | Build/package approval |
| Immutable runner identity | Historical digest, platform and UID validate. | Successor image digest, platform, user, entrypoint, command, labels, SBOM and build evidence. | Authorized builder + Owner | Source preparation only | Yes |
| Immutable PostgreSQL identity | Digest `9f4fd4...ae3b`, platform and expected PostgreSQL 18.7 contract are recorded. | Fresh preflight confirmation for the exact execution environment. | Host coordinator | No static substitute | Execution authorization |
| Action 1 credentials | Three-file secret contract exists. | Fresh task credentials and host creation evidence. | Host coordinator | Host orchestrator missing | Yes |
| Action 2 runner environment | UID/mount/status checks and preflight hash validation exist. | Fresh host-preflight artifact for successor resources. | Host coordinator | Contract design possible | Yes |
| Action 3 PostgreSQL wait/isolation | Negative probes are implemented. | Runtime results from both containers. | Coordinator runtime | No | Execution authorization |
| Action 4 role/bootstrap | Separate roles and six historical databases are specified. | Successor bounded one-use database pool and creation evidence. | Coordinator + database adapter | Requires successor | Yes |
| Action 5 identity checkpoint | Exact version/host/port check exists. | Runtime evidence. | Coordinator runtime | No | Execution authorization |
| Actions 6–10 database proof | Commands/spec list exist but have the three confirmed incompatibilities. | Remediated runner, exact inventory, fresh execution output and catalog equivalence. | Successor runner | Yes as a bound successor | Build then execution approval |
| Actions 11–13 evidence assembly/finalization | Closed lifecycle and checksum rules exist. | Fresh complete finalized artifact set. | Coordinator runtime | Unit-testable only | Execution authorization |
| Action 14 credential revocation | Runner can revoke roles and delete secret files. | Runtime revocation result plus host-side secret-volume handling. | Coordinator + host coordinator | Host portion missing | Yes |
| Action 15 transfer readiness | Runner records only `READY_AFTER_FINALIZATION`. | Actual bounded host transfer, checksum comparison and destination identity. | Host coordinator | Host orchestrator missing | Yes |
| Condition 1 exact images | Historical images validate. | Successor runner image identity and fresh PostgreSQL verification. | Authorized builder/host coordinator | No current-image reuse | Yes |
| Conditions 2–6 task network/no ports/no extra networks | Manifest specifies them. | Fresh host inspection evidence. | Host coordinator | Orchestrator missing | Yes |
| Conditions 7–10 no route/egress and only intended DB reachability | Runtime probes partly exist. | Runtime proof plus host-side network inspection. | Runner, PostgreSQL and host coordinator | No static substitute | Execution authorization |
| Condition 11 no socket/mount/privilege/capabilities | Manifest and runner checks exist. | Fresh container-create/inspect evidence. | Host coordinator | Orchestrator missing | Yes |
| Conditions 12–13 least privilege/separate roles | Adapter verifies both roles are non-superuser and `NOCREATEDB`. | Successor pool ownership/grants and runtime role evidence. | Database adapter | Requires successor | Yes |
| Condition 14 bounded verified transfer | Lifecycle validates finalized files only. | Host transfer artifact binding source manifest, exported archive hash, destination and post-transfer verification. | Host coordinator | Orchestrator missing | Yes |
| Condition 15 complete cleanup | Runner ends before host cleanup. | Positive inventory of task-created resources, ordered removal results, absence verification and preserved pre-existing inventory. | Host coordinator | Orchestrator missing | Yes |
| Recorded exceptions | Worktree `INDETERMINATE`, default bridge `UNATTRIBUTED_CHANGE`, OS CVE analysis incomplete, upstream signed provenance unverified. | Explicit carry-forward in successor ballot and decision. | Owner | Documentation only | Yes |

## Exact missing Owner/coordinator input

The coordinator preparation package is complete. The immediate missing input is the exact canonical six-field Authorization B JSON bound to build-request SHA-256 `83a70e7fabc4fe443df4febacea490bec2fcd5cfb363f5be2e1caf5d1ee2e5fb`, as specified in the successor execution specification. The current mandate does not supply it, so the successor image, SBOM, build evidence, candidate and execution manifest do not exist.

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

- Pure successor contract/unit/integration/security suite: 53 runs, 240 assertions, 0 failures.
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

The smallest valid next step is Owner/coordinator issuance of the exact Authorization B JSON for the immutable build request. Only after that one build and independent acceptance may the coordinator generate the exact successor candidate/manifest and the Owner issue Authorization C. Static review and synthetic tests are not Gate PASS evidence.
