# AFTER FOUR Branch Context CAS Expand/Contract Runbook

**Document status:** ACTIVE

**Operational state:** Required deployment procedure for migration `20261217137000`

**Purpose:** Add compare-and-set Branch selection without breaking old application instances

## Compatibility contract

The expand migration keeps both signatures:

- legacy: `identity_select_workforce_branch(uuid, varchar, uuid)`;
- CAS: `identity_compare_and_select_workforce_branch(uuid, varchar, uuid, integer)`.

Old application instances may continue using the legacy signature while new instances use CAS. The expand migration must not remove the legacy function. A future contract migration may remove it only after fleet/version evidence proves no caller uses it.

## Preflight and backup checkpoint

1. Create and verify a restorable database backup using the canonical backup runbook.
2. Record application SHA, schema migration version, database owner, and `AFTER_FOUR_DATABASE_ROLE_PREFIX`.
3. Verify the intended `<prefix>_runtime` role already exists. An absent role causes no broad fallback grant; application rollout must stop until role provisioning is corrected.
4. Verify there are no negative Branch-context versions and that active sessions have valid user/Brand relationships.
5. Rehearse the populated upgrade and both function paths on a disposable PostgreSQL database.

## Execution order

1. Run migration `20261217137000` with the migration role.
2. Immediately verify from PostgreSQL catalogs:

   ```sql
   SELECT to_regprocedure('public.identity_select_workforce_branch(uuid,varchar,uuid)');
   SELECT to_regprocedure('public.identity_compare_and_select_workforce_branch(uuid,varchar,uuid,integer)');
   SELECT has_function_privilege('public',
     'public.identity_compare_and_select_workforce_branch(uuid,varchar,uuid,integer)',
     'EXECUTE');
   SELECT has_function_privilege('<prefix>_runtime',
     'public.identity_compare_and_select_workforce_branch(uuid,varchar,uuid,integer)',
     'EXECUTE');
   ```

   Expected: both signatures exist, PUBLIC is false, and only the intended runtime role is true.
3. Keep old application instances serving and verify a legacy selection on a disposable/synthetic session.
4. Roll out the new application and verify successful CAS selection, stale-version rejection, and server-authoritative reload.
5. Complete the fleet rollout. Retain the legacy signature until a separately reviewed contract migration.

## Failure and forward recovery

- If migration fails before completion, stop the application rollout and preserve the error/catalog evidence. Correct the cause and rerun the idempotent deployment process from the verified backup point.
- If the runtime grant is absent, provision the exact role and apply the exact-signature grant under change control. Never grant to PUBLIC.
- If new instances report stale versions, confirm client reload behavior and session version values; do not reset versions or bypass CAS.
- If old instances cannot select a Branch, halt rollout. The legacy function must still exist; restore the pre-migration backup only if a forward repair cannot preserve service safely.

The migration's `down` path removes only the new CAS objects/columns and is not the normal production recovery path. Prefer forward correction after any application instance has observed a Branch-context version.
