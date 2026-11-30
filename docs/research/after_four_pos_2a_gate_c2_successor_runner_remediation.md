# AFTER FOUR — POS-2A Gate C2 successor-runner remediation assessment

**Document status:** ACTIVE

**Date:** 2026-11-30

**Development baseline:** `6935afee28b29e3147d68a8d001d1856ae17c800` (PR #145 merge)

**Assessment boundary:** Static inspection and successor design only. Gate C2, its coordinator proof, PostgreSQL, SQL, migrations and evidence export were not executed.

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

No execution decision can be prepared until the coordinator supplies a successor package containing: current baseline SHA; complete source/build-context manifest; exact successor manifest; post-attestation ballot binding; fixed command/environment contracts; bounded one-use database-pool inventory; host preflight schema; host orchestration source; condition-14 transfer evidence contract; condition-15 cleanup evidence contract; image build specification; expected platform/user/entrypoint/command; SBOM and vulnerability-analysis status; and preserved exceptions.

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

## Status and next step

`GATE_C2: BLOCKED — NOT EXECUTED — NO PASS`

The smallest valid next step is coordinator approval of a successor runner/host-orchestrator preparation package that binds the current repository baseline and the remediation above. Only after an authorized build and static acceptance may the Owner issue the exact five-field execution decision.
