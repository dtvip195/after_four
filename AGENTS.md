# AFTER FOUR agent guide

## Scope

AFTER FOUR is an internal chain-first cafe POS and management system. The repository contains:

- a React/TypeScript/Vite frontend under `frontend/`;
- a Rails API modular-monolith backend under `backend/`;
- PostgreSQL-specific migrations and `structure.sql`; and
- canonical architecture documentation under `docs/architecture/`.

Repository presence is not implementation authorization. Modify backend, database, authentication, authorization, deployment, or business workflows only when the user explicitly places that work in scope. Historical milestone authorization language does not override the current Owner Decision Baseline.

Canonical decision and architecture sources:

- [Owner Decision Baseline](docs/architecture/after_four_owner_decision_baseline.md) for Owner-confirmed business decisions;
- [ADR-0011](docs/architecture/adr/0011-project-wide-layered-ddd.md) for the Owner-confirmed project-wide Layered DDD rules;
- [DDD Foundation](docs/architecture/after_four_ddd_foundation.md) for Layered DDD application guidance and proposed context ownership;
- [Business Domain Model](docs/architecture/after_four_business_domain_model.md) and synchronized data/API documents for canonical domain detail; and
- [ADR-0026](docs/architecture/adr/0026-brand-rooted-repository-architecture.md) for the accepted Brand-rooted repository contract; and
- ADRs under `docs/architecture/adr/` for accepted/proposed architecture decisions.

Historical workshop, workflow, design, and roadmap documents are evidence of earlier thinking, not current Owner authority when a historical/superseded notice points to the canonical baseline. Never infer an Owner decision from an assistant recommendation, prototype behavior, or stale workshop question.

## Frontend stack

- React, TypeScript, and Vite
- Tailwind CSS through `@tailwindcss/vite`
- shadcn/ui source components with Radix primitives
- Lucide React icons
- npm for dependency management

## Structure

- `frontend/src/app/`: application composition, providers, and routing setup
- `frontend/src/components/ui/`: shadcn/ui primitives; keep them reusable and business-agnostic
- `frontend/src/features/`: business features grouped by domain
- `frontend/src/hooks/`: reusable React hooks
- `frontend/src/lib/`: framework-independent utilities and integrations
- `frontend/src/styles/`: global CSS and future design tokens
- `frontend/src/types/`: shared cross-feature TypeScript types

Keep feature-specific components, hooks, types, and logic inside their feature. Promote code to shared folders only after it has a genuine cross-feature consumer.

Backend structure follows the accepted Rails modular-monolith ADRs and current Phase 1 implementation. `backend/app/contexts/` is the filesystem collection of Bounded Contexts; its child directories remain top-level Ruby namespaces such as `Orders`, `Payments`, and `Preparation`, with no enclosing `Contexts` module. Inside each context, `domain/`, `application/`, and `infrastructure/` identify Layered DDD responsibilities. Logical DDD context names do not authorize Ruby namespace renames; the Sales/Billing versus Orders/Payments vocabulary amendment remains a proposal pending Owner approval.

The active business hierarchy is `Platform Root → Brand → Branch → POS & Operations`. Organization is historical terminology only and must not appear in active source, schema, APIs, authorization, or new documentation. Owner identity is separate from workforce identity. Current active Brand ownership authorizes Owner Brand/POS operations across the Brand's active Branches; Manager/Staff authority comes only from the selected active Branch membership and exact capabilities on its pinned Permission Profile revision. Platform Root remains isolated and grants neither authority source.

## Project-wide Layered DDD

All source code created or modified from 2026-11-15 follows [ADR-0011](docs/architecture/adr/0011-project-wide-layered-ddd.md) within the task's authorized scope. Existing code is not implicitly authorized for wholesale migration. Apply only the layers whose responsibilities genuinely exist; empty directories and speculative classes are not required.

Before implementing a source change:

1. Read the canonical architecture baseline and relevant ADRs.
2. Identify the owning Bounded Context from the Business Domain Model.
3. Identify which Domain, Application, Infrastructure and Presentation responsibilities are affected.
4. Place each responsibility in its owning layer and preserve the dependency direction in ADR-0011.
5. Keep business rules in Domain and use-case/transaction orchestration in Application.
6. Keep Active Record, PostgreSQL enforcement, persistence mapping and external adapters in Infrastructure where those mechanisms apply.
7. Keep HTTP/request/response adaptation in Presentation and route business workflows through Application.
8. Use explicit integration contracts for real cross-context interactions; do not directly manipulate another context's Infrastructure records.
9. Add ports, repositories, mappers or other abstractions only for a demonstrated seam; do not create empty layers or speculative classes.
10. Report relevant legacy violations and unresolved architecture decisions without expanding the authorized task into unrelated refactoring.

## TypeScript and naming

- Keep strict typing and use `unknown` plus narrowing when input is not trusted. Use `any` only at a documented integration boundary.
- Use PascalCase for React components and exported types, camelCase for functions and variables, and kebab-case for non-component filenames.
- Prefer explicit domain names over abbreviations. Keep one primary component per component file.
- Model UI state locally and keep business rules in feature services or hooks, separate from presentational components.

## React and UI

Vietnamese (`vi-VN`) is the default and required language for every user-facing interface. This rule applies to web, mobile, and backend-generated messages shown to users across all roles and flows, including Platform Root, Owner, Manager, Staff, authentication, onboarding, POS, catalog, workforce, audit, settings, and future user-facing areas.

- Write natural, professional Vietnamese with correct diacritics and consistent product terminology.
- Never expose permission keys, translation keys, internal enum values, exception class names, or internal error codes as visible labels. Finite machine values require complete Vietnamese presentation mappings and a safe Vietnamese fallback.
- Keep source code identifiers, database values, API field names, stable error codes, permission keys, audit identifiers, logs, and developer documentation in their established technical language, generally English.
- Do not add an English locale, language selector, or fallback that can silently appear on screen.
- Proper names, user-entered content, brand names, URLs, email addresses, and necessary established abbreviations such as AFTER FOUR, POS, QR, PIN, TOTP, UUID, VND, and Passkey remain unchanged where appropriate.
- New or modified UI and backend user messages must include regression coverage for Vietnamese presentation and must preserve machine-readable contracts.
- Format user-visible dates, times, numbers, currency, and units for `vi-VN` without changing stored values, time zones, currency codes, or business calculations.

The UI language is Vietnamese. Technical implementation and machine contracts retain existing conventions; translating the interface never authorizes renaming persisted identifiers or changing business behavior.

- Prefer shadcn/ui when a suitable primitive exists; extend its source rather than recreating an equivalent component.
- Keep components focused. Split orchestration, data access, and complex state away from rendered UI.
- Use semantic HTML, visible focus states, keyboard access, and accessible names. Verify desktop and tablet layouts.
- Use Lucide React as the single icon family. Do not use text glyphs or add another icon package.
- Use semantic CSS variables and Tailwind utilities. Preserve the neutral foundation until a design direction and tokens are approved.
- When Better Design MCP tools are available, load focused guidance before visual work and run its review workflow afterward. Never claim MCP review when only the local skill is available.
- Keep mock data in explicit development fixtures or stories. Production modules must not contain mock business logic.

## Gem-first engineering

Before implementing an established technical capability, complete this dependency decision:

1. State the actual requirement and constraints.
2. Search the repository for an installed gem, Rails/Ruby capability or existing internal implementation.
3. Research mature Ruby/Rails gems from official sources.
4. Check current Ruby/Rails compatibility, maintenance and release activity, license, security advisories and transitive footprint.
5. Compare gem adoption with an internal implementation and its operational cost.
6. Prefer one established gem when it materially improves correctness, security, maintainability or delivery time; present its concise trade-off when a decision is needed.
7. Record a material addition's capability, selected gem and version constraint, official source, alternatives, rationale, operational requirements, security/maintenance result and reason custom code was rejected or retained.

Apply this process especially to pagination, caching, background jobs, authentication and authorization primitives, serialization/parsing, validation, file processing, retry/backoff, rate limiting, observability, internationalization, date/time handling, HTTP clients, cryptography and testing infrastructure.

Keep the capability internal when Rails/Ruby already supplies it, the implementation is genuinely trivial, or a candidate gem is unmaintained, incompatible, duplicative, oversized, operationally disproportionate, hides business semantics, expands security surface without benefit or violates DDD boundaries. A gem is an implementation tool: business rules stay in their owning Bounded Context, and infrastructure dependencies stay behind a demonstrated boundary. Add an adapter only where it creates a real seam; do not wrap a gem merely to rename its API. Replacing existing secure or domain-specific behavior requires explicit compatibility and security review.

For frontend dependencies, use existing platform and shadcn capabilities first and obtain user approval for a new UI library or substantial runtime package. Never replace major dependencies as incidental cleanup.

## Verification

Run from `frontend/` after relevant changes:

```bash
npm run typecheck
npm run lint
npm run build
```

For local review, run `npm run dev`. A change is complete only when the relevant checks pass and generated or temporary artifacts are excluded from source.

For documentation-only tasks, do not run application/database commands unless explicitly authorized. Validate changed Markdown links, anchors, decision references, and status consistency with non-mutating tools. Report commands actually run and never claim application tests passed when they were not executed.
