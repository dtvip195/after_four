# AFTER FOUR — POS 2C PR #186 Remediation Closure Record

**Document status:** ACTIVE

> **2026-12-07 superseding Development note.** The Owner subsequently authorized the
> historical Price reconciliation described in
> [Price Provenance Reconciliation](after_four_price_provenance_reconciliation.md). The
> PR #187 fail-closed behavior recorded below remains accurate for that earlier candidate,
> but it is no longer the current `1050` Development migration policy. Current behavior keeps
> unprovable creators explicitly `NULL`, verifies an actor only from a strict contemporaneous
> Session/assurance/role/Audit envelope, and keeps all future creation actor-bound.

**Implementation state:** IMPLEMENTED CANDIDATE — INDEPENDENT REVIEW REQUIRED

**Document date:** 2026-12-04

**Scope:** PR #186 remediation lineage beginning at `547aaecedd868cd47375d7a52f26b56436df59e4`, based on `development` `d093b99ebc3096db6852fc369d016aaa45332dd7`

**Production state:** NOT AUTHORIZED; this record is neither Owner acceptance nor an independent review verdict

**Post-merge correction note:** the integration audit found that the original migration `1050` could not update a retained Price while its pre-existing history trigger was active and would have rebuilt replay evidence from mutable current values. PR #187's first correction still trusted caller-supplied historical Audit identity and a future envelope. The focused correction based on `development` `43aea56891c8b6e6871dc9ca52b6824abb7796a3` now fails closed for every retained Price because no durable protected record proves which historical Audit actor was consumed by the original completion transaction. Empty-database migration remains an implementation candidate; populated-database reconciliation requires a separate Owner decision.

## 1. Finding closure matrix

| Finding | Implemented technical closure | Executable evidence | Candidate status |
|---|---|---|---|
| `AUTHZ-01` | All Catalog mutation authorization stages use database time and Identity's 15-minute active-lock predicate. Before mutation, the authorization lock stage locks the User first; freshness, replay and completion then recheck the same authoritative state while those transaction locks remain held. | Runtime-role active/expired lock, existing Session, direct DML, concurrent lockout and no-partial-commit cases in `postgresql_security_provisioning_spec.rb`. | `IMPLEMENTED_AWAITING_INDEPENDENT_REVIEW` |
| `AUD-02` | `catalog_append_runtime_audit` derives protected fields from current-transaction pending evidence. The generic append trigger independently rejects fabricated Catalog v2 fields and binds one pending attempt to one event. Generic non-Catalog append remains available. | Runtime-role direct append, tampered target/actor/Session/state/digest/attempt, transaction reuse, exact success and rollback cases in `postgresql_security_provisioning_spec.rb`. | `IMPLEMENTED_AWAITING_INDEPENDENT_REVIEW` |
| `PRICE-01` | Price creation result has an exact key set and per-member JSON type contract. PostgreSQL derives canonical row values, VND string minor units, JSON numeric `lock_version`, canonical UTC microsecond text, and null lifecycle evidence. | Accepted canonical result plus numeric-string substitution, lock type, timestamp equivalence, missing/extra member and immutable replay tests in `catalog_commercial_records_spec.rb`. | `IMPLEMENTED_AWAITING_INDEPENDENT_REVIEW` |
| `PRICE-02` | New Price request identity is Organization + trusted initiating actor + key. Actor is persisted with an Organization-scoped User foreign key and included in fingerprint, result, runtime guard and Audit receipt lookup. Retained historical Prices are not transformed: pre-`1060` generic Audit authority makes their actor provenance unprovable after the transaction context was deleted, so `1050` reports the first Price and rolls back. | Same/cross-actor sequential and concurrent PostgreSQL tests, a real runtime Rails request using two authenticated Owners, the exact `031110` historical transaction fixture, provisioned-runtime fabrication, two-session lock proofs, and whole-schema rollback in `catalog_price_actor_migration_spec.rb`. | `PARTIAL_HISTORICAL_RECONCILIATION_DECISION_REQUIRED` |
| `ARCH-01` | `Catalog::Application::UseCases::ExecuteCommercialMutation` owns transaction, boundary, dispatch, replay, Audit and result orchestration behind Catalog-owned ports. Composition constructs and wires implementations only. | Focused orchestration specs, audited integration specs, real runtime request and strengthened `catalog_layering_spec.rb`. | `IMPLEMENTED_AWAITING_INDEPENDENT_REVIEW` |
| `ARCH-02` | One feature hook owns Catalog mutation transport, idempotency and ETag options; rendered panels receive semantic mutation callbacks and retain form/rendering state only. | `catalog-frontend-architecture.spec.ts` statically rejects API mutation ownership in rendered panels; typecheck, lint, build and real browser flows cover behavior. | `IMPLEMENTED_AWAITING_INDEPENDENT_REVIEW` |
| Browser Session evidence | Real authenticated sessions are revoked or expired through non-production fixture scripts; the next protected fetch returns `401`, reload routes to sign-in, and protected Catalog UI is absent. | `authentication.spec.ts` login→revoke and login→expire Playwright journeys against the real Rails API and PostgreSQL. | `IMPLEMENTED_AWAITING_INDEPENDENT_REVIEW` |

## 2. Price actor-bound behavior

The technical contract is actor-bound; it is not Organization-wide idempotency:

| Request combination | Result |
|---|---|
| Same actor, same key, same normalized payload | Return that actor's original Price and exact Audit receipt as a replay. |
| Same actor, same key, conflicting payload | Return deterministic conflict; retain the original Price and receipt. |
| Different actor, same key, same payload | Create an independent Price and receipt for the second actor; never disclose the first actor's result. |
| Different actor, same key, conflicting payload | Apply the second actor's independent identity; no mutation or receipt interference with the first actor. |
| Concurrent same-actor requests | Actor-scoped uniqueness permits one Price; the matching request replays or a differing request conflicts. |
| Concurrent cross-actor requests | Each actor may create at most one independently keyed Price; no cross-actor receipt lookup is possible. |

`created_by_actor_id` is immutable. The request supplies no actor field; Application passes the trusted authorization actor and PostgreSQL checks the runtime mutation context actor.

## 3. Database and privilege changes

Migration `20261204105000` adds the Price actor schema only when `catalog_price_versions` is empty. It cannot safely backfill a retained Price. The actual `031110` event stores object-form database-derived state without the replay result/fingerprint, while `041010` stores a fuller array envelope only for later events. In both eras, the generic append function accepted caller-selected actor, Session and metadata. The original completion function verified a genuine event against a trusted in-transaction context, but that context and pending receipt were deleted at commit. The surviving event has no durable protected marker proving it was the event consumed by completion, so an append-only row, digest, matching Organization, or plausible Session is insufficient actor authority.

`1050` takes locks in Price → registration catalog → Audit event order, then performs one bounded first-Price check. A retained Price raises a Price-specific reconciliation-required error. No Audit candidate is selected; no Price result, fingerprint, or actor is rewritten; the history trigger is never dropped; and no temporary table or migration function exists. PostgreSQL rollback removes the newly added column/comment and restores the exact pre-migration schema, data, triggers, functions, ACLs and migration version. The Audit relation `SHARE` lock blocks all generic and context-specific inserts while the gate is active and releases on commit or rollback. On an empty database, `1050` installs the actor-bound schema and migration `1060` remains unchanged.

### Migration `1050` SQLSTATE contract

When `20261204105000_bind_catalog_price_creation_to_actor.rb` detects at least one retained Price row, it raises `SQLSTATE 23514`. For this migration, `SQLSTATE 23514` means that retained Price records exist whose historical actor provenance cannot be established from the currently retained trustworthy protected evidence. It does not mean that the Price records themselves are invalid or corrupt. The migration intentionally refuses to infer or fabricate a historical actor, and a database with zero retained Prices is its only supported automatic path.

The migration must remain fail-closed until a separate Owner-approved historical reconciliation decision and procedure have been explicitly authorized and implemented. No such procedure is approved by this closure record. Operators must not:

- bypass or suppress `SQLSTATE 23514`;
- retry the migration as though it were a transient database failure;
- treat it as a routine constraint violation repairable through arbitrary data updates;
- assign the current Owner or another User as the historical actor;
- fabricate historical Sessions, assurance records, role assignments or Audit evidence;
- rewrite immutable historical Audit events; or
- delete retained Price records merely to make the migration pass.

This documentation does not authorize production migration, populated-database reconciliation, deployment or production activation, Price publication or cancellation, or any unresolved Catalog policy decision.

Migration `20261204106000` adds the active-lock predicate to all Catalog authorization functions, installs the exact Catalog Audit insert guard and Catalog-specific append function, removes transaction identity dependence on PostgreSQL subtransaction `xmin`, and relies on trigger-bound one-time event identity. The provisioning manifest owns the new functions, grants runtime only the reviewed Catalog entrypoints, preserves generic non-Catalog append, revokes `PUBLIC`, and verifies exact owners, security mode, search paths and ACLs.

Both migrations are irreversible. Deployment requires the maintenance-window checkpoint and whole-checkpoint recovery procedure in [POS 2C Security Cutover and Recovery](after_four_pos_2c_security_cutover_and_recovery.md). The disposable populated-migration suite proves the exact pre-`1050` boundary and exercised failure rollback paths; it does not establish the quality of production history, production lock duration, provider backup/restore rehearsal, credential custody, monitoring, operator readiness, or Production Authorization.

## 4. Architecture responsibility

Catalog Application owns the use-case workflow. Catalog-owned ports describe unit-of-work execution, runtime mutation evidence and commercial Audit append/lookup. Infrastructure and composition adapters translate Active Record/PostgreSQL and Platform Audit mechanisms without moving workflow decisions back into composition. Catalog Domain remains framework-independent, and Application contains no concrete Infrastructure dependency.

The frontend follows the same responsibility split without adding a framework: the feature hook translates semantic Catalog operations into API calls, while panels render forms and invoke supplied operations.

## 5. Preserved authority gates and non-claims

Product lifecycle remains excluded. Price publication and Published Price cancellation remain fail-closed pending exact Owner authority. No Order, Payment, Preparation, inventory, procurement, accounting, tax or e-invoice capability was added. No production credential, role, database, deployment or external reviewer was touched.

This record reports implementation evidence only. The Owner retains merge and production decisions, and an independent reviewer must determine whether the findings are actually closed.
