# AFTER FOUR — POS-2A autonomous completion report

**Document status:** ACTIVE

**Date:** 2026-11-30

**Integration baseline:** `cf192434176b77401c82cde07d0ba88eb0dfcb0a`

**Implementation commit:** `206d523d1dec59dff67fd848d9f5441b7307d8ec`

**Authority:** Owner-supplied `POS-2A AUTONOMOUS COMPLETION MANDATE`

## Completion assessment

| Area | Assessment |
|---|---|
| B1 Policy Core | `IMPLEMENTED` — existing capability policy, trusted context, closed authorization result and fail-closed evidence interfaces retained; real Organization and Workforce query adapters are composition-wired. |
| B2 Workforce foundation | `IMPLEMENTED_AND_DISPOSABLY_VERIFIED` — Domain/Application/read-only Infrastructure, PostgreSQL migration pair, generated structure and focused tests are active source. |
| Business runtime activation | `NOT_ACTIVE` — deferred Role Assignment, User–Employee Link and MFA inputs prevent a positive non-Owner runtime path; no business controller/route or assignment writer was introduced. |
| Gate C2 hardened runner | `NOT_EXECUTED` — no PASS is claimed. The immutable historical runner requires exact bound attestation JSON and needs a successor for the defects below. |
| Production readiness | `NOT_READY` — production roles, deployment, migration execution, data/backfill, monitoring, qualified security review and operational acceptance remain separate. |

## Implemented controls

- Workforce owns immutable effective-dated Employee Branch Assignment facts and the closed `effective`, `not_effective`, `invalid`, `inconsistent`, `unavailable` query result.
- PostgreSQL 18.7 enforces Organization/Employee/Brand/Branch consistency with restrictive composite foreign keys, temporal overlap exclusions with `btree_gist` 1.8, immutable-history triggers, bounded temporary duration, supersession lineage and rollback refusal for populated data.
- The reader performs one committed-state recursive query, rejects an already-open transaction and maps malformed persisted graphs fail closed.
- Identity consumes only the Workforce Application contract. It does not read Workforce Active Record records or interpret opaque approval references as authority.
- No production writer, route, seed, callback, job, backfill or feature flag was added.

## Corrective changes found during verification

1. Shortened an over-63-byte PostgreSQL constraint identifier so the database no longer silently truncates it.
2. Corrected the D6 duplicate-reference fixture so it tests opaque-reference reuse without violating the separately enforced temporal-overlap rule.
3. Disabled transactional fixtures for the connection-switching concurrency group, preventing teardown from reconnecting to a deleted disposable database.
4. Bounded the new ownership/ACL equivalence slice to B2-owned objects so unrelated Audit ACL behavior does not contaminate Package B equivalence.

## Verification evidence

Environment: Docker Engine 29.8.0, Ruby 3.4.13, Rails 8.1.4.1, PostgreSQL 18.7 (`server_version_num=180007`), `btree_gist` 1.8. Resources used a task-specific internal Docker network, container and volume with no published PostgreSQL port.

| Command group | Result |
|---|---|
| Final focused B1/B2 Domain, Application, adapter, architecture, persistence, concurrency, schema, migration lifecycle and equivalence specs | `61 examples, 0 failures` |
| Affected legacy Catalog/Workforce migration, isolation and concurrency compatibility specs | `17 examples, 0 failures` |
| Full randomized backend suite | No PASS claimed: seed `24707` exposed the pre-existing payment concurrency race (`1 example, 0 failures` in isolation) and later stalled; seed `4653` stalled after the six intentionally skipped B2 database examples. Both stalled runs were stopped after PostgreSQL showed an idle transaction and no progress. |
| RuboCop full backend scope | `441 files inspected, no offenses` |
| Packwerk | `437 files inspected; no offenses; no stale violations` |
| Brakeman | `0 errors; 0 security warnings` |
| Bundler Audit | `No vulnerabilities found` against advisory DB commit `c87703e7f2c64f8745ce032711308a17d10cda55` |
| Documentation verifier | `204 Markdown documents; 30 canonical declarations; passed` |

## Gate C2 limitation

The previously built immutable image `after-four-b2-topology-c-runner@sha256:51840070159d7b028ff26020879fd55a2a516f0729127e4c27b863899c57769f` was inspected and not executed. Its exact final candidate still requires strict JSON bound to candidate `7ac2065458148f58b0ea99810ac67b01cdbd64777b0a1c0529613674e0d1384a` and manifest `440d1680c3f2f9b05897dcaa2e8f1c339d9650b5d487778e7ecf47b187ab249e`; the broader completion mandate did not supply that JSON and this report does not fabricate it.

Independent code inspection also found that a successor runner must:

- replace unavailable Rails 8 command `db:structure:dump` with the supported SQL-schema dump task;
- set the explicit proof flag so database specs execute rather than skip; and
- provide a bounded setup path for the disposable-database specs without granting `CREATEDB` to the runtime role or contradicting the recorded role proof.

The recorded exceptions remain unchanged: pre/post worktree fingerprint `INDETERMINATE`; Docker default bridge `UNATTRIBUTED_CHANGE`; image-level CVE analysis incomplete; upstream signed provenance unverified. No cryptographic expiry, revocation or single-use claim is made.
