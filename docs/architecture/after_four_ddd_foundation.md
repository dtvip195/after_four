# AFTER FOUR — DDD Foundation

**Document status:** CANONICAL

**Last reconciled:** 2026-12-16

ADR-0011 requires Layered DDD for all source code created or modified from 2026-11-15. ADR-0026 fixes
the active Brand-rooted context relationships. This document is application guidance, not authorization
to create speculative abstractions.

## Layers

| Layer | Responsibility | May depend on |
|---|---|---|
| Domain | Entities, Value Objects, Aggregates, invariants, domain policies | Domain only |
| Application | Use cases, commands/queries, orchestration, ports, transaction intent | Domain and inward contracts |
| Infrastructure | Active Record, PostgreSQL, persistence mapping, external adapters | Domain and contracts implemented |
| Presentation | HTTP/request/response adaptation and presentation validation | Application contracts/use cases |

```text
Presentation ──> Application ──> Domain
Infrastructure ──> Domain and implemented Application ports
Domain ──> no framework or outer layer
```

Use only the layers whose responsibilities exist. Empty directories, generic repositories, mappers,
ports, or services are not goals.

## Repository layout

- `backend/app/contexts/<context>/domain`
- `backend/app/contexts/<context>/application`
- `backend/app/contexts/<context>/infrastructure`
- `backend/app/controllers` and `backend/app/presenters` for Presentation
- `backend/app/composition` for application wiring and explicit cross-context adapters

`backend/app/contexts/` is an autoload-root collection. Its child contexts remain top-level Ruby
namespaces. Do not add an enclosing `Contexts` module.

## Current context dependency map

```mermaid
flowchart LR
  BM[Brand Management] --> ID[Identity]
  BM --> AC[Access Control]
  WF[Workforce] --> AC
  ID --> AC
  BM --> CAT[Catalog]
  AC --> POS[POS application use cases]
  CAT --> ORD[Orders]
  ORD --> PAY[Payments]
  PAY --> PREP[Preparation]
  PREP --> INV[Inventory]
  PAY --> CASH[Cash Management]
  ORD --> CUST[Customers / Loyalty]
  ORD --> REPORT[Reporting]
```

Arrows mean an explicit Application contract or composition dependency, not shared database ownership.

## Integration rules

1. Identify the owning context before changing source.
2. Keep business rules in Domain and use-case/transaction orchestration in Application.
3. Keep Active Record, SQL enforcement, encryption/provider clients, and persistence mapping in
   Infrastructure.
4. Keep request parsing, CSRF/cookie adaptation, status codes, and response serialization in
   Presentation.
5. Cross-context consumers depend on narrow Application contracts. Composition adapters may translate
   between contracts but may not re-own policy.
6. A context never manipulates another context's persistence record directly.
7. Add a port only for a demonstrated seam, not to rename an API.
8. Preserve idempotency, transaction, audit, and failure semantics at the use-case boundary.

## Authorization placement

Authentication belongs to Identity. Permission Profile policy and membership belong to Access Control.
Business contexts declare exact operations and consume a sealed authorization result; they do not infer
authority from titles, Owner identity, request parameters, or raw database records.

Brand/Branch directory facts come from Brand Management Application contracts. No Organization bridge,
resolver, or hidden operational tenant is permitted.

## Database and events

PostgreSQL constraints protect cross-row scope and lifecycle invariants where application checks alone
are unsafe. Migrations and `structure.sql` are the physical schema authority. Domain events/outbox/audit
records contain stable business evidence and Brand/Branch scope, not credentials or permission claims
copied from clients.

## Frontend and mobile

The same ownership applies outside Rails: feature modules own orchestration and API contracts;
presentational components render state; business authority stays server-side. The client may hide
unavailable controls for usability, but backend authorization remains decisive.

## Review checklist

- Correct context and layer?
- Inward dependency direction preserved?
- Exact Brand/Branch authority derived server-side?
- Cross-context interaction behind a real contract?
- Business invariant tested at its owning layer?
- PostgreSQL enforcement added where concurrency or cross-scope integrity demands it?
- No compatibility path, duplicate authority, or speculative abstraction introduced?

## Historical link map

<a id="2-context-map"></a>
<a id="32-catalogpricing"></a>

