# AFTER FOUR Platform Administration API

**Document status:** ACTIVE  
**Contract state:** Implemented  
**Document ID:** `AF-PLATFORM-ADMIN-API-001`  
**Date:** 2026-12-07  
**Authority:** [AF-PLATFORM-ADMIN-001](after_four_platform_administration.md) · [ADR-0020](adr/0020-platform-administration-identity-and-governance.md) · [ADR-0021](adr/0021-qualified-majority-owner-governance.md)

## 1. Trust boundaries

Root, Owner, and Organization User authentication are separate cookie and CSRF channels. A valid Organization User session never satisfies a Root or Owner endpoint. Root and Owner cookies contain opaque session material; persisted verifiers are one-way digests. Unsafe requests require same-origin validation and the matching CSRF header. Root commands listed as sensitive also require an unconsumed WebAuthn step-up assurance bound to session, action code, and target.

Root endpoints use `/api/v1/platform`; Owner endpoints use `/api/v1/owner`; workforce invitation acceptance uses `/api/v1/workforce-invitations`. All access scope is reconstructed server-side. Client-supplied Brand, Organization, or Branch IDs only select a target and never grant authority.

## 2. Authentication contracts

| Method and path | Purpose | Public exposure rule |
|---|---|---|
| `POST /api/v1/platform/root/bootstrap/status` | Hydrate persisted Root factor count and next enrollment ordinal | Valid current bootstrap grant; no ceremony or state mutation; rate-limited |
| `POST /api/v1/platform/root/bootstrap/options` | Begin one-time Root factor enrollment | Requires a valid short-lived offline-issued bootstrap grant |
| `POST /api/v1/platform/root/bootstrap/verification` | Verify a Root factor registration | Challenge-bound; activation requires the factor policy |
| `POST /api/v1/platform/root/bootstrap/existing-credential/options` | Begin pending-Root assertion with an existing active credential | Valid resume grant; Development single-factor policy only; allow-list restricted |
| `POST /api/v1/platform/root/bootstrap/existing-credential/verification` | Verify pending-Root assertion and activate through the selected policy | Token/Root/purpose/generation/policy/challenge bound; creates recovery material but no session |
| `POST /api/v1/platform/root/authentication/options` | Begin Root WebAuthn authentication | Generic failure; rate-limited |
| `POST /api/v1/platform/root/authentication/verification` | Verify assertion and issue Root session | Exact RP/origin, UV required, ceremony single-use |
| `GET/DELETE /api/v1/platform/root/session` | Inspect or revoke current Root session | Root cookie channel only |
| `POST /api/v1/platform/root/step-up/options` | Begin action-bound reauthentication | Active Root session and CSRF |
| `POST /api/v1/platform/root/step-up/verification` | Create five-minute assurance | Exact action and target binding |
| `POST /api/v1/platform/root/factors/options` | Begin additional-factor enrollment | Active Root session, CSRF, fresh assurance |
| `POST /api/v1/platform/root/factors/verification` | Register additional Root factor | Challenge single-use |
| `DELETE /api/v1/platform/root/factors/{id}` | Revoke one Root factor | Target-bound step-up; remaining set must satisfy policy; all sessions revoked |
| `POST /api/v1/platform/root/recovery/options` | Begin replacement-factor enrollment | Short-lived token from delayed dual-custodian control-plane authorization |
| `POST /api/v1/platform/root/recovery/verification` | Register a replacement factor | Root remains locked until the complete two-factor policy is satisfied |
| `POST /api/v1/owner/invitation/options` | Begin Owner invitation acceptance | Valid digest-stored, pending, unexpired invitation |
| `POST /api/v1/platform/administration/owner-invitations/:id/token-reissue` | Rotate an existing pending Owner invitation token | Active Root session, fresh `platform.owner.invitation.reissue` step-up bound to the invitation UUID, exact Brand/Owner association, invited membership, unexpired invitation and unsubmitted pending email delivery |
| `POST /api/v1/owner/invitation/verification` | Register Owner credential and activate membership | Invitation and ceremony single-use |
| `POST /api/v1/owner/authentication/options` | Begin Owner WebAuthn authentication | Generic failure; rate-limited |
| `POST /api/v1/owner/authentication/verification` | Verify assertion and issue Owner session | Exact RP/origin and UV required |
| `GET/DELETE /api/v1/owner/session` | Inspect or revoke current Owner session | Owner cookie channel only |
| `POST /api/v1/owner/step-up/options` and `/verification` | Begin/complete Owner action-bound reauthentication | Active Owner session and CSRF |
| `POST /api/v1/owner/factors/options` and `/verification` | Add an Owner factor | Fresh Owner step-up and single-use ceremony |
| `DELETE /api/v1/owner/factors/{id}` | Revoke an Owner factor | Target-bound step-up; at least one factor remains; all sessions revoked |
| `POST /api/v1/owner/recovery/options` and `/verification` | Replace all Owner factors | Short-lived Root-issued token; memberships remain unchanged |

An expired bootstrap for an existing `pending_bootstrap` singleton is continued only through the non-Production `platform_root:resume_bootstrap` control-plane task after separate Owner authorization. The resumed grant is bound to the existing Root, `bootstrap_resume` purpose and a monotonically increasing generation. Issuance invalidates outstanding bootstrap ceremonies; subsequent status/options/verification requests accept only the current token binding. The status response derives `factor_count`, `next_factor_ordinal` and policy satisfaction from persisted active credentials, so a browser refresh cannot reset the enrollment ordinal. Resume issuance never creates a second Root, Root session, recovery material, or credential.

The separate `root-webauthn-dev-single-factor-v1` exception is documented only in the Development runbook. Runtime selection requires an explicit flag plus exact `development`/`after_four_development` process and database facts; invalid selection prevents boot. Canonical `root-webauthn-v1` and ADR-0020 are unchanged.

## 3. Root Administration resources

| Area | Routes | Sensitive action code |
|---|---|---|
| Overview | `GET /platform/administration/overview` | — |
| Brands | `GET/POST /platform/administration/brands`; `GET/PATCH /brands/{id}`; `POST /brands/{id}/status` | `platform.brand.create`, `.update`, `.status` |
| Owners | `GET /platform/administration/owners`; `POST /brands/{brand_id}/initial-owner-invitations`; `POST /owner-governance-proposals/{id}/decision` | `platform.owner.invite`, `.governance.countersign` |
| Organizations | `GET/POST /platform/administration/organizations`; `POST /organizations/{id}/status` | `platform.organization.create`, `.status` |
| Branches | `GET/POST /platform/administration/branches`; `POST /branches/{id}/status` | `platform.branch.create`, `.status` |
| Accounts | `GET /platform/administration/accounts`; `PATCH /owners/{id}`; `POST /owners/{id}/recovery` | `platform.owner.identity.manage`, `.recovery.issue` |
| Security | `GET /platform/administration/security`; `DELETE /security/sessions/{id}`; Root factor routes above | `platform.root.session.revoke`, `.factor.manage`, `.factor.revoke` |
| Audit | `GET /platform/administration/audit-events` | — |
| Support | `GET/POST /platform/administration/support-access`; `POST /support-access/{id}/activation`; `DELETE /support-access/{id}` | `.request`, `.activate`, `.revoke` |
| Settings/operations | `GET /platform/administration/settings`; `GET /platform/administration/operations` | — |

Root list/read responses expose platform directory, identity, governance, session, and administrative audit metadata only. There is no Root Order, Payment, Customer, margin, or employee-sensitive business-data endpoint.

## 4. Equal Owner Administration resources

Every endpoint requires an active Owner session and an active membership for the selected Brand. Repository queries constrain Brand before Organization or Branch lookup.

| Method and path | Behavior |
|---|---|
| `GET /owner/administration/dashboard` | Memberships and scoped counts |
| `GET/POST /owner/administration/organizations` | List/create Organizations for an owned Brand |
| `GET/POST /owner/administration/branches` | List/create Branches for an owned Brand/Organization |
| `GET /owner/administration/workforce` | Scoped Users, roles, and invitations |
| `POST /owner/administration/workforce-invitations` | Create Manager or Staff invitation |
| `DELETE /owner/administration/workforce-invitations/{id}` | Cancel a pending invitation while preserving history |
| `POST /owner/administration/workforce/{id}/status` | Suspend or deactivate exact scoped workforce access and sessions |
| `POST /owner/administration/workforce/{id}/recovery` | Revoke sessions and issue one-time password recovery |
| `POST /owner/administration/workforce-delegations` | Grant exact-Branch Staff-invitation authority to one active Manager |
| `DELETE /owner/administration/workforce-delegations/{id}` | Revoke delegated invitation authority immediately |
| `GET/POST /owner/administration/governance-proposals` | List/create equal-Owner proposals |
| `POST /owner/administration/governance-proposals/{id}/decisions` | Eligible non-target Owner approve/reject |
| `POST /owner/administration/governance-proposals/{id}/cancellation` | Proposer cancels before another decision; voluntary departure remains cancellable throughout its cooling-off period |
| `GET /owner/administration/support-access` | List own-Brand support grants |
| `POST /owner/administration/support-access/{id}/approval` | Approve requested grant |
| `DELETE /owner/administration/support-access/{id}` | Revoke a grant |
| `POST /workforce-invitations/acceptance` | Consume invitation and create exact User/Employee/Role/Branch assignment |
| `POST /workforce-recoveries` | Consume one-time recovery token and replace the password |
| `POST /manager/workforce-invitations` | Active Manager creates Staff invitation in the delegation's exact Branch scope |

### 4.1 Governance state contract

New proposals use the approved `qualified-majority-v2` policy and expose their immutable eligible-membership snapshot, threshold, decision rule, policy version, proposer, target, reason, notice/review/expiry times, execution revalidation, decision evidence and notification references. Additions require two-thirds of all active Owners and 48-hour notice. Routine suspension and restoration require a non-target simple majority; suspension has 24-hour notice. Removal requires a non-target two-thirds majority, Root countersign and 72-hour notice. Signed voluntary departure has a cancellable 72-hour cooling-off and no other vote. Emergency suspension requires one non-target Owner and Root security countersign, then auto-restores unless a non-target majority ratifies within 72 hours.

If a departure would remove the final active Owner, proposal creation returns HTTP 409 with `final_owner_continuity_required` and creates no proposal or decision. The response directs the Owner to appoint and activate another equal Owner first. The rule is the same for closed Brands and does not create an Owner vote or Root veto.

Root may decide only proposals in `awaiting_root`, only when that proposal requires the recorded countersign, and only with action/target-bound step-up. Root is never included in an Owner threshold and cannot create an additional-Owner proposal. Existing `provisional-v1` proposals retain their original policy snapshot and unanimous resolver.

## 5. Response and failure contract

Success returns `{ "data": ... }`; collection metadata is returned under `meta` where applicable. Authentication, authorization, scope, validation, conflict, and step-up failures use stable codes: `authentication_required`, `authorization_denied`, `not_found`, `invalid_input`, `conflict`, `final_owner_continuity_required`, and `step_up_required`. Public authentication and invitation endpoints do not disclose identity existence. Raw tokens, cookie secrets, challenges, WebAuthn payloads, and passwords are never returned except for the deliberately one-time bootstrap or invitation delivery value at the authorized creation boundary.

## 6. External delivery limitation

The repository contains the selected Resend adapter, encrypted delivery outbox, signed-webhook verification and exact-recipient routing, but provider credentials and sender DNS remain disabled until separately authorized Production activation. Immediate bootstrap, initial-invitation, workforce-invitation and recovery commands expose a one-time delivery value only at their authorized creation boundary; raw values are not persisted. A v2 additional-Owner invitation is created only after its 48-hour notice, by background reconciliation, so its secret is available only in the encrypted delivery outbox and requires an activated provider for real recipient delivery. See [AF-PLATFORM-ADMIN-IMPL-001](../development/after_four_platform_administration_implementation_report.md).
