# AFTER FOUR — Identity and Authorization

**Document status:** CANONICAL

**Last reconciled:** 2026-12-16

## Identity planes

| Plane | Credential/session | Business scope | Forbidden substitution |
|---|---|---|---|
| Platform Root | PIN + TOTP; isolated Root session and Root-only WebAuthn controls | Platform governance operations | Owner or workforce session |
| Owner | Owner ID + password; Owner session and password reauthentication | one active Owner Brand Assignment | POS/workforce access |
| Workforce | Brand + account ID + password; workforce session | selected Branch membership | Owner/Root authority |

Credentials, cookies/tokens, session tables, controllers, and authorization contracts are separate. A
session from one plane is invalid in another plane.

## Root recovery

- Root PIN Reset and TOTP Recovery are distinct ceremonies.
- PIN recovery material can reset only PIN.
- The single persistent reusable TOTP Recovery Key can recover/re-enrol only TOTP.
- Recovery and protected changes revoke affected Root sessions and write audit evidence.
- Root-only WebAuthn cannot bypass the normal Root PIN/TOTP policy or authenticate ordinary accounts.

## Owner access

An Owner request succeeds only when the Owner session is valid and its `owner_brand_assignment` is
active for the resource Brand. Brand context is derived from that assignment, never selected by an
untrusted request field. Suspension denies Dashboard, Growth, and administration.

Protected Owner commands use password reauthentication bound to the current Owner session/action. This
is step-up, not mandatory MFA. Owner credentials never enter workforce Branch selection or POS
authorization.

Platform Root alone creates Owner identities and authorizes Brand assignment invitations. Existing
Owners, Manager/Staff accounts, and public clients cannot invoke that authority and do not vote on
admission. Invitation acceptance revalidates Root provenance, Brand/Owner binding, expiry, revocation,
single use, and assignment eligibility inside the assignment transaction.

`qualified-majority-v2` still governs voluntary departure, routine suspension, emergency
suspension/review, permanent removal, and restoration. New proposals cannot use action `add`.
Historical admissions keep their original proposal, decision, invitation, policy, actor, and timestamp
evidence.

## Workforce authentication and Branch selection

1. Authenticate account ID and password inside the supplied Brand login namespace.
2. Load only active/suspended memberships whose account, Branch, profile, and revision share that Brand.
3. Select a Branch through the server operation that revalidates all relationship/lifecycle facts.
4. Store trusted selected membership/Branch evidence in the server-side session.
5. Revalidate the active session and exact capability on every protected operation.

Request Brand/Branch IDs remain resource locators. They do not alter the authenticated scope.

## Runtime authorization algorithm

For a workforce operation, deny unless all are true:

1. session is active and belongs to an active workforce account;
2. selected membership belongs to that account and requested Branch;
3. account, Branch, membership, profile, and revision share one Brand;
4. Branch and membership are eligible for the operation;
5. revision is published or superseded and is the revision pinned by the membership;
6. the revision contains the exact capability code;
7. any operation-specific resource ancestry and state guards pass.

Report operations additionally enforce category, period, and Branch-scope dimensions from the pinned
revision. `all` in one dimension never expands another dimension.

## Non-authorities

The following never authorize an operation by themselves:

- Manager/Staff classification;
- Employee record or Employee Branch Assignment;
- User–Employee link;
- UI visibility;
- request actor/role/capability claims;
- Owner identity or prior Owner approval;
- audit evidence from another action;
- client-calculated Price, total, status, or ancestry.

## Lifecycle and revocation

- Workforce password change, suspension, or deactivation revokes active workforce sessions.
- Owner assignment suspension blocks Owner access without converting the identity into workforce.
- Revoked, expired, replayed, or concurrently consumed Owner assignment invitations cannot create an
  assignment.
- Membership/profile changes affect authorization through explicit lifecycle and revision rules.
- Cross-Brand assignment or membership is rejected by Application validation and composite database
  constraints.
- Unavailable or inconsistent evidence fails closed.

## Capability source

The executable catalogue lives in
`backend/app/contexts/access_control/domain/permission_catalogue.rb` and is composed from the registered
POS and Brand-operation capability value objects. Business contexts map each command or query to one
exact catalogue code. The [Permission Capability Inventory](after_four_permission_capability_inventory.md)
records every active identifier, its enforcement path, the three inactive identifiers, and historical
data treatment.

## Audit

Security and business audit records contain trusted actor/session/scope/action/correlation evidence and
safe before/after facts. They never contain plaintext credentials, recovery material, session secrets,
or client-authored authority claims.

## Historical link map

<a id="21-separation-of-concerns"></a>
<a id="31-fixed-roles-plus-capabilities"></a>
<a id="33-authorization-calculation"></a>
<a id="6-audit-event-design"></a>
<a id="7-implemented-security-trust-foundation-slice-2026-11-26"></a>
