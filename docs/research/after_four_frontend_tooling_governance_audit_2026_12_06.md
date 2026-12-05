# AFTER FOUR — Frontend Tooling Governance Audit

**Document status:** ACTIVE

**Audit date:** 2026-12-06 (Asia/Tokyo)

**Scope:** UI/UX Pro Max, shadcn MCP, the current frontend Design System, and the collaboration workflow between them.

**Authorization boundary:** This report is an audit and governance proposal only. It does not authorize a redesign, component installation, dependency change, token change, configuration change, or frontend implementation.

## 1. Executive conclusion

Both requested tools are available, but they have different operating characteristics:

- **UI/UX Pro Max is installed and operational as a local design-intelligence skill.** Its instruction file is readable, Python is available, and its local search CLI returns stack guidance when the query matches its dataset. Its recommendations are advisory. Defaults such as Phosphor icons or a complete dark theme conflict with current AFTER FOUR rules and must not be applied automatically.
- **shadcn MCP is connected and operational for explicit registry work.** It successfully searched `@shadcn`, viewed Button metadata, and returned current examples. Project-aware registry discovery reports no configured registries because `frontend/components.json` has an empty `registries` object. Therefore default list/search calls fail unless the registry is passed explicitly.
- **The frontend already has a coherent source-owned component and token foundation.** The repository contains 21 UI primitive files, widespread imports from `@/components/ui`, Radix-backed interaction primitives, semantic Tailwind/CSS-variable mappings, and Lucide as the single icon family.
- **The main governance gap is not a missing component library.** It is the absence of one current canonical Design System specification. The detailed design documents under `docs/design/` are marked `SUPERSEDED`; `globals.css` is the implementation source for current rendering, but it explicitly says the exact brand values remain initial proposals. Tool output must not resolve that authority gap.

The recommended model is:

`business requirement -> UI/UX Pro Max analysis -> shadcn MCP mapping -> AFTER FOUR authority/token check -> approved plan -> implementation -> validation`

UI/UX Pro Max decides neither component infrastructure nor tokens. shadcn MCP decides neither product flow nor brand direction. Codex owns the reconciliation and must stop at the planning boundary unless implementation is explicitly authorized.

## 2. Current Tooling Status

### 2.1 UI/UX Pro Max

| Check | Evidence | Status |
|---|---|---|
| Skill installed | `.agents/skills/ui-ux-pro-max/SKILL.md` exists and was read in full | **ĐÃ XÁC MINH** |
| Runtime prerequisite | `python3 --version` returned Python 3.14.2 | **ĐÃ XÁC MINH** |
| Search CLI | `search.py "preset" --stack shadcn` returned one active shadcn CLI guideline | **ĐÃ XÁC MINH** |
| Query behavior | The broader query `component reuse design governance` returned no match; the required narrower retry succeeded | **ĐÃ XÁC MINH** limitation |
| Project-specific design truth | The skill has general datasets and quick-reference rules, but no authoritative AFTER FOUR business or token model | **CHƯA XÁC MINH** by the tool; repository evidence is required |
| Visual/runtime review | No browser, screenshot, screen-reader, or device review was requested or performed in this audit | **CHƯA XÁC MINH** |

Operational interpretation:

- The skill is usable for UX analysis, accessibility heuristics, interaction requirements, responsive reasoning, hierarchy, form/table/navigation guidance, and review checklists.
- A zero-result search is not evidence that a concern is irrelevant. Follow the skill contract: narrow the query once, verify the returned domain/category, then label any fallback as general guidance.
- The skill's own defaults are not repository decisions. In particular, its Phosphor preference is overridden by AFTER FOUR's Lucide-only rule, and its dark-theme guidance is blocked until a dark palette is authorized.

### 2.2 shadcn MCP

| Check | Evidence | Status |
|---|---|---|
| MCP availability | shadcn tools were callable in this session | **ĐÃ XÁC MINH** |
| Explicit registry search | Searching `button` in `@shadcn` returned Button and Button Group | **ĐÃ XÁC MINH** |
| Item inspection | Viewing `@shadcn/button` returned registry type, source count, and dependencies `cn` and `radix-ui` | **ĐÃ XÁC MINH** |
| Examples | `button-demo` returned current composition and accessible icon-button examples | **ĐÃ XÁC MINH** |
| Project registry discovery | `get_project_registries` returned no registry names; default listing reported “No registries are configured” | **ĐANG GẶP LỖI** for project-aware default discovery, not for explicit `@shadcn` access |
| Full stack compatibility | The manifest versions are present, but no typecheck/build/runtime command was run in this documentation-only audit | **CHƯA XÁC MINH** |
| Generated-code audit | The MCP audit checklist was not called because no component or code was created | Not applicable |

The MCP is therefore usable now if every registry lookup explicitly supplies `registries: ["@shadcn"]`. The empty `registries` map should not be changed automatically: first confirm whether the desired MCP integration expects an explicit official-registry entry or merely explicit tool parameters.

### 2.3 Installed frontend baseline

`frontend/package.json` records the current implementation baseline:

- React 19.3.1 and React DOM 19.3.1;
- Vite 8.3.6 and `@vitejs/plugin-react` 6.1.2;
- Tailwind CSS and `@tailwindcss/vite` 4.3.5;
- shadcn CLI 4.23.0 as a development dependency;
- `radix-ui` 1.8.1, Lucide React 1.72.0, CVA, `cn`, `cmdk`, and Vaul.

These are verified manifest facts, not a new compatibility certification. shadcn MCP item metadata confirmed that the inspected Button expects dependencies already represented in the project. Complete compatibility still requires the repository's normal typecheck, lint, build, browser, accessibility, and responsive checks after an authorized change.

## 3. UI/UX Pro Max Responsibility

UI/UX Pro Max is the **Design Intelligence** input. Appropriate assignments are:

1. Translate a bounded business problem into user needs, tasks, flows, information hierarchy, and interaction requirements.
2. Identify usability risks, cognitive load, error-recovery needs, repeated-operation efficiency, and responsive priorities before code is planned.
3. Specify observable states: initial, loading, empty, partial, success, validation error, authorization denial, transport uncertainty, disabled, stale, and recovery.
4. Define accessibility outcomes: semantics, accessible names, keyboard path, focus movement, announcements, touch target expectations, contrast roles, reduced motion, and zoom/reflow behavior.
5. Review a proposed or implemented interface against AFTER FOUR operational context, especially POS speed, error prevention, Branch context clarity, and server-authoritative outcomes.
6. Produce design recommendations in terms of requirements and acceptance criteria, not package-install commands.

UI/UX Pro Max must not:

- select or install a component library;
- create a parallel component infrastructure;
- introduce tokens, colors, fonts, spacing, radii, motion, or icons that are not approved by AFTER FOUR;
- treat its product/style datasets as Owner authority;
- move business rules, transaction truth, permissions, money, lifecycle, idempotency, or concurrency into presentation code;
- claim browser, device, assistive-technology, or visual verification without the corresponding execution evidence.

Required output for a future task:

- user and operational need;
- user flow and information architecture;
- interaction/state matrix;
- responsive behavior;
- accessibility acceptance criteria;
- unresolved business/design decisions;
- explicit distinction between repository evidence and general guidance.

## 4. shadcn MCP Responsibility

shadcn MCP is the **Component Intelligence** input. Appropriate assignments are:

1. Search the official registry only after the UX requirement is known.
2. Inspect the local component inventory before proposing any registry item.
3. Compare the current local source with registry metadata, source composition, dependencies, variants, and examples.
4. Map UX requirements to existing local primitives first, then to an official registry component, then to a justified custom composition.
5. Identify Radix behavior relevant to keyboard control, focus management, dismissal, selection, and accessible state.
6. Provide the smallest integration surface and note whether an item introduces dependencies or overwrites source-owned files.
7. Supply an audit checklist after code generation, never as proof that runtime behavior already passed.

shadcn MCP must not:

- determine the complete UX flow;
- redefine brand identity or token values;
- install components during research/audit;
- assume registry defaults override local source customizations;
- recommend bulk installation;
- treat a registry example as production-ready business UI;
- claim React/Vite/Tailwind compatibility solely because an item exists in the registry;
- replace current Radix infrastructure or introduce another component system without a separate decision.

Required output for a future mapping task:

- local component reuse candidate;
- registry item and explicit registry name;
- required subcomponents/primitives;
- variants, state, and composition notes;
- accessibility behavior to preserve and test;
- dependency/file-overwrite impact;
- custom behavior that remains feature-owned;
- gaps that the registry item does not solve.

## 5. Existing Design System Assessment

### 5.1 Current source foundation

`frontend/src/styles/globals.css` currently implements:

- Be Vietnam Pro for UI and Geist Mono for numeric/tabular data;
- a named typography scale and font-weight/tracking roles;
- brand palette variables and Tailwind mappings;
- shadcn semantic surface/foreground pairs;
- operational status surface/foreground pairs;
- chart and sidebar mappings;
- a 4px spacing base with named control/target/touch sizes;
- radius, shadow, border, and focus variables;
- a `numeric-data` utility;
- global semantic background/foreground and font behavior.

`frontend/components.json` is aligned with that source:

- style `radix-nova`;
- React Server Components disabled;
- TypeScript enabled;
- Tailwind CSS file `src/styles/globals.css`;
- neutral base color and CSS variables enabled;
- Lucide icon library;
- aliases for components, UI, utilities, libraries, and hooks.

This is a strong implemented foundation. It matches the repository rules to prefer semantic variables, shadcn source components, Radix primitives, and Lucide icons.

### 5.2 Authority limitation

The detailed design documents `docs/design/phase-3.2.1-design-direction.md`, `phase-3.2.2-design-tokens.md`, `phase-3.2.3-component-showcase.md`, and `phase-3.3-application-shell.md` are all marked `SUPERSEDED`. They remain useful historical rationale but are not current authority.

The current CSS also states: “Initial brand proposals; only the direction and palette roles are approved.” Therefore:

- current source values are the truth for how the application renders today;
- the visual direction, font roles, and palette roles have historical decision evidence;
- exact brand HEX values must not be described as final Owner-approved brand values;
- no tool may resolve the missing canonical brand/token status by generating a new palette;
- the accepted POS frontend ADR confirms preservation of the existing neutral visual foundation, shadcn/Radix primitives, Lucide icons, and Tailwind tokens, but it is not a complete Design System specification.

Recommended authority order for frontend design work:

1. AFTER FOUR business requirements and Owner-confirmed canonical architecture decisions.
2. A current canonical AFTER FOUR Design System specification, once established.
3. Current token/component source for implemented behavior.
4. Approved task-specific UX requirements.
5. UI/UX Pro Max guidance.
6. shadcn/Radix defaults and examples.
7. Superseded design documents as historical context only.

### 5.3 Unverified design-system qualities

This audit did not verify:

- rendered color contrast for all states and composed overlays;
- keyboard traversal and focus containment at runtime;
- screen-reader behavior;
- 200% zoom, text scaling, reduced motion, touch hardware, or orientation behavior;
- dark mode, because no approved dark palette exists;
- final brand values, official logo, or final wordmark;
- real-device POS density and target sizes.

Those are validation or Owner-decision gaps, not permission to redesign the system.

## 6. Component Reuse Assessment

### 6.1 Inventory and reuse

The project contains 21 source-owned files in `frontend/src/components/ui/`:

`Alert`, `Badge`, `Button`, `Card`, `Checkbox`, `Command`, `Dialog`, `Drawer`, `Dropdown Menu`, `Input Group`, `Input`, `Label`, `Progress`, `Radio Group`, `Select`, `Sheet`, `Switch`, `Table`, `Tabs`, `Textarea`, and `Tooltip`.

Repository search found 127 imports from `@/components/ui/` in application and feature source. Product routes directly reuse the high-frequency primitives—especially Button, Card, Alert, Badge, Input, Label, Select, Sheet, Tabs, Textarea, Checkbox, Dropdown Menu, and Tooltip. Other installed primitives are currently showcase-only or transitive; their presence is not evidence that they should be removed or used in a feature without a requirement.

The current layering is generally correct:

- business-agnostic primitives live in `components/ui`;
- application shell components live under `app`;
- Catalog, authentication, and POS compositions remain feature-owned;
- only Lucide imports were found; no competing icon family was found;
- raw color values were concentrated in the token stylesheet rather than feature components.

### 6.2 Custom composition boundary

Two operational list rows use semantic native `<button>` elements around full-width card-like content in Orders and Kitchen. This is not automatically a duplicate of shadcn Button: a dense selectable row has different layout and semantics from a standard action control. Future review should evaluate accessible name, focus visibility, selected state, and touch target behavior before deciding whether to extract a feature-neutral selectable-row primitive.

No evidence justifies adding another UI library or bulk-installing shadcn items. For each future feature, use this reuse ladder:

1. Existing feature component with the same business responsibility.
2. Existing `components/ui` primitive or composition.
3. Existing primitives composed into a feature-local component.
4. Official shadcn registry item, inspected through MCP.
5. A new business-agnostic primitive only when multiple real consumers demonstrate the seam.
6. A new dependency only after explicit approval and an evidence-based comparison.

## 7. Recommended Collaboration Workflow

### Phase 0 — Authority and scope gate

Codex records:

- the business requirement and authorized workflow;
- relevant canonical decisions and Bounded Context ownership;
- whether the task is audit, design, plan, prototype, or implementation;
- the current Design System/token/component sources;
- explicit prohibitions and unresolved Owner decisions.

Stop if the requested UX depends on an undefined business rule, authorization policy, transaction outcome, or brand decision.

### Phase 1 — UX Analysis with UI/UX Pro Max

Use one focused query at a time and verify the match. Produce:

- user need and operational scenario;
- task flow and information hierarchy;
- state/feedback/recovery matrix;
- responsive behavior for the supported contexts;
- accessibility acceptance criteria;
- design risks and open questions.

Do not ask UI/UX Pro Max to select packages or invent tokens.

### Phase 2 — Component Mapping with shadcn MCP

1. Search the local component inventory.
2. Reuse existing source when it meets the requirement.
3. If a gap remains, query shadcn MCP with explicit `registries: ["@shadcn"]`.
4. Inspect item metadata, examples, dependencies, variants, composition, and accessibility behavior.
5. Record what remains feature-specific.
6. Do not call an add command during audit/planning.

### Phase 3 — Design-System Alignment by Codex

For every proposed element, Codex checks:

- semantic token rather than raw library color;
- Be Vietnam Pro/Geist Mono roles;
- Lucide-only icons;
- spacing, density, radius, border, focus, and shadow conventions;
- operational status semantics and non-color cues;
- desktop/tablet/mobile requirements actually authorized;
- no default dark theme, visual style, or component variant silently overrides AFTER FOUR.

Any conflict is documented with its business, accessibility, maintenance, and visual impact. The higher-authority repository requirement wins; an unresolved material conflict returns to the Owner.

### Phase 4 — Implementation Planning

The plan must include:

- UX specification and acceptance criteria;
- local reuse map;
- shadcn/Radix mapping;
- custom feature component requirements;
- exact file impact and layer ownership;
- dependency impact, including “none” when existing capabilities suffice;
- loading, empty, error, disabled, stale, authorization, and recovery states;
- TypeScript, unit/component, E2E, accessibility, responsive, and visual checks;
- explicit non-goals and decisions still required.

The plan is not implementation authorization.

### Phase 5 — Implementation and validation, only when authorized

After an explicit implementation request:

1. Make the smallest source-owned change.
2. Preserve existing shadcn customizations and tokens; review registry overwrites before accepting them.
3. Keep business rules in their owning backend/Application boundary and presentation logic in the feature.
4. Run `npm run typecheck`, `npm run lint`, and `npm run build` from `frontend/`.
5. Add/run the narrowest relevant tests.
6. Validate keyboard, focus, accessible names/states, error feedback, reflow, supported viewports, and visual consistency.
7. Use the shadcn audit checklist only after code generation is complete.
8. Report exactly what was and was not verified.

Phase 5 was not entered during this audit.

## 8. Configuration Issues

### CFG-01 — shadcn MCP project registry auto-discovery

- **Status:** **ĐANG GẶP LỖI**
- **Evidence:** `frontend/components.json` has `"registries": {}`; MCP project discovery returns no names, and an unqualified list call fails. Explicit `@shadcn` search/view/example calls succeed.
- **Impact:** Agents may incorrectly report shadcn MCP as unavailable or may obtain no results if they omit the registry.
- **Current safe workaround:** Always pass `registries: ["@shadcn"]` for official registry research.
- **Recommendation:** Verify the expected MCP/project-registry convention before changing `components.json`. Do not add configuration solely to silence the discovery message.

### CFG-02 — Tool defaults conflict with repository rules

- **Status:** **ĐÃ XÁC MINH**
- **Evidence:** UI/UX Pro Max includes a Phosphor default and generic dark-theme guidance; AFTER FOUR requires Lucide and has no approved dark palette.
- **Impact:** Blindly applying tool guidance would create icon inconsistency or unauthorized tokens.
- **Recommendation:** Maintain a task preamble stating “AFTER FOUR tokens and Lucide override tool defaults.”

### CFG-03 — No current canonical Design System specification

- **Status:** **CHƯA XÁC MINH** as an Owner-approved final system
- **Evidence:** the detailed design documents are `SUPERSEDED`; `globals.css` contains implemented values but labels exact brand values as proposals.
- **Impact:** Reviewers can confuse current rendering, historical rationale, and final brand authority.
- **Recommendation:** In a separately authorized documentation decision, publish or designate one canonical Design System specification that distinguishes approved direction/roles, implemented provisional values, and unresolved brand decisions.

### CFG-04 — Compatibility proof is incomplete by design

- **Status:** **CHƯA XÁC MINH**
- **Evidence:** package versions, aliases, local components, and registry metadata align, but this audit did not execute the application checks or render components.
- **Impact:** MCP availability can be mistaken for compile/runtime/accessibility compatibility.
- **Recommendation:** Require repository checks and interaction validation after every authorized component change; do not use MCP output as a passing test.

### CFG-05 — Search relevance requires disciplined queries

- **Status:** **ĐÃ XÁC MINH** limitation
- **Evidence:** a broad governance query returned zero UI/UX Pro Max matches; the narrower stack query succeeded.
- **Impact:** broad prompts can produce no evidence or tempt unlabelled generic advice.
- **Recommendation:** Keep queries to one intent with 2–5 meaningful terms, retry once, and record when no verified dataset match exists.

## 9. Risks and Recommendations

| Priority | Risk | Recommendation | Classification |
|---|---|---|---|
| P0 | Tool output is treated as design or business authority | Add the authority/scope gate to every frontend task; stop on unresolved Owner/business decisions | **ĐỀ XUẤT CẢI TIẾN** |
| P0 | Registry defaults overwrite local source/tokens | Inspect diff/file impact and local customization before any authorized add/update command | **ĐỀ XUẤT CẢI TIẾN** |
| P1 | Empty project registry discovery is misdiagnosed as total MCP failure | Use explicit `@shadcn`; separately verify whether project configuration should change | **ĐANG GẶP LỖI** with workaround |
| P1 | Historical superseded design documents are cited as current authority | Establish one canonical Design System specification or explicit authority index | **ĐỀ XUẤT CẢI TIẾN** |
| P1 | Generic tool defaults introduce Phosphor, dark tokens, or new visual language | State Lucide/token constraints in the task contract and reject conflicts at Phase 3 | **ĐÃ XÁC MINH** risk |
| P1 | Registry examples are mistaken for accessible, production-ready workflows | Treat examples as API/composition evidence only; validate actual interaction and business states | **ĐỀ XUẤT CẢI TIẾN** |
| P2 | Existing showcase-only components drive feature design merely because they exist | Start with the user/operational need; reuse only when semantics match | **ĐỀ XUẤT CẢI TIẾN** |
| P2 | Agents install components or dependencies during research | Make audit/design/plan phases read-only; reserve add commands for explicit implementation scope | **ĐỀ XUẤT CẢI TIẾN** |
| P2 | “Accessible by Radix” is treated as end-to-end accessibility proof | Require labels/content semantics, runtime keyboard/focus checks, and appropriate automated/manual evidence | **CHƯA XÁC MINH** |

No new dependency is justified by this governance audit. No component addition is currently required. The available tools and existing source foundation are sufficient for the requested collaboration workflow.

## 10. Final Status Summary

### ĐÃ XÁC MINH

- UI/UX Pro Max is installed, readable, and locally searchable.
- Python prerequisite is available.
- shadcn MCP is connected and can search, inspect, and return examples from explicit `@shadcn` queries.
- `components.json`, the current package baseline, 21 local UI primitives, semantic token mappings, and Lucide-only usage are present.
- The current source generally follows the desired feature/component responsibility split.

### CHƯA XÁC MINH

- Full React 19/Vite 8/Tailwind 4 runtime compatibility after a future registry change.
- Rendered accessibility, contrast, focus, screen-reader, zoom, device, and responsive behavior.
- Final Owner-approved brand values and a current canonical complete Design System specification.
- Whether project-level registry auto-discovery should be configured differently.

### ĐANG GẶP LỖI

- shadcn MCP cannot discover/list a default project registry from the current empty `registries` map. Explicit `@shadcn` calls work, so the MCP itself is not down.

### ĐỀ XUẤT CẢI TIẾN

- Adopt the five-phase collaboration workflow and its Phase 0 authority gate.
- Require explicit registry names in shadcn MCP research until configuration semantics are resolved.
- Establish a current canonical Design System authority document without changing tokens by implication.
- Add a standard conflict note to frontend plans: AFTER FOUR business rules, canonical decisions, tokens, and Lucide override tool/library defaults.
- Require evidence-based reuse and explicit authorization before any component, dependency, or configuration change.

## 11. Audit Completion

- No frontend source code was changed.
- No dependency or lockfile was changed.
- No Design System token was changed.
- No shadcn component was installed, updated, or overwritten.
- No tool configuration was changed.
- No application, build, test, database, direct Git, or mutating Git operation was run. The repository documentation verifier was attempted once; it performs a read-only `git ls-files` internally and failed on unrelated `.agents/skills/**` Markdown files that do not carry repository document-status headers.
- The only created artifact is this governance audit report.

`TOOLING_GOVERNANCE_AUDIT_COMPLETE — IMPLEMENTATION_NOT_AUTHORIZED`
