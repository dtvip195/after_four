# AFTER FOUR PostgreSQL Privilege Boundary Acceptance Report

**Document status:** ACTIVE

**Date:** 2026-11-27

**Branch:** `feat/security-trust-foundation`

**Baseline:** `391b02ad35928f1b8d4653afbc19a39dff2cdc51`

**Verdict:** `PARTIALLY_COMPLETE`

## Implemented acceptance boundary

The PostgreSQL 18.7 acceptance harness creates a fresh disposable database and unique cluster roles, migrates the real schema, installs a synthetic catalog registration, applies the intended ownership and ACL graph, executes positive and adversarial operations, drops the database, and then drops every role it created.

| Principal | Login/inheritance | Effective authority in acceptance environment |
|---|---|---|
| Migration test administrator | Test-only superuser | Creates/drops the positively identified disposable database and provisions roles; not the simulated runtime |
| Audit schema owner | `NOLOGIN`, `NOINHERIT` | Owns both Audit tables and helper/trigger functions; receives `USAGE, CREATE` on `public`; establishes restrictive default ACLs |
| Audit function owner | `NOLOGIN`, `NOINHERIT` | Owns the exact append function; receives only catalog `SELECT`, event `SELECT, INSERT`, and helper execution |
| Rails runtime | `NOLOGIN`, `NOINHERIT` in this connection-emulation harness | Receives schema `USAGE` and `EXECUTE` on the exact 17-argument append signature only; has no role membership or direct table privilege |
| Outsider | `NOLOGIN`, `NOINHERIT` | No Audit authority; proves absence of `PUBLIC` execution |

The runtime identity is emulated with PostgreSQL `SET SESSION AUTHORIZATION`, which evaluates object access as that exact role without granting it owner membership. This proves PostgreSQL effective ACL behavior but does not prove a deployed Rails credential or provider role configuration.

## Ownership and function boundary

The accepted append signature is:

`audit_evidence_append_organization_event(uuid, uuid, uuid, varchar, varchar, varchar, varchar, smallint, timestamptz, uuid, uuid, uuid, uuid, varchar, uuid, varchar, jsonb)`

It remains `SECURITY DEFINER`, `VOLATILE`, `PARALLEL UNSAFE`, with fixed `search_path = pg_catalog, pg_temp`, schema-qualified relations, no dynamic SQL, and object-level `PUBLIC` revocation. The function owner is separate from table ownership and runtime.

## Executable evidence

Allowed operations verified:

- exact runtime function execution persists the correct Organization scope;
- identical replay returns `matched_existing_in_current_snapshot`;
- existing database specs separately verify conflicting replay, rollback and append-only behavior.

Denied with PostgreSQL SQLSTATE `42501`:

- direct event insert/update/delete/truncate;
- catalog insertion;
- table alter/drop;
- function replacement through another signature;
- function execution by an outsider/PUBLIC-only role;
- runtime `SET ROLE` to the owner;
- runtime attempt to grant itself owner membership;
- runtime mutation of a representative future owner-created table;
- runtime execution of a representative future owner-created function.

Default privileges for the schema owner revoke table privileges and function execution from `PUBLIC`. The future-object tests verify effective behavior, not only SQL text. No sequences are used by the Audit relations.

## Validation

- Focused PostgreSQL privilege acceptance: 1 example, 0 failures.
- PostgreSQL: 18.7, isolated workstream-owned container with no host-published port.
- RuboCop for changed acceptance files: 2 files, no offenses.
- `git diff --check`: passed.

## Later bounded follow-up

The later [Rails runtime credential and connection-pool acceptance](AFTER_FOUR_RAILS_RUNTIME_CREDENTIAL_CONNECTION_POOL_ACCEPTANCE_REPORT.md) at checkpoint `8977c64e5cdef2625ffaaaac46562ce9b1196cbe` supplied disposable LOGIN-credential, checkout/checkin, reconnection, rollback, stale-capability and Thread/Fiber evidence for the pooled Rails scenario. That later evidence addresses finding 2 and the pooled-runtime portion of finding 4 below; it does not alter this report's `391b02a` snapshot, prove deployment provisioning/default-ACL coverage, or grant Production authority.

## Remaining findings

1. Repository production/development database configuration still defaults to one `POSTGRES_USER`; no separately reviewed deployment provisioning mechanism installs these roles or ensures Rails runtime credentials select only the runtime role.
2. The acceptance runtime role is deliberately `NOLOGIN` and is exercised through session authorization. A later disposable connection-pool test must use a LOGIN runtime credential to prove checkout/checkin and reconnection identity end to end.
3. Default ACL acceptance covers objects created by the Audit schema owner. A real migration pipeline must prove every object-creating principal uses the same defaults before deployment.
4. Function-owner misuse, missing-EXECUTE, rollback, connection reuse and stale-capability behavior have partial coverage across existing focused specs, but are not yet consolidated into one real-role pooled Rails scenario.

Because those deployment and pooled-credential guarantees remain unverified, this milestone is not reported complete. No Production role, database, credential or service was accessed or changed.
