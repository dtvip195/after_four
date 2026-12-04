# AFTER FOUR — POS 2C PR #186 Remediation Closure Record

**Document status:** ACTIVE

**Implementation state:** IMPLEMENTED CANDIDATE — INDEPENDENT REVIEW REQUIRED

**Document date:** 2026-12-04

**Scope:** PR #186 remediation lineage beginning at `547aaecedd868cd47375d7a52f26b56436df59e4`, based on `development` `d093b99ebc3096db6852fc369d016aaa45332dd7`

**Production state:** NOT AUTHORIZED; this record is neither Owner acceptance nor an independent review verdict

**Post-merge correction note:** the integration audit found that the original migration `1050` could not update a retained Price while its pre-existing history trigger was active and would have rebuilt replay evidence from mutable current values. The populated-database correction based on `development` `43aea56891c8b6e6871dc9ca52b6824abb7796a3` remains an implementation candidate pending fresh independent review.

## 1. Finding closure matrix

| Finding | Implemented technical closure | Executable evidence | Candidate status |
|---|---|---|---|
| `AUTHZ-01` | All Catalog mutation authorization stages use database time and Identity's 15-minute active-lock predicate. Before mutation, the authorization lock stage locks the User first; freshness, replay and completion then recheck the same authoritative state while those transaction locks remain held. | Runtime-role active/expired lock, existing Session, direct DML, concurrent lockout and no-partial-commit cases in `postgresql_security_provisioning_spec.rb`. | `IMPLEMENTED_AWAITING_INDEPENDENT_REVIEW` |
| `AUD-02` | `catalog_append_runtime_audit` derives protected fields from current-transaction pending evidence. The generic append trigger independently rejects fabricated Catalog v2 fields and binds one pending attempt to one event. Generic non-Catalog append remains available. | Runtime-role direct append, tampered target/actor/Session/state/digest/attempt, transaction reuse, exact success and rollback cases in `postgresql_security_provisioning_spec.rb`. | `IMPLEMENTED_AWAITING_INDEPENDENT_REVIEW` |
| `PRICE-01` | Price creation result has an exact key set and per-member JSON type contract. PostgreSQL derives canonical row values, VND string minor units, JSON numeric `lock_version`, canonical UTC microsecond text, and null lifecycle evidence. | Accepted canonical result plus numeric-string substitution, lock type, timestamp equivalence, missing/extra member and immutable replay tests in `catalog_commercial_records_spec.rb`. | `IMPLEMENTED_AWAITING_INDEPENDENT_REVIEW` |
| `PRICE-02` | Price request identity is Organization + trusted initiating actor + key. Actor is persisted with an Organization-scoped User foreign key and included in fingerprint, result, runtime guard and Audit receipt lookup. Retained Prices are transformed only from validated immutable creation evidence. | Same/cross-actor sequential and concurrent PostgreSQL tests, a real runtime Rails request using two authenticated Owners, and the pre-`1050` populated migration scenarios in `catalog_price_actor_migration_spec.rb`. | `IMPLEMENTED_AWAITING_INDEPENDENT_REVIEW` |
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

Migration `20261204105000` adds and strictly backfills the Price actor, installs the composite User/Organization foreign key and actor-scoped unique index, and replaces receipt lookup with the actor-bound signature. It does not reconstruct the original creation result from the Price's mutable current amount or effective dates. For each retained Price, it validates the immutable pre-`1050` result and fingerprint against the exact single-row creation envelope from one matching Catalog v2 `price_create` Audit event, then adds only the event's trusted actor to that original result and recomputes the actor-bound fingerprint from those original values. Missing, ambiguous, inconsistent, or noncanonical evidence identifies the affected Price and aborts the transaction.

The retained-row transformation is deliberately migration-local. Under an `ACCESS EXCLUSIVE` Price-table lock, `1050` first stages every validated transformation in a transaction-local temporary table. It drops the existing history trigger only after all retained rows validate, applies the staged values, and recreates final history protection before the transaction commits. PostgreSQL rolls the schema, rows, trigger DDL, and migration version back together on failure. The temporary table disappears at commit, no migration function or runtime grant is installed, and migration `1060` remains unchanged.

Migration `20261204106000` adds the active-lock predicate to all Catalog authorization functions, installs the exact Catalog Audit insert guard and Catalog-specific append function, removes transaction identity dependence on PostgreSQL subtransaction `xmin`, and relies on trigger-bound one-time event identity. The provisioning manifest owns the new functions, grants runtime only the reviewed Catalog entrypoints, preserves generic non-Catalog append, revokes `PUBLIC`, and verifies exact owners, security mode, search paths and ACLs.

Both migrations are irreversible. Deployment requires the maintenance-window checkpoint and whole-checkpoint recovery procedure in [POS 2C Security Cutover and Recovery](after_four_pos_2c_security_cutover_and_recovery.md). The disposable populated-migration suite proves the exact pre-`1050` boundary and exercised failure rollback paths; it does not establish the quality of production history, production lock duration, provider backup/restore rehearsal, credential custody, monitoring, operator readiness, or Production Authorization.

## 4. Architecture responsibility

Catalog Application owns the use-case workflow. Catalog-owned ports describe unit-of-work execution, runtime mutation evidence and commercial Audit append/lookup. Infrastructure and composition adapters translate Active Record/PostgreSQL and Platform Audit mechanisms without moving workflow decisions back into composition. Catalog Domain remains framework-independent, and Application contains no concrete Infrastructure dependency.

The frontend follows the same responsibility split without adding a framework: the feature hook translates semantic Catalog operations into API calls, while panels render forms and invoke supplied operations.

## 5. Preserved authority gates and non-claims

Product lifecycle remains excluded. Price publication and Published Price cancellation remain fail-closed pending exact Owner authority. No Order, Payment, Preparation, inventory, procurement, accounting, tax or e-invoice capability was added. No production credential, role, database, deployment or external reviewer was touched.

This record reports implementation evidence only. The Owner retains merge and production decisions, and an independent reviewer must determine whether the findings are actually closed.
