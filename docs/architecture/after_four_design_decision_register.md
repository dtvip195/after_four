# AFTER FOUR — Design Decision Register

**Document status:** CANONICAL

**Governance state:** Active decision register

**Owner:** AFTER FOUR repository maintainers

**Last reconciled:** 2026-12-06

**Scope:** Records delegated design decisions for the internal POS frontend. It does not
authorize business workflows, Production deployment, or official marketing identity.

| ID | Decision | Status | Evidence and boundary |
|---|---|---|---|
| `AF-DS-001` | Adopt Modern Specialty + Warm Minimal + Contemporary Industrial as the internal operational direction. | Accepted | Carries historical direction forward under the 2026-12-06 delegated program; not marketing art direction. |
| `AF-DS-002` | Adopt Be Vietnam Pro for UI and Geist Mono for identifiers/numeric evidence. | Accepted | Existing self-hosted assets; no external font runtime. |
| `AF-DS-003` | Adopt the exact current warm light palette and semantic state pairs in the canonical Design System. | Accepted | Contrast evidence recorded in the Design System; no official logo or dark palette decision. |
| `AF-DS-004` | Use a pragmatic primitive → semantic → demonstrated interaction-token hierarchy. | Accepted | Avoids speculative per-component token proliferation. |
| `AF-DS-005` | Keep compact generic primitives and require at least 44px targets at operational call sites. | Accepted | Reconciles desktop density with touch/error prevention; quantity controls and financial forms comply. |
| `AF-DS-006` | Use shadcn source components, Radix behavior, Tailwind semantics, and Lucide only. | Accepted | No additional UI runtime library. |
| `AF-DS-007` | Use `AlertDialog` confirmation for consequential or financially sensitive intent, not all actions. | Accepted | Confirmation is Presentation safety only; backend remains authority. |
| `AF-DS-008` | Present authoritative status with Vietnamese text plus semantic color and retain machine traceability. | Accepted | Unknown values fall back neutrally; the browser never infers a transition. |
| `AF-DS-009` | Protect the internal Design System route behind authentication. | Accepted | The showcase is internal tooling, not a public product surface. |
| `AF-DS-010` | Support and verify active workspaces at 390px, 768px, and 1440px evidence widths. | Accepted | Layout evidence only; not a hardware certification matrix. |
| `AF-DS-011` | Keep a light-only baseline. | Accepted | Dark theme is deferred until a real requirement and complete semantic palette exist. |
| `AF-DS-012` | Reject the UI/UX Pro Max generated bright amber/Fredoka/Nunito recommendation for this task. | Accepted | It conflicts with repository evidence, adds font dependencies, and is less suitable for the restrained operational surface. Useful recovery and target-size guidance was retained. |

## Open decisions

| ID | Decision required | Current state |
|---|---|---|
| `AF-DS-OPEN-001` | Official logo/wordmark artwork and external brand identity | Not in this program; AFTER FOUR text identity remains temporary. |
| `AF-DS-OPEN-002` | Dark theme | No requirement or approved palette; not implemented. |
| `AF-DS-OPEN-003` | Real-device and assistive-technology certification matrix | Automated viewport and semantic checks exist; hardware/AT lab evidence remains external. |
| `AF-DS-OPEN-004` | Chart semantics and data-visualization palette | No current operational chart requirement; existing chart tokens are dormant. |

## Conflict rule

The [Design System](after_four_design_system.md) and accepted design ADRs govern the current
internal UI. The Owner Decision Baseline governs Owner-confirmed business decisions. Current
source proves implementation but cannot silently replace either authority. Superseded design
documents may explain history but do not override this register.

