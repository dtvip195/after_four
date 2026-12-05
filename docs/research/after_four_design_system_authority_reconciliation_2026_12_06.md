# AFTER FOUR — Design System Authority Reconciliation

**Document status:** SUPERSEDED

**Evidence retention:** Retained as reconciliation evidence

**Reconciliation date:** 2026-12-06 (Asia/Tokyo)

**Authority state:** Reconciliation evidence superseded by the delegated 2026-12-06 baseline

**Scope:** Brand identity, Design System documentation, tokens, typography, color, spacing, sizing, radius, shadows, borders, iconography, component conventions, responsive conventions, and source authority.

**Authorization boundary:** This document records evidence and proposes a review baseline. It does not approve a brand value, redesign the product, change a token, modify a component, or authorize implementation.

> **Successor notice:** The later autonomous POS frontend program supplied the required
> delegated design authority. The canonical
> [Design System](../architecture/after_four_design_system.md),
> [Design Decision Register](../architecture/after_four_design_decision_register.md), and
> [ADR-0019](../architecture/adr/0019-pos-frontend-design-system-and-operational-ux.md)
> now control. The inventory and historical analysis below remain valid evidence; the
> `pending Owner approval` conclusion no longer describes current repository state.

## 1. Executive Summary

AFTER FOUR does not currently have one complete, current, Owner-approved Design System specification. It has four different kinds of evidence that must not be conflated:

1. **Current authoritative repository rules:** the Owner Decision Baseline confirms only that the Brand is AFTER FOUR; `AGENTS.md` fixes the frontend stack and requires shadcn/Radix, Lucide-only icons, semantic CSS variables, accessibility, and preservation of the neutral foundation until design direction and tokens are approved. The canonical data/artifact register defines conflict routing by concern but contains no Design System artifact family, leaving Design System authority unrouted.
2. **A bounded accepted frontend decision:** ADR-0018 authoritatively preserves the existing neutral visual foundation, shadcn/Radix primitives, Lucide icons, and Tailwind tokens for the POS frontend integration workstream. It is not a complete brand or token ratification.
3. **Historical Owner-approval evidence inside superseded design documents:** Phase 3.2.2 states that the visual direction, font roles, palette roles, supported device classes, and temporary wordmark were Owner-approved. That is evidence of a historical approval, but the document is now `SUPERSEDED`, no canonical source explicitly carries every decision forward, and the same document says exact HEX values and sizes were not approved.
4. **Current implementation facts:** `frontend/src/styles/globals.css`, `fonts.css`, `components.json`, and 21 source-owned UI primitives define what renders now. Source use proves implementation, not Owner approval. The CSS itself labels the brand values “Initial brand proposals.”

The strongest evidence supports the following narrow conclusions:

- **AUTHORITATIVE:** the product/Brand name AFTER FOUR; the frontend's shadcn/Radix/Lucide/semantic-variable governance; the accepted POS workstream's decision to retain the existing neutral foundation.
- **OWNER_APPROVED with historical, scope-limited evidence:** Modern Specialty personality + Warm Minimal restraint + Contemporary Industrial operational density; Be Vietnam Pro for primary UI; Geist Mono for numeric/tabular values; restrained Clay/Copper accent direction; desktop/tablet/mobile as intended device classes; temporary AFTER FOUR wordmark. Because the recording document is superseded, these decisions need canonical carry-forward or ratification before they are treated as a complete current Design System.
- **PROVISIONAL:** every exact brand, semantic, status, chart, and sidebar color value; the complete type scale; 4px spacing and named control sizes; exact radii, shadows, borders, focus dimensions, component density, and current Tailwind breakpoint usage.
- **UNVERIFIED or OWNER_DECISION_REQUIRED:** official logo/wordmark artwork, final brand values, operational status vocabulary mapping, dark theme, real device matrix, exact breakpoint acceptance, chart palette, component sizing strategy, overlay scrim, and final component-state conventions.

At the time of this read-only reconciliation, no evidence supported
`DESIGN_SYSTEM_BASELINE_ESTABLISHED`, so its historical completion state was
`RECONCILIATION_COMPLETE_PENDING_OWNER_APPROVAL`. The successor notice records the later
delegated decision that closed that authority gap.

## 2. Evidence Inventory

### 2.1 Primary authority and current implementation sources

| Source | Evidence | Relevance | Classification |
|---|---|---|---|
| `AGENTS.md:14-22` | Names canonical decision sources and says superseded design/workshop documents are not current Owner authority | Governs evidence precedence | `AUTHORITATIVE` repository governance |
| `AGENTS.md:24-30,70-78` | Fixes React/Vite/Tailwind/shadcn/Radix/Lucide; requires semantic variables, accessibility, and neutral foundation until approval | Current frontend design/implementation constraints | `AUTHORITATIVE` repository governance, not final brand approval |
| `docs/architecture/after_four_owner_decision_baseline.md:267-275` | `ODB-PLN-01`: “The Brand is AFTER FOUR” | Product identity | `AUTHORITATIVE` and `OWNER_APPROVED` |
| `docs/architecture/after_four_canonical_data_and_artifact_register.md:1-30` | Defines canonical artifact families and conflict routing; contains no Design System family | Repository authority routing and identified governance gap | `AUTHORITATIVE` register; Design System route `UNVERIFIED`/absent |
| `docs/architecture/adr/0018-pos-frontend-ux-integration.md:1-21,38-53,98-106` | Accepted, canonical, Owner-delegated POS frontend decision; retains existing neutral foundation and existing shadcn/Radix/Lucide/Tailwind stack | Bounded frontend workstream | `AUTHORITATIVE` within ADR scope |
| `docs/architecture/after_four_pos_frontend_ux_integration.md:1-15` | Canonical implemented source architecture with recorded baseline | Current POS frontend implementation record | `AUTHORITATIVE` for integration architecture, not full brand system |
| `frontend/src/styles/globals.css:1-192` | Current Tailwind mappings and token values; line 113 labels brand values initial proposals | Current rendered token implementation | `PROVISIONAL` design values; authoritative only as implementation fact |
| `frontend/src/styles/fonts.css:1-124` | Self-hosted Be Vietnam Pro 400–700 and Geist Mono Variable, Latin/Vietnamese subsets | Current font delivery | `PROVISIONAL` implementation; historical approval evidence supports font roles |
| `frontend/components.json:1-24` | `radix-nova`, neutral base, CSS variables, Lucide, aliases | Current shadcn project configuration | `PROVISIONAL` implementation under authoritative stack constraints |
| `frontend/src/components/ui/*.tsx` | 21 source-owned UI primitives | Current component implementation | `PROVISIONAL` styling; registry-derived/source-owned fact |

### 2.2 Historical and research sources

| Source | Recorded state and content | Classification |
|---|---|---|
| `docs/design/phase-3.2.1-design-direction.md:1-12` | Research proposal; explicitly says colors, dimensions, and tokens were not official | `SUPERSEDED`; its design recommendations are `PROPOSED` historical evidence |
| `docs/design/phase-3.2.2-design-tokens.md:1-31` | Says visual direction, font roles, palette roles, device classes, and temporary wordmark were Owner-approved; says exact values remained proposals | Document is `SUPERSEDED`; named approvals are `OWNER_APPROVED` historical evidence with current carry-forward `UNVERIFIED` |
| `docs/design/phase-3.2.2-design-tokens.md:33-302` | Records current token values, provisional status, responsive rules, contrast calculations, and remaining Owner decisions | `SUPERSEDED`; values are `PROVISIONAL`/`PROPOSED` rather than approved |
| `docs/design/phase-3.2.3-component-showcase.md:92-142,144-180,249-269` | Records registry origin of the 21 primitives, token usage, accessibility intent, and unresolved sizing/radius/table questions | `SUPERSEDED`; useful implementation provenance, not current authority |
| `docs/design/phase-3.3-application-shell.md:1-11,119-124` | Historical implemented shell using existing tokens, shadcn, and Lucide | `SUPERSEDED`; implementation history only |
| `docs/design/phase-3.4.1-pos-screen-layout.md` through `phase-3.4.6-upstairs-delivery-ui.md` | Historical UI/prototype records | `SUPERSEDED`; prototype behavior is not current Design System authority |
| `docs/phase-2-design-tools-research.md:1-18` | Active research about design tools and MCP setup | `PROPOSED`/research evidence; no brand authority |
| `docs/phase-3.1-frontend-foundation-research.md:1-18` | Active research recommending frontend technical foundation | `PROPOSED`/technical research; no brand authority |
| `docs/research/after_four_frontend_tooling_governance_audit_2026_12_06.md:1-24,135-198` | Active audit identifying authority ambiguity and implemented foundation | `PROPOSED` governance; not an Owner decision |

### 2.3 Evidence limitations

- No current canonical Design System document was found.
- The canonical data/artifact register has no Design System artifact family. Its conflict rule routes Owner decisions, architecture, schema, and commercial facts, but does not identify a Design System source of truth.
- No current canonical source explicitly ratifies each historical Phase 3.2.2 design decision.
- No current Owner Decision Baseline entry records final colors, typography, spacing, component density, responsive breakpoints, or logo artwork.
- No Git history was inspected because this task forbids Git operations. File-line evidence and documented baseline references are used instead.
- Current registry parity of every source-owned shadcn component was not established; historical documentation records registry origin, while current files establish implementation only.

## 3. Authority Classification

### 3.1 Classification rules applied

- `AUTHORITATIVE`: current canonical/accepted repository evidence or explicit governing instruction.
- `OWNER_APPROVED`: explicit Owner confirmation exists, but its scope or current carry-forward must be recorded.
- `PROVISIONAL`: live implementation without final approval.
- `PROPOSED`: recommendation awaiting a decision.
- `SUPERSEDED`: source explicitly marked replaced and not current authority.
- `CONFLICTED`: sources disagree on content or approval status.
- `UNVERIFIED`: evidence is insufficient.

### 3.2 Current authority matrix

| Topic | Best current evidence | Classification | Scope boundary |
|---|---|---|---|
| Product/Brand name “AFTER FOUR” | Owner Decision Baseline `ODB-PLN-01` | `AUTHORITATIVE`, `OWNER_APPROVED` | Confirms name only, not logo, wordmark artwork, palette, or voice |
| React/Vite/Tailwind/shadcn/Radix/Lucide foundation | `AGENTS.md:24-30`; ADR-0018:98-106 | `AUTHORITATIVE` | Technical/frontend workstream; does not finalize visual values |
| Lucide as the single icon family | `AGENTS.md:74-76`; `components.json:13`; ADR-0018:98-106 | `AUTHORITATIVE` convention | Icon family only; exact glyph/size/stroke usage still needs conventions |
| Semantic CSS variables and Tailwind utilities | `AGENTS.md:74-77`; ADR-0018:98-106 | `AUTHORITATIVE` convention | Requires semantic usage, not approval of current values |
| Neutral visual foundation | `AGENTS.md:76`; ADR-0018:98-106 | `AUTHORITATIVE` preservation rule | Preserve pending approval; not a final palette decision |
| Visual direction formula | Superseded Phase 3.2.2:11-18 | `OWNER_APPROVED` historical evidence; current carry-forward `UNVERIFIED` | Needs canonical ratification |
| Be Vietnam Pro / Geist Mono roles | Superseded Phase 3.2.2:11-18; current CSS/fonts | `OWNER_APPROVED` historical evidence plus `PROVISIONAL` implementation | Needs canonical carry-forward; exact loading/subsets remain implementation |
| Palette roles: Coffee, Warm White, Beige, Charcoal, restrained Clay/Copper | Superseded Phase 3.2.2:11-18,29-44 | `OWNER_APPROVED` historical evidence; current carry-forward `UNVERIFIED` | Roles, not exact HEX values |
| Exact brand and semantic colors | `globals.css:112-168`; Phase 3.2.2:21-39 | `PROVISIONAL` | Explicitly not approved |
| Status colors | `globals.css:140-147`; Phase 3.2.2:80-91 | `PROVISIONAL` | Generic status surfaces; business mapping unresolved |
| Type scale, weights, tracking | `globals.css:8-34`; Phase 3.2.2:120-139 | `PROVISIONAL` | Implemented; no current canonical approval |
| 4px spacing and control/target/touch sizes | `globals.css:89-93`; Phase 3.2.2:162-188 | `PROVISIONAL` | Primitive files do not uniformly use the named size targets |
| Radius/shadow/border/focus values | `globals.css:95-109,155-159`; Phase 3.2.2:190-226 | `PROVISIONAL` | Implemented values; final convention unresolved |
| Desktop/tablet/mobile intent | Superseded Phase 3.2.2:11-18 | `OWNER_APPROVED` historical evidence; current scope `CONFLICTED`/`UNVERIFIED` | Accepted ADR verifies bounded desktop/tablet behavior, not a complete device matrix |
| Tailwind default breakpoints | Phase 3.2.2:228-249; current source usage | `PROVISIONAL` | Exact device acceptance and container strategy unresolved |
| Dark theme | Phase 3.2.2:21-27,93-106; no `.dark` token set | `UNVERIFIED`; not approved | Dark utility variants exist in components but no theme is activated |
| Official logo/wordmark artwork | Phase 3.2.2:21-27,292-302 | `UNVERIFIED` / `OWNER_DECISION_REQUIRED` | Brand name and temporary text wordmark do not approve artwork |

## 4. Document Supersession Analysis

### 4.1 Superseded chain

The design series from Phase 3.2 through Phase 3.4 is explicitly marked `SUPERSEDED`. Under `AGENTS.md:22`, these files are evidence of earlier thinking, not current Owner authority. Their status has two consequences:

1. Their implementation facts can be checked against current source.
2. Their embedded approval statements can demonstrate that an approval occurred historically, but cannot by themselves define the complete current baseline after supersession.

### 4.2 Partial successor evidence

ADR-0018 is the strongest current successor for the bounded POS frontend workstream. It carries forward:

- reuse of existing shadcn/Radix primitives;
- Lucide icons;
- Tailwind tokens;
- the existing neutral visual foundation;
- semantic headings, landmarks, labels, keyboard focus, and responsive desktop/tablet verification.

It does not carry forward an exact palette, font family, type scale, spacing scale, radius scale, shadows, component sizes, dark theme, logo, or full responsive device matrix. Therefore ADR-0018 is a partial successor, not the missing comprehensive Design System authority.

The canonical data/artifact register does not close this gap: it has no Design System artifact family. Its conflict rule remains applicable by concern—Owner baseline for Owner decisions and accepted ADRs for architecture—but it supplies no current route for visual identity, token values, or component-style governance. Current implementation can establish rendered repository state, not approval.

### 4.3 Status conflict versus content conflict

Most reconciliation issues are **status conflicts**, not competing color proposals:

- Phase 3.2.2 says direction/font/palette roles were approved, but it is superseded and has no canonical carry-forward record.
- `globals.css` uses exact values while declaring those values initial proposals.
- `AGENTS.md` says preserve the neutral foundation until direction/tokens are approved, while historical Phase 3.2.2 says direction/roles were approved. The sources agree that exact values are not final; they disagree or are incomplete about the current approval status of the broader direction.

The principal **content conflict** is component density:

- historical Phase 3.2.2 proposes 40px dense controls and 44–48px touch targets;
- current Button, Input, Select, and Tabs primitives use compact default heights around 28–32px, with larger sizing applied contextually at call sites;
- superseded Phase 3.2.3 explicitly records this as an unresolved Owner review item.

No evidence authorizes silently changing either the primitives or the contextual sizing strategy.

## 5. Current Design Token Inventory

All values below are implementation facts from `frontend/src/styles/globals.css`; unless explicitly stated otherwise, their authority is `PROVISIONAL`.

### 5.1 Brand and surface colors

| Token | Implemented value | Current role | Authority |
|---|---|---|---|
| `--brand-coffee` | `#5b3a29` | Primary brand/action primitive | `PROVISIONAL`; Coffee role has historical Owner approval |
| `--brand-warm-white` | `#f7f3ec` | App canvas primitive | `PROVISIONAL`; Warm White role has historical Owner approval |
| `--brand-beige` | `#e7d9c7` | Secondary surface primitive | `PROVISIONAL`; Beige role has historical Owner approval |
| `--brand-charcoal` | `#25211e` | Main foreground primitive | `PROVISIONAL`; Charcoal role has historical Owner approval |
| `--brand-clay` | `#98542f` | Restrained brand accent | `PROVISIONAL`; Clay/Copper direction has historical Owner approval |
| `--card`, `--popover`, sidebar surfaces | `#fffdf9` | Elevated/independent surfaces | `PROVISIONAL` |

### 5.2 Semantic colors

| Semantic token | Implemented value | Pair/usage | Authority |
|---|---|---|---|
| `background` | `var(--brand-warm-white)` | `foreground` = Charcoal | `PROVISIONAL` |
| `card` | `#fffdf9` | `card-foreground` = Charcoal | `PROVISIONAL` |
| `popover` | `#fffdf9` | `popover-foreground` = Charcoal | `PROVISIONAL` |
| `primary` | `var(--brand-coffee)` | `primary-foreground` = `#fffdf9` | `PROVISIONAL` |
| `secondary` | `var(--brand-beige)` | `secondary-foreground` = `#352b25` | `PROVISIONAL` |
| `muted` | `#efe8de` | `muted-foreground` = `#665d55` | `PROVISIONAL` |
| `accent` | `#f1e0d5` | `accent-foreground` = Coffee | `PROVISIONAL` |
| `destructive` | `#a33a32` | `destructive-foreground` = `#fffdf9` | `PROVISIONAL` |
| `border` | `#d4c8ba` | Decorative divider/boundary | `PROVISIONAL` |
| `input` | `#89796e` | Control boundary | `PROVISIONAL` |
| `ring` | `#7a4a32` | Focus indication | `PROVISIONAL` |

### 5.3 Operational, chart, and sidebar colors

| Group | Implemented values | Authority and issue |
|---|---|---|
| Success | `#e3f0e8` / `#24543e` | `PROVISIONAL`; generic success only, no business-state mapping approval |
| Warning | `#faedd1` / `#6f4708` | `PROVISIONAL`; generic warning only |
| Error | `#f8e2df` / `#812e29` | `PROVISIONAL`; generic error only |
| Information | `#e0edf3` / `#274f65` | `PROVISIONAL`; generic information only |
| Chart 1–5 | Coffee, Clay, `#665d55`, `#7a4a32`, `#352b25` | `PROVISIONAL`; chart palette explicitly awaits approval |
| Sidebar | Surface `#fffdf9`, Charcoal foreground, Coffee primary, clay tint accent, semantic border/ring | `PROVISIONAL`; derived from current palette |

### 5.4 Typography

| Token/group | Implemented value | Evidence state |
|---|---|---|
| UI/heading family | Be Vietnam Pro | Historical `OWNER_APPROVED`; current implementation `PROVISIONAL` pending canonical carry-forward |
| Numeric family | Geist Mono Variable | Historical `OWNER_APPROVED`; current implementation `PROVISIONAL` pending canonical carry-forward |
| UI weights | 400, 500, 600, 700 | `PROVISIONAL`; self-hosted Latin/Vietnamese WOFF2 |
| Numeric weight range | 100–900 variable | `PROVISIONAL` implementation |
| `text-meta` | 12/16px; tracking 0.01em | `PROVISIONAL` |
| `text-label` | 14/20px | `PROVISIONAL` |
| `text-body` | 16/24px | `PROVISIONAL` |
| `text-section` | 18/26px | `PROVISIONAL` |
| `text-page` | 24/32px | `PROVISIONAL` |
| `text-display` | 32/40px | `PROVISIONAL` |
| Heading tracking | -0.015em | `PROVISIONAL` |

The source defines a scale but not a canonical semantic heading-to-HTML-level specification. Component source often uses Tailwind `text-sm`/`text-base` directly; the named type tokens are not the only sizing mechanism.

### 5.5 Spacing, sizing, radius, shadows, and borders

| Group | Implemented values | Authority and issue |
|---|---|---|
| Base spacing | `0.25rem` (4px) | `PROVISIONAL`; aligns with historical proposal |
| Named sizes | control 40px, target 44px, touch 48px | `PROVISIONAL`; not uniformly used by primitive defaults |
| Radius | 4, 4, 6, 8, 12, 16, 20, 24px, full | `PROVISIONAL` |
| Shadows | xs `0 1px 2px / 4%`; sm `/ 6%`; md `0 8px 24px / 10%`; lg `0 16px 40px / 14%` | `PROVISIONAL` |
| Border widths | default 1px; emphasis 2px | `PROVISIONAL`; named custom properties are not uniformly consumed directly |
| Focus dimensions | width 2px; offset 2px | `PROVISIONAL`; current components often use a 3px Tailwind ring |
| Icon default in primitives | commonly 16px; component/context variants vary | `PROVISIONAL`; Lucide family is authoritative, exact sizing is not |

### 5.6 Responsive convention

Current source uses Tailwind's default mobile-first variants. Historical Phase 3.2.2 maps base, `sm`, `md`, `lg`, `xl`, and `2xl` to mobile/tablet/desktop roles, but explicitly leaves real device thresholds unresolved. ADR-0018 preserves verified desktop/tablet layouts within its workstream; it does not establish a product-wide responsive contract. Current responsive conventions are therefore `PROVISIONAL` with a historical `OWNER_APPROVED` intention to support desktop, tablet, and mobile.

## 6. Token-to-Evidence Mapping

| Token domain | Current implementation | Supporting evidence | Authority | Conflict | Owner approval needed |
|---|---|---|---|---|---|
| Brand name | AFTER FOUR text identity | Owner baseline `ODB-PLN-01` | `AUTHORITATIVE`, `OWNER_APPROVED` | None | No for name; yes for artwork |
| Visual direction | Warm/coffee neutral implementation | Superseded Phase 3.2.2:11-18 | Historical `OWNER_APPROVED`; carry-forward `UNVERIFIED` | Status gap | Yes, canonical ratification |
| Brand roles | Coffee/Warm White/Beige/Charcoal/Clay | Phase 3.2.2:29-44; CSS:36-41,112-118 | Historical `OWNER_APPROVED` roles; values `PROVISIONAL` | Status gap | Yes for canonical roles and all exact values |
| Semantic palette | Current shadcn pairs | CSS:43-62,120-138; Phase 3.2.2:62-78 | `PROVISIONAL` | No competing values found; approval absent | Yes |
| Status palette | Current surface/foreground pairs | CSS:64-72,140-147; Phase 3.2.2:80-91 | `PROVISIONAL` | Business mapping unresolved | Yes |
| Fonts | Be Vietnam Pro / Geist Mono | CSS:9-13; fonts.css; Phase 3.2.2:11-18 | Historical `OWNER_APPROVED`; implementation `PROVISIONAL` | Canonical carry-forward absent | Yes to ratify current baseline |
| Type scale | Six named roles, 12–32px | CSS:15-34; Phase 3.2.2:120-139 | `PROVISIONAL` | Named scale coexists with direct Tailwind sizes | Yes |
| Spacing | 4px base; 40/44/48 named sizes | CSS:89-93; Phase 3.2.2:162-188 | `PROVISIONAL` | Primitive defaults are often 28–32px | Yes |
| Radius | 4–24px plus full | CSS:95-104; Phase 3.2.2:190-205 | `PROVISIONAL` | Badge uses 24px/pill-like radius; review unresolved | Yes |
| Shadows | Four warm-neutral levels | CSS:106-109; Phase 3.2.2:217-226 | `PROVISIONAL` | No competing values; approval absent | Yes |
| Borders/focus | Border/input/ring colors; 1/2px; 2px focus proposal | CSS:136-138,155-159; components | `PROVISIONAL` | Components commonly render 3px rings | Yes |
| Icon family | Lucide | `AGENTS.md:75`; components.json:13; source imports | `AUTHORITATIVE` convention | UI/UX tool defaults do not apply | No for family; yes for sizing/usage spec |
| Responsive | Tailwind defaults and contextual layouts | historical Phase 3.2.2:228-249; ADR-0018 | `PROVISIONAL`, partial authoritative workstream evidence | Full device matrix absent | Yes |
| Dark theme | Custom variant and dormant `dark:` component classes; no dark token set | CSS:6; component source; Phase 3.2.2:21-27,106 | `UNVERIFIED`, not approved | Source supports selectors but not a theme | Yes |

## 7. Conflict Register

| Conflict ID | Sources | Conflict type | Analysis | Resolution state |
|---|---|---|---|---|
| `DS-CON-01` | `AGENTS.md:76`; superseded Phase 3.2.2:9-31; `globals.css:112-118` | Approval-status conflict | Repository instruction says preserve neutral foundation until direction/tokens are approved; historical doc says direction/roles approved; CSS says exact values remain proposals | `OWNER_DECISION_REQUIRED`: ratify scope and values in a current canonical source |
| `DS-CON-02` | Phase 3.2.2:162-188; current Button/Input/Select/Tabs source | Content/implementation conflict | Proposed 40px controls and 44–48px touch targets coexist with 28–32px primitive defaults | `OWNER_DECISION_REQUIRED`: choose primitive versus contextual sizing policy after device review |
| `DS-CON-03` | Phase 3.2.2:206-215; current primitives | Content conflict | Historical focus dimension is 2px/2px; many current primitives use `ring-3` and no explicit offset | `OWNER_DECISION_REQUIRED`: define final focus convention based on accessibility evidence |
| `DS-CON-04` | Phase 3.2.2:190-205; Badge source; Phase 3.2.3:249-269 | Content conflict | Historical radius discipline reserves very large/full radii; Badge uses `rounded-4xl`; historical review flagged pill appearance | `OWNER_DECISION_REQUIRED` |
| `DS-CON-05` | Phase 3.2.2:21-27,106; component `dark:` classes; no `.dark` token palette | Status/implementation conflict | Dark selectors compile but no approved dark theme exists | No source change required; document light-only baseline and require Owner decision before activation |
| `DS-CON-06` | historical desktop/tablet/mobile approval; ADR-0018 desktop/tablet verification; current Tailwind defaults | Scope conflict | Intended device classes are broader than current authoritative validation | `OWNER_DECISION_REQUIRED`: device/browser/orientation matrix and breakpoint acceptance |
| `DS-CON-07` | `globals.css` focus/border named properties; component Tailwind classes | Documentation/consumption conflict | Some named width/offset tokens are defined but components use literal Tailwind widths | `OWNER_DECISION_REQUIRED` only if these custom properties are intended as normative component tokens |
| `DS-CON-08` | Dialog/Drawer/Sheet `bg-black/10`; semantic-token policy | Convention conflict | Overlay scrim uses a direct neutral utility rather than an explicit semantic overlay token | `PROVISIONAL`; decide whether overlay semantics require a documented token before any refactor |
| `DS-CON-09` | Historical Owner-approval claims in a superseded document; no canonical Design System successor | Supersession conflict | Approval provenance exists, but current normative location is missing | Canonical carry-forward must preserve provenance and unresolved scope without upgrading values |
| `DS-CON-10` | Canonical data/artifact register; Owner baseline; ADR-0018; executable frontend source | Authority-routing gap | The register has no Design System family; concern-specific precedence identifies partial evidence but no complete visual-system source of truth | Add an Owner-approved Design System family and conflict route to the register only after the canonical artifact is approved |

No competing alternative exact palette was found. The dominant risk is approval ambiguity, not a contest between two fully specified color systems.

## 8. Component Design Governance Assessment

### 8.1 Shared conclusions

- Historical Phase 3.2.3 records all 21 primitives as shadcn registry source, with Button re-emitted by the CLI and Input Group pulled by Command.
- Current components retain shadcn conventions: `data-slot` anatomy, `className` composition through `cn`, CVA for variant-bearing components, Radix/Slot primitives where appropriate, semantic Tailwind classes, and source ownership.
- No primitive directly references `brand-coffee`, `brand-clay`, or another raw brand token. Primitive brand changes flow indirectly through semantic tokens. This is not an application-wide rule in practice: application and feature source directly use `text-brand-clay`, `text-brand-coffee`, `border-brand-clay`, `bg-brand-clay`, and a `--brand-beige` gradient.
- Dialog, Drawer, and Sheet use `bg-black/10` overlay scrims; this is the only direct named palette utility found in the primitive set.
- Badge and Tabs contain documented lint-suppression comments to preserve exported variant APIs. No current evidence proves other manual deviations from the registry; exact current registry parity is `UNVERIFIED`.
- Many components contain dormant `dark:` classes. Those classes do not constitute an approved dark theme.

### 8.2 Primitive-by-primitive assessment

| Primitive | Convention/foundation | Source-owned styling | Main token exposure if values change | Governance classification |
|---|---|---|---|---|
| Alert | Native/CVA, shadcn slots | Card/destructive variants | card, destructive, muted, radius, spacing, type | Registry-derived; styling `PROVISIONAL` |
| Badge | Radix Slot/CVA | Compact 20px height, `rounded-4xl`, exported variants | primary, secondary, destructive, muted, radius, icon size | Registry-derived; radius/density `CONFLICTED` |
| Button | Radix Slot/CVA | Compact size variants, active translation, semantic variants | primary/secondary/destructive, border, ring, radius, type, size | Registry-derived; density/focus `CONFLICTED` |
| Card | Native compound anatomy | `--card-spacing`, ring boundary, heading font | card, foreground, muted, radius, spacing, type | Registry-derived; indirect token dependency |
| Checkbox | Radix | 16px visual with expanded pseudo hit area | primary, input, destructive, ring | Registry-derived; exact touch/focus validation `UNVERIFIED` |
| Command | cmdk + local Dialog/Input Group | Search/list composition | popover, input, muted, border, radius, type | Registry-derived; source-owned composition |
| Dialog | Radix | Direct black/10 scrim; popover surface; heading font | popover, foreground, muted, radius, overlay, type | Registry-derived; overlay semantics `PROVISIONAL` |
| Drawer | Vaul | Direct black/10 scrim; direction-specific radius/layout | popover, muted, radius, overlay, type | Registry-derived; overlay semantics `PROVISIONAL` |
| Dropdown Menu | Radix | Destructive and submenu states | popover, accent, destructive, muted, border, shadow, radius | Registry-derived; indirect token dependency |
| Input Group | Native/CVA composition | 32px control, addons/actions | input, ring, destructive, muted, radius, type, size | Registry-derived; density/focus `CONFLICTED` |
| Input | Native input | 32px control; responsive text size | input, foreground, muted, ring, destructive, radius, type, size | Registry-derived; density/focus `CONFLICTED` |
| Label | Radix Label | Semantic disabled/peer states | typography and inherited foreground | Registry-derived; low direct color exposure |
| Progress | Radix | 4px track | primary, muted, radius | Registry-derived; state semantics `PROVISIONAL` |
| Radio Group | Radix | 16px visual with expanded pseudo hit area | primary, input, destructive, ring | Registry-derived; exact touch/focus validation `UNVERIFIED` |
| Select | Radix | 28/32px triggers, popover composition | input, popover, accent, ring, destructive, shadow, radius, type, size | Registry-derived; density/focus `CONFLICTED` |
| Sheet | Radix Dialog | Direct black/10 scrim; popover surface; heading font | popover, foreground, muted, shadow, overlay, type | Registry-derived; overlay semantics `PROVISIONAL` |
| Switch | Radix | 14/18.4px visual sizes with expanded pseudo hit area | primary, input, background, ring, destructive | Registry-derived; exact sizing `PROVISIONAL` |
| Table | Semantic native table | Horizontal overflow wrapper; dense 40px header | muted, foreground, border, type, spacing | Registry-derived; density/responsive behavior `PROVISIONAL` |
| Tabs | Radix/CVA | 32px list, default/line variants, exported CVA | muted, background, foreground, ring, shadow, radius, size | Registry-derived; density/focus `CONFLICTED` |
| Textarea | Native textarea | 64px minimum, responsive type | input, muted, ring, destructive, radius, type | Registry-derived; focus convention `CONFLICTED` |
| Tooltip | Radix | Inverted semantic colors, animated content/arrow | foreground/background, radius, type | Registry-derived; indirect token dependency |

### 8.3 Conventions already consistent

- Source-owned shadcn composition instead of a second UI library.
- Radix/semantic HTML foundations for interaction semantics.
- Lucide-only icon imports.
- Semantic foreground/background pairs rather than raw brand values in primitives.
- `className` escape hatch and feature-level composition.
- `data-slot` naming and CVA where variants exist.
- Disabled, focus-visible, invalid, selected/open, and transition states in primitive source.

### 8.4 Conventions not yet canonicalized

- Control and touch target sizing by device/context.
- Final focus ring width, offset, and state contrast.
- Component-specific token layer versus direct Tailwind semantic utilities.
- Overlay/scrim color and opacity.
- Badge radius and operational status variants.
- Table density and intentional horizontal overflow rules.
- Icon size/stroke rules by component role.
- Motion duration/easing and reduced-motion policy.
- Dark-theme behavior.
- Registry update/re-emission policy for preserving local source changes.

## 9. Owner Decisions Required

| Decision ID | Topic | Current State | Evidence | Proposed Resolution | Owner Approval Required |
|---|---|---|---|---|---|
| `DS-AUTH-01` | Canonical Design System authority | No complete current canonical source | AGENTS; superseded Phase 3.2 docs; ADR-0018 partial scope | Approve a canonical Design System document and authority/supersession rules | Yes |
| `DS-AUTH-02` | Canonical artifact routing | Artifact register has no Design System family or conflict route | Canonical data/artifact register:13-28 | After approving the canonical Design System, add its artifact family, ownership boundary, and precedence rule to the register | Yes |
| `DS-BRAND-01` | Brand name | AFTER FOUR | Owner baseline `ODB-PLN-01` | Preserve as already confirmed | No |
| `DS-BRAND-02` | Visual direction | Historical Owner approval recorded in superseded document | Phase 3.2.2:11-18 | Ratify, narrow, or supersede the direction in the canonical source | Yes |
| `DS-BRAND-03` | Palette roles | Coffee/Warm White/Beige/Charcoal/Clay roles historically approved | Phase 3.2.2:29-44 | Ratify roles separately from exact values | Yes |
| `DS-BRAND-04` | Exact brand colors | Live provisional values | CSS:112-118; Phase 3.2.2:21-39 | Review specimens on target devices; approve or replace each value explicitly | Yes |
| `DS-BRAND-05` | Logo and wordmark | Brand name confirmed; temporary text wordmark historically approved; artwork absent | Owner baseline; Phase 3.2.2:18,21-27 | Decide official wordmark/logo scope and asset authority | Yes |
| `DS-COLOR-01` | Semantic palette | Live values mapped to shadcn roles | CSS:120-138 | Approve as a set after rendered contrast/state review, or record changes | Yes |
| `DS-COLOR-02` | Status palette and vocabulary | Generic colors implemented; business mapping unresolved | CSS:140-147; Phase 3.2.2:80-91 | Approve generic UI roles separately from domain status mappings | Yes |
| `DS-COLOR-03` | Chart palette | Five values scaffolded | CSS:149-153; Phase 3.2.2:301 | Keep provisional until reporting/chart requirements exist and are reviewed | Yes before production chart use |
| `DS-TYPE-01` | Font roles | Historical approval; live implementation | Phase 3.2.2:11-18; CSS/fonts.css | Canonically ratify Be Vietnam Pro and Geist Mono roles | Yes |
| `DS-TYPE-02` | Type scale and hierarchy | Six live roles plus direct Tailwind sizes | CSS:15-34; component source | Define semantic usage, HTML hierarchy, minimum operational sizes, and exceptions | Yes |
| `DS-SPACE-01` | Spacing scale | 4px base and named sizes implemented | CSS:89-93 | Ratify base scale and document semantic spacing usage | Yes |
| `DS-SIZE-01` | Control/touch density | Named 40/44/48px targets conflict with compact primitive defaults | CSS; Button/Input/Select/Tabs; Phase 3.2.3:249-269 | Decide whether sizing is primitive-level, contextual, or variant-based after device testing | Yes |
| `DS-SHAPE-01` | Radius | Live scale; Badge pill-like radius unresolved | CSS:95-104; Badge; Phase 3.2.3 | Ratify scale and component exceptions | Yes |
| `DS-ELEV-01` | Shadows/borders | Live provisional values | CSS:106-109,155-159 | Ratify elevation/border roles after rendered review | Yes |
| `DS-FOCUS-01` | Focus system | 2px named proposal versus 3px component rings | CSS and primitive source | Approve one accessible focus convention and exception policy | Yes |
| `DS-ICON-01` | Icon family | Lucide-only rule is current | AGENTS:75; components.json:13; ADR-0018 | Preserve Lucide as authoritative | No |
| `DS-ICON-02` | Icon sizing/stroke semantics | Component defaults vary; no canonical role table | Primitive source | Define role-based sizes, decorative/meaningful behavior, and stroke consistency | Yes |
| `DS-RESP-01` | Supported devices | Desktop/tablet/mobile historical intent; bounded current desktop/tablet evidence | Phase 3.2.2; ADR-0018 | Approve real device/browser/orientation/input matrix | Yes |
| `DS-RESP-02` | Breakpoints/layout policy | Tailwind defaults used provisionally | Phase 3.2.2:228-249; source | Ratify breakpoints only after mapping to actual devices; define container-query policy | Yes |
| `DS-THEME-01` | Dark theme | Not approved or implemented; dormant component variants exist | CSS:6; Phase 3.2.2:21-27,106 | Explicitly keep light-only or authorize a separate dark-theme design phase | Yes |
| `DS-OVERLAY-01` | Overlay scrim | Dialog/Drawer/Sheet use `bg-black/10` | Primitive source | Decide whether to retain as documented convention or create a semantic overlay token later | Yes if made normative |
| `DS-COMP-01` | Registry update policy | Source-owned registry components; exact parity unverified | Phase 3.2.3:92-130; current source | Require review of local changes/token impact before any CLI re-emission | Yes for governance ratification |
| `DS-MOTION-01` | Motion/reduced motion | Component transitions exist; no canonical motion system | Primitive source | Define minimal operational motion and reduced-motion requirements before expansion | Yes |

## 10. Recommended Authoritative Design System Structure

After Owner review, establish one canonical document—proposed location `docs/architecture/after_four_design_system.md`—and optionally an accepted ADR that names it as the normative Design System source. Do not create or mark that document canonical until the Owner approves its decision set and repository allowlist/process.

Recommended structure:

1. **Status, scope, authority, and provenance**
   - current Owner decision references;
   - superseded sources and preserved historical evidence;
   - implementation versus approval labels.
2. **Brand identity**
   - confirmed name;
   - approved visual direction;
   - logo/wordmark authority and asset location.
3. **Token architecture**
   - primitive brand values;
   - semantic surface/foreground and status roles;
   - component-specific tokens only where a demonstrated need exists;
   - each token's approval status and change owner.
4. **Typography and numeric data**
   - families, weights, loading, semantic roles, HTML hierarchy, localization.
5. **Layout, spacing, sizing, and responsive behavior**
   - spacing scale, density tiers, touch targets, device matrix, breakpoints, container behavior.
6. **Shape, elevation, border, focus, and motion**
   - exact roles and exceptions;
   - reduced-motion and accessibility rules.
7. **Color and accessibility**
   - approved values and pairings;
   - contrast evidence and non-color communication;
   - light/dark scope.
8. **Iconography and assets**
   - Lucide-only rule, role sizes, stroke treatment, accessible naming, official brand assets.
9. **Component governance**
   - shadcn/Radix reuse, source ownership, variants, states, composition, registry update policy.
10. **Decision register and change control**
    - Owner-approved, delegated technical, provisional, proposed, and unresolved states;
    - required evidence for changes;
    - supersession procedure.
11. **Implementation mapping**
    - normative token-to-`globals.css` mapping;
    - component source locations;
    - verification requirements.

The canonical document should state intent and approved values. Source files should implement that decision, not serve as the sole approval record. Superseded Phase 3 documents should remain historical and link to the canonical successor rather than being edited into current authority.

## 11. Proposed Baseline — Pending Owner Approval

This baseline is a review package, not an approved Design System.

### 11.1 Preserve as current authority

- Brand/product name: AFTER FOUR.
- React/Vite/Tailwind CSS v4 frontend foundation.
- Source-owned shadcn components with Radix primitives.
- Lucide as the only icon family.
- Semantic CSS variables and Tailwind utilities.
- Business-agnostic shared UI primitives and feature-owned business presentation.
- Semantic HTML, visible focus, keyboard access, accessible names, and desktop/tablet verification requirements.
- Neutral foundation preservation until the decisions below are approved.

### 11.2 Present for Owner ratification, based on historical approval evidence

- Visual direction: Modern Specialty personality + Warm Minimal restraint + Contemporary Industrial operational density.
- Primary UI/heading font: Be Vietnam Pro.
- Numeric/tabular font: Geist Mono.
- Palette roles: Coffee Brown, Warm White, Beige, Charcoal, and restrained Clay/Copper.
- Intended device classes: desktop, tablet, and mobile.
- Temporary text wordmark: AFTER FOUR, pending official artwork.

### 11.3 Preserve only as provisional implementation values

- All exact current HEX values.
- Current semantic/status/chart/sidebar mappings.
- Six-role type scale, weights, and tracking.
- 4px spacing base and 40/44/48px named sizing tokens.
- Current radius and shadow scales.
- Border/focus dimensions.
- Current component sizes, variants, overlays, and transitions.
- Tailwind default breakpoints and current responsive compositions.

These values may remain in source while reviewed; continued use must not be described as approval.

### 11.4 Explicitly unresolved

- Final brand palette and semantic pairings.
- Official logo/wordmark artwork.
- Domain status vocabulary/color mapping.
- Chart palette.
- Primitive versus contextual control sizing.
- Focus ring convention.
- Badge/radius policy.
- Icon size/stroke convention.
- Overlay scrim token.
- Motion/reduced-motion system.
- Dark theme.
- Real device/browser/orientation/input matrix and final responsive thresholds.
- Component registry update policy and component-specific token layer.

### 11.5 Approval effect

Owner approval should be granular. Approving the proposed baseline structure must not automatically approve every provisional value. Each decision row should record one of:

- `OWNER_APPROVED` with exact scope;
- `DELEGATED_TECHNICAL_DECISION` with bounded authority;
- `PROVISIONAL_IMPLEMENTATION_PRESERVED`;
- `PROPOSED_FOR_REVIEW`;
- `OWNER_DECISION_REQUIRED`.

Only after that review may a canonical Design System source be declared and source reconciliation be separately authorized.

## 12. Risks and Next Steps

### 12.1 Risks

| Priority | Risk | Consequence |
|---|---|---|
| P0 | Treating `globals.css` as proof of approval | Provisional brand values become de facto permanent without Owner decision |
| P0 | Treating superseded Phase 3.2.2 as current authority | Historical scope and unresolved values are silently upgraded |
| P1 | Approving the system as one bundle | Owner may intend to approve direction but not HEX, density, breakpoints, or dark theme |
| P1 | Changing primitives before sizing/focus decisions | Cross-application regression and inconsistent POS density |
| P1 | Activating dormant dark variants without a palette | Unreviewed contrast and brand behavior |
| P1 | Mapping generic status colors to domain states | Presentation invents business meaning not approved by the Owner |
| P2 | Re-emitting registry components without local review | Source-owned styling and accessibility behavior may be overwritten |
| P2 | Adding component tokens speculatively | Token architecture deepens without demonstrated component-specific need |
| P2 | Assuming responsive breakpoints equal device support | Layout passes at CSS widths but fails on actual hardware/input/orientation |

### 12.2 Recommended next steps

1. Owner reviews the decision table, starting with authority scope, visual direction, palette roles, fonts, and whether current exact values remain provisional.
2. Record granular decisions without changing source.
3. Once decisions are complete, create/designate the canonical Design System document and supersession links under a separately authorized documentation task.
4. Compare approved decisions with `globals.css`, `fonts.css`, `components.json`, and primitive source; produce a source-change plan only if differences exist.
5. If implementation is authorized, validate specimens on the approved device/browser/input matrix before changing shared tokens or primitive defaults.
6. Run accessibility and responsive verification appropriate to the affected decisions; do not infer acceptance from historical screenshots or registry primitives.
7. Keep this report as reconciliation evidence, not as the canonical Design System itself.

### 12.3 Historical completion status

- Relevant repository sources were inventoried without Git history inspection.
- Important sources were classified by authority.
- Supersession and partial successor relationships were recorded.
- Current tokens were mapped to documentary evidence and approval state.
- Conflicts and Owner decisions were enumerated.
- All 21 UI primitives were assessed without source changes.
- No brand decision was promoted from proposed/provisional to approved.
- No frontend, token, component, dependency, configuration, backend, API, database, or unrelated document was changed.

Historical marker: `RECONCILIATION_COMPLETE_PENDING_OWNER_APPROVAL`

Current successor state: `DESIGN_SYSTEM_BASELINE_ESTABLISHED_BY_DELEGATED_PROGRAM`
