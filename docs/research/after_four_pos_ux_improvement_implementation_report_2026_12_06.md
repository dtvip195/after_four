# AFTER FOUR — POS UX Improvement Implementation Report

**Document status:** ACTIVE

**Implementation date:** 2026-12-06 (Asia/Tokyo)

**Layer:** Frontend Presentation only

## Delivered

- Added source-owned shadcn/Radix AlertDialog and a POS confirmation composition.
- Added confirmation ceremonies for Order confirmation, exact cash receipt, reconciliation
  approval/rejection, Refund approval/execution/failure, and final Ticket completion.
- Added feature-owned, non-color-only operational status presentation and Vietnamese labels.
- Increased POS quantity controls and financial inputs/actions to operational target sizing.
- Exposed API field errors, retryability, `Retry-After`, and request IDs in command feedback.
- Added adjacent amount/digest validation with accessible descriptions.
- Added Payment activity cursor continuation with deduplication and explicit loading/error.
- Added a semantic overlay token across Dialog, Drawer, Sheet, and AlertDialog.
- Protected the Design System route and updated its showcase and authority language.
- Improved narrow dashboard layout and verified all active workspaces at phone, tablet, and
  desktop evidence widths.
- Reconciled mixed raw English/machine terminology without hiding exact technical evidence.

## Component and dependency decision

The local component inventory was reused first. shadcn MCP inspection selected the official
AlertDialog composition because it provides focus-managed, keyboard-accessible confirmation
on the existing Radix package. No npm package, UI system, global form library, query cache, or
state library was added.

Feature-owned components remain under `features/pos`; the business-agnostic primitive remains
under `components/ui`. The HTTP API stays the demonstrated integration seam.

## Business and security preservation

No confirmation grants permission, performs client settlement, or predicts a backend result.
All commands still use existing CSRF, idempotency, capability/MFA, Branch scope, version, and
lifecycle enforcement. No raw evidence digest, external reference, credential, or database
authority is added to logs or financial activity output.

## Source scope

Changes are limited to frontend routes, styles, source-owned UI/POS components and hooks,
Playwright evidence, canonical architecture/design documentation, and research reports. No
backend source, schema, migration, gem, package manifest, or production configuration changed.

