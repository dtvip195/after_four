# AFTER FOUR Inherited Permission Authority Migration Runbook

**Document status:** ACTIVE

**Operational state:** Required procedure for irreversible migration `20261217137100`

**Purpose:** Make runtime authority honor grants inherited by the membership's pinned Permission Profile revision

## Why the migration is irreversible

The migration changes the security predicate used on every permission-backed decision. Replacing it with the former direct-grant-only predicate can silently revoke legitimate inherited authority, so Rails rollback is intentionally refused. Recovery is forward repair or restoration of the pre-migration backup with the compatible application version.

## Preflight and dry run

1. Create a restorable backup checkpoint and record its identifier, application SHA, and schema version.
2. On a disposable copy of populated prior-schema data, migrate only through `20261217137000`.
3. Validate:

   - every active membership points to a published or superseded revision in the same Brand;
   - every parent revision and parent profile belongs to the same Brand;
   - parent chains terminate and contain no invalid status/profile;
   - report capabilities have the required report grant dimensions; and
   - session, user, membership, Branch, and pinned revision relationships remain current.

4. Run the populated upgrade proof. Confirm a capability present only on an active parent is false before migration, true after migration, and false again when the parent profile becomes inactive.
5. Confirm application versions before and after the migration use the same eight-argument function signature.

## Production execution

1. Pause permission-profile publishing/assignment changes for the short migration window.
2. Run migration `20261217137100` with the migration role.
3. Verify the function has `SECURITY DEFINER`, the fixed `pg_catalog, pg_temp` search path, the exact eight-argument signature, and no PUBLIC execute privilege.
4. Test representative pinned profiles:

   - direct Staff grant;
   - Manager inheritance from Staff;
   - custom child inheritance;
   - inactive parent denial;
   - suspended membership denial;
   - stale/revoked session denial; and
   - daily-closing/report grant dimensions.

5. Resume permission changes only after authorization and denial samples match the canonical catalogue.

## Post-migration monitoring

Monitor authorization denials, database predicate errors, session revocations, and permission-profile changes. Compare affected membership/profile/revision UUIDs without logging session secrets. Never work around a denial with a role-name shortcut or direct grant mutation.

## Forward recovery and restore decision

- For an isolated invalid parent/profile chain, deactivate the affected assignment/profile through the approved application workflow, correct the data under a reviewed forward change, and re-evaluate authority.
- For a predicate defect with the schema intact, deploy a reviewed `CREATE OR REPLACE FUNCTION` forward migration that retains fail-closed checks and exact privileges.
- If authority is broadly incorrect and safe forward repair is not available, stop affected traffic, restore the recorded backup into a separately verified environment, deploy the pre-migration compatible application, validate authority, then perform the controlled restore/cutover procedure.
- Do not edit `schema_migrations`, invoke the irreversible `down`, or replace the function manually outside change control.

Operator decision points and evidence must be attached to the deployment record: backup verification, preflight result, migration output, privilege query, representative allow/deny results, and the explicit resume/restore decision.
