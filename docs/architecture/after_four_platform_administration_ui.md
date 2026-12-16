# AFTER FOUR — Platform Administration UI

**Document status:** ACTIVE

**Last reconciled:** 2026-12-16

## Separate applications

- `/platform/*`: Root sign-in/bootstrap/recovery and platform administration.
- `/owner/*`: Owner sign-in, Dashboard, Brand administration, permissions, Growth, notifications.
- `/sign-in`, `/workforce/*`, and operational routes: Manager/Staff authentication and POS.

Each provider rebuilds authentication from its own server session. Route guards improve navigation but
never grant authority.

## Root workspace

The Root shell exposes Overview, Brands, Owners, Accounts, Security, Audit, Support Access, Settings, and
Operations. It has no Organization navigation and no POS controls. Brand and Owner are created
independently; Brand Detail can assign an unassigned Owner.

Root recovery presents separate PIN Reset and TOTP Recovery paths. Root-only WebAuthn migration/security
controls do not appear in Owner or workforce interfaces.

## Owner workspace

The Owner shell derives one Brand from the active assignment. `/owner/dashboard` is the landing page and
links to Brand Administration, Permission Settings, and Growth. It shows real Branch, workforce,
membership, profile, and unassigned-account summaries without Root controls.

Owners administer Branch/workforce/Permission Profile configuration. Operational controls are absent;
the UI explains that POS execution requires a separate workforce account, selected Branch membership,
and exact capability.

## Interaction requirements

All forms have labels, validation, keyboard access, visible focus, loading/empty/error/success states,
and explicit confirmation for destructive lifecycle changes. Lucide is the single icon family. Desktop,
tablet, and phone layouts must not overflow or hide the primary action.
