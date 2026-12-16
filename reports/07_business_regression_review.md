# Business Regression Review

**Document status:** ACTIVE

**Verification state:** PASS WITH NON-BLOCKING FINDINGS

## Owner Dashboard and Brand/Branch management

Owner Dashboard remains the authenticated Owner landing experience. Brand scope is derived server-side from the accepted Owner-to-Brand assignment; client-supplied `brand_id` is not authorization authority. Platform Root functionality remains outside the Owner Dashboard.

Brand and Branch management, onboarding profiles, suspension and activation are preserved. Manager assignment is allowed during onboarding; Staff assignment requires an active Branch. Owner credentials do not become workforce/POS credentials. The real Root → Owner → Branch → Permission Profile → workforce browser journey passed.

## Authorization

Permission Profile revisions remain the sole workforce authorization authority. Brand/Branch composite constraints and authorization guards prevent cross-Brand scope. Suspended memberships/Branches fail closed. Governance restoration does not reintroduce Organization or a second role-code authority.

## POS and operations

The 75-test real Playwright/API suite exercises catalog administration, availability, POS orders, cash and bank payment evidence, refunds/reconciliation, kitchen/preparation execution, cash sessions, customers/loyalty, inventory and daily closing. Full Rails request/domain/integration coverage also passed.

No scope transfer was made from Orders/Payments into Preparation. No catalog pricing authority, Order/Payment lifecycle, refund separation-of-duties or audit semantics were changed to remediate architecture. The daily-closing frontend change only cancels superseded reads and preserves the newest authorized state.

## Audit and recovery

Append-only audit/outbox protections remain. Owner-governance events add policy and decision evidence without weakening operational audit trails. Restart/interruption evidence in the full Rails suite confirmed a paid order remained confirmed/fully paid and preparation dispatched exactly once.

## Mobile

The Expo/React Native baseline and fetch-based API integration were retained. No new state, HTTP, WebSocket, grid or offline-queue dependency was added. Typecheck and Expo lint passed; Jest passed 22 suites / 87 tests. Contracts and authorization fixtures remain synchronized.

`npm audit` reports 22 moderate advisories in transitive Expo/Jest development tooling (`glob`/`minimatch`). The offered fixes force breaking Expo/Jest changes and are not an authorized incidental upgrade. This is a non-blocking maintenance risk, not a passing security claim.

## Commercial constraints

CORE-OD-01 v3, product classifications, packaging, catalog/pricing governance and the absence of a speculative accounting/tax module were not changed. No historical/proposed document was promoted into a new business decision.

## Evidence

- Rails: 1,226 examples, 0 failures.
- Real Playwright/API: 75 passed.
- Mock Playwright: 7 passed.
- Frontend typecheck/lint/build: passed.
- Mobile typecheck/lint/Jest: passed.
- Vietnamese message catalogue: 19 files / 552 messages, valid and current.
- Frontend audit: 0 vulnerabilities.

**Finding closure:** business-regression aspects of REV-H4, REV-I1 and REV-I2 are CLOSED.
