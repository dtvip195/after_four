# AFTER FOUR — POS Frontend Validation & Regression Report

**Document status:** ACTIVE

**Validation date:** 2026-12-06 (Asia/Tokyo)

**Environment:** Node 24.22.1; isolated Rails/PostgreSQL Compose project
`afterfour_frontend_readiness`; Rails port 3100; PostgreSQL port 55433.

## Results

| Check | Result |
|---|---|
| `npm run typecheck` | Passed |
| `npm run lint` | Passed with no warnings |
| `npm run build` | Passed; 2,358 modules transformed; main JS 412.32kB / 129.38kB gzip |
| Focused pure Playwright invariants/components | 9 passed |
| POS real-API suite, retries disabled | 7 passed in 1.1 minutes |
| Owner workflow focused rerun, retries disabled | 1 passed in 15.3 seconds |
| Full final Playwright suite, retries disabled | 34 passed in 1.9 minutes |
| Design System route + AlertDialog Escape/focus-return checks | Passed within the final suite |
| Responsive/no-overflow | Passed at 390×844, 768×1024, and 1440×900 for dashboard, POS, Orders, and Preparation |
| Visible button-name heuristic | Passed across the same active workspaces and widths |
| `git diff --check` | Passed |

The real-API workflow covers cash settlement, settlement-created Preparation, item and Ticket
completion, Refund request/approval/execution, bank observation/reconciliation, redacted
activity, Staff financial denial, cross-Branch concealment, offline unknown-outcome retry,
duplicate replay, stale mutation rejection, loading/empty/failure states, and later-page
Preparation polling.

## shadcn/Radix component audit

- The explicit `@shadcn/alert-dialog` registry item, source composition, dependencies, and
  example were inspected before implementation.
- The local primitive includes Root, Trigger, Portal, Overlay, Content, Header, Footer, Title,
  Description, Cancel, and Action with the established `data-slot` convention.
- Every operational use supplies a visible title, consequence description, cancel route, and
  explicit action label. Trigger state and business behavior remain feature-owned.
- Escape dismissal and focus return to the trigger passed in the real-API owner workflow.
- Existing Radix, Button, semantic overlay, focus-ring, and animation infrastructure is reused;
  package manifests and runtime dependencies are unchanged.

## Environment findings

The host's default Node 25 binary cannot start because a Homebrew `simdjson` dynamic library
is missing. Node 24 is already the repository's functional local path and all frontend checks
pass with it.

The existing developer PostgreSQL database was 31 migrations behind and correctly failed the
seed script. It was not migrated or reset. Verification used a new isolated Compose project,
prepared from repository migrations. The original developer database remained untouched.

## Visual and interaction review

The real-API failure capture was used for visual inspection of the Orders/Payment workspace.
It confirmed readable warm surfaces, clear card hierarchy, visible status pairing, full-width
form targets, and stable high-magnitude money layout. The review surfaced remaining mixed
English/machine labels, which were translated or mapped before the final regression run.

## Scope note

These results verify source behavior in the controlled local environment. They do not certify
real hardware, a screen-reader matrix, Production infrastructure, production MFA, monitoring,
staff training, or live financial operation.

