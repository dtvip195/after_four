# Database Migration and Data Integrity

**Document status:** ACTIVE

## Populated historical-governance upgrade

`populated_owner_governance_history_migration_spec.rb` constructs the actual schema at
`20261214270000`, before contraction migration `20261216120000`. The fixture contains:

- one Brand and three Owner identities;
- active and departed `brand_owner_memberships` with exact UUIDs and UTC lifecycle timestamps;
- accepted invitation provenance tied to a historical `add` proposal;
- executed historical admission/removal proposals and a still-pending suspension proposal;
- an ended target and historical decision whose current relationship no longer exists; and
- current `owner_brand_assignments` used for safe current-foreign-key mapping.

The successful path proves exact row identity, Owner/Brand/invitation links, policy version, action,
reason, status, target/electorate/decider evidence, UTC timestamps, assignment provenance, and
post-migration immutability. Historical ended participants remain attributable through legacy evidence
IDs while only current assignments receive current foreign keys.

The failure path deliberately omits the current assignment needed by an active proposal. The migration
fails with an explicit unmappable-active-proposal error, leaves the old tables intact, records no
schema migration, and creates no partial replacement. After fixture repair, the same migration
succeeds. This proves rollback and retry behavior rather than only a happy-path transform.

## Defects found and corrected

The populated fixture exposed two defects hidden by clean replay:

1. the proposal immutability trigger rejected the migration's evidence-column backfill; and
2. the approval-threshold constraint could reject preserved historical electorates after current-ID
   filtering.

The migration now disables only its proposal/decision protection triggers inside the migration
transaction, copies/maps evidence, and re-enables them before commit. The threshold constraint accepts
the greater of current eligible IDs and preserved legacy eligible evidence IDs. The checked-in
`structure.sql` contains the same corrected constraint.

## Admission policy migration

`20261216178000_record_platform_root_owner_admission_policy.rb` records
`platform-root-owner-admission-v1` and schema/policy metadata without rewriting older governance policy
rows. Runtime assignments retain Root actor provenance through `assigned_by_type` and `assigned_by_id`.
New `add` proposals are rejected in Domain/Application code; persisted historical `add` proposals stay
readable and immutable.

## Verification

- Populated governance and Permission Profile upgrade specs together: 3 examples, 0 failures.
- Full Rails suite: 1,237 examples, 0 failures. This includes empty-database full migration replay,
  `structure.sql` loading, schema migration enumeration, immutability/security constraints, and
  application/database integrity regressions.
- Production-equivalent topology: provisioning, restricted migration role, object-owner handoff,
  runtime/authentication role separation, and security inventory all passed.

The first full suite attempt failed 2 examples because the new spec used generic constants also used by
the Permission Profile migration spec; load order selected the wrong pre-migration target. The constants
were renamed to governance-specific names, the two migration specs passed together, and the complete
suite then passed. No application or migration failure was hidden.

No Production, development, or shared test database was migrated. Every stateful verification used an
invocation-owned disposable PostgreSQL database and cleaned it up.
