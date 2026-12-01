# AFTER FOUR PostgreSQL Security Provisioning Acceptance Report

**Document status:** ACTIVE

**Date:** 2026-12-01

**Workstream:** B — PostgreSQL Security

**Acceptance status:** IMPLEMENTED — LOCAL DISPOSABLE EVIDENCE

## Implemented boundary

The repository now contains parameterized, secret-free PostgreSQL provisioning and drift inventory for separate ordinary-object, Audit, and Restore Control owners; an isolated migration login; a runtime login; an Audit append-function owner; NOLOGIN Audit/restore readers; and a restore-controller login. Provisioning reconciles exact role attributes, membership options, owners, ACLs, default privileges, exact function execution, and application table classification inside one transaction.

Production database configuration selects `RUNTIME_DATABASE_URL` or `MIGRATION_DATABASE_URL` through `AFTER_FOUR_DATABASE_MODE`, requires migration connections to assume the configured non-login object owner, and rejects exposing either the other application credential class or the provisioning credential to one production process. Provisioning uses a third short-lived `PROVISIONING_DATABASE_URL` with database-administration authority; it is not read by Rails configuration. No credential value is present in source or evidence output.

The integrated manifest classifies the Identity authorization relations explicitly.
Runtime may read Role Assignment and User–Employee Link evidence, but it cannot insert,
update, or delete those histories. It may read and invalidate Session MFA assurance
rows, while direct INSERT and DELETE remain denied; the database trigger restricts
UPDATE to the one-way invalidation transition. This is the least privilege required
by the currently implemented Session revocation path and does not activate a factor
verification/enrollment writer.

## Acceptance result

The focused suite covers thirteen examples:

- two manifest identifier/membership examples;
- eight production database credential-selection/fail-closed examples; and
- three PostgreSQL 18.7 integration examples covering fresh bootstrap, positive access, negative access, a real generated LOGIN credential, reader/controller separation, drift detection/repair, owner limitation evidence, and injected partial-failure rollback.

Executed from `backend/` with the isolated Compose project `after_four_security_b` and host port `55441`:

| Check | Result |
|---|---|
| `bundle exec rspec spec/config/database_credential_separation_spec.rb spec/domains/platform/database_security/infrastructure/role_manifest_spec.rb spec/integration/postgresql_security_provisioning_spec.rb` | 13 examples, 0 failures; seed 51123 |
| `bundle exec rspec` with `/tools` mounted read-only as required by the repository Gate C2 spec | 575 examples, 0 failures; seed 14836; repository-configured `b2_database` opt-in examples excluded |
| `bundle exec rubocop` | 452 files, no offenses |
| `bin/packwerk validate` | Validation successful |
| `bin/packwerk check` | No offenses or stale violations |
| `bin/rails zeitwerk:check` | All is good |
| `bundle exec brakeman --no-pager` | 0 errors, 0 security warnings |
| Direct `postgresql_security_provision bootstrap` with an intentionally wrong expected database | Exit 1 before mutation with the expected-database mismatch message |
| `bundle exec bundler-audit check` | Failed: existing `websocket-driver` 0.8.2 is affected by critical GHSA-pf93-24xc-xgxc; advisory requires 0.9.0 or later |

The dependency advisory is an open repository-wide security item. This branch does not change dependencies because Workstream B is limited to PostgreSQL provisioning and database configuration. These local results must not be read as production evidence.

## Preserved mechanisms

PR #142's append function, transaction binding, append-only triggers, restore ledger, generation fencing, and controller behavior remain in place. This work changes their ownership and effective privilege graph through external provisioning rather than duplicating their business or recovery logic.

## Explicit limitations

- The provisioning tool is not run against Production by this workstream.
- Login roles are created with no password; an external secret/IAM channel must establish authentication.
- Audit and restore reader roles are NOLOGIN and unassigned; reader/export authorization is not activated.
- The restore controller is a database capability only and does not authorize a restore workflow.
- Object owners, the migration executor when it assumes an owner, database owners, superusers, and equivalent infrastructure administrators can bypass database controls.
- Provider IAM, TLS, network isolation, monitoring, break-glass governance, rotation, backup custody, and deployed pool identity remain external verification requirements.
- An unclassified future table fails provisioning until its runtime privilege class is reviewed.

No compliance, production readiness, FOA, or Production Authorization is claimed.

## Integrated closure update

The integrated Security Program branch added the three Identity authorization tables
and five Identity plus one Workforce protection functions to the exact object manifest,
and added the Restore target-transition function from Workstream C. Unknown objects
still fail closed. The production-like topology proof then exercised the real sequence:
bootstrap, external disposable password assignment, migration-login to non-login-owner
handoff, Rails `psql` structure load, Restore Control owner installation, full apply,
drift check, and runtime startup. It verified `after_four_migration` /
`after_four_object_owner` separation and `after_four_runtime` as the live application
identity with no database host port. This closes the repository-level B/D/C/F
composition gap; the Production limitations above remain unchanged.
