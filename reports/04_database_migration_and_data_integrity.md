# Database Migration and Data Integrity

**Document status:** ACTIVE

**Verification state:** PASS IN DISPOSABLE POSTGRESQL 18.7 ENVIRONMENTS

No migration was run against production, a shared environment or the user's development database.

## Governance preservation

`20261216120000_contract_brand_rooted_architecture.rb` was changed from destructive governance deletion into a data-preserving contraction. It retains governance policies, proposals, decisions and invitations, preserves legacy appointment evidence in immutable `owner_assignment_history`, uses restrictive foreign keys and installs database guards for valid decision evidence and proposal mutation. It does not fabricate history when the source lacks it.

Clean installation and representative prior-schema upgrade are distinct tested paths. Historical `provisional-v1` policy snapshots remain identifiable; new work uses `qualified-majority-v2`. The migration is intentionally irreversible because it establishes the Brand-rooted authority contract and cannot truthfully recreate retired Organization authority.

## Permission Profile authority migration

`20261216170000_contract_permission_profile_authority.rb` migrates deterministic `branch_manager` and `staff` authority to exact, migration-owned Permission Profile revisions. The capability lists are explicit and role-specific; the migration does not choose a broader existing profile. It preserves active versus suspended membership state, Brand/Branch scope, account identity, invitation/delegation provenance and legacy timestamps.

Ambiguous or invalid records fail closed:

- conflicting active assignments;
- inactive/mismatched workforce accounts;
- invalid Brand/Branch scope;
- missing active Owner evidence;
- future-effective assignments;
- legacy Owner-role records that must not become workforce authority;
- orphaned, duplicate or otherwise unmappable invitations/delegations.

Such source rows are copied into immutable `legacy_*` archive tables and recorded in `workforce_authority_migration_exceptions` with source type/id, Brand, Branch, user, exception code, complete JSON snapshot and detection time. They do not receive an active membership. The indexed exception registry is the reconciliation surface; the redundant view was removed so there is one authoritative representation.

The migration is transactionally interruption-safe and its inserts use stable identifiers/uniqueness checks where rerun behavior matters. Its `down` raises `ActiveRecord::IrreversibleMigration`: the old authority cannot be reconstructed without losing post-migration Permission Profile meaning. Recovery is therefore backup/restore plus reconciliation, not a misleading reverse migration.

## Runtime database enforcement

The database-security provisioner/verifier classify all restored governance and archived migration tables. Live runtime can mutate only required workflow tables/functions; decisions/history are append-only or read-only; archived authority and migration exceptions are application-private. Migration, runtime and authentication database identities are separate. Structure output excludes owner-dependent `COMMENT ON SCHEMA public`, preserves required security-definer functions and is reproducible through `script/dump_disposable_structure`.

## Executed evidence

| Verification | Result |
|---|---|
| Clean migration replay through final `structure.sql` | PASS |
| Representative populated legacy upgrade | PASS |
| Multi-Brand / multi-Branch / active / suspended / pending / orphan / conflict fixtures | PASS |
| Governance table and history before/after reconciliation | PASS |
| Permission subset/no-escalation assertions | PASS |
| Duplicate and interruption recovery scenarios | PASS |
| Composite Brand/Branch foreign keys and negative probes | PASS |
| Structure dump consistency | PASS; runner fingerprints matched |
| Production-like role/grant provisioning | PASS in Docker proof |

These scenarios run in the full Rails suite and focused integration specs, including `populated_permission_profile_authority_migration_spec.rb`, `governance_data_preservation_spec.rb`, `structure_sql_security_dump_spec.rb`, database security provisioner/verifier specs and runtime authority specs.

## Cutover dependencies

Before a production upgrade: take and verify a restorable backup; run the supplied count/constraint reconciliation against a copy; resolve every exception or retain its safe inactive state; confirm application/migration roles and grants; and compare generated structure. Physical production execution remains outside this remediation.

**Finding closure:** REV-C3, REV-H3 and database aspects of REV-I2 are CLOSED.
