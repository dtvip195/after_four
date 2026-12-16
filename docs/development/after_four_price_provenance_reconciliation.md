# AFTER FOUR — Price Provenance Reconciliation

**Document status:** ACTIVE

**Environment scope:** DEVELOPMENT ONLY

**Owner authorization date:** 2026-12-07

**Production state:** NOT AUTHORIZED

## 1. Decision and invariant

Migration `20261204105000_bind_catalog_price_creation_to_actor.rb` preserves retained Price
history and represents creator knowledge explicitly:

| Classification | Durable representation | Meaning |
|---|---|---|
| `historical_actor_verified` | `created_by_actor_id` is non-NULL and the legacy immutable `creation_result` has no actor member | One exact contemporaneous protected creation envelope proves the historical actor. |
| `historical_creator_unverified` | `created_by_actor_id` is NULL and `creation_result` has no actor member | The retained evidence does not prove a creator. This is valid historical data, not an error or placeholder actor. |
| `future_actor_bound` | `created_by_actor_id` is non-NULL and equals the actor member in `creation_result` | The Price was created through the post-cutover trusted authorization, replay, and audit contract. |

The migration never rewrites Price values, timestamps, lifecycle/publication fields,
`creation_request_fingerprint`, or `creation_result`; never creates or backdates Audit evidence;
and never uses a current Owner, Git author, migration identity, or system identity as a creator.
Creator identity and creation evidence are immutable after classification.

## 2. Historical verification rule

A retained Price receives an actor only when exactly one candidate event satisfies every
condition below:

- registered `catalog.commercial_administration` / `catalog.price_version.changed` v2 success;
- exact Organization, Price target, Brand, Branch, `price_create` operation, capability, and
  stable key `catalog.price.create/<price-id>/<creation-request-id>`;
- valid event and state digests, recorded time not before occurred time, and occurred time
  within one second of the retained creation timestamp;
- the event actor is an Organization User and the referenced Session belongs to that actor,
  was authenticated, unexpired, and not revoked at the event time;
- the referenced `catalog.price.manage` assurance belongs to that Session and actor and was
  valid at the event time;
- the referenced Owner or same-Branch Branch Manager assignment belonged to that actor and was
  effective at the event time; and
- the immutable object or single-row array state matches the original canonical creation
  result and replay fingerprint. The legacy object representation permits only the documented
  JSON number/string amount difference and equivalent UTC timestamp spelling.

Malformed, incomplete, fabricated, duplicated, conflicting, or merely plausible events do not
abort preservation and do not receive an actor; their Price remains
`historical_creator_unverified`.

## 3. Future fail-closed contract

The column may remain nullable only to preserve unverified history. New inserts are rejected by
the creation-integrity trigger when the trusted actor is absent. Actor identity must also match
the server-created runtime mutation context, Organization-scoped User foreign key, canonical
fingerprint, immutable creation result, actor-scoped idempotency identity, and exact transaction
Audit receipt. Client-supplied actor identity is not accepted. Actor substitution, cross-actor
receipt lookup, replay metadata mutation, and creation without an actor fail closed.

## 4. Migration compatibility

Databases that applied the earlier empty-only `1050` retain their stricter physical `NOT NULL`
column; this is behaviorally equivalent because they have no unverified historical exception.
Databases with retained unverified history use the nullable column plus the provenance-shape
constraint and new-insert trigger. Both paths enforce the same future actor-bound contract.

Development also contained a historical ledger drift: `20261204104000` was recorded although
its request-bound `replay_key`, function signature, and guard were absent. `1050` recognizes only
the exact wholly absent legacy shape and transactionally reapplies the complete `1040` contract
before reconciliation. A partially present shape is ambiguous and raises an irreversible
migration error instead of guessing.

The same restored checkpoint exposed an earlier Identity drift: `20261204100000` was recorded
but `identity_authenticate_credentials` still had the pre-fix expired-lockout failure branch.
`1050` accepts only the exact known stale or exact current function fragments, replaces the
stale fragment with the source-canonical lockout restart semantics, and fails closed for an
unknown definition. This compatibility repair changes no Identity rows or credentials.

## 5. Operational gate

Before writing Development, take a checksum-recorded logical backup, restore it to an isolated
disposable database, verify the pre-migration Price and migration-ledger digests, migrate the
restore to source head, and verify record counts, provenance classification, constraints, and
future missing-actor rejection. Production requires its own explicit authorization, provider
backup/restore rehearsal, credential and role evidence, maintenance plan, and go/no-go decision.

## 6. Development execution evidence

The authorized Development reconciliation completed on 2026-12-07 against
`after_four_development` on PostgreSQL 18.7:

- preflight was 34 applied migrations with latest `20261204104000`, 34 pending migrations,
  and 57 retained Price rows;
- the pre-migration custom-format backup is
  `/Users/tad/.codex/backups/after_four/price-provenance-20261206T231714Z/after_four_development_pre_reconciliation.dump`
  with SHA-256
  `86174057933d0d9af1322e9d117c7c7105e40113747d560c2ed7cc9c4d772b9c`;
- the backup restored successfully into the workstream-owned disposable database and migrated
  to source head before the Development write;
- the authorized `db:migrate` completed with 68 of 68 migrations UP and source head
  `20261206156000`;
- all 57 retained Prices remain: 55 are `historical_creator_unverified`, two are
  `historical_actor_verified`, and none is represented as `future_actor_bound`;
- the two verified Price IDs are `65cb14e9-fd2f-43b8-bcc8-f4cb60849b6a` and
  `a36578dd-b7a9-485f-8ca1-82fdc67f159d`, both proved by exact contemporaneous evidence for
  actor `61fc1460-3f0b-4f86-a4b4-0419e6b05561`;
- a complete ordered export of all 20 pre-existing Price columns has identical SHA-256
  `9d6f87e5b14f8ba2be431a40fcbf9e3057ad7be298757f01930c5301be08c109` in the restored
  checkpoint and migrated Development database; and
- Organization, Brand, and Branch counts remain 1, 1, and 2. The existing Docker volume was
  retained. The verified disposable restore was removed after comparison; the logical backup
  remains available.

## 7. Platform Administration acceptance

All seven Platform Administration migrations from `20261206150000` through
`20261206156000` are UP. This historical observation recorded `qualified-majority-v2` as the approved
policy at that time. ADR-0027 now governs admission; v2 remains current for non-admission lifecycle
actions, `provisional-v1` remains retired evidence, `equal_owner_authority` is true, and
`root_is_owner` is false.

Development has zero Platform Root identities, so no authenticated console access was
fabricated. The backend live and ready probes returned HTTP 200. Browser acceptance verified
that `/platform/administration/overview` redirects to `/platform/sign-in`, the unauthenticated
Root session and Administration overview APIs return HTTP 401, and `/platform/bootstrap`
renders the one-time-token/two-factor ceremony without page errors. Initial Root activation
therefore remains an explicit human ceremony under
`after_four_platform_root_bootstrap_and_recovery.md`; it requires an issued one-time grant and
two distinct user-verifying credentials, including cross-platform/non-backup coverage.

The first backend request exposed a Development-only configuration defect: Rails renders every
`database.yml` stanza, and the inactive test stanza used an eager
`ENV.fetch("POSTGRES_TEST_DATABASE")`. The stanza now permits non-test rendering while the
pre-Rails test safety guard continues to require and validate an owned disposable test target.
The regression and credential-separation specs pass, and both health probes pass after restart.

## 8. Verification summary

- Full isolated Rails suite: 1,191 examples, 0 failures.
- Focused final database boot and credential separation: 16 examples, 0 failures.
- RuboCop: 1,116 files, 0 offenses; final touched-spec lint: 1 file, 0 offenses.
- Packwerk: 1,099 files, no offenses or stale violations.
- Zeitwerk: eager load successful.
- Brakeman: 0 warnings. Bundler Audit: 0 known vulnerabilities.
- Frontend typecheck, lint, and production build: passed. `npm audit`: 0 vulnerabilities.
- Safe Platform Administration Playwright coverage: passed; direct browser acceptance also had
  no page errors.
- `git diff --check`: passed.

The real-API Platform browser scenario intentionally remains gated to a fresh disposable test
database because it creates Root, Brand, Owner, workforce, governance, recovery, and support
fixtures. It was not pointed at Development. Authenticated Admin Page verification requires the
human bootstrap ceremony described above; no virtual credential or recovery secret was created
for the Owner.
