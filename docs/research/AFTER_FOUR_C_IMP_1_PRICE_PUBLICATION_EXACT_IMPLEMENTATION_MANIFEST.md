# AFTER FOUR — C-IMP-1 Price Publication Exact Implementation Manifest

**Document status:** PROPOSED

> **Status:** `REVIEW_READY_MANIFEST_ONLY — NOT IMPLEMENTATION AUTHORIZATION — NO PRICES APPROVED — NOT ACTIVE`
> **Manifest:** `C-IMP-1`, version `1.1`, prepared 2026-11-28
> **Implementation baseline:** integrated `development` commit `815614660c27504b3f834b9572d4e79503228d8f`, subject to §16 repository reconciliation.

## 1. Authority, scope and exclusions

Source decisions are `ODB-CAT-08`, `ODB-CAT-09`, `ODB-CAT-10`, `ODP-COM-02`, `ODP-COM-04`, `ODP-COM-06`, and the Owner's C-IMP-1 clarification. Initial publication is Owner-only; delegation is deferred; Price Versions are prospective, immutable and effective-dated; retroactive edit, overlap and stale publication are prohibited; activation requires action-bound step-up; publish/replace/withdraw require distinct Audit events; a quote carries the exact Price Version; confirmation revalidates it; and Order Items preserve Price Version and sold-price snapshot.

This manifest covers dormant Catalog publication and Orders quote/confirmation integration. It excludes actual prices, menu data population, tax treatment, authoritative rounding, costing/margin assumptions, chain defaults, Branch overrides, manual overrides, price-changing Modifiers, promotions/free items, delegation, controllers/routes/UI, Audit catalog registration, runtime wiring, activation, deployment and production use. Integer VND only; no floating point; no service charge; zero-price sale lines are rejected.

## 2. Verified current seams and gaps

The integrated baseline has Product/Variant persistence and a framework-independent effective-price read seam at `backend/app/contexts/catalog/application/contracts/effective_variant_price.rb`, `backend/app/contexts/catalog/application/ports/effective_variant_price_reader.rb`, and `backend/app/contexts/catalog/application/queries/resolve_effective_variant_price.rb`. Those three paths are present in integrated commit `8156146...` but not yet materialized in the active `c05b7ed...` worktree, so they deliberately are not local Markdown links. There is no production reader adapter, price table, Price Version aggregate, publication command, authorizer, step-up, Audit adapter or Catalog composition root.

Orders currently creates a draft from a caller-supplied total in [`CreateDraft`](../../backend/app/contexts/orders/application/use_cases/create_draft.rb), stores only an Order total in [`Order`](../../backend/app/contexts/orders/domain/aggregates/order.rb), and confirms without re-resolving price in [`Confirm`](../../backend/app/contexts/orders/application/use_cases/confirm.rb). There are no Order Items, quote token, exact Price Version references or sold-price snapshots. Payments consumes the Order total and requires no change for this bounded slice.

The integrated baseline also has an Orders Audit port at `backend/app/contexts/orders/application/ports/audit_log.rb`, a legacy adapter at `backend/app/contexts/orders/infrastructure/adapters/active_record_audit_log.rb`, and an atomic `order_confirmed` call inside the existing confirmation unit of work. That adapter writes the legacy Branch-scoped `order.confirmed` event using a raw actor UUID and only `payment_expires_at` metadata. Existing failure-injection evidence shows that its append failure rolls confirmation back. The Organization Audit design lists an `order.confirmed.v1` candidate only as `PROPOSED_NOT_OWNER_APPROVED`. Therefore the legacy event is current implementation evidence, not an accepted Organization-level event contract, and it cannot be reused as an Organization Audit fallback or represented as approval for sold-price snapshot evidence.

The Audit foundation and action-bound step-up capability are not implemented. Therefore Domain/schema/test preparation can be independently reviewed, but publication composition and activation have hard predecessors.

## 3. Price timeline model

### 3.1 Immutable records

`PriceVersion` is an immutable Catalog Domain entity with UUID, Branch, Product Variant, positive integer VND amount, `VND` currency, prospective `effective_from`, creator evidence, publication request UUID and created-at. It is never updated or deleted. An immutable `PriceVersionRetirement` ends a version prospectively at `effective_until`; action is `replaced` or `withdrawn`, and replacement identifies exactly one successor version. This separate append-only record permits unplanned prospective replacement/withdrawal without editing the Price Version.

Effective interval is `[price_version.effective_from, retirement.effective_until)` or open-ended. Publication inserts a first version. Replacement atomically inserts a successor plus predecessor retirement at the same future boundary. Withdrawal inserts only a retirement. An action must be scheduled strictly after authoritative transaction time; there is no backdating. A replacement boundary equals the successor start, so there is no overlap or gap unless an explicitly future policy later allows a gap.

### 3.2 Staleness, concurrency and idempotency

Each command carries a publication-request UUID, expected current Price Version UUID and expected timeline revision. The transaction locks the stable Product Variant anchor and Branch/Variant timeline key in deterministic order, re-resolves the current/scheduled tail, rejects stale expectations, overlap, duplicate retirement, an earlier/equal effective boundary, or more than one successor at a boundary, then appends records and required Audit evidence atomically. Exact replay returns the same version/action; changed facts with the same request UUID conflict. Because the effective end is an immutable row in a second table, cross-table constraint triggers running under that mandatory anchor lock—not a falsely claimed single-table exclusion constraint—plus unique predecessor-retirement and request keys provide database defense in depth. No stale command is silently rebased.

## 4. Quote and Order model

`QuoteOrder` accepts Variant/quantity requests, not a client total. It resolves each exact Branch/Variant Price Version through the Catalog Application contract at server quote time, rejects missing/zero/non-VND/ambiguous prices, and creates draft Order Items with `price_version_id`, positive integer `unit_amount`, quantity, integer line amount and quote timestamp. The Order total is the exact checked sum of line amounts; no tax, service charge, discount, promotion, modifier price or rounding is applied.

At confirmation, Orders locks the Order and items and asks Catalog to revalidate every `(Branch, Variant, Price Version)` at the authoritative confirmation time. If any exact version is no longer effective, confirmation returns `quote_stale` with no state change; the user must request and review a new quote. It never silently substitutes the new version. On successful confirmation, each item's quoted version/amount becomes the immutable sold Price Version and sold unit/line snapshot. Later Catalog changes cannot rewrite confirmed items or totals.

Draft quote refresh is an explicit new idempotent command that replaces all draft item quote facts only after user review; it cannot run after confirmation. Existing `CreateDraft` is narrowed to internal construction from server-resolved lines and stops accepting caller totals. Payments continues to consume the confirmed Order total and does not read Catalog.

## 5. Authorization and Audit

Publication commands require an issued trusted Identity context, a current Organization-scoped Owner assignment, exact Brand/Branch/Variant scope, and a fresh one-use action-bound step-up bound to action, request UUID, target timeline, amount and effective boundary. Raw actor IDs are insufficient. Delegated Brand authority is rejected.

Three distinct proposed Catalog producer operations are required—publish, replace and withdraw—but their producer names, event identifiers, versions, metadata, failure classes and canonical registrations require separate Audit approval. They remain three independently registered operations; approval or implementation of one never enables another. All three must be human-attributed and atomic-fail-closed with the applicable Catalog mutation. No event identifier is invented in this manifest.

Audit responsibility by operation is bounded as follows:

| Operation | Audit responsibility and current status |
|---|---|
| Price publication | Requires its own future approved Organization Audit operation and registration, atomic with the first Price Version publication. Not registered or authorized here. |
| Price replacement | Requires a different future approved Organization Audit operation and registration, atomic with successor plus retirement. Not registered or authorized here. |
| Price withdrawal | Requires a third future approved Organization Audit operation and registration, atomic with retirement. Not registered or authorized here. |
| Quote creation / refresh | Resolving or reading an effective Price Version grants no publication authority and does not by itself require or authorize a new Audit event. Existing Order lifecycle evidence is preserved; any future quote-specific event requires a separate decision and registration. |
| Order confirmation / sold-price snapshot | Existing confirmation writes a legacy Branch `order.confirmed` event atomically, but that contract is not accepted Organization Audit and does not evidence the future sold-price snapshot. It is unresolved whether a future accepted confirmation contract may migrate/extend an approved operation or requires a separately approved Organization event. No tuple, metadata or registration is inferred. Confirmation activation remains blocked until this dependency is decided and implemented under separate authority. |

## 6. Exact existing files to modify

| Existing path | Exact change | Boundary |
|---|---|---|
| [`backend/app/contexts/catalog/package.yml`](../../backend/app/contexts/catalog/package.yml) | Add Identity and Platform dependencies only for approved Infrastructure adapters/composition. | Catalog Domain/Application do not access their Infrastructure. |
| [`backend/app/contexts/orders/package.yml`](../../backend/app/contexts/orders/package.yml) | Add `app/contexts/catalog` for the Orders Infrastructure gateway to Catalog Application. | No Catalog record/model access. |
| [`backend/app/contexts/orders/domain/aggregates/order.rb`](../../backend/app/contexts/orders/domain/aggregates/order.rb) | Own item collection, authoritative total, quote revision and confirm-time snapshot transition. | Orders Domain. |
| [`backend/app/contexts/orders/application/use_cases/create_draft.rb`](../../backend/app/contexts/orders/application/use_cases/create_draft.rb) | Replace caller-total input with server-resolved line facts; preserve creation idempotency. | Orders Application. |
| [`backend/app/contexts/orders/application/use_cases/confirm.rb`](../../backend/app/contexts/orders/application/use_cases/confirm.rb) | Revalidate every exact Price Version before confirmation; stale quote leaves draft unchanged. | Orders Application. |
| [`backend/app/contexts/orders/infrastructure/persistence/order_record.rb`](../../backend/app/contexts/orders/infrastructure/persistence/order_record.rb) | Add item association and aggregate validations; total remains integer. | Orders Infrastructure. |
| [`backend/app/contexts/orders/infrastructure/persistence/order_mapper.rb`](../../backend/app/contexts/orders/infrastructure/persistence/order_mapper.rb) | Map item quote/sold snapshots without Catalog models. | Orders Infrastructure. |
| [`backend/app/composition/ordering_composition.rb`](../../backend/app/composition/ordering_composition.rb) | Wire Orders price gateway for quote/revalidation only after accepted Catalog reader exists. | Composition. |
| [`backend/db/structure.sql`](../../backend/db/structure.sql) | Generated output of separately authorized migrations; never hand-edited. | Database artifact. |
| [`backend/spec/domains/orders/application/support/application_fakes.rb`](../../backend/spec/domains/orders/application/support/application_fakes.rb) | Add exact Price Version gateway fake and call assertions. | Test support. |
| [`backend/spec/architecture/opp_dependency_characterization_spec.rb`](../../backend/spec/architecture/opp_dependency_characterization_spec.rb) | Preserve Payments/Preparation isolation from Catalog pricing. | Architecture test. |

Existing `ResolveEffectiveVariantPrice` and its contracts/port remain unchanged and are reused.

The existing Orders Audit port, legacy Branch adapter and current failure-injection spec are preserved unchanged by this manifest. They are baseline behavior, not an Organization Audit solution. No Order Audit adapter, event identifier or registration file is added until the unresolved confirmation/snapshot responsibility receives a separate decision.

## 7. Exact new files proposed — Catalog

| Proposed path | Owner/layer and purpose | Reuse |
|---|---|---|
| `backend/app/contexts/catalog/domain/entities/price_version.rb` | Catalog Domain; immutable positive integer-VND version. | Existing UUID/value validation style. |
| `backend/app/contexts/catalog/domain/entities/price_version_retirement.rb` | Catalog Domain; immutable prospective replacement/withdrawal. | Avoids editing PriceVersion. |
| `backend/app/contexts/catalog/domain/aggregates/price_timeline.rb` | Catalog Domain; effective interval, stale/overlap and transition rules. | New genuine aggregate seam. |
| `backend/app/contexts/catalog/application/contracts/price_publication_command.rb` | Catalog Application; typed publish/replace/withdraw command with trusted references. | Existing Branch/Variant references. |
| `backend/app/contexts/catalog/application/contracts/price_publication_result.rb` | Catalog Application; applied/replayed/stale/denied/unavailable outcomes. | Current result pattern. |
| `backend/app/contexts/catalog/application/ports/price_timeline_repository.rb` | Catalog Application; locked timeline load and append. | New persistence seam. |
| `backend/app/contexts/catalog/application/ports/price_publication_authorizer.rb` | Catalog Application; trusted current-Owner evidence. | Future Identity contract through adapter. |
| `backend/app/contexts/catalog/application/ports/price_publication_step_up.rb` | Catalog Application; one-use action/fingerprint-bound assurance. | Future Identity step-up service. |
| `backend/app/contexts/catalog/application/ports/price_publication_audit_log.rb` | Catalog Application; three event-specific methods, no generic strings. | Future Platform Audit Application. |
| `backend/app/contexts/catalog/application/ports/price_publication_unit_of_work.rb` | Catalog Application; Audit-wrapper-owned atomic transaction. | Future Platform wrapper. |
| `backend/app/contexts/catalog/application/use_cases/publish_price_version.rb` | Catalog Application; first Owner-only publication. | Ports/timeline above. |
| `backend/app/contexts/catalog/application/use_cases/replace_price_version.rb` | Catalog Application; append successor + retirement atomically. | Ports/timeline above. |
| `backend/app/contexts/catalog/application/use_cases/withdraw_price_version.rb` | Catalog Application; append retirement atomically. | Ports/timeline above. |
| `backend/app/contexts/catalog/infrastructure/persistence/price_version_record.rb` | Catalog Infrastructure; immutable Price Version record. | `ApplicationRecord`. |
| `backend/app/contexts/catalog/infrastructure/persistence/price_version_retirement_record.rb` | Catalog Infrastructure; append-only retirement record. | `ApplicationRecord`. |
| `backend/app/contexts/catalog/infrastructure/persistence/active_record_price_timeline_repository.rb` | Catalog Infrastructure; deterministic scope locking and mapping. | Current Catalog persistence conventions. |
| `backend/app/contexts/catalog/infrastructure/persistence/active_record_effective_variant_price_reader.rb` | Catalog Infrastructure; production implementation of existing reader port. | Existing exact read contract. |
| `backend/app/contexts/catalog/infrastructure/adapters/identity_price_publication_authorizer.rb` | Catalog Infrastructure; converts trusted Identity evidence, never raw IDs. | Future Identity Owner/step-up contracts. |
| `backend/app/contexts/catalog/infrastructure/adapters/platform_price_publication_audit_log.rb` | Catalog Infrastructure; maps three approved operations after registration. | Future Platform Audit Application. |
| `backend/app/contexts/catalog/infrastructure/adapters/platform_price_publication_unit_of_work.rb` | Catalog Infrastructure; wrapper-owned same-primary transaction. | Future Platform wrapper. |
| `backend/app/composition/catalog_composition.rb` | Composition; dormant construction only after all adapters are accepted. | Existing composition convention. |
| `backend/db/migrate/20261128130000_create_price_version_foundation.rb` | Catalog schema; price versions/retirements, positive VND, immutability, request uniqueness, mandatory anchor-lock protocol and cross-table temporal constraint triggers. | Primary PostgreSQL. |

## 8. Exact new files proposed — Orders and tests

| Proposed path | Owner/layer and purpose | Reuse |
|---|---|---|
| `backend/app/contexts/orders/domain/entities/order_item.rb` | Orders Domain; quoted/sold Price Version and integer snapshot invariants. | Existing `Money`. |
| `backend/app/contexts/orders/application/contracts/order_line_request.rb` | Orders Application; Variant/quantity input, no price. | Existing Branch reference conventions. |
| `backend/app/contexts/orders/application/ports/effective_variant_price_gateway.rb` | Orders Application; resolve/revalidate exact Price Version. | Catalog Application read seam through adapter. |
| `backend/app/contexts/orders/application/use_cases/quote_order.rb` | Orders Application; server-side priced draft construction. | `CreateDraft` internal persistence path. |
| `backend/app/contexts/orders/application/use_cases/refresh_order_quote.rb` | Orders Application; explicit reviewed replacement of stale draft quote. | Same gateway/repository/unit of work. |
| `backend/app/contexts/orders/infrastructure/adapters/catalog_effective_variant_price_gateway.rb` | Orders Infrastructure; maps Catalog result into Orders-owned fact. | Existing Catalog query. |
| `backend/app/contexts/orders/infrastructure/persistence/order_item_record.rb` | Orders Infrastructure; item quote/sold snapshots. | OrderRecord association. |
| `backend/db/migrate/20261128131000_create_order_item_price_snapshots.rb` | Orders schema; item rows, positive quantities/amounts, Price Version reference and confirmed immutability. | Primary PostgreSQL. |
| `backend/spec/domains/catalog/domain/price_timeline_spec.rb` | Catalog Domain lifecycle/boundary tests. | RSpec convention. |
| `backend/spec/domains/catalog/application/price_publication_spec.rb` | Owner/step-up/idempotency/Audit behavior for all three actions. | Application fakes. |
| `backend/spec/domains/catalog/infrastructure/price_publication_persistence_spec.rb` | Mapping/lock/reader behavior. | Catalog DB specs. |
| `backend/spec/domains/orders/domain/order_item_pricing_spec.rb` | Quote/sold snapshot and historical immutability. | Orders Domain specs. |
| `backend/spec/domains/orders/application/use_cases/quote_order_spec.rb` | Exact resolution, zero/missing price and total tests. | Application fakes. |
| `backend/spec/domains/orders/application/use_cases/refresh_order_quote_spec.rb` | Explicit stale-quote review path. | Application fakes. |
| `backend/spec/domains/orders/application/use_cases/confirm_price_revalidation_spec.rb` | Price-change-at-confirmation behavior. | Existing Confirm specs. |
| `backend/spec/integration/price_version_database_integrity_spec.rb` | Immutability, VND/positive, overlap and stale DB controls. | Integration convention. |
| `backend/spec/integration/price_publication_concurrency_spec.rb` | Concurrent publish/replace/withdraw races. | PostgreSQL concurrency convention. |
| `backend/spec/integration/order_price_snapshot_integrity_spec.rb` | Confirmed snapshot cannot be rewritten; Catalog change has no historical effect. | Integration convention. |
| `backend/spec/integration/price_publication_audit_atomicity_spec.rb` | Mutation/Audit rollback and commit ambiguity. | Future Audit foundation suite. |

## 9. Schema and Packwerk implications

Catalog owns `price_versions` and `price_version_retirements`; Orders owns `order_items`. Orders stores opaque `price_version_id` evidence and sold snapshots but never accesses Catalog records. A database FK from `order_items.price_version_id` to `price_versions.id` is permitted as integrity, not model ownership; deletion is prohibited. Catalog's Branch/Variant scope is validated with exact FKs and composite uniqueness. The cross-table temporal constraint triggers require the same stable Product Variant anchor lock used by the repository; implementation review must prove the lock, trigger and serializable outcome from migrations, concurrency evidence and `structure.sql`.

Catalog adds dependencies on Identity and Platform only when concrete Infrastructure adapters exist. Orders adds Catalog and maps at an Application contract. Payments remains dependent on Orders, never Catalog. Platform remains dependency-free. No cycle exists.

## 10. Transaction, failure and recovery

Each Catalog publication action, its timeline rows and its separately registered mandatory Audit append must share the Platform wrapper-owned primary transaction. Audit/step-up/authorization/storage/timeouts fail closed. Quote creation/refresh is an Orders transaction after complete price resolution; if any line fails, no Order or refreshed quote persists, but price reading alone creates no new Audit authority or event. Confirmation locks Order/items, revalidates all versions and atomically commits status plus immutable sold snapshots. The current legacy Branch audit call remains current behavior and must not be dropped or relabeled; however, it cannot satisfy Organization-level confirmation/snapshot evidence. The final Organization Audit transaction contract for confirmation is unresolved, so this manifest does not claim that the future snapshot plus Organization event can yet be atomically guaranteed.

Exact replays return prior results; changed request fingerprints conflict. Unknown commit outcome is never reported as publication/confirmation success. No asynchronous publication append, legacy-Branch-as-Organization fallback or cross-database path is allowed. If the separately approved confirmation Audit design cannot share the Order/snapshot transaction on the primary connection, implementation must stop rather than substitute best effort or an outbox. Rollback of empty migrations requires quiescence and empty tables; after publication/order evidence exists, destructive rollback is prohibited and forward disable/remediation is required.

## 11. Acceptance and test matrix

| Requirement | Positive | Negative/concurrent |
|---|---|---|
| Owner-only + step-up | Current Owner with fresh action-bound proof publishes prospectively. | Non-Owner, delegated Brand actor, raw ID, missing/expired/replayed/wrong-fingerprint step-up denied. |
| Immutable timeline | Publish, future replace, future withdraw append records; boundary resolves correctly. | Update/delete, retroactive/equal time, overlap, duplicate retirement and stale expected version rejected. |
| Concurrency/idempotency | One winner; identical request returns original. | Concurrent different publications or changed replay facts conflict. |
| Monetary boundary | Positive integer VND lines sum with checked integer arithmetic. | Float, non-VND, zero/negative, overflow, tax/service-charge/promotion/free-item input rejected. |
| Quote | Each line carries exact effective Price Version and amount. | Missing/ambiguous price or caller-supplied total rejected. |
| Quote Audit boundary | Quote creation/refresh resolves price without gaining publication authority and without inventing a read-triggered Audit event. | Any new quote event, producer tuple or registration absent separate approval is rejected. |
| Confirmation | Same exact versions revalidate and sold snapshots lock. | Any changed/withdrawn version returns stale quote; no silent substitution/state change. |
| Confirmation Audit boundary | Current legacy Branch confirmation evidence remains attributable as existing behavior; the future Organization confirmation/snapshot dependency is reported unresolved and tested only after separate approval. | Legacy Branch event cannot satisfy Organization Audit; no unapproved event/metadata/registration is inferred, and activation remains blocked. |
| History | Later price changes leave confirmed Order Items/totals unchanged. | Snapshot/version mutation rejected in Domain and DB. |
| Catalog Audit | Each independently registered publish, replace or withdraw operation commits atomically only with its own mutation. | Missing/wrong registration, cross-operation substitution, invalid actor/provenance/metadata or append failure rolls the applicable publication action back. |

## 12. Security invariants

Only trusted issued Owner evidence authorizes; step-up is action/request/target/value/time bound and one use; price/action/request identities are server validated; no caller total or price is authoritative; prices are positive integer VND; publication history and sold snapshots are immutable; Catalog and Orders enforce Organization/Branch scope through contracts; no direct cross-context record access; event identifiers are registered, never caller supplied; and publication cannot succeed without its action-specific mandatory Audit. Quote reads grant no publication or Audit authority. The legacy Branch event is never promoted into Organization evidence, and Order confirmation/snapshot activation remains fail closed until its Organization Audit responsibility is separately decided.

## 13. Independent review requirements

Before implementation authorization: DDD/Packwerk review of Catalog/Orders ownership; PostgreSQL review of immutable temporal constraints, races and rollback; security review of Owner authority and step-up; Audit review of atomic wrapper integration and three exact Catalog registration packages; and monetary review confirming that this slice performs no tax/rounding. Before Order confirmation implementation/activation, the Owner must separately decide or approve the exact Organization Audit responsibility for confirmation and sold-price snapshot evidence, followed by architecture/security review of its transaction boundary. Before activation: actual price evidence/Owner publication decisions, approved Catalog registrations, resolved confirmation Audit dependency, production Identity/Audit/step-up adapters, Control Acceptance, quote UX review, operational rollback/drill evidence and Production Authorization. Qualified tax/accounting input remains required before authoritative tax/rounding behavior.

## 14. Combined dependency graph

```text
Identity trusted Owner + action-bound step-up ─┐
Platform Audit empty foundation + registrations├─> C publication runtime
Catalog Price Timeline Domain/schema ──────────┘
       -> existing Catalog effective-price Application query
       -> Orders Catalog gateway -> quote (no read-triggered Audit event)
       -> confirmation revalidation -> immutable Order Item snapshot
            -> legacy Branch confirmation event remains current only
            -> Organization confirmation/snapshot Audit dependency UNRESOLVED
       -> Payments reads confirmed Order total only

A recovery Domain/schema (independent)
B Identity correction producer (independent tuple; shares Platform foundation)
```

A and B do not precede Catalog Domain/schema work. B does not register C events. C quote/order code can be reviewed after Catalog contracts exist, but publication runtime requires Identity step-up plus Audit foundation and three separate Catalog registrations. Order confirmation activation separately requires resolution and approval of its Organization Audit/snapshot responsibility. Shared capabilities introduce no reverse Platform dependency or cycle.

## 15. Files preserved unchanged

Payments and Preparation code/schema, Catalog Product/Variant models, existing effective-price contracts/query, legacy Branch Audit, Identity Domain, Organization/Workforce models, controllers/routes/frontend, CE-02/CE-03, actual costing/price artifacts, canonical Owner decisions, runtime configuration and production state remain unchanged. No actual Price Version row is created.

## 16. Gates, blockers and stop conditions

1. Reconcile active worktree `c05b7ed...` plus concurrent changes to integrated `development` `8156146...`.
2. Review and separately authorize the exact Catalog then Orders file sets; they may be split into independently accepted implementation slices.
3. Decide/implement action-bound step-up (`ODP-ID-05`) and effective Owner persistence.
4. Implement/accept empty Audit foundation; separately approve publish/replace/withdraw producer tuples and catalog registrations.
5. Decide and separately approve the Organization Audit responsibility for Order confirmation and immutable sold-price snapshot; do not treat the legacy Branch event as satisfying it.
6. Implement dormant Domain/schema/application code and pass §11 without routes/runtime activation.
7. Supply actual Owner price publications; unresolved tax/rounding remains outside initial untaxed/no-rounding behavior and must not be invented.
8. Obtain independent review, Control/Operational Acceptance and separate activation/Production Authorization.

Stop if implementation needs a float, invented price/tax/rounding, caller-supplied authoritative price, cross-database atomicity, best-effort Audit, Brand delegation, retrospective mutation, promotion/free item, or historical snapshot rewrite.

## 17. Validation plan and disposition

For authorized implementation: exact specs in §§7–8; Catalog/Orders schema, migration lifecycle, structure equivalence and concurrency suites in an isolated test database; `bin/packwerk check`; `bundle exec rspec`; static forbidden dependency/raw-price searches; `git diff --check`; link validation. No application, test, migration or database command was run to prepare this manifest.

Disposition: `MANIFEST_REVIEW_READY_WITH_BLOCKERS`. No price, registration, implementation, activation or production authority is implied.
