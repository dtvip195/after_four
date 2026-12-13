# AFTER FOUR Stage C Completion Report

**Document status:** ACTIVE

**Report date:** 2026-12-13 (Asia/Tokyo)

**Software verdict:** `STAGE_C_COMPLETE`

**Operational verdict:** `STAGE_C_OPERATIONAL_ACCEPTANCE_READY`

Operational acceptance is ready for Owner-led non-Production testing. It does not claim that a physical printer has been installed, that paper output has been verified, or that a real-staff rehearsal has passed.

## 1. Executive result

Stage C delivers one coherent first-Branch frontline flow:

- Preparation completion can be explicitly marked ready and then handed to a customer without rewriting Preparation history.
- Customer receipts and Preparation tickets have durable, evidence-based Print Jobs, exact-snapshot reprints, visible uncertain/failure states, and a numbered-manual-slip fallback.
- A short optional dine-in table reference flows through Order, Preparation, service, and print views without creating a Table Session.
- Owner or exact-Branch Manager can stop and restore Branch sellability quickly under Session MFA; the backend remains authoritative against stale UI and direct API requests.

No Stage D/E capability, Production activation, merge, deployment, physical operation, or shared Development database mutation is included.

## 2. Preflight and Git baseline

- Original repository: `/Users/tad/project/after_four`
- Dedicated worktree: `/Users/tad/project/after_four-stage-c`
- Branch: `feat/stage-c-frontline-service-operations`
- Pull Request base: `development`
- Verified starting SHA and `origin/development`: `ba95da6d4ad8423667a823457022e687d826c052`
- Stage B PR #204 was verified merged at the same integration SHA.
- The original repository was clean; existing branches/worktrees were preserved.
- The baseline contains LR-A04, Cash Management, Cancellation/Remake, Bank Transfer, Refund, and Daily Closing.

## 3. Workstream results

### C-01 — Service and handoff: complete

The Preparation queue exposes item progress while a separate Preparation-owned handoff aggregate records `ready`, `handed_over`, and append-only issue evidence. Only a fully completed ticket may be readied. Duplicate and stale commands fail closed or replay idempotently. Wrong-Branch resources are concealed. A ready ticket older than ten minutes is marked unclaimed. The service UI shows Order number, items, quantities, modifiers, service channel, optional table reference, timestamp, and the approved verbal-reference/table-presence confirmation.

### C-02 — Receipt and Preparation printing: complete in software

The new Operations context persists Print Jobs and append-only outcome events. Each job has an immutable source snapshot and SHA-256 fingerprint. A customer receipt is available only from an authoritative paid/refunded payment state; a Preparation ticket uses the accepted Preparation snapshot. Browser submission is not physical success. Staff explicitly record operator confirmation, failure, unknown outcome, or numbered manual fallback. Reprint requires a reason and copies the original snapshot and fingerprint exactly. Printing does not mutate Order, Payment, Refund, or Preparation state.

The software flow and 80 mm print CSS are complete. Physical printer, driver, cutter, and transport behavior remain an operational gate.

### C-03 — Optional table reference: complete

`table_reference` is optional, dine-in-only, normalized free text with a 32-character limit. It can be supplied at Draft creation or corrected while Draft with optimistic versioning. Replacing/removing an existing value requires an attributable reason and appends immutable history. Takeaway rejects the field. Dine-in remains valid without it. Accepted Preparation retains its dispatch-time snapshot. No Table Session, occupancy, reservation, floor plan, transfer, merge, or split-bill workflow was added.

### C-04 — Rapid stockout: complete

Stage C reuses `catalog_branch_assortments.available` as the authoritative Branch sellability fact. Owner and exact-Branch Manager may change it with Session MFA; Staff have read visibility. Disablement requires a reason, expected restoration is optional, and every transition records actor/time/reason with optimistic versioning and bound idempotency. Draft confirmation revalidates sellability; an unavailable item preserves the recoverable Draft. Accepted and paid Orders are unchanged and use existing cancellation/remake handling if fulfillment later fails. No inventory quantity, Recipe/BOM, valuation, procurement, or automatic Refund was introduced.

## 4. Delegated decision register

The complete records, alternatives, rationale, risks, consequences, and acceptance criteria are in [AFTER FOUR Stage C Delegated Owner Decisions](../architecture/after_four_stage_c_delegated_owner_decisions.md).

| Decision | Selected policy | Status |
|---|---|---|
| `STAGE-C-DD-01` | Whole-ticket service handoff; partial preparation stays visible; ready >10 minutes is unclaimed | `DELEGATED_OWNER_DECISION_APPROVED` |
| `STAGE-C-DD-02` | Browser-first, evidence-based Print Jobs with exact-snapshot reprint and numbered manual fallback | `DELEGATED_OWNER_DECISION_APPROVED` |
| `STAGE-C-DD-03` | Optional dine-in free-text table reference; no Table Session | `DELEGATED_OWNER_DECISION_APPROVED` |
| `STAGE-C-DD-04` | Branch-scoped binary sellability controlled by Owner/Branch Manager with Session MFA | `DELEGATED_OWNER_DECISION_APPROVED` |

## 5. Architecture and bounded-context ownership

- **Orders** owns the table reference and its correction evidence.
- **Preparation** owns execution and the distinct handoff aggregate/evidence.
- **Catalog** owns Branch sellability and the guarded commercial-mutation boundary.
- **Operations** owns Print Jobs and outcome evidence; its Application port receives printable snapshots through composition-root adapters.
- **Identity** owns business authorization, Branch scope, Session MFA, and the new POS capabilities.
- **Presentation** controllers translate HTTP only; business workflows execute through Application use cases.

The Catalog availability use case consumes a Catalog-owned authorization contract. Identity-to-Catalog adaptation stays in the composition root, preserving ADR-0011 and strict Packwerk direction. No new gem or frontend runtime dependency was required.

## 6. API and frontend workflows

All API paths are under `/api/v1/branches/:branch_id`:

- `GET /catalog/availability`
- `POST /catalog/variants/:variant_id/availability-changes`
- `POST /orders/:order_id/table-reference-changes`
- `GET /preparation-handoffs`
- `POST /preparation-tickets/:ticket_id/readiness-confirmations`
- `POST /preparation-handoffs/:handoff_id/completions`
- `POST /preparation-handoffs/:handoff_id/issues`
- `GET|POST /print-jobs`
- `POST /print-jobs/:id/submissions`
- `POST /print-jobs/:id/confirmations`
- `POST /print-jobs/:id/failures`
- `POST /print-jobs/:id/unknown-outcomes`
- `POST /print-jobs/:id/fallbacks`

Frontend routes:

- `/service` — ready/handoff queue, Print Job preview/history/outcomes/fallback.
- `/availability` — Branch availability read and authorized stockout/restore.
- `/pos` — optional table reference during Draft creation/correction and unavailable-state enforcement.
- `/kitchen` and `/orders` — table reference and modifier-aware operational display.

The new screens use the existing React/shadcn/Lucide design system, Vietnamese operator text, named controls, visible focus, non-color status labels, minimum 44 px primary actions, and verified 390/768/1440 px layouts.

## 7. Database and migration

Migration `20261213020000_create_stage_c_frontline_service_operations` is additive on a compatible Stage B schema and was exercised on invocation-owned PostgreSQL 18.7 databases. It:

- adds `orders.table_reference`;
- adds immutable service-channel/table-reference snapshots to Preparation tickets;
- creates `order_table_reference_changes`;
- creates `catalog_branch_availability_events`;
- creates `preparation_handoffs` and `preparation_handoff_events`;
- creates `operations_print_jobs` and `operations_print_job_events`;
- extends the guarded Catalog runtime boundary for `availability_transition`;
- installs constraints, foreign keys, unique idempotency indexes, and append-only history triggers.

The migration is intentionally irreversible because it introduces operational evidence that must not be deleted. A forward migration is required for later correction. Migration lifecycle, PostgreSQL security provisioning, and `structure.sql` equivalence passed. No migration was applied to `after_four_development`; no existing Docker volume was changed or deleted.

## 8. Validation evidence

Final verification was executed against the delivered working tree. Stateful commands used the repository's ownership-verifying disposable test wrapper with PostgreSQL `18.7 (Debian 18.7-1.pgdg13+2)`.

| Check | Result |
|---|---|
| `bundle exec ruby script/run_disposable_tests` | `1332 examples, 0 failures`; line `89.15%`, branch `66.04%` |
| Focused Catalog authorization/API regression | `9 examples, 0 failures` |
| Migration lifecycle and schema equivalence | `5 examples, 0 failures` |
| PostgreSQL security provisioning | `8 examples, 0 failures` |
| `bundle exec packwerk validate && bundle exec packwerk check` | validation successful; no offenses; no stale violations |
| `bundle exec rubocop` | `1331 files inspected, no offenses detected` |
| `bundle exec brakeman --no-pager` | 0 errors; 0 security warnings |
| `bundle exec bundler-audit check --update` | no vulnerabilities found |
| `bundle exec rails zeitwerk:check` | `All is good!` |
| `npm run typecheck` | exit 0 |
| `npm run lint` | 0 warnings; 0 errors |
| `npm run build` | production build complete; only the pre-existing >500 kB chunk advisory |
| Stage C mocked Playwright suite | 3 passed: handoff/print/reload, stockout recovery states, 390/768/1440 accessibility/layout |
| Full real-backend Playwright suite | 52 passed, 1 intentionally skipped, 0 failed |
| Development backend image build | success |
| Production image build and non-mutating boot probe | success; `STAGE_C_PRODUCTION_BOOT_OK` |

The first full backend run prompted a final boundary review; Packwerk then identified one direct Catalog-to-Identity reference. It was replaced with a Catalog-owned authorization contract and composition adapter, followed by focused and final-suite re-verification. The first E2E harness pass also exposed two stale test fixtures missing the new contract fields; both fixtures were corrected before the final green run.

## 9. Acceptance matrix

The matrix adapts item 4 to the approved whole-ticket policy: partial preparation is represented accurately, but a partial customer handoff is intentionally unavailable.

| # | Scenario | Status | Evidence |
|---:|---|---|---|
| 1 | Preparation item becomes ready | PASS | Preparation request/domain regression |
| 2 | Ready item appears in handoff screen | PASS | Handoff request + browser suite |
| 3 | Correct Staff hands Order to customer | PASS | Capability, linkage, request tests |
| 4 | Partial handoff where supported | PASS | Partial progress shown; whole-ticket handoff blocked by approved policy |
| 5 | Handoff survives reload | PASS | Persisted API + browser reload test |
| 6 | Unprepared item cannot be handed over | PASS | Aggregate/schema/request guards |
| 7 | Receipt preview reflects authoritative Order/Payment | PASS | Printable adapter rejects unpaid and snapshots paid data |
| 8 | Printing creates a traceable attempt | PASS | Print request/repository/schema tests |
| 9 | Cancelled dialog is not physical success | PASS | Explicit submitted/failed/unknown UI states |
| 10 | Preparation ticket has correct items/modifiers | PASS | Adapter + modifier browser assertion |
| 11 | Failed print remains visible | PASS | Persisted event and reload paths |
| 12 | Reprint creates no Order/dispatch | PASS | Exact-snapshot reprint and full regression |
| 13 | Optional table reference enter/display | PASS | Order operation/read/browser tests |
| 14 | Dine-in without Table Session | PASS | Domain/request tests |
| 15 | Takeaway requires no table | PASS | Domain/request tests |
| 16 | Table reference survives reload | PASS | Persisted read/browser contract |
| 17 | Approved stockout authority works | PASS | Owner/Manager/Staff authorization tests |
| 18 | POS reflects unavailable | PASS | Catalog/POS request and browser tests |
| 19 | Stale frontend cannot sell stockout | PASS | Draft confirmation revalidation |
| 20 | Direct API cannot bypass stockout | PASS | Backend authoritative rejection |
| 21 | Accepted Orders unchanged after stockout | PASS | Availability request regression |
| 22 | Availability can be restored | PASS | Transition/API tests |
| 23 | Concurrent stockout updates safe | PASS | optimistic version/conflict tests |
| 24 | Cross-Branch access denied | PASS | branch isolation tests |
| 25 | Existing Draft recovery correct | PASS | full backend and real-browser regression |
| 26 | Refund, Cash Session, Daily Closing correct | PASS | full backend and real-browser regression |
| 27 | Preparation cancellation/remake correct | PASS | full backend regression |
| 28 | No Stage B regression | PASS | 1,332-example backend + real-backend browser suite |

## 10. Operational Test Pack and physical limits

The Owner-led rehearsal is specified in [AFTER FOUR Stage C First-Branch Operational Test Pack](after_four_stage_c_operational_test_pack.md), including setup, roles, test data, Vietnamese operator steps, failure/recovery scenarios, evidence format, and safe disposable reset.

| Operational gate | Status |
|---|---|
| Automated software verification | PASS |
| Browser-specific dialog on the selected operator OS/browser | NOT_RUN |
| Actual 80 mm paper width/layout/cutter | NOT_RUN |
| USB/network disconnect and recovery on selected printer | NOT_RUN |
| Real-staff peak-hour handoff rehearsal | NOT_RUN |

## 11. Residual risks

- Operator print confirmation is procedural evidence, not device telemetry.
- Physical printer/driver/paper/cutter behavior can differ from browser preview.
- Free-text table references can contain operator spelling differences.
- Availability is intentionally binary and not inventory quantity.
- Whole-ticket handoff does not support an operating model that physically hands independent items separately.
- Evidence-bearing Stage C tables use forward-only migration correction.
- The application bundle retains the existing Vite large-chunk advisory; Stage C routes are already lazy-loaded and the advisory does not block this scope.

## 12. Explicit exclusions and next recommendation

Stage D/E inventory, Recipe/BOM, purchasing, receiving, stocktaking, waste, valuation, customer profiles, Loyalty, Promotion, public API, AI/forecasting, delivery marketplaces, offline-first synchronization, full Table Session, reservations, floor plan, table/bill merge/split, multi-Branch expansion, and printer-fleet orchestration remain excluded.

Next: review the regular Stage C Pull Request, then execute the Operational Test Pack next week with the selected browser and physical 80 mm printers. Record the four open operational gates as `PASS`, `FAIL`, `NOT_RUN`, or `BLOCKED`. Do not merge or deploy until the Owner completes normal review and provides separate authority.
