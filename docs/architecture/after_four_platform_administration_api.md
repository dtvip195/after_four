# AFTER FOUR — Platform Administration API

**Document status:** ACTIVE

**Last reconciled:** 2026-12-16

The executable route authority is `backend/config/routes.rb`. This companion lists stable Platform and
Owner families.

## Trust channels

Root, Owner, and workforce use separate sessions and CSRF channels. All unsafe browser commands require
same-origin validation and the matching CSRF token. Protected Root/Owner commands additionally use their
own step-up contract where configured.

## Root authentication and recovery

- `/api/v1/platform/root/bootstrap/*`
- `/api/v1/platform/root/authentication/verification`
- `/api/v1/platform/root/session`
- `/api/v1/platform/root/recovery/pin-reset*`
- `/api/v1/platform/root/recovery/totp*`
- `/api/v1/platform/root/step-up/*`
- `/api/v1/platform/root/migration/webauthn/*`

PIN-reset material is rejected by TOTP recovery and vice versa.

## Platform administration

- `/api/v1/platform/administration/overview`
- `/api/v1/platform/administration/brands*`
- `/api/v1/platform/administration/owners*`
- `/api/v1/platform/administration/security`
- `/api/v1/platform/administration/audit-events`
- `/api/v1/platform/administration/support-access*`
- `/api/v1/platform/administration/settings`
- `/api/v1/platform/administration/operations`

Owner creation and Brand creation are independent. Root alone issues and revokes assignment
invitations for an eligible unassigned Owner and any eligible Brand; existing Owners do not vote on
admission. Acceptance attaches the Owner to at most one Brand. Owner lifecycle-governance routes remain
for non-admission actions; there are no Organization compatibility routes.

## Owner administration

- `/api/v1/owner/authentication/verification`, `/owner/session`, `/owner/step-up/*`
- `/api/v1/owner/dashboard`
- `/api/v1/owner/brand/branches*`, `/owner/brand/accounts*`
- `/api/v1/owner/settings/permissions/*`
- `/api/v1/owner/administration/branch-onboarding*`, `/workforce*`, `/growth-overview`
- `/api/v1/owner/administration/bank-beneficiary-configurations*`, `/support-access*`

The Owner Brand comes from the active assignment. Client IDs locate resources but cannot change scope.

## Error and secrecy rules

Authentication/recovery failures disclose no credential existence or secret material. Raw bootstrap or
recovery secrets appear only in their one-time issuance response. Reads and audit events never return
passwords, PINs, TOTP seeds, recovery keys, session verifiers, CSRF values, or provider secrets.
