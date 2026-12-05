# AFTER FOUR — Design System

**Document status:** CANONICAL

**Governance state:** Delegated POS frontend baseline

**Owner:** AFTER FOUR repository maintainers

**Decision date:** 2026-12-06

**Owner classification:** `OWNER_DELEGATED_POS_FRONTEND_UX_PROGRAM_DECISION`

**Authority boundary:** This baseline governs the current internal React application and POS
workspaces. It does not approve official logo artwork, external marketing assets, a dark
theme, Production deployment, Operational Acceptance, or a business capability absent from
the backend.

## 1. Design direction

AFTER FOUR uses **Modern Specialty** character, **Warm Minimal** restraint, and
**Contemporary Industrial** operational density. The UI is warm and recognizable without
becoming decorative. Information hierarchy, fast scanning, reliable recovery, and safe
operator action take priority over marketing expression.

The system is light-theme only until a separately evidenced dark-theme requirement and
complete semantic palette are approved. A dormant Tailwind dark variant in source is not an
activated theme.

## 2. Token architecture

Tokens use the smallest demonstrated hierarchy:

1. **Primitive brand tokens** name the stable warm palette.
2. **Semantic tokens** express surface, text, action, boundary, focus, and operational state.
3. **Interaction/component tokens** exist only for demonstrated shared needs: control,
   target and touch size, radius, shadow, and overlay.

Feature components consume semantic Tailwind utilities. Raw color literals belong only in
the token stylesheet. Component-specific tokens must not be added until more than one real
consumer demonstrates the seam.

### 2.1 Color baseline

| Role | Token | Value |
|---|---|---|
| Coffee | `--brand-coffee` | `#5b3a29` |
| Warm White | `--brand-warm-white` | `#f7f3ec` |
| Beige | `--brand-beige` | `#e7d9c7` |
| Charcoal | `--brand-charcoal` | `#25211e` |
| Clay | `--brand-clay` | `#98542f` |
| Card / popover | `--card`, `--popover` | `#fffdf9` |
| Primary | `--primary` | Coffee with `#fffdf9` foreground |
| Secondary | `--secondary` | Beige with `#352b25` foreground |
| Muted | `--muted` | `#efe8de` with `#665d55` foreground |
| Accent | `--accent` | `#f1e0d5` with Coffee foreground |
| Destructive | `--destructive` | `#a33a32` with `#fffdf9` foreground |
| Border / input / ring | semantic | `#d4c8ba` / `#89796e` / `#7a4a32` |
| Overlay | `--overlay` | Charcoal at 42% alpha |

The accepted text contrast evidence is: foreground/background 14.44:1,
muted-foreground/background 5.82:1, primary pair 9.93:1, Clay/background 5.21:1,
destructive/card 6.44:1, success pair 7.42:1, warning pair 7.01:1, error pair
7.19:1, and information pair 7.35:1. The input boundary contrast of 3.78:1 is a
non-text control boundary. Composed states still require runtime review.

### 2.2 Operational state colors

| Meaning | Surface / foreground | Examples |
|---|---|---|
| Success | `#e3f0e8` / `#24543e` | paid, approved, completed, closed |
| Warning | `#faedd1` / `#6f4708` | queued, open, unpaid, pending, partial refund |
| Error | `#f8e2df` / `#812e29` | failed, rejected, cancelled, expired |
| Information | `#e0edf3` / `#274f65` | confirmed, dispatched, in progress, fully refunded |

Color is always paired with a visible Vietnamese label. The original machine value remains
available as a title for traceability. Unknown states render a neutral readable fallback;
they are never guessed into a business outcome.

## 3. Typography and numeric data

- Be Vietnam Pro is the UI and heading family at weights 400, 500, 600, and 700.
- Geist Mono Variable is reserved for identifiers, versions, and tabular numeric evidence.
- The semantic scale is meta 12/16, label 14/20, body 16/24, section 18/26,
  page 24/32, and display 32/40 pixels.
- Heading tracking is `-0.015em`; label tracking is `0.01em`.
- Money remains a decimal string and uses tabular numeric presentation; the UI never
  converts an authoritative amount to an imprecise JavaScript number.

## 4. Spacing, sizing, shape, and depth

- The spacing base is 4px.
- Dense reusable primitives may remain compact, but operational call sites use at least
  44px (`target`) for buttons, inputs, selects, quantity controls, and consequential actions.
- 48px (`touch`) is available for mobile-primary or especially error-prone controls.
- Radii range from 4px to 24px. Controls use restrained 6–8px radii; cards and overlays may
  use 12–16px. Full pills are reserved for compact statuses and metadata.
- Shadows are restrained: 1–2px for local separation, 8–24px for overlays, and 16–40px only
  for the highest floating surface.
- Focus uses the current visible 3px translucent semantic ring plus a semantic border. Focus
  must never rely on color change alone.

## 5. Component authority

`frontend/src/components/ui/` is the business-agnostic source-owned primitive layer. Use an
existing local shadcn/Radix primitive first. Registry items are inspected with explicit
`@shadcn` scope before addition. Feature-specific status mappings, confirmations, payment
fields, and command recovery remain under `frontend/src/features/pos/`.

The approved primitive inventory adds `AlertDialog` for consequential intent confirmation.
It introduces no package because the existing Radix dependency provides its behavior.
Dialog, Drawer, Sheet, and AlertDialog share the semantic overlay token. Lucide remains the
only icon family.

Consequential confirmations do not replace backend authorization. They are used for cash
receipt, Order confirmation, reconciliation approval/rejection, Refund approval/execution/
failure, and final Ticket completion. High-frequency reversible item actions do not receive
an extra ceremony.

## 6. Interaction, content, and recovery

- Use Vietnamese operator-facing language. Preserve exact identifiers, codes, and domain
  terms where translation would reduce traceability.
- Show machine status as a human label and semantic badge, not a raw code or color alone.
- Disabled state prevents submission; `aria-busy` exposes active loading where the control
  remains visible.
- Field validation is adjacent to the field and referenced with `aria-describedby`.
- Server field errors, retryability, retry delay, request ID, authority denial, representation
  failure, and unknown network outcome remain visible.
- Unknown command outcome instructs the operator to refresh or retry the same intent; the UI
  must not create a new intent or claim failure.
- Informational persistent alerts use polite status semantics. Actual failures use assertive
  alert semantics.

## 7. Responsive and accessibility contract

The supported internal layout classes are phone (390px evidence width), tablet (768px), and
desktop (1440px). Breakpoints remain Tailwind defaults; they are layout transitions, not
device detection. Active workspaces must avoid horizontal page overflow and retain a single
primary heading, semantic landmarks, visible focus, keyboard reachability, and accessible
names. Information may stack but must not disappear solely to make a small viewport fit.

Animations are brief feedback only and must respect the platform's reduced-motion behavior.
No parallax, decorative continuous motion, or animation-dependent meaning is permitted.

## 8. Change governance

Changes to exact palette values, typography roles, target sizes, activated themes, component
system, or operational state meaning require an ADR or an entry in the
[Design Decision Register](after_four_design_decision_register.md). Product source cannot
silently become authority for a new brand decision. Historical design documents remain
evidence, not a competing baseline.

