# AFTER FOUR Stage C Delegated Owner Decisions

**Document status:** ACTIVE

**Decision status:** `DELEGATED_OWNER_DECISION_APPROVED`

**Decision date:** 2026-12-13 (Asia/Tokyo)

**Authority:** Owner's explicit Stage C delegation dated 2026-12-13. These choices were made by Codex within that delegation; this record does not claim that the Owner separately reviewed or signed each choice.

## Authority boundary

These decisions authorize only Stage C frontline service operations for the initial AFTER FOUR Branch. They do not authorize Stage D/E inventory, Recipe/BOM, procurement, Loyalty, Promotion, Production deployment, a physical printer claim, a full Table Session, reservations, a floor plan, bill splitting, or multi-station printer orchestration.

Accepted ADRs, the Owner Decision Baseline, equal-Owner governance, immutable financial history, and the existing Orders/Payments/Preparation lifecycles remain authoritative.

## `STAGE-C-DD-01` — whole-ticket service handoff

**Status:** `DELEGATED_OWNER_DECISION_APPROVED`

**Problem:** Preparation completion proves production work, not customer receipt. A small team needs a reliable pickup queue without a second Preparation state machine.

**Selected policy:**

- Preparation continues to own `queued`, `in_progress`, and `completed` execution facts.
- The service queue shows incomplete work and item progress, but only a completed Preparation Ticket may receive an explicit `ready` fact.
- Initial handoff is whole-ticket. It records `ready`, then `handed_over`; it never rewrites Preparation completion.
- Handoff requires either verbal Order-reference matching or table-reference plus table-presence matching.
- A ready ticket older than ten minutes is visibly unclaimed.
- A mistaken or disputed handoff is not erased. Staff append an attributable issue fact for intervention.
- Staff, Branch Manager, and Owner may read/execute routine handoff within their effective Branch authorization.

**Alternatives considered:** Per-item handoff; automatic readiness when Preparation completes; reopening a handed-over record.

**Rationale:** Whole-ticket handoff matches one-counter/one-bar operations and avoids ambiguous partial custody. Showing partial preparation still gives service staff the required visibility. Explicit readiness prevents completion from being mistaken for customer receipt.

**Risks and constraints:** A future operating model that hands independent items separately will require a separately approved item-level handoff policy. Issue facts do not undo physical delivery.

**Acceptance outcomes:** Incomplete tickets are visible but cannot be readied; completed tickets survive reload; duplicate readiness/handoff is prevented; wrong-Branch access is concealed; ready age is visible; issue history is append-only.

## `STAGE-C-DD-02` — browser-first bounded printing

**Status:** `DELEGATED_OWNER_DECISION_APPROVED`

**Problem:** The repository has no verified printer adapter or installed hardware. Frontline work still needs traceable receipt and preparation output without falsely claiming paper success.

**Selected policy:**

- Every initial print and reprint is a durable Print Job with an immutable document snapshot and SHA-256 fingerprint.
- Customer receipts are printable only when the authoritative Payment is fully paid or has a later partial/full Refund state. Unpaid documents are rejected.
- Preparation tickets use the accepted Preparation snapshot, including channel, modifiers, notes, and optional table reference.
- First-Branch topology is one cashier receipt destination and one preparation-bar destination, implemented through 80 mm browser print CSS.
- Browser submission is only `submitted_to_browser`. Physical success requires explicit operator confirmation; cancellation/timeout may be recorded `failed` or `unknown`.
- Reprint is a separate job, requires a reason, points to the original job, and copies its exact snapshot and fingerprint.
- If printing is unavailable, Staff use a numbered manual slip and record `fallback_used` with a reason.

**Supersession:** For the implemented first-Branch browser topology, this evidence-based state vocabulary supersedes the earlier workshop-only `pending / printing / printed / failed / cancelled` proposal. The historical proposal remains intact in the Business Domain Model; Stage C does not claim device-confirmed `printed` evidence that the browser cannot provide.

**Alternatives considered:** Treating `window.print()` return as success; direct USB/network drivers; a local print daemon; speculative multi-printer routing.

**Rationale:** Browser printing is deployable without a new dependency and accurately represents available evidence. A device adapter can be added later behind the existing source/repository ports when real hardware and authoritative acknowledgements exist.

**Risks and constraints:** Browser dialog behavior differs by OS. No physical printer, paper width, USB/network transport, drawer pulse, or device acknowledgement has been verified. Operator confirmation is procedural evidence, not device telemetry.

**Acceptance outcomes:** Initial attempts and outcomes survive reload; duplicate requests replay safely; unknown/failure remains visible; reprint does not create an Order, Payment, or dispatch; exact old snapshots remain printable; no state says physical success without operator confirmation.

## `STAGE-C-DD-03` — optional lightweight table reference

**Status:** `DELEGATED_OWNER_DECISION_APPROVED`

**Problem:** Dine-in service benefits from a location cue, but the initial Branch does not need seating, reservation, occupancy, or Table Session complexity.

**Selected policy:**

- `table_reference` is optional, dine-in-only free text normalized to single whitespace.
- The value is limited to 32 printable characters. There is no configured table registry in Stage C.
- A cashier may set it at Draft creation. Draft correction/removal is optimistic-lock protected.
- Replacing or removing an existing value requires a reason and appends immutable correction evidence.
- Preparation receives a snapshot at dispatch. Later Draft changes do not rewrite an already accepted Preparation snapshot.
- Takeaway Orders reject a table reference; dine-in Orders remain valid with none.

**Alternatives considered:** Mandatory table number; configured table list; floor plan; occupancy/Table Session.

**Rationale:** A short reference supports “Bàn 12”, “Sân 2”, or another local cue without inventing an inventory of seats or changing Order/payment semantics.

**Risks and constraints:** Free text can contain operator spelling differences. A governed table registry is a future decision, not implicit Stage C scope.

**Acceptance outcomes:** Optional value is visible in POS, Preparation, service, and print snapshots; reload preserves it; invalid/takeaway values fail closed; corrections are attributable; totals and lifecycle are unchanged.

## `STAGE-C-DD-04` — Branch-scoped rapid stockout

**Status:** `DELEGATED_OWNER_DECISION_APPROVED`

**Problem:** The Branch needs to stop new sales immediately when a sellable variant becomes temporarily unavailable, without creating ingredient inventory or unpublishing the approved menu.

**Selected policy:**

- Reuse `catalog_branch_assortments.available` as the server-authoritative Branch sellability fact.
- Owner and the exact-Branch Manager may change availability after Session MFA. Staff may read but cannot mutate.
- Disabling requires a normalized reason; expected restoration time is optional. Restoring does not require a reason.
- Each transition uses optimistic `lock_version`, a bound idempotency key, canonical Catalog audit evidence, and an append-only availability event.
- The Catalog runtime mutation boundary explicitly permits only `available`, `lock_version`, and `updated_at` for this operation and validates Owner/Manager authority through commit.
- The published Branch Menu remains published. This command is not assortment editing and does not draft or republish the menu.
- Draft confirmation re-quotes authoritative sellability and remains recoverable when unavailable. Accepted/paid Orders are unchanged; fulfillment exceptions use existing cancellation/remake flows and never auto-Refund.

**Alternatives considered:** Staff mutation; frontend-only disablement; menu draft/unpublish; inventory quantity; automatic restore timer.

**Rationale:** Owner/Manager mutation balances peak-hour speed with accountability. Existing Catalog sellability already rejects stale clients and direct API requests. An expected time is informative, not an unsafe automatic state change.

**Risks and constraints:** Owners/Managers need active business Session MFA. Availability is binary and intentionally does not represent quantity, ingredients, valuation, procurement, or theoretical consumption.

**Acceptance outcomes:** Exact Branch authorization; stale-version conflict; durable reason/actor/time; POS latest state; confirmation rejects unavailable items while preserving the Draft; accepted history unchanged; restore succeeds; published menu unchanged.

## Context ownership and dependency outcome

- **Orders** owns the optional table reference and correction history.
- **Preparation** owns execution and the separate handoff aggregate/evidence.
- **Catalog** owns Branch availability and its guarded commercial mutation/audit boundary.
- **Operations** owns print attempts and result evidence; printable data is obtained through an Application port and composition-root adapters for Orders, Payments, and Preparation.
- **Identity** owns Branch-scoped business authorization and the registered capabilities.

No new gem or frontend runtime dependency is selected. Rails, Ruby JSON/SHA-256, PostgreSQL constraints/locks, browser printing, existing React/shadcn/Lucide primitives, and existing command-intent recovery cover the demonstrated requirements.
