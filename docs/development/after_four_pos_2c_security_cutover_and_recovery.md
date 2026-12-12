# AFTER FOUR — POS 2C Security Cutover and Recovery Runbook

**Document status:** ACTIVE

> **2026-12-07 Development reconciliation notice.** The Owner has now authorized the
> populated-Development reconciliation that the original PR #187 candidate deliberately
> left blocked. Migration `20261204105000` now classifies retained Prices without rewriting
> their commercial values, timestamps, lifecycle, publication evidence, replay result, or
> fingerprint: exact contemporaneous protected evidence may establish a historical actor;
> otherwise `created_by_actor_id` remains `NULL` and explicitly means
> `historical_creator_unverified`. Every post-cutover insert still requires an actor from the
> trusted server-side authorization context and exact actor-bound replay/audit evidence. The
> migration also repairs the known Development ledger drift where `041040` was recorded before
> its request-bound replay contract existed; partially applied variants fail closed. See
> [Price Provenance Reconciliation](after_four_price_provenance_reconciliation.md). The older
> no-populated-database path below remains historical evidence for the pre-authorization
> candidate and is not Production authorization.

**Operational state:** review candidate; production execution is not authorized

**Applies to:** the merged PR #186 lineage and the PR #187 migration `1050` fail-closed correction candidate based on `development` `43aea56891c8b6e6871dc9ca52b6824abb7796a3`

**Cutover model:** maintenance window only; no rolling or mixed-version deployment

## 1. Boundary and recovery checkpoint

The cutover changes authentication function signatures and privileges, Catalog mutation evidence, function ownership/ACL expectations, and process credentials. Code from PR #184 or PR #185 must not receive traffic after the final migrations begin. The recovery point is one application-and-database checkpoint taken after all writers are stopped and before the first migration below runs.

The PR #186 migration sequence is:

1. `20261204100000_secure_identity_authentication_authority.rb`
2. `20261204101000_complete_catalog_runtime_integrity.rb`
3. `20261204102000_restore_catalog_replay_and_lock_order.rb`
4. `20261204103000_allow_exact_assortment_secondary_evidence.rb`
5. `20261204104000_prove_catalog_price_replay_across_owner_boundary.rb`
6. `20261204105000_bind_catalog_price_creation_to_actor.rb`
7. `20261204106000_close_catalog_lockout_and_audit_fabrication.rb`

These migrations are deliberately irreversible. The first removes caller-asserted authentication functions and replaces their authority contract. The remaining migrations change retained audit evidence, security-definer functions, Price replay ownership, and active-lock enforcement. Migration `031110` recorded creation `before_state` as JSON `null` and `after_state` as a JSON object that deliberately omitted `creation_request_fingerprint` and `creation_result`. Migration `041010` changed future evidence to a single-row array envelope containing those fields, but did not and could not rewrite immutable earlier events.

Neither envelope proves a historical creator after the transaction has ended. Before `1060`, the runtime principal could call the generic Audit append function with caller-selected actor, Session, target, request key, and metadata. The original transaction contract verified a genuine event against a trusted, database-derived pending mutation and PostgreSQL transaction identity at commit, but the pending mutation and authorization context were deleted at commit. No durable protected receipt records that a surviving Audit row was the row consumed by that completion check. Append-only storage and correct digests therefore protect the supplied row from later modification; they do not make its caller-supplied identity authoritative.

Migration `1050` consequently has no automatic populated-database path. It establishes its transaction boundary, locks Price and Audit evidence, and rejects the lexicographically first retained Price with a Price-specific error requiring a separately Owner-approved reconciliation policy. It never selects a current Owner, guesses from an Audit actor, rewrites a retained Price, drops the history trigger, or installs a migration bypass. Only a database with zero retained Prices continues to the actor-bound schema. Migration `1060` remains the authority that installs active-lock checks and the transaction-bound Catalog Audit append guard for new mutations. Recovery restores the whole pre-cutover checkpoint; it never runs a reverse migration.

### 1.1 Migration `1050` SQLSTATE contract

When `20261204105000_bind_catalog_price_creation_to_actor.rb` detects at least one retained Price row, it raises `SQLSTATE 23514`. For this migration, `SQLSTATE 23514` means that the database contains retained Price records whose historical actor provenance cannot be established from the currently retained trustworthy protected evidence. It does not mean that the Price records themselves are invalid or corrupt. The migration intentionally refuses to infer or fabricate a historical actor; its only supported automatic path is a database with zero retained Prices.

The required response is to stop and keep the migration fail-closed. A populated database cannot proceed until a separate Owner-approved historical reconciliation decision and procedure have been explicitly authorized and implemented. No such procedure is authorized by this runbook.

Operators must not:

- bypass or suppress `SQLSTATE 23514`;
- retry the migration as though it were a transient database failure;
- treat it as a routine constraint violation repairable through arbitrary data updates;
- assign the current Owner or another User as the historical actor;
- fabricate historical Sessions, assurance records, role assignments or Audit evidence;
- rewrite immutable historical Audit events; or
- delete retained Price records merely to make the migration pass.

This contract does not authorize production migration, populated-database reconciliation, deployment or production activation, Price publication or cancellation, or any unresolved Catalog policy decision.

## 2. Deployment prerequisites and owners

The change coordinator must record all of the following before approving the window:

- exact Git SHA, immutable application image digest, current database identity, PostgreSQL version, and role prefix;
- a provider-supported, previously rehearsed backup and restore procedure that covers database schema and data, PostgreSQL global roles/memberships, object owners, ACLs, extensions, and required database/role settings;
- measured backup and restore duration for the actual database size, approved RPO/RTO, storage capacity, encryption/custody, and restore target isolation;
- named release operator, database recovery operator, Security verifier, application verifier, and go/no-go authority;
- secret-manager version identifiers for the pre-cutover runtime, migration, provisioning, authentication-executor, Rails secret-key, and database-bootstrap credentials;
- the intended new runtime and authentication-executor secret versions, with each secret readable only by its intended process;
- retained pre-cutover application artifact and secret versions for recovery; and
- an approved reconciliation owner and procedure if any legitimate write occurs after cutover.

Provider backup commands, production database size, secret-manager commands, monitoring queries, and operator identities are not defined by this repository. They are mandatory deployment inputs and must not be improvised during the window.

## 3. Preflight and checkpoint manifest

Before maintenance mode:

1. Verify the candidate with `bundle exec rails zeitwerk:check`, the full backend suite, the disposable PostgreSQL migration and security suites, `script/postgresql_security_provision check` against a production-like isolated database, and `script/verify_deployment_topology` locally. The migration suite must reproduce the exact `031110` supported runtime transaction and immutable object envelope, preserve that event through `041010`, prove retained Prices fail closed at `1050`, and separately prove an empty database migrates through `1060` with history protection intact.
2. Verify the target database name, session user, role prefix, PostgreSQL version, extension inventory, and that the current provisioning check is clean.
3. Capture secret-free `script/postgresql_security_inventory` output and retain it with the release evidence.
4. Verify both old and new application artifacts are available and immutable.
5. Verify the new topology has four separate process classes: edge, runtime web, authentication web, and runtime worker. Only authentication receives `IDENTITY_AUTHENTICATION_DATABASE_URL`; only runtime web/worker receive `RUNTIME_DATABASE_URL`.
6. Perform a restore rehearsal from the same backup class into an isolated target and run the pre-cutover release's schema, authentication, Catalog, Audit, ownership, and ACL checks there. Count retained Prices before running `1050`. A nonzero count is an expected stop, not an operator-fixable warning: this candidate must fail closed and the production window must not proceed. No repository-approved reconciliation or override exists.

After entering maintenance mode:

1. Stop external traffic at the edge and return a maintenance response.
2. Stop schedulers and workers, then stop authentication and runtime web processes.
3. Drain application connections. Confirm no old application, worker, authentication, migration, or ad-hoc session remains capable of writing.
4. Record the database transaction/WAL checkpoint identifier supplied by the platform.
5. Take a consistent database schema-and-data backup and a separate global-role/membership backup.
6. Capture object ownership and ACL inventory, extensions and versions, database/role settings, and the secret-version manifest.
7. Mark the checkpoint immutable and record its successful restore-test evidence. No migration starts without this gate.

The backup must include all application schemas and retained audit tables, including `organization_audit_events`, Catalog tables, `catalog_runtime_mutation_contexts`, `catalog_runtime_pending_audits`, Identity tables, migration metadata, and `restore_control`. A partial Catalog-only or schema-only backup is not a recovery checkpoint.

## 4. Maintenance-window cutover

Run each command from the exact candidate artifact with separately injected credentials. Never co-mount these credentials into one long-lived process.

1. If the reviewed role graph is not present on a fresh target, run the one-shot bootstrap described in [PostgreSQL Security Provisioning](after_four_postgresql_security_provisioning.md). Existing production targets must use their approved, already identified provisioning path; do not recreate roles casually.
2. With only the migration credential, exact database guard, role prefix, and `MIGRATION_OBJECT_OWNER_ROLE=<prefix>_object_owner`, run:

   ```bash
   bin/rails db:migrate
   script/restore_control_schema_install
   ```

3. With only the short-lived provisioning credential and the script's exact database/session acknowledgement variables, run:

   ```bash
   script/postgresql_security_provision apply
   script/postgresql_security_provision check
   script/postgresql_security_inventory
   ```

4. Compare the secret-free post-provisioning inventory with the reviewed PR #186 manifest. Any unclassified object, owner drift, membership drift, unexpected function execution, or failed check is a no-go.
5. Inject the new secret versions into their exact processes. Start database dependencies first, then authentication and runtime web, then the edge, and finally runtime workers. Old application containers stay stopped and must not receive the new credentials.
6. Prove that runtime sessions use the runtime login and authentication sessions use the authentication-executor login. Verify worker and runtime container mounts do not contain the executor secret.
7. Run smoke tests through the edge:
   - readiness/liveness;
   - legitimate login returning a newly generated Session and CSRF token;
   - current-session authentication and fresh CSRF verification;
   - logout followed by rejection of the revoked Session;
   - a permitted Catalog mutation with matching Organization Audit receipt;
   - a same-key Price replay returning the original semantic result and receipt;
   - an Assortment mutation whose audit envelope contains the exact primary row and, when changed, its Branch Menu row; and
   - negative direct Catalog/Audit/Identity DML and unsupported-function checks with the runtime and executor principals.
8. Re-enable workers only after all security and application smoke gates pass. Re-enable external traffic last.

## 5. Go/no-go gates

The Security verifier and database recovery operator must jointly reject cutover when any of these is true:

- old code or old workers can still connect after migration begins;
- a process sees more than its single database credential class;
- `identity_issue_authentication_session` or `identity_record_authentication_attempt` remains callable;
- runtime can invoke `identity_authenticate_credentials`, or the executor can read/mutate Identity tables directly or reach Catalog/Audit authority;
- CSRF succeeds for an expired, revoked, locked, suspended, or deactivated Session/User;
- provisioning or inventory reports drift;
- Catalog DML can commit without exact current-transaction Audit evidence;
- any retained Price exists before `1050`; this candidate cannot prove its historical creator from durable protected evidence and contains no reconciliation override;
- Price creation accepts inconsistent fingerprint/result evidence, a noncanonical result JSON type/timestamp, or an actor not bound to the trusted Organization authorization;
- another actor can retrieve or conflict with the first actor's same-key Price replay or receipt;
- a Catalog v2 success event can be appended without exact current-transaction mutation evidence;
- backup, restore rehearsal, monitoring, or named recovery ownership is missing; or
- Product lifecycle, Price publication, or Published Price cancellation has been enabled without the unresolved Owner decisions.

## 6. Failure handling

Every Rails migration is transactional where PostgreSQL permits it, but the seven-file sequence is not one transaction. A failure can therefore leave a valid prefix applied.

- **Before the first migration:** keep the old application stopped until the cause is resolved, or restart the unchanged release. No database restore is needed if the checkpoint comparison proves no mutation occurred.
- **During migrations:** do not start old or new application code. Capture the exact applied version and error. The go/no-go authority chooses either a reviewed forward repair or full checkpoint restore. Never run `db:rollback` for these migrations.
- **During migration `1050`:** lock order is `catalog_price_versions ACCESS EXCLUSIVE`, `organization_audit_event_catalog SHARE`, then `organization_audit_events SHARE`. The last lock conflicts with every insert/update/delete path, including the generic security-definer append function and other context producers, so no qualifying evidence can appear or change while the gate runs. With any retained Price, the transaction raises before row transformation, trigger DDL, indexes, constraints, or function replacement. Rollback restores the pre-migration schema, Price/Audit rows, trigger and function definitions, grants, and migration version and releases every relation lock. Do not bypass the error, disable the trigger, or assign an actor manually.
- **After migrations but before provisioning:** keep all application processes stopped. Either correct provisioning and re-run its transaction, or restore the checkpoint.
- **After provisioning but before credential cutover:** keep all application processes stopped. A failed `apply` rolls its transaction back; a failed post-apply verification requires correction plus a clean `check`, or checkpoint restore.
- **After credential cutover but before traffic:** stop the candidate processes, revoke/disable the new secret versions through the approved secret/database control plane, then correct forward or restore.
- **After traffic resumes:** fence all writers immediately. Record the cutoff transaction/WAL position and all confirmed legitimate writes. Restoring the checkpoint would discard those writes, so the named reconciliation authority must choose and approve forward repair, point-in-time recovery, or restore plus domain-specific replay. This repository contains no generic safe replay tool; do not fabricate one.

## 7. Full checkpoint restore order

Use only the rehearsed provider procedure and an isolated restore target until verification is complete:

1. Fence traffic, workers, authentication, runtime, migration, provisioning, and ad-hoc database sessions.
2. Preserve the failed target and its logs/inventory for investigation; do not overwrite the only evidence.
3. Restore PostgreSQL global roles and exact membership options before restoring objects that name those owners. Do not restore passwords from plaintext dumps; bind the recorded pre-cutover secret versions through the approved secret manager.
4. Create or select the exact recovery database and restore required extensions and reviewed database/role settings.
5. Restore the consistent pre-cutover schema and data checkpoint, including migration metadata and `restore_control`.
6. Restore and verify object ownership, table/sequence/function/schema/database ACLs, default ACLs, function owners, `SECURITY DEFINER` flags, and fixed search paths against the pre-cutover inventory.
7. Rebind the pre-cutover application artifact and its exact compatible secret versions. New PR #186 credentials must remain revoked or unmounted.
8. Run the pre-cutover release's provisioning check/inventory and its complete authentication, Catalog, Audit, and readiness smoke suite on the isolated target.
9. Have the database recovery operator verify checkpoint identity and row counts; have Security verify roles, memberships, owners, ACLs, function execution, and credential mounts; have the application verifier confirm business/API behavior.
10. Promote or reconnect the restored target only after the named go/no-go authority signs the recovery record. Start web/authentication as required by the pre-cutover topology, then workers, then traffic.
11. Reconcile any post-cutover legitimate writes under the separately approved plan and retain an immutable reconciliation report.

## 8. Credential compromise and live revocation

If the authentication-executor credential is exposed, stop and isolate the authentication process, terminate its database connections, revoke or rotate that login through the approved database/secret control plane, and inspect authentication/session activity before starting a replacement process with a new secret version. Runtime and workers must not be restarted with the executor credential. Existing Sessions are not automatically trustworthy after an executor compromise; Security must decide whether to revoke affected Sessions using an approved administrative incident procedure. The application self-revocation functions are secret-bound and are not an unrestricted incident-administration API.

If the runtime credential is exposed, fence runtime web/workers and terminate their connections before rotation. Re-run the provisioning check after either incident. Never print a connection URL, password, raw Session secret, or CSRF token in the recovery record.

## 9. Completion record

Recovery or cutover is complete only when the release operator records the exact artifact and secret versions, the database operator records the checkpoint/restore identity, Security signs the role/ACL/function/credential-isolation evidence, the application verifier signs the smoke results, and the go/no-go authority explicitly authorizes traffic. This runbook is source evidence only and does not itself grant production authorization.

## 10. Disposable migration proof and production limits

The focused migration proof uses task-only PostgreSQL 18.7 databases. It creates a Price through the exact `031110` open/lock/mutate/database-derived-evidence/generic-append/complete transaction, verifies the immutable object envelope remains unchanged through `041010`, and proves `1050` reports the retained Price instead of inventing actor or replay fields. Separate cases cover the post-`041010` array envelope, missing evidence, fabricated Session and actor/session associations, conflicting/duplicate events, multiple retained Prices, an actually provisioned runtime principal fabricating a same-Organization actor, and post-`1060` creation/replay and cross-actor isolation.

The two-session proof uses a test-only DDL event-trigger barrier after all three migration locks are held. A runtime-principal generic append is observed waiting for `RowExclusiveLock` on `organization_audit_events`. On populated-migration rollback it resumes only after the locks release; on an empty successful `1050` it resumes after commit, and `1060` then rejects a later equivalent fabricated Catalog event. The barrier and helper function exist only in each disposable test database and are not migration capabilities.

The former per-Price Audit scans and duplicate candidate predicates were removed. The populated gate issues one bounded Price query and never scans Audit. On repeated runs over a synthetic disposable dataset of 500 retained Prices and 2,000 Audit events, PostgreSQL 18.7 planned `Limit -> Index Only Scan` on `catalog_price_versions` with 3 shared-buffer hits and 0 reads; observed failing migration transactions ranged from 0.686 to 0.716 seconds. These are exact disposable measurements, not production estimates. Actual database size, catalog state, concurrent producer load, lock wait/hold time, provider backup correctness, role/global-object recovery, RPO/RTO, credential custody, monitoring, and operator execution remain unverified. A representative isolated restore and a separate Owner decision for any historical reconciliation are prerequisites; this candidate is not production-ready for a populated database.
