# ADR-0022: Stage D Inventory context and append-only stock ledger

**Document status:** CANONICAL

**Decision status:** Accepted

**Decision date:** 2026-12-13

**Authority:** `DELEGATED_OWNER_DECISION_APPROVED`

**Supersedes:** proposed Recipe ownership in Catalog where it would create operational Recipe or stock authority

## Context

AFTER FOUR needs material identity, Recipe versions, receiving, stocktake, physical consumption, waste and moving-cost visibility. These facts have lifecycles and invariants independent from Catalog product identity, Preparation execution, Orders and Payments. The current Commercial candidate BOMs are research evidence, not approved operating formulas.

## Decision

Introduce a dedicated `Inventory` bounded context. Inventory owns Branch material/supplier records, operational Recipe/BOM lifecycle, positions, append-only movements, receipt/count/consumption/waste evidence and management inventory valuation. Catalog continues to own Product/Variant identity and manual Branch sellability. Preparation continues to own execution and calls an Inventory Application port at Item start through a composition-root adapter. Management margin consumes Orders historical-price and Payments refund Application read contracts through another composition-root adapter; it does not acquire transaction authority in either context.

The authoritative write model is an append-only movement ledger plus a transactionally maintained, lock-versioned position projection. Evidence-bearing records cannot be updated or deleted. Corrections are additional attributable facts. No foreign context Infrastructure model or table is accessed by Inventory; external identifiers are retained as UUID references and integrated through Application contracts.

## Consequences

- Recipe and stock rules remain cohesive and can evolve without turning Catalog into a warehouse model.
- Inventory failure can roll back a Preparation start atomically without rewriting an accepted Order or Payment.
- A Product with no effective Recipe stays under the existing manual sellability control and creates no fabricated consumption.
- A Product with an effective Recipe fails Preparation start with a recoverable intervention when stock is uninitialized or insufficient.
- The migration is forward-only because deleting immutable evidence would violate audit and reconciliation requirements.
- This ADR does not approve any real Recipe, supplier cost, opening balance, receipt, stocktake or waste fact.

## Rejected alternatives

- **Put operational Recipes and stock in Catalog:** duplicates lifecycle and makes Catalog responsible for physical custody.
- **Put consumption records in Preparation:** gives Preparation cost/stock authority and couples it to valuation.
- **Derive balance without a position projection:** correct but needlessly expensive and harder to serialize for first-Branch commands.
- **Reserve ingredients at Order confirmation:** duplicates state machines without evidence that first-Branch operations need reservations.

## Verification

- Packwerk and architecture checks enforce context boundaries; margin projection uses typed Application contracts rather than foreign Active Record access.
- PostgreSQL constraints, uniqueness, row locks and append-only triggers protect persistence.
- Domain, persistence, migration, request, concurrency and Preparation integration tests cover the decision.
