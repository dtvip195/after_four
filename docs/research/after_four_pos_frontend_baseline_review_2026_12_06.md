# AFTER FOUR — POS Frontend Baseline Review

**Document status:** ACTIVE

**Review date:** 2026-12-06 (Asia/Tokyo)

**Starting Git baseline:** `679ba99935e962556f00aeeaf241c62954df23b2`

**Scope:** Read-only baseline evidence for the autonomous POS frontend, UX, Design System,
and operational-readiness program.

## Outcome

The starting frontend was already a sound Presentation layer over POS 2B–2F. React 19,
TypeScript, Vite, Tailwind 4, shadcn/Radix source components, Lucide, strict runtime response
decoding, server-owned totals, command idempotency, optimistic versions, Branch scoping, and
real-API Playwright coverage were present. No stack replacement or new runtime package was
justified.

## Evidence reviewed

- Owner Decision Baseline, Business Domain Model, DDD Foundation, ADR-0011, and POS ADRs
  0014–0018.
- Canonical API, error, state-machine, Payment, POS status, and frontend integration records.
- Frontend routes, providers, feature APIs, hooks, UI primitives, styles, tests, package files,
  and Vite/Playwright configuration.
- Prior frontend technology, architecture-gap, tooling-governance, Design System authority,
  and POS integration reports.
- Focused UI/UX Pro Max guidance for interrupted workflows, recovery, and touch targets.
- Explicit `@shadcn` registry inspection of AlertDialog composition and form examples.

The generated UI/UX Pro Max amber/Fredoka/Nunito direction was rejected because it conflicted
with repository evidence, added unnecessary font dependencies, and weakened operational
restraint. Its recovery, adjacent-validation, non-color state, and target-size guidance was
retained.

## Starting technical state

| Area | Baseline finding |
|---|---|
| Routes | Authenticated dashboard, POS, Orders/Payment, Preparation, and Catalog; internal Design System was public. |
| Trust | Backend owned identity, Branch authority, totals, state transitions, capability, MFA, and persistence. |
| Commands | Stable idempotency intent, unknown-outcome retention, CSRF, `If-Match`, explicit refresh recovery. |
| Read models | Server pagination for Orders/Preparation; Payment activity client read stopped after its first 50. |
| Components | 21 source-owned shadcn/Radix primitives; no competing icon/UI library. |
| Tokens | Strong warm light implementation, but exact values and authority remained provisional. |
| Accessibility | Semantic shell, skip link, labels and focus states; operational target sizing was inconsistent at a few call sites. |
| Tests | Pure command/decoder/component invariants and real API workflows already existed. |

## Baseline verification

With Node 24 placed first in `PATH`, `npm run typecheck`, `npm run lint`, and `npm run build`
passed before implementation. Six focused Playwright invariants also passed. The default Node
25 installation could not start because its Homebrew `simdjson` dynamic library was missing;
that host-toolchain defect was not treated as a product failure.

## Immutable boundaries carried into implementation

- No browser-authored price, total, settlement, authorization, or lifecycle rule.
- No mock business success in production routes.
- No split/partial tender, provider, Cash Management, cancellation, remake, station,
  handover, printing, or closure simulation.
- No Production deployment, data, transaction, acceptance, or authorization claim.
- No backend, schema, gem, or npm dependency change.

