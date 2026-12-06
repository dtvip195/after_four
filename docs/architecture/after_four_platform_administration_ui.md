# AFTER FOUR Platform Administration UI Specification

**Document status:** ACTIVE  
**Implementation state:** Implemented with recorded limitations  
**Document ID:** `AF-PLATFORM-ADMIN-UI-001`  
**Date:** 2026-12-06  
**Sources:** [Domain specification](after_four_platform_administration.md) · [API contract](after_four_platform_administration_api.md)

## 1. Applications and routes

The frontend has three deliberately separate entry surfaces:

- `/platform/sign-in`, `/platform/bootstrap`, `/platform/recovery`, and `/platform/*` for Platform Root;
- `/owner/sign-in`, `/owner/invitation`, `/owner/recovery`, and `/owner/*` for equal Brand Owners;
- `/workforce/invitation` and `/workforce/recovery` for Manager/Staff activation and recovery; and
- `/manager/workforce-invitations` for an authenticated Manager holding an exact-Branch invitation delegation.

Root and Owner providers keep only the non-secret CSRF value in `sessionStorage`; authenticated state is rebuilt from the corresponding server session endpoint. Host-only HttpOnly cookies remain inaccessible to React. Route guards improve navigation but do not grant authority.

## 2. Root shell

The responsive Root shell exposes Overview, Brands, Owners, Organizations, Accounts, Security, Audit, Support Access, Settings, and Operations. Desktop uses a persistent navigation rail; smaller viewports use a compact navigation control. Each section consumes the live API and supplies loading, empty, error, permission-denied, and success feedback.

Forms provide explicit labels and validation. Native semantic controls and shadcn/Radix primitives preserve keyboard behavior and visible focus. Lucide is the only icon family. Owner listings deliberately use equal visual weight and contain no primary-owner badge or sort.

Sensitive mutations first obtain an action/target-bound WebAuthn step-up and then submit the command with the matching CSRF header. Status transitions and support activation use explicit confirmation language. Audit views have no mutation controls.

## 3. Owner workspace

The Owner workspace selects only among Brands represented by the authenticated Owner's active memberships. It supports Organization and Branch creation; Owner factor add/revoke; workforce invitation, cancellation, recovery, suspension and deactivation; Manager delegation create/revoke; voluntary departure and other equal-Owner governance; and support-access approval. Brand scope is sent as a target selector and independently verified by the API.

The governance panel identifies `qualified-majority-v2`, shows the eligible-voter count, exact threshold, Root-countersign state, notice/cooling/review deadlines and recorded reasons, and enables only decisions available to the current snapshotted Owner. It distinguishes routine suspension, emergency containment, permanent removal and restoration. Approval/rejection and Root countersign require a reason. The proposer may cancel before another decision; a departing Owner may cancel throughout the 72-hour cooling-off. No visual treatment implies a primary Owner or gives Root an Owner vote.

When the current membership is the Brand's only active Owner, the workspace replaces the departure action with `Final active Owner · departure unavailable` and explains that another equal Owner must be appointed and activated first. The API independently enforces the same rule for active and closed Brands.

The workforce invitation acceptance page creates only the proposed Manager/Staff scope. The one-time delivery token is entered by the invitee and is not retained after completion.

## 4. Accessibility and responsive behavior

- navigation and form controls have accessible names;
- focus indicators remain visible;
- status is communicated in text, not color alone;
- data-heavy sections have compact mobile representations;
- destructive-looking actions are lifecycle transitions, not physical deletes; and
- error content avoids disclosing hidden identity or cross-Brand resource existence.

## 5. Verification and recorded limitations

The real-backend Playwright scenario passed with Chromium virtual internal and USB WebAuthn authenticators. It covers Root bootstrap/sign-in/recovery/factor lifecycle, two equal Owners, Brand/Organization/Branch management, Manager/Staff activation, exact-Branch delegation, workforce suspension, Owner removal with Root countersign, support/audit, session invalidation/expiry, and tablet overflow. Voluntary departure, cancellation/expiry, Owner/workforce recovery, and denial cases also have backend integration coverage.

No physical authenticator or deployed device matrix was available, so physical hardware provenance, firmware/PIN behavior, and real custody are not claimed. Resend delivery remains disabled pending separately authorized provider/DNS activation. The UI displays immediate one-time delivery values when an initiating API command returns one; delayed v2 additional-Owner invitations require the encrypted provider path after the 48-hour notice and cannot be manually recovered from the UI.
