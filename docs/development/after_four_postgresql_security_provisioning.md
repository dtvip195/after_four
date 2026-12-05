# AFTER FOUR PostgreSQL Security Provisioning

**Document status:** ACTIVE

**Scope:** Workstream B repository provisioning, inventory, and disposable acceptance boundary

**Production execution:** NOT AUTHORIZED

## Purpose

The PostgreSQL security module reconciles a parameterized role graph, object ownership, memberships, database/schema/object and column ACLs, default ACLs, exact function execution, and a separately owned restore ledger. It is Infrastructure code under `Platform::DatabaseSecurity`; it does not decide human authorization or replace Identity, Audit Evidence, Restore Control, or a business context.

Provisioning is transactional. A missing prerequisite, an unclassified new public table, injected failure, or verification drift rolls the entire transaction back. Login roles are created without passwords. A deployment platform must inject passwords, certificates, IAM bindings, or other authentication material outside this repository.

## Role graph

The default prefix is `after_four`; `AFTER_FOUR_DATABASE_ROLE_PREFIX` may supply another lowercase PostgreSQL-safe prefix.

| Suffix | Login | Ownership or authority |
|---|---:|---|
| `object_owner` | No | Owns reviewed ordinary `public` tables, sequences, and non-extension functions. |
| `migration` | Yes | May `SET ROLE` to the reviewed non-login owners with `INHERIT FALSE`, `SET TRUE`, `ADMIN FALSE`; owns no application object and has database `CONNECT` only. |
| `runtime` | Yes | Rails web/job identity. Receives an explicit table allowlist, Phase 1 audit append, exact Organization Audit append-function execution, and only the reviewed POS 2D commercial-transition function surface. |
| `identity_authentication_executor` | Yes | Isolated credential-verification/login identity. Receives only the exact atomic credential-authentication function. It has no direct Identity DML and no Catalog/Audit authority. |
| `identity_function_owner` | No | Owns Identity authentication/session security-definer functions and minimum Identity table/crypto privileges. No application process can assume it. |
| `audit_owner` | No | Owns Branch and Organization Audit relations and protection/helper functions. |
| `audit_function_owner` | No | Owns only the Organization Audit append function and receives the minimum catalog/event/helper privileges needed by that function. |
| `audit_reader` | No | Receives Audit `SELECT` only. No login or membership is provisioned, so application reader/export authorization remains a separate Workstream A/D concern. |
| `restore_owner` | No | Owns the `restore_control` schema, ledger relations, sequence, and all Restore operation/enforcement functions. |
| `restore_controller` | Yes | Receives ledger `SELECT` plus `EXECUTE` on six exact Restore-owner `SECURITY DEFINER` operations. It has no table DML or sequence privilege. |
| `restore_reader` | No | Receives restore ledger `SELECT` only; no login or membership is provisioned. |

Runtime, authentication executor, restore controller, and migration are `NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS NOINHERIT`. They receive database `CONNECT` only. During the pre-migration bootstrap window, the non-login `object_owner` and `restore_owner` receive database `CREATE`; the migration login may assume reviewed owners but never inherits their authority. This permits trusted extensions/schema creation through the exact owner. Full `apply` revokes database `CREATE` after installation. `PUBLIC` receives no database, application-schema, protected-relation, or application-function access.

## Exact object policy

- Every current public table, sequence, and non-extension function is explicitly classified. An unknown table, sequence, view, materialized view, foreign table, or non-extension function stops provisioning until the manifest and reconciliation behavior are reviewed.
- Catalog and Organization reference tables are runtime read-only. Catalog lifecycle mutation remains unavailable through ordinary runtime DML.
- New Orders created by runtime must use commercial schema version `2`; runtime cannot change an existing Order's schema version. Existing schema-version `1` history remains readable. The private Order Item ownership relation permanently reserves each UUID after first use, including after Draft removal, and is unreadable/unwritable by runtime.
- Runtime cannot insert Repricing Acceptance evidence or access the private commercial-transition context/attempt relations. It may invoke only the exact POS 2D open/evidence/complete signatures plus the side-effect-free Payment-total checker already required by deferred Payment triggers. Row triggers capture the actual state of all six human Order mutations, revalidate Catalog eligibility and fingerprints for item creation/change, protect immutable creation identity and upsert conflicts, normalize every operation-receipt time, and require the same-transaction canonical `orders.pos_operations` event before commit. All six operations require the exact receipt/result; the context requires version `0` for creation and exactly one version advance for every non-create mutation, rechecked by the deferred trigger at commit. Quantity and reprice additionally require database-created immutable acceptance evidence and a reconciled Order total.
- Role Assignment and User–Employee Link are runtime read-only. Session MFA assurance is runtime read/update-only; INSERT and DELETE are denied and its trigger permits only the one-way invalidation update used by Session revocation.
- `audit_events` permits runtime `SELECT, INSERT`, while UPDATE, DELETE, and TRUNCATE remain unavailable and database-trigger protected.
- Organization Audit event persistence remains reachable through the exact 17-argument `SECURITY DEFINER` append signature for approved generic producers. `PUBLIC EXECUTE` and all overload access are denied. Catalog runtime success events additionally require `catalog_append_runtime_audit(uuid, varchar)`: its context identifier must belong to the current backend and transaction, and the Organization Audit insert trigger accepts Catalog v2 only when every protected field equals database-derived pending Catalog evidence. Direct fabricated Catalog success append fails closed without weakening non-Catalog producers.
- Audit readers can select Audit relations and cannot append, mutate, truncate, alter, or own them.
- Restore readers can select the ledger. The controller reaches state changes only through six exact Restore-owner operations with fixed search paths; it has no direct table DML or sequence access and cannot mutate append-only evidence/transitions, truncate, alter, own, or create ledger objects.
- Object-level and owner-specific global/per-schema default ACLs revoke `PUBLIC` table, sequence, and function access. Future functions do not inherit PostgreSQL's default `PUBLIC EXECUTE`.
- No runtime, reader, or controller role has a direct or indirect membership path to an owner or migration role. The verifier inspects `INHERIT`, `SET`, and `ADMIN` membership options.
- `session_replication_role` SET privilege is rejected for every managed role, including the migration executor.
- After migration `20261205109000`, runtime receives `SELECT` only on `payments` and `payment_attempts`. Order confirmation creates an unused target through `payment_create_order_target`; cash settlement opens, applies, and completes only through the exact Payment transition functions. The private settlement context is unreadable and unwritable by runtime. Provisioning intentionally fails mixed-version callers that still expect generic Payment DML.
- After migration `20261205108000`, the Preparation worker has no table privilege on `preparation_dispatch_attempts`. It may discover token-free candidates, claim work, validate an active token, heartbeat, succeed, fail, and quarantine only through exact functions. The immutable failure-evidence relation and both private transition relations have no worker table grant.

## Required sequence

1. On a fresh database, use the isolated provisioning administrator to create the role graph, exact membership options, connection/schema grants, and owner-specific default ACLs before any application object is created:

   ```bash
   PROVISIONING_DATABASE_URL=... \
   AFTER_FOUR_PROVISIONING_EXPECTED_DATABASE=... \
   AFTER_FOUR_PROVISIONING_EXPECTED_SESSION_USER=... \
   AFTER_FOUR_DATABASE_SECURITY_ACK=apply-to-identified-database \
     backend/script/postgresql_security_provision bootstrap
   ```

2. Apply reviewed Rails migrations with the isolated migration credential. Production database configuration requires `MIGRATION_OBJECT_OWNER_ROLE=<prefix>_object_owner`; the container entrypoint also sets exact libpq `PGOPTIONS` so Rails' external `psql` structure loader cannot bypass the owner handoff. Migration objects are created under the non-login ordinary-object owner rather than the login.
3. Before full privilege cutover, run `script/restore_control_schema_install` with only the migration credential, `AFTER_FOUR_MIGRATION_EXPECTED_DATABASE`, and the reviewed role prefix. It verifies the exact database and migration session user, resets the ordinary owner, assumes `<prefix>_restore_owner`, and transactionally installs a fresh Restore Control schema or upgrades an exact owner-controlled legacy schema. Upgrade preserves retained rows, restores the versioned operation functions, and refuses wrong ownership; relation persistence, rewrite-rule, column-definition, column-ACL, type, trigger, constraint, or function drift; and unsupported schema versions. A current-version function manifest is verified without executing its schema-owned version function and before any replacement, so drift is not silently executed or repaired. Full `apply` removes database `CREATE` after installation. The runtime restore controller cannot run this installer after privilege cutover.
4. Run full `apply` through the provisioning administrator. It reclassifies Audit and Restore Control ownership, applies exact object ACLs, and refuses any table, sequence, or non-extension function absent from the reviewed manifest.
5. Run inventory and retain the secret-free JSON result:

   ```bash
   PROVISIONING_DATABASE_URL=... backend/script/postgresql_security_inventory
   ```

6. Review the identified database, session user, role prefix, owners, and drift. The script never prints the connection URL.
7. Reconcile again when required with explicit acknowledgement:

   ```bash
   PROVISIONING_DATABASE_URL=... \
   AFTER_FOUR_PROVISIONING_EXPECTED_DATABASE=... \
   AFTER_FOUR_PROVISIONING_EXPECTED_SESSION_USER=... \
   AFTER_FOUR_DATABASE_ROLE_PREFIX=after_four \
   AFTER_FOUR_DATABASE_SECURITY_ACK=apply-to-identified-database \
     backend/script/postgresql_security_provision apply
   ```

8. Run `check` through the same isolated provisioning channel. A nonzero result blocks cutover. Mutating modes additionally require the expected database and session user to match the live connection before the transaction starts. The provisioning database-administration URL is not a migration or runtime credential and must be removed when reconciliation finishes.
9. Inject only `RUNTIME_DATABASE_URL` or `RUNTIME_DATABASE_URL_FILE` into runtime web/job processes. Inject only `IDENTITY_AUTHENTICATION_DATABASE_URL` or its file form into the isolated authentication process. Inject only `MIGRATION_DATABASE_URL` or its file form plus `MIGRATION_OBJECT_OWNER_ROLE=<prefix>_object_owner` into the migration process. Supply provisioning through its distinct URL/file only to the one-shot process. Never place authentication-executor, provisioning, migration, owner, restore-controller, or break-glass credentials in a runtime or worker environment. The executable local topology verifies exact mounts and routes.

The PR #186 function split is exact: the authentication executor may execute only `identity_authenticate_credentials(uuid, varchar, varchar)`; runtime may execute only Session authentication, fresh CSRF verification, single-session revocation, and authenticated all-session revocation. `PUBLIC` and other managed roles receive no execution. The Identity function owner, not either login, owns those functions and the underlying minimum table/pgcrypto privileges.

The transition to these signatures is not mixed-version compatible. Use the maintenance-window and full-checkpoint procedure in [POS 2C Security Cutover and Recovery](after_four_pos_2c_security_cutover_and_recovery.md).

## Executable evidence

`spec/integration/postgresql_security_provisioning_spec.rb` uses PostgreSQL 18.7 and a disposable database. It proves:

- secret-free provisioning followed by an externally supplied, in-memory random runtime password;
- fresh-database bootstrap where the runtime cannot create an object and the migration login can create one only after assuming the non-login owner;
- successful runtime Organization Audit append through the exact function;
- active User lockout denial at Catalog context opening, lock/freshness recheck, concurrent authorization race, direct DML, replay/completion, with Identity-consistent expiry;
- POS 2D runtime denial for new schema-version `1`, schema downgrade, positive empty Order, Order Item reparent/reuse (including a real concurrent delete/reinsert attempt), direct commercial DML, total bypass, private-table access, direct acceptance insert, forged before-state/actor/receipt, cross-Order/Branch context, replayed completion, and stale Catalog evidence;
- legitimate runtime schema-version `2` creation, item creation/removal, confirmation with exact Payment target, multiple quantity acceptances, rollback/retry, and explicit historical-to-current repricing with exact receipt/Audit/acceptance provenance;
- rejection of direct or field-tampered Catalog v2 success append under the runtime role, while approved non-Catalog append remains available;
- exact one-time binding of a legitimate Catalog event to current-transaction mutation evidence and atomic rollback on failure;
- actor-bound Price creation and replay across two authenticated Owners using the same request key;
- Audit and restore reader positive reads and negative writes;
- restore-controller positive ledger write and negative TRUNCATE;
- Restore operation `SECURITY DEFINER`/fixed-search-path verification and exact
  versioned relation, rewrite-rule, column, type, trigger, constraint, and
  function-manifest drift detection;
- runtime denial for direct Audit mutation, privileged `SET ROLE`, and `session_replication_role`;
- migration-only `SET ROLE` to an object owner;
- outsider/PUBLIC denial;
- detection and repair of a direct Audit UPDATE grant, a Restore column-level UPDATE
  grant, and runtime owner-membership drift;
- complete rollback of role creation and ownership transfer after an injected failure; and
- the explicit limitation that an Audit owner can disable its trigger and mutate evidence, demonstrated only inside a rolled-back disposable transaction.

## Limits and non-claims

PostgreSQL ownership is privileged. The four non-login owners can alter or regrant access to objects they own if a sufficiently privileged session assumes them. The migration executor can assume those owners and is therefore a sensitive deployment credential. Database owners, PostgreSQL superusers, provider administrators, filesystem/backup administrators, and equivalent control-plane authorities can bypass, replace, disable, or erase database-enforced controls. This design provides least privilege and drift evidence; it is not cryptographic immutability or protection from the database administration plane.

The provisioning URL necessarily represents database-administration authority capable of creating roles and changing ownership. It must be supplied only to the short-lived provisioning process and is outside Rails runtime and migration configuration. The repository does not provision production passwords, IAM, TLS, network policy, credential rotation, break-glass custody, monitoring, backup custody, or provider control-plane permissions. The NOLOGIN reader roles do not authorize a human or process to read/export evidence. Restore controller privileges do not authorize a restore attempt. Application trusted authorization and audit reader/export policy remain separate controls.

Local disposable success proves PostgreSQL 18.7 behavior only. It does not establish production deployment assurance, compliance, Final Operational Acceptance, or Production Authorization.
