# AFTER FOUR — POS Frontend & UX Gap Assessment

**Document status:** ACTIVE

**Assessment date:** 2026-12-06 (Asia/Tokyo)

**Scope:** Evidence-based gaps within the authorized frontend Presentation layer.

## Prioritized findings and disposition

| Priority | Finding | Risk | Disposition |
|---|---|---|---|
| High | Cash, reconciliation, Refund, Order finalization, and Ticket completion issued immediately. | Consequential operator error. | Resolved with feature-owned confirmation composition over shadcn/Radix AlertDialog. |
| High | Quantity icon buttons rendered at 28px despite the operational target token. | Touch and hurried-operation error. | Resolved at the POS call site with 44px minimum targets. |
| High | Raw state codes dominated Orders, Payment, Refund, and Preparation scanning. | Slow recognition and color-only ambiguity. | Resolved with visible Vietnamese status labels, semantic badges, and machine-value traceability. |
| High | Payment activity read supported cursors but the UI stopped at the first 50. | Incomplete financial review view. | Resolved with explicit cursor continuation, deduplication, loading, and error handling. |
| Medium | Server field errors/retry timing were retained in transport but not presented. | Weak recovery and support evidence. | Resolved in command feedback; local amount/digest errors are adjacent and described. |
| Medium | Operational financial inputs and some actions used compact primitive defaults. | Missed targets and inconsistent density. | Resolved contextually; generic primitives remain compact for dense desktop reuse. |
| Medium | Dialog/Sheet/Drawer used direct black overlay values. | Token-authority drift. | Resolved with one semantic overlay token, also used by AlertDialog. |
| Medium | `/design-system` was an unauthenticated internal showcase. | Unnecessary public internal surface. | Resolved by moving it behind ProtectedRoute without nesting it in the application main landmark. |
| Medium | Dashboard header could crowd narrow screens. | Phone overflow. | Resolved with a stacked small-screen layout; verified at 390px. |
| Low | UI mixed Vietnamese labels with raw English operational headings. | Inconsistent comprehension. | Resolved for Payment, reconciliation, Refund, handoff, channel, method, and activity labels. |
| Governance | Exact tokens and component conventions lacked a current canonical authority route. | Repeated design ambiguity. | Resolved by Design System, Design Decision Register, ADR-0019, and artifact-index updates. |

## Gaps intentionally not implemented

The following are not frontend gaps that can be truthfully closed in this scope: production
MFA ceremony, complete Draft recovery, durable Reconciliation/Refund detail reads, provider
settlement, split tender, Cash Management, cancellation/remake, station/capacity, printing,
handover, inventory/recipe integration, deployment, monitoring ownership, Operational
Acceptance, and Production Authorization.

## Architecture conclusion

Every implemented change remains Presentation responsibility. Confirmation captures operator
intent; status mapping improves comprehension; pagination exposes an existing read contract;
feedback renders existing error evidence. None determines eligibility or outcome. Backend
Domain/Application rules remain authoritative under ADR-0011 and ADRs 0014–0018.

