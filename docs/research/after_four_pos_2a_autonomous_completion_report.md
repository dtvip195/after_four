# AFTER FOUR — POS-2A autonomous completion and closure report

**Document status:** ACTIVE

**Date:** 2026-11-30

**Integrated development baseline:** `073bedc2231c24db4dac438d11378618132a3a36` (PR #144)

**Integrated implementation commits:** `206d523d1dec59dff67fd848d9f5441b7307d8ec`, `cfc9fee6ebae9ae08515c369cc5e91cee50548f3`

**Closure authority:** Owner-supplied `POS-2A FULL AUTONOMOUS COMPLETION & CLOSURE MANDATE`, SHA-256 `a2957c1d8a6be6774509fa6cd23676f9c16b328a71891d61fc5968785ca2519b`

## Completion assessment

| Area | Classification | Assessment |
|---|---|---|
| B1 Policy Core | `IMPLEMENTED_AND_VERIFIED` | Capability policy, trusted context, closed authorization result and fail-closed evidence interfaces remain implemented; real Organization and Workforce query adapters are composition-wired. |
| B2 Workforce foundation | `IMPLEMENTED_AND_VERIFIED` | Domain/Application/read-only Infrastructure, PostgreSQL migration pair, checked-in structure and authorized disposable-database proof are implemented. |
| B1/B2 integration | `IMPLEMENTED_AND_VERIFIED` | Identity consumes the Workforce Application contract only. Deferred Role Assignment, User–Employee Link and MFA inputs still prevent an active non-Owner business path. |
| Payment concurrency | `IMPLEMENTED_AND_VERIFIED` | Production Payment locking and deferred database integrity enforcement were not defective. The reported double commit was a false-concurrency test-lifecycle defect and is corrected as described below. |
| Transaction lifecycle | `IMPLEMENTED_AND_VERIFIED` | The order-dependent stall is corrected; two formerly failing/hanging full-suite seeds complete, and the disposable server has no idle-in-transaction session after the runs. |
| Gate C2 hardened runner | `BLOCKED` | Historical build evidence and immutable image identities validate, but execution remains prohibited by the candidate's exact strict-JSON attestation contract. The closure mandate does not contain that exact JSON or its required bindings. No Gate PASS is claimed. |
| Business runtime activation | `NOT_IMPLEMENTED` | No business controller/route, assignment writer, Role Assignment/User–Employee Link persistence, real MFA integration, backfill or feature flag was introduced. |
| Production readiness | `NOT_IMPLEMENTED` | Production roles, deployment, migration execution, data/backfill, monitoring, operational acceptance and production authorization remain separate. |

## Implemented controls

- Workforce owns immutable effective-dated Employee Branch Assignment facts and the closed `effective`, `not_effective`, `invalid`, `inconsistent`, `unavailable` query result.
- PostgreSQL 18.7 enforces Organization/Employee/Brand/Branch consistency with restrictive composite foreign keys, temporal overlap exclusions with `btree_gist` 1.8, immutable-history triggers, bounded temporary duration, supersession lineage and rollback refusal for populated data.
- The reader performs one committed-state recursive query, rejects an already-open transaction and maps malformed persisted graphs fail closed.
- Identity consumes only the Workforce Application contract. It does not read Workforce Active Record records or interpret opaque approval references as authority.
- Payment Application locks Order then Payment inside one ambient transaction; the database independently reconciles successful Attempt totals through deferred constraint triggers.
- No production writer, route, seed, callback, job, backfill or feature flag was added.

## Payment concurrency and idle-transaction root cause

The original deterministic failure was full-suite seed `24707`: the Payment database-integrity concurrency example reported two commits where one transaction must be rejected. RSpec bisect reduced 343 preceding examples to one B2 database example that was intentionally skipped from an `around` hook:

```text
rspec './spec/integration/payment_database_integrity_concurrency_spec.rb[1:1]' \
  './spec/integration/pos_authorization_schema_spec.rb[1:6]' --seed 24707
```

That minimized command failed 10/10 before correction, while the Payment example passed 20/20 in isolation. Hook-level `skip` occurred before Rails completed its normal example lifecycle and left transactional fixtures pinned. The two worker blocks could therefore share one PostgreSQL backend rather than run as independent transactions. This produced a false double commit and could later deadlock a queue/lock test while PostgreSQL displayed the shared connection as idle in transaction.

The correction excludes unauthorized `:b2_database` examples through RSpec metadata before their lifecycle begins. The B2 files no longer invoke `skip` from `around` hooks. The Payment regression test now also proves that its two workers use two distinct `pg_backend_pid()` values before asserting that exactly one transaction commits. No Payment production code, lock order, isolation level, timeout or authorization rule was weakened.

The expected PostgreSQL warning `there is no transaction in progress` remains on the deliberately rejected deferred-constraint transaction: PostgreSQL has already rolled the transaction back when Active Record performs its defensive rollback. Post-run inspection reported zero idle-in-transaction sessions; this warning is not a connection leak.

## Verification evidence

Environment: Docker Engine 29.8.0, Ruby 3.4.13, Rails 8.1.4.1, PostgreSQL 18.7 (`server_version_num=180007`), `btree_gist` 1.8. Resources used a task-specific internal Docker network, container and volume with no published PostgreSQL port.

| Command group | Result |
|---|---|
| Minimized order-dependent regression, repeated | Corrected command passed `10/10`; before correction it failed `10/10` |
| Payment concurrency example in isolation, pre-correction control | `20/20` passed, establishing order dependence |
| Final focused B1/B2, architecture, authorized database and Payment concurrency suite | `63 examples, 0 failures`, seed `34924` |
| Full randomized backend suite | `560 examples, 0 failures`, seed `24707` |
| Full randomized backend suite, former stall seed | `560 examples, 0 failures`, seed `4653` |
| Full randomized backend suite, closure-branch confirmation | `560 examples, 0 failures`, seed `34924` |
| PostgreSQL lifecycle inspection after full suite | `0` idle-in-transaction sessions |
| RuboCop | `441 files inspected, no offenses detected` |
| Packwerk | `437 files inspected`; no offenses and no stale violations |
| Brakeman | `80` checks; `0` errors and `0` security warnings |
| Bundler Audit | Advisory database commit `c87703e7f2c64f8745ce032711308a17d10cda55`; no vulnerabilities found |
| Documentation verifier | Passed: `204` Markdown documents and `30` canonical declarations |

## Gate C2 result

The follow-up [successor-runner remediation assessment](after_four_pos_2a_gate_c2_successor_runner_remediation.md) revalidated the historical lineages against development baseline `6935afee28b29e3147d68a8d001d1856ae17c800`. It confirms that the immutable runner cannot be repaired in place: remediation changes the runner source, manifest, build context, image/SBOM identities and candidate binding. Gate C2 therefore remains blocked pending a separately approved successor package and exact successor-bound Owner decision.

The later successor preparation work rebased this conclusion on development `6029c5196f112dd10c05407e08ff6ca63fd52867` and completed the repository-remediable runner, host, database-pool, transfer, cleanup and strict-authorization implementation. The [successor execution specification](../architecture/after_four_pos_2a_gate_c2_successor_execution_specification.md) records the exact source/context/build-request identities. Authorization B remains absent, so no successor build output or final candidate exists; Authorization C necessarily remains absent and Gate C2 remains not executed.

The historical build-evidence manifest validates completely. The local images match:

- runner: `after-four-b2-topology-c-runner@sha256:51840070159d7b028ff26020879fd55a2a516f0729127e4c27b863899c57769f`, Linux/arm64, UID/GID `10001:10001`;
- PostgreSQL: `postgres@sha256:9f4fd4aa918f52ae3d6f3b687f1de90d8f867cd4d520021545a9a50c120eae3b`, Linux/arm64;
- final candidate: `7ac2065458148f58b0ea99810ac67b01cdbd64777b0a1c0529613674e0d1384a`;
- final execution manifest: `440d1680c3f2f9b05897dcaa2e8f1c339d9650b5d487778e7ecf47b187ab249e`.

| Gate C2 criterion | Result |
|---|---|
| Historical evidence checksums and image identities | `PASS_STATIC` |
| Exact strict-JSON Owner attestation | `BLOCKED_MISSING` |
| Immutable runner/PostgreSQL runtime identity | `NOT_EXECUTED` |
| Isolated network and negative-route proof | `NOT_EXECUTED` |
| No port/additional-network/host-mount/socket/capability proof | `NOT_EXECUTED` |
| Migration and B2 database-spec execution | `NOT_EXECUTED` |
| Structure generation/load/equivalence | `NOT_EXECUTED` |
| Role separation and least-privilege proof | `NOT_EXECUTED` |
| Bounded finalized evidence transfer and cleanup | `NOT_EXECUTED` |
| Overall Gate C2 | `BLOCKED — NO PASS` |

The candidate requires strict JSON with token `APPROVE_GATE_C2_TOPOLOGY_C_REMEDIATED_EXECUTION` and exact candidate/manifest hashes. The closure mandate is broader prose authority but explicitly prohibits expanding the approved proof scope or converting a limitation into PASS; it is not the required JSON and cannot be normalized into it.

Static inspection also reconfirmed that the immutable runner cannot successfully prove the integrated implementation: it invokes unavailable Rails 8 command `db:structure:dump`, does not allow or set `B2_DATABASE_PROOF_AUTHORIZED=1`, and runs disposable-database specs through a migration role created with `NOCREATEDB`. These immutable defects require a separately bound successor runner; historical evidence was not modified.

The recorded exceptions remain unchanged: pre/post worktree fingerprint `INDETERMINATE`; Docker default bridge `UNATTRIBUTED_CHANGE`; image-level CVE analysis incomplete; upstream signed provenance unverified. No cryptographic expiry, revocation or single-use claim is made.

## Final boundary

The merged B1/B2 implementation and integration are technically verified, including reliable full-suite completion and the corrected test transaction lifecycle. Gate C2 remains an external exact-attestation blocker and is not represented as executed or passed. Milestone 2B, runtime activation, assignment mutation, production migration/data, deployment, Operational Acceptance and Production Authorization remain unauthorized.
