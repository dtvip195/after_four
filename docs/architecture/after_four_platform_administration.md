# AFTER FOUR Platform Administration

**Document status:** ACTIVE  
**Specification state:** Canonical implementation specification  
**Document ID:** `AF-PLATFORM-ADMIN-001`  
**Date:** 2026-12-06  
**Authorization:** Owner-authorized Platform Administration workstream  
**Architecture:** [ADR-0020](adr/0020-platform-administration-identity-and-governance.md)

**Companion contracts:** [API](after_four_platform_administration_api.md) · [UI](after_four_platform_administration_ui.md) · [Bootstrap/recovery runbook](../development/after_four_platform_root_bootstrap_and_recovery.md) · [Verification](../development/after_four_platform_administration_verification.md) · [Implementation report](../development/after_four_platform_administration_implementation_report.md)

## 1. Scope and domain overview

Platform Administration manages platform identities, Brands, Brand Owner Memberships, the `Brand → Organization → Branch` directory, privileged invitations, governance, security, immutable platform audit evidence, and controlled support access. It does not own Orders, Payments, Customers, Catalog commercial data, employee-sensitive business data, or Brand operating decisions.

The Platform Administration module presents one operation-oriented Application interface. Presentation adapts HTTP to that interface. Composition coordinates Organization, Identity, Workforce, Platform Audit and Notification Application contracts; it does not manipulate another context's persistence records. Domain rules remain in their owning contexts, and Infrastructure adapters implement inward-owned ports for Active Record, PostgreSQL constraints, WebAuthn verification, and Redis-backed throttling. The exact dependency remediation is recorded in the [architecture debt investigation](../development/after_four_platform_administration_architecture_debt_investigation.md).

## 2. Identity separation

| Identity | Scope | May hold | Must never imply |
|---|---|---|---|
| Platform Root | Global platform | Root WebAuthn factors, Root sessions, platform step-up | Brand ownership or business-data access |
| Owner Identity | Global person | Memberships in multiple Brands, Owner WebAuthn factors and sessions | Root authority or Organization employment |
| Organization User | One Organization | Manager/Staff Role Assignments and sessions | Brand ownership or work eligibility |
| Employee | One Organization | Workforce employment and Branch Assignments | Authentication or authorization |

Platform Root receives a distinct trusted Platform context containing only Root identity, Root session, assurance, and policy-version evidence. Existing `Identity::Application::Contracts::TrustedAuthorizationContext` remains Organization-scoped and cannot be constructed from a Root or Owner session.

## 3. Directory and data model

- A Brand is the platform business identity and may contain multiple Organizations.
- An Organization belongs to exactly one Brand at a time.
- A Branch belongs to exactly one Organization and therefore exactly one Brand.
- Brand, Organization, and Branch lifecycle status is `active`, `suspended`, or `closed`.
- Closing is a controlled lifecycle transition; ordinary Platform interfaces provide no physical delete.
- Existing `brands.organization_id` is retained as a compatibility anchor only. New Platform logic uses `organizations.brand_id` and `branches.organization_id`.
- A Brand is initially created with one Organization so the canonical hierarchy and the compatibility anchor can be established atomically with deferred foreign keys.

Important relationships:

```text
Platform Root (exactly one)

Owner Identity ──< Brand Owner Membership >── Brand ──< Organization ──< Branch
                                             │
                                             ├──< Owner Invitation
                                             ├──< Membership Proposal ──< Decision
                                             └──< Controlled Support Grant

Organization ──< User ──< Role Assignment
Organization ──< Employee ──< Employee Branch Assignment
```

## 4. Equal Owner governance

Every active Brand Owner Membership grants the same Brand-level permission set. There is no primary/secondary/co-owner field, creator advantage, seniority, weighted vote, or hidden tie-break.

Membership lifecycle states are `invited`, `active`, `suspended`, `departed`, and `revoked`. Terminal history is never rewritten as active. A later reappointment creates a new membership generation linked to the earlier membership and new governance evidence.

### 4.1 Approved governance policy v2

The Owner approved `qualified-majority-v2` on 2026-12-06. [ADR-0021](adr/0021-qualified-majority-owner-governance.md) is authoritative for the complete policy.

| Operation | Approval rule |
|---|---|
| Initial Owner appointment | Root creates one single-use 72-hour invitation only for a Brand with no invited, active, or suspended membership |
| Add Owner | Two-thirds of all active Owners; a sole Owner may add the second; 48-hour notice; Root notification only |
| Voluntary departure | Target's signed request, no other vote or Root veto; cancellable 72-hour cooling-off; final active Owner denied |
| Routine suspension | Simple majority of active non-target Owners; 24-hour notice; all target sessions revoked on execution |
| Emergency suspension | One non-target Owner plus Root security countersign applies immediate temporary containment; non-target majority must ratify within 72 hours or membership auto-restores |
| Remove Owner | Two-thirds of active non-target Owners plus Root permanence/security countersign; 72-hour notice |
| Restore suspension | Simple majority of active non-target Owners; Root countersigns only when Root countersigned the suspension; no artificial delay |

Ordinary proposals expire after seven days. Silence is abstention, not approval. Every proposal snapshots the policy version, eligible memberships, threshold, timing, reason, proposer, target, and correlation ID. Decisions are append-only, unique per proposal/actor, and retain exact identity, membership, authentication-session, assurance, reason, and time evidence. The affected Owner cannot vote on their own membership. Execution row-locks and revalidates the snapshot, target lifecycle, Brand state, identity eligibility, conflicts, and final-Owner continuity. Delayed actions and emergency reviews are reconciled every minute and fail closed if reconciliation is unavailable.

`provisional-v1` is retired for new proposals. Existing v1 proposals and decisions remain linked to their immutable v1 policy and resolve only under unanimous v1 rules; no migration fabricates or reinterprets their approvals.

The final active Owner's departure request is rejected before proposal creation, including for a closed Brand. This is a continuity eligibility check, not an Owner vote or Root veto. The UI marks departure unavailable and the API returns `final_owner_continuity_required`; the Owner must first appoint and activate another equal Owner. Eligible non-final departure remains a signed self-request and executes at the exact cooling-off deadline after revalidation.

## 5. Permission matrix

| Capability | Root | Active Brand Owner | Manager | Staff |
|---|---:|---:|---:|---:|
| Create Brand and first Organization | Yes, step-up | No | No | No |
| Manage platform Brand metadata/status | Yes, step-up for status | No | No | No |
| View Brand Owner history | Yes | Own Brands | No | No |
| Initial Owner appointment | Yes, step-up | No | No | No |
| Propose additional Owner | No | Own Brand | No | No |
| Decide Owner proposal | Countersign where required | Eligible equal Owners | No | No |
| Manage Organizations/Branches | Platform metadata only | Own Brands | Explicit delegated scope | No |
| Invite Manager/Staff | No business impersonation | Own Brands | Explicit delegated scope | No |
| Suspend/revoke workforce access | Platform security intervention only | Own Brands | Explicit delegated scope | No |
| Read Platform audit | Yes | Own-Brand administrative subset | No | No |
| Read Brand business data | No by default | Only through separate business capabilities | Explicit scope | Explicit scope |
| Activate support grant | Yes, step-up and Owner approval | Approve own Brand | No | No |

## 6. Root security architecture

Root uses WebAuthn-only authentication with `userVerification: required`. Bootstrap and recovery require exact configured RP ID and allowed origin arrays. Challenges are random, short-lived, purpose-bound, atomically single-use, and never logged. Credential private keys and biometric data never reach AFTER FOUR.

Activation requires at least two registered credentials, including at least one non-backup-eligible cross-platform credential recorded as hardware-key coverage. Root sessions use an opaque UUID plus random secret, one-way server verifiers, separate CSRF secret, a 15-minute idle timeout, and an 8-hour absolute timeout. Sensitive operations require a fresh five-minute WebAuthn assurance bound to the exact session and action code.

Root may list/revoke sessions and add or revoke factors in the implemented console. Revocation is target-bound, preserves credential history, refuses a remaining set that violates the Root factor policy, and invalidates every Root session and assurance. Total-factor-loss recovery is executable through a dual-custodian control-plane ceremony and a token-gated browser enrollment path; it never creates a second Root identity.

Rails 8.1 native `rate_limit` protects bootstrap, authentication, step-up, invitation acceptance, and recovery. Deployed multi-process environments must configure a dedicated Redis security store or namespace. Cache unavailability fails closed for Root authentication and recovery.

## 7. Bootstrap and recovery

The database migration creates no Root, credential, password, or active bootstrap path. A control-plane command creates the pending singleton Root and prints one short-lived bootstrap grant once; only its digest is stored. Browser enrollment is exact-origin, grant-bound, and can register only WebAuthn factors. The grant becomes unusable after activation.

Normal factor replacement requires an existing Root factor and step-up. Activation creates two independently labelled offline recovery codes. Total-factor-loss recovery requires the first code to lock Root and open a request, the different second code to approve it, both codes again after a positive delay to authorize one short-lived enrollment token, and two policy-compliant replacement factors. Old factors are revoked only after successful replacement; both codes rotate. Cancellation requires both codes, revokes partial replacements, restores old factors, and leaves all old sessions revoked. Production execution still requires named custodians, notification channels, custody procedures, and a physical-device drill.

See [Root bootstrap and recovery runbook](../development/after_four_platform_root_bootstrap_and_recovery.md).

## 8. Owner, Manager, and Staff workflows

Owner invitations are single-use, digest-stored, expiring, and Brand-scoped. Acceptance registers an Owner WebAuthn credential and activates only the membership named by the invitation. An Owner Identity may accept memberships in multiple Brands without gaining any unlisted Brand.

A lost initial-invitation token can be reissued without replacing the invitation, identity or membership. The operation requires an exact-invitation Root step-up, rotates the digest and positive token generation under row locks, retains the original expiry, makes the previous pending email terminal and non-dispatchable, and records immutable safe audit evidence. Only the command response may contain the new raw token.

Manager/Staff invitations are Organization- and Branch-scoped. Acceptance creates or activates only the Organization User and exact Role Assignment proposed by the invitation. A Manager may invite Staff only when an explicit delegated capability and Branch scope are present. Workforce Branch Assignment and Identity Role Assignment remain separate facts; both are required where existing authorization policy requires both.

The implemented Owner workflow supports addition, voluntary departure and cancellation, routine/emergency suspension, restoration, permanent removal, metadata/status administration, WebAuthn factor lifecycle, and Root-issued account recovery without changing Brand memberships. Suspension, removal, departure, factor revocation, identity suspension/revocation, and recovery issuance invalidate affected sessions while retaining history. Emergency review expiry restores only the membership; previously revoked sessions remain revoked.

Workforce invitation and activation, invitation cancellation/expiry, password recovery, suspension/deactivation, permission termination, and session revocation are implemented. An Owner may grant a Manager an expiring delegation bound to exactly one Organization and Branch. Only that live Manager may use it, and only for a Staff invitation in the same scope; it cannot authorize another Manager or broaden scope through the Brand.

## 9. Controlled Support Access

A support request records Brand, business justification, requested data classes, requested operations, start/expiry, and read-only/read-write mode. Read-only is the default. Activation requires an active Brand Owner approval, Root step-up, a bounded duration, and an allowlisted scope. Revocation is immediate and auditable.

The grant is authorization evidence, not a generic bypass. A business context must implement an explicit support-access consumer before Root can read that data. No such consumer may accept an unscoped grant or omit access audit.

## 10. Audit event catalog

Platform events are immutable through ordinary application and database runtime paths. Each event contains actor type/reference, action, target, outcome, occurred time, correlation/request reference, policy version, and allowlisted safe metadata.

Required families include:

- `platform.root.bootstrap.*`, `platform.root.authentication.*`, `platform.root.factor.*`;
- `platform.root.session.*`, `platform.root.step_up.*`, `platform.root.recovery.*`;
- `platform.brand.created|updated|status_changed`;
- `platform.organization.created|updated|status_changed`;
- `platform.branch.created|updated|status_changed`;
- `platform.owner.invitation.*`, `platform.owner.membership.*`, `platform.owner.proposal.*`;
- `platform.workforce.invitation.*`, `platform.workforce.access.*`;
- `platform.support_access.*`; and
- `platform.authorization.denied`, `platform.rate_limit.denied`, `platform.security_policy.changed`.

Raw cookies, ceremony challenges, bootstrap/invitation/recovery tokens, WebAuthn payloads, passwords, customer data, payment data, and unrestricted request bodies are prohibited metadata.

## 11. Root Admin experience

The responsive `/platform` application has Overview, Brands, Owners, Organizations, Accounts, Security, Audit, Support Access, Settings, and Operations areas. Every view uses real Platform Administration endpoints and provides loading, empty, error, denied, and success states. Tables have accessible names, filters, keyboard focus, and mobile alternatives. Sensitive actions use confirmation dialogs and require a fresh step-up challenge.

No Root route is rendered solely because its URL is known. The frontend uses a distinct Root session provider and cookie/CSRF channel; the backend verifies every request independently.

## 12. Contract and error rules

Platform endpoints live under `/api/v1/platform`. Successful responses use the canonical `{data, meta}` envelope. Errors use the existing canonical error envelope and do not reveal whether Root, an Owner Identity, invitation, credential, or recovery artifact exists.

State-changing commands require same-origin validation, the correct CSRF token, authenticated context, exact capability, target scope, and step-up when registered for the operation. Proposal/decision uniqueness, row locking, lifecycle guards, and notification idempotency prevent duplicate authority effects. General command-level idempotency keys remain a recorded Platform Administration limitation outside this governance activation.

## 13. Verification and completion evidence

Executed evidence and explicit exclusions are recorded in [AF-PLATFORM-ADMIN-VERIFY-001](../development/after_four_platform_administration_verification.md). Real-backend browser coverage passed with Chromium virtual authenticators. Physical-authenticator and deployed-infrastructure drills remain explicit external limitations.

The final implementation report records exact commands, database and Git state, unresolved external production inputs, and one of the authorized completion statuses. No UI screenshot or mocked response is completion evidence.

