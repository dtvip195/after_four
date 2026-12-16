# AFTER FOUR Owner invitation token reissue

**Document status:** SUPERSEDED

Status: historical; Owner membership invitations and token reissue were removed on 2026-12-16.

> Current Platform Root creates Owner identities and assigns an unassigned Owner directly to one Brand.
> No compatibility endpoint or invitation token remains.

Platform Root may reissue the token for an existing Owner invitation only from Platform Administration → Owners. The action is visible only while the linked membership is `invited` and the exact invitation is `pending` and unexpired.

The operation requires an active Platform Root session plus fresh WebAuthn step-up bound to `platform.owner.invitation.reissue` and the exact invitation UUID. The confirmation identifies the exact Owner email, Brand and original expiry and requires a reason.

On success, one transaction:

- locks and revalidates the invitation and linked membership;
- replaces the SHA-256 token digest with a digest of a new `SecureRandom` token;
- increments `token_generation`, invalidating every earlier token;
- preserves the invitation UUID, membership UUID/generation and original expiry;
- changes the original unsubmitted email delivery from `pending` to terminal `superseded`, so it cannot dispatch the old token; and
- appends `platform.owner.invitation_token_reissued` with safe identity, generation, expiry, Root actor and step-up evidence metadata.

The raw replacement token exists only in the command response and the current in-memory UI notice. Copy and store it before leaving the page or changing Brand scope. Reads and audit records never return it. Email delivery is not enabled by this workflow.

The API is `POST /api/v1/platform/administration/owner-invitations/:id/token-reissue` with `brand_id`, `owner_identity_id` and `reason`. It is same-origin, CSRF-protected, rate-limited to three attempts per 15 minutes per source IP, and fails closed on missing security-store, notification-store or persistence dependencies.

Migration `20261207003000_add_owner_invitation_token_reissue` adds the positive invitation token generation and terminal `superseded` delivery status. Do not apply it or execute a real reissue without separate database and token-issuance authorization.
