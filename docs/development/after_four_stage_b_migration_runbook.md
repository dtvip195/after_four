# AFTER FOUR Stage B Migration Runbook

**Document status:** ACTIVE

**Verification state:** Fresh PostgreSQL 18.7 replay verified; shared Development and Production not migrated

**Date:** 2026-12-13 (Asia/Tokyo)

## 1. Scope and authority boundary

This runbook covers the fourteen migrations that complete the Stage B financial controls, business WebAuthn/action-bound step-up, Owner business-user provisioning, encrypted bank-beneficiary administration, canonical Session MFA compatibility, and proof-bound Owner privileged commands. It is a future integration procedure, not authorization to mutate any shared database.

Never run these commands against a shared Development, staging, or Production database without a separate authorization naming the exact environment, database, migration range, backup evidence, and stop conditions. Never use `db:prepare`, `db:reset`, `db:drop`, or `db:schema:load` as a substitute for the controlled forward migration.

## 2. Ordered migration set

| Version | Capability | Rollback implication |
|---|---|---|
| `20261212010000` | Durable manual Refund execution intents | Irreversible; retained payout evidence cannot be discarded. |
| `20261212011000` | Cash Management foundation | Irreversible; custody and movement history must be retained. |
| `20261212011100` | Cash recovery, forced close, and movement authorization | Irreversible; recovery evidence must remain. |
| `20261212012000` | Cancellation and Preparation recovery foundation | Irreversible; operational cases and consequences must remain. |
| `20261212012100` | Remake completion evidence | Irreversible; completion evidence must remain. |
| `20261212012200` | Corrected cancelled-Order guard | Irreversible; removing the corrected fence would weaken retained evidence. |
| `20261212013000` | Beneficiary binding, actor separation, and cash-refund custody | Irreversible; financial controls and evidence must remain. |
| `20261212014000` | Immutable Daily Closing revisions | Irreversible; finalized reporting history must remain. |
| `20261213010000` | Business WebAuthn, Session MFA, and action-bound assurance | Irreversible; credentials and consumed assurance evidence are security history. |
| `20261213011000` | Owner-to-business workforce invitation role | Structurally reversible only while no `owner` workforce invitation exists. Treat as forward-only after use because the down constraint rejects retained Owner invitations. |
| `20261213012000` | Encrypted, versioned bank-beneficiary configurations | Irreversible; configuration and revocation history must remain. |
| `20261213013000` | Accept canonical `identity.session.mfa` at six database authority functions while retaining action-specific compatibility | Irreversible; withdrawing canonical Session MFA would break the approved business WebAuthn authorization chain. |
| `20261213014000` | Bind Owner privileged commands to an immutable, one-time command-intent assurance | Irreversible; consumed Owner command authority is retained security evidence. |
| `20261213015000` | Require exact consumed Owner assurance before workforce WebAuthn recovery revocation | Irreversible; recovery authority consumption and credential revocation history must remain. |

These migrations are additive or control-hardening changes. They do not delete or rewrite existing business rows. A failed deployment is handled by stopping the release and applying a reviewed forward repair. Database restore is an incident operation, not a casual rollback mechanism.

## 3. Required preflight

1. Record the authorized environment, exact database name, current application SHA, PostgreSQL server/client versions, and current migration head.
2. Confirm the target is not Production unless the authorization explicitly names Production.
3. Confirm a verified, checksummed backup and restore point exist under the [Backup and Disaster Recovery Runbook](after_four_backup_disaster_recovery_runbook.md).
4. Confirm the application and migration images contain the same source migration set and PostgreSQL 18 client tools.
5. Confirm `AFTER_FOUR_BANK_BENEFICIARY_ENCRYPTION_KEY` is present in the authorized runtime secret store before any bank configuration is created. Do not print it. The decoded value must be exactly 32 bytes and must be independently recoverable.
6. Stop if there are unresolved schema changes, an unexpected migration version, a wrong database identity, active incident recovery, or a failed backup verification.

Read-only identity commands, with the authorized environment variables already supplied, are:

```bash
bin/rails runner 'puts({ environment: Rails.env, database: ActiveRecord::Base.connection_db_config.database, server: ActiveRecord::Base.connection.select_value("SHOW server_version") }.to_json)'
bin/rails db:migrate:status
```

Do not continue unless the output exactly matches the authorization.

## 4. Disposable verification command

From `backend/`, place the project Ruby and PostgreSQL 18 tools first in `PATH`, then run the repository-owned disposable harness:

```bash
PATH=/Users/tad/.rbenv/shims:/opt/homebrew/opt/postgresql@18/bin:/opt/homebrew/bin:/usr/bin:/bin \
  script/run_disposable_tests \
  spec/integration/catalog_migration_lifecycle_spec.rb \
  spec/integration/catalog_schema_equivalence_spec.rb \
  spec/integration/audit_evidence_structure_load_spec.rb \
  spec/integration/canonical_session_mfa_database_authority_spec.rb \
  spec/integration/postgresql_security_provisioning_spec.rb

PATH=/Users/tad/.rbenv/shims:/opt/homebrew/opt/postgresql@18/bin:/opt/homebrew/bin:/usr/bin:/bin \
  B2_DATABASE_PROOF_AUTHORIZED=1 \
  script/run_disposable_tests -- --tag b2_database
```

These commands create invocation-owned PostgreSQL clusters and disposable databases. They must show the complete migration ledger through `20261213015000`, semantic equality between migration replay and `db/structure.sql`, the immutable audit-catalog supplement, valid database-principal boundaries, and the separately gated B2 database proofs. They do not authorize a shared-database migration.

## 5. Separately authorized forward migration

After the preflight and backup gates pass, use the normal Rails migrator in the exact authorized environment:

```bash
RAILS_ENV=<authorized-environment> bin/rails db:migrate
```

Do not supply a different database through an ad hoc URL after the identity check. Do not run concurrent migrators. If any migration fails, stop writers if required by the incident plan, preserve the exact output, and do not automatically run `db:migrate:down` or edit `schema_migrations`.

## 6. Post-migration verification

Run, in order:

```bash
RAILS_ENV=<authorized-environment> bin/rails db:migrate:status
RAILS_ENV=<authorized-environment> bin/rails runner 'puts({ environment: Rails.env, database: ActiveRecord::Base.connection_db_config.database, migration_head: ActiveRecord::Base.connection.select_value("SELECT max(version) FROM schema_migrations") }.to_json)'
RAILS_ENV=<authorized-environment> bin/rails zeitwerk:check
```

Then verify through application/read-only probes:

- all fourteen versions are `up`, with head `20261213015000`;
- business authentication tables, immutable triggers, and exact-action assurance constraints exist;
- all six POS database authority functions accept canonical `identity.session.mfa` while action-bound WebAuthn assurance remains separately required and consumed by the Application layer;
- Owner privileged commands consume an exact immutable command-intent assurance once, and workforce recovery cannot call the database revocation authority without the expected active Owner, Brand, Session, target user, action code, digest and consumption reference;
- Owner workforce invitations accept `owner` while retaining Branch and Organization scope;
- bank configuration history is empty unless a separately authorized Owner action created it;
- bank transfer remains fail closed with no active beneficiary;
- no Root/Owner/workforce credential, Session, recovery material, financial record, or Daily Closing was fabricated by migration;
- runtime and authentication principals pass the database-security verifier; and
- the deployed application SHA and migration image remain the reviewed pair.

## 7. Recovery decision

Do not attempt a destructive rollback. If application code must be withdrawn, first confirm the prior code can safely coexist with the additive schema. If not, stop the release and prepare a forward compatibility repair. Restore from backup only under the disaster-recovery control plane with a new isolated target, two-person Production approval, checksum verification, full Stage B control-total comparison, and retained original evidence.

Shared Development and Production remained untouched by the 2026-12-13 Stage B closure verification.
