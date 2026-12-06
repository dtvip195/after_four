# AFTER FOUR Notification Event Catalog

**Document status:** ACTIVE  
**Implementation state:** Implemented catalog; policy v1  
**Document ID:** `AF-PLATFORM-NOTIFY-CATALOG-001`  
**Date:** 2026-12-06

This catalog defines the recipient and channel policy for Platform Administration security/account events. `Email + in-app` means the same logical notification owns both channels; disabling external email does not discard the in-app record. “Exact” always means the server-selected account/invitation, never a client address.

| Source event | Recipient | Severity | Channel | Purpose |
|---|---|---:|---|---|
| `platform.brand.created` | fixed Platform Root | important | Email + in-app | confirmation of new platform directory boundary |
| `platform.owner.initial_invitation_created` | exact invited Owner; fixed Root confirmation | important | Email + in-app | purpose-bound invitation and appointment evidence |
| `owner.governance.proposal_created` | eligible Owners and affected Owner; fixed Root only when countersign is required | important/critical for removal | Email + in-app | proposal, conflict and pending-countersign awareness |
| `owner.governance.decision_recorded` | eligible Owners and affected Owner; fixed Root when countersign remains required | important/critical | Email + in-app | decision and resolution state |
| `platform.owner.governance.countersigned` | eligible Owners and affected Owner | critical | Email + in-app | independent Root decision and final state |
| approved Owner addition | exact newly invited Owner | important | Email + in-app | single-use invitation |
| `platform.owner.invitation.accepted` | exact Owner | important | Email + in-app relay | factor enrollment/account activation confirmation |
| Owner factor add/revoke, recovery complete, identity update | exact Owner | important/critical | Email + in-app relay | account-security detection |
| Owner recovery issued | exact Owner | critical | Email + in-app | single-use recovery link; prior sessions revoked |
| `owner.workforce.invitation_created` / `manager.workforce.invitation_created` | exact invitee address | important | Email + invitee history | single-use Manager/Staff invitation |
| `owner.workforce.invitation_accepted` | exact created Workforce account | important | Email + in-app relay | Manager/Staff activation confirmation |
| Workforce suspend/deactivate | exact Workforce account | important/critical | Email + in-app | access state and session revocation |
| Workforce recovery issued/completed | exact Workforce account | critical | Email + in-app/relay | recovery detection and completion |
| Root factor add/revoke, recovery-material rotation, recovery stages/cancel, session revoke | fixed Platform Root | important/critical | Email + in-app relay | Root security detection; never recovery authority |
| `platform.support.access_requested` | every active Owner of affected Brand | critical | Email + in-app | explicit Owner approval required |
| `owner.support.access_approved` / `owner.support.access_revoked` | fixed Root and every active affected Owner | critical | Email + in-app | approval/revocation evidence |
| `platform.support.access_activated` / `platform.support.access_revoked` | every active affected Owner | critical | Email + in-app | actual access-state detection |

Brand/Organization/Branch edits, routine successful sign-ins, reads and list operations remain audit-only to avoid notification fatigue. Authentication failures remain rate-limited and audited; anomaly-alert aggregation belongs to Phase 5 monitoring rather than sending one email per failed request.

## Delivery rules

1. One source event may intentionally create one notification per affected recipient; the database unique key is source event + recipient kind + recipient reference.
2. Root confirmation and ordinary-user messages may share a source event but never a recipient record or encrypted payload.
3. An invitation recipient that has not yet become an account uses the invitation UUID as its reference. It cannot read another identity's inbox.
4. Membership changes notify the affected Owner even when that change immediately removes interactive access; email remains an independent detection channel.
5. A missing ordinary Workforce email means in-app-only account notification where the workflow permits it. It never means Root fallback.
6. Bounced or complained addresses are suppressed without redirection. Operators must correct the intended account address through its authorized identity workflow before clearing suppression.
