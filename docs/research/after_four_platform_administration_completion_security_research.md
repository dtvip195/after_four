# AFTER FOUR Platform Administration Completion Security Research

**Document status:** ACTIVE  
**Research state:** P0 completion input  
**Document ID:** `AF-PLATFORM-ADMIN-COMPLETION-SECURITY-001`  
**Research date:** 2026-12-06  
**Repository baseline:** `8078afaa6dc244d655d04e5bb0e6018b45aa5489` on `development`, including the current uncommitted Platform Administration implementation  
**Scope:** Platform Root total-factor-loss recovery, WebAuthn factor lifecycle, ceremony and session security, and invitation delivery

## Purpose and authority boundary

This note evaluates the current Platform Administration implementation against primary standards, framework documentation, provider documentation, and repository source. It recommends the remaining security controls but does not authorize production provisioning, choose a mail vendor, or modify production code.

The dependency baseline and broader authentication choices remain in [Platform Root Authentication Dependency Research](after_four_platform_root_authentication_dependency_research.md). This completion note focuses on implementation-specific gaps found after that research.

## Executive result

The Root session and WebAuthn foundation is directionally sound: exact-origin configuration, user verification, opaque server-side sessions, idle and absolute expiry, credential-bound assertions, persisted step-up assurances, and one-time recovery material are present. The following are production-blocking gaps:

| Priority | Gap | Required result |
|---|---|---|
| P0 | Total-factor-loss recovery exists only as schema and a design-only runbook | Implement an isolated, delayed, dual-control state machine; keep Root locked until replacement factors satisfy policy |
| P0 | Step-up options do not persist `target_id`; verification accepts a new client-supplied target | Bind the exact action and target to the ceremony before issuing its challenge |
| P0 | Failed WebAuthn verification rolls back without consuming or counting the ceremony | Make the first server verification attempt terminal, or persist a strictly bounded attempt result independently of the verification transaction |
| P0 | Factor removal/revocation and revoke-all sessions are absent | Add policy-preserving credential revocation, session/assurance invalidation, and security-version rotation |
| P0 | The activation policy treats client-supplied `authenticator_attachment` as hardware-key evidence | Either describe it accurately as non-backup cross-platform evidence or implement an attestation/AAGUID trust policy |
| P0 | Invitation secrets are returned to UI; there is no mail delivery implementation or approved provider | Add an invitation-delivery boundary, safe secret handling, delivery observability, and an explicitly selected provider |
| P1 | Authentication failure, expiry, replay, counter anomaly, and notification events are incomplete | Add security audit coverage, alerting, cleanup, and an exercised operational runbook |

## Verified repository state

### Root authentication and sessions

The current adapter, [WebauthnPlatformRootAuthentication](../../backend/app/contexts/identity/infrastructure/adapters/webauthn_platform_root_authentication.rb), uses `webauthn` 3.5.2 and requires user verification for registration and assertions. It creates:

- a 30-minute bootstrap grant whose 32-byte random value is stored only as a SHA-256 digest;
- five-minute registration, authentication, step-up, and factor-registration ceremonies;
- opaque sessions with independent 32-byte cookie and CSRF secrets, digest-only storage, a 15-minute idle limit, and an eight-hour absolute limit; and
- five-minute, session- and action-scoped step-up assurances.

The session record's `security_version` is compared with the singleton Root identity on every authenticated request, so incrementing the Root version is a usable immediate revoke-all primitive. The console currently exposes selected-session revocation, not revoke-all. NIST distinguishes inactivity and overall timeouts, and requires the relying party to enforce them rather than relying on client behavior ([NIST SP 800-63B, Session Management](https://pages.nist.gov/800-63-4/sp800-63b/session/)). OWASP likewise requires server-side invalidation on logout and reauthentication after risk events ([OWASP Session Management Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Session_Management_Cheat_Sheet.html)).

### WebAuthn credentials and ceremonies

The schema in [CreatePlatformAdministrationFoundation](../../backend/db/migrate/20261206150000_create_platform_administration_foundation.rb) records public key, sign count, attachment, transports, backup flags, last use, and revocation fields. It also records ceremony purpose, session, action, challenge, policy version, expiry, consumption, and outcome.

Two implementation details need correction:

1. `step_up_options` returns the caller's `target_id` but the ceremony does not store it. `step_up_verify` accepts a fresh `target_id` and writes the assurance against that value. A valid assertion obtained for one target can therefore be submitted for another target under the same action code.
2. `consume_ceremony` only locks and finds an unconsumed row. `consumed_at` is written after successful cryptographic verification. A verification exception rolls back the transaction and leaves the ceremony reusable until expiry. The IP-only Rails rate limit reduces volume but is not a per-ceremony replay boundary.

The factor policy in [PlatformRootFactorPolicy](../../backend/app/contexts/identity/domain/policies/platform_root_factor_policy.rb) requires two active credentials and one credential reported as `cross-platform` and not backup-eligible. `backup_eligible` is signed authenticator data; `authenticator_attachment` is supplied by the browser request and currently passed separately by the client. It is not device provenance. WebAuthn states that self or no attestation provides no provenance on which a relying party can base a trust decision; trusted attestation requires validation against policy and trust anchors ([W3C WebAuthn Level 3, attestation](https://www.w3.org/TR/webauthn-3/#sctn-attestation)).

### Recovery

Bootstrap activation creates one 24-byte URL-safe recovery secret and stores only its SHA-256 digest. Its 192 bits of generated entropy exceed NIST's 64-bit minimum for a saved recovery code. NIST also requires saved codes to be hashed, throttled, invalidated after use, and used only once ([NIST SP 800-63B, Authenticator Event Management](https://pages.nist.gov/800-63-4/sp800-63b/events/)).

The database has recovery-material, request, and approval tables, including an availability delay and one enrollment-token slot. There are no corresponding persistence models, application use cases, controllers, routes, or operator commands. The [bootstrap and recovery runbook](../development/after_four_platform_root_bootstrap_and_recovery.md) correctly labels emergency recovery “design only” and non-executable.

The approval schema identifies a custodian only by a free-form label and an approval-reference digest. A unique `(request, custodian_label)` constraint prevents duplicate labels but does not prove two distinct people, devices, credentials, or authorities. It is not sufficient evidence for a two-person rule.

### Invitation delivery

The repository has Rails Action Mailer loaded and locked at Rails 8.1.4.1, and Solid Queue is configured. It has no application mailer, invitation mailer/templates, production `action_mailer` delivery configuration, mail-provider dependency, mail environment variables, delivery-event model, or provider webhook. The only sender setting is Devise's development-safe default, `no-reply@invalid.after-four.local`.

Initial Owner and workforce invitations generate high-entropy, digest-stored, expiring tokens, but [the administration workflow](../../backend/app/contexts/platform/administration/application/workflows/administration_workflow.rb) returns the raw `delivery_token`, and the current Owner administration UI displays it. This is a development/manual handoff, not completed production delivery. No mail provider or mail infrastructure is approved in the repository.

## P0 total-factor-loss recovery design

### State machine

Implement recovery inside Identity as an Application workflow using the existing Platform persistence records. Keep provider, notification, and custody mechanisms behind Infrastructure ports. Recommended transitions are:

`active → recovery_locked → pending → approved → ready → enrolling → completed → active`

`pending|approved|ready → denied|cancelled`

Every transition must lock the singleton Root and recovery request, validate the expected prior state, append audit evidence in the same transaction, and be safe under duplicate commands.

1. **Open through an isolated control plane.** No public “forgot Root” endpoint. Record an incident/correlation reference and reason. Atomically set `recovery_locked`, increment `security_version`, revoke all sessions and assurances, and invalidate all outstanding WebAuthn and bootstrap ceremonies.
2. **Prove saved-code possession once.** Compare its digest in constant time under a row lock. Consume it atomically on the first accepted recovery submission. Rate-limit by request/material as well as network source. Do not let this code alone unlock Root.
3. **Obtain two independent authenticated approvals.** Add an explicit custodian registry containing stable custodian IDs and approved authentication/public-key or externally verified approval-channel references. Each approval must bind request ID, decision, policy version, expiry, and incident reference. A denial terminates the request.
4. **Enforce a positive delay.** `available_at` must be server-set and non-bypassable. Notify every independently pre-verified channel when recovery opens, each approval arrives, the delay completes, replacement begins, and recovery completes. Notification is detection, not recovery authority.
5. **Mint one narrow enrollment grant.** Only after the saved code, two valid approvals, and delay are satisfied, store a digest of a new 32-byte, short-lived, single-use token. It authorizes only recovery registration, never a Platform session or administrative action.
6. **Replace factors while locked.** Revoke all old credentials without deleting history. Register new credentials using recovery-specific ceremonies. Keep Root locked until the full, versioned factor policy is satisfied and each new factor has been confirmed by an assertion.
7. **Finish atomically.** Consume the enrollment grant, rotate the saved recovery material, invalidate all outstanding artifacts again, increment `security_version`, activate Root, and emit independent notifications. Require a normal WebAuthn sign-in; do not auto-create a session from recovery.

For an account treated as AAL2, NIST recovery requires two different recovery methods, or a recovery code plus a still-bound single-factor authenticator, or repeated identity proofing. AFTER FOUR's saved code plus operational approvals may be intentionally stricter, but it must not be described as NIST AAL2 recovery unless the custodian mechanisms are shown to be independent authenticated recovery methods under that model ([NIST SP 800-63B, Account Recovery](https://pages.nist.gov/800-63-4/sp800-63b/events/#account-recovery)).

### Schema completion

Add or constrain the existing records so they carry:

- stable `recovery_custodian_id` rather than label-only authority;
- `policy_version`, required approval count, request expiry, approval expiry, incident reference, and optimistic/row-lock version;
- exactly one nonterminal recovery request for the singleton Root;
- timestamps for code verification, lock, readiness, enrollment start, denial, and completion;
- enrollment-grant purpose and use timestamp; and
- explicit terminal-state consistency checks.

Do not store raw recovery, approval, or enrollment secrets in events, jobs, request logs, or support tools.

## P0 WebAuthn lifecycle and revocation

### Binding and addition

NIST requires records of authenticator lifecycle events, authentication at the appropriate assurance level before adding a factor, and an independent notification when a new authenticator is bound. It also recommends at least two separate means of authentication ([NIST SP 800-63B, Authenticator Binding](https://pages.nist.gov/800-63-4/sp800-63b/events/#authenticator-binding)). Keep the existing fresh `platform.root.factor.manage` step-up, then:

- bind the registration ceremony to session, Root, action, policy version, and intended factor-management operation;
- exclude every previously registered credential ID, including revoked rows; a revoked credential must never be silently reactivated;
- write binding source, safe device label, backup flags, AAGUID/attestation result when available, and lifecycle timestamps;
- send an independent security notification; and
- require a confirming assertion before the new credential can satisfy activation/recovery policy.

### Revocation

Add a step-up-protected revoke command that locks Root and credential, records reason/actor/time, and never deletes or reuses the row. It must reject revocation that would violate the minimum factor policy unless the account is already in the isolated recovery workflow.

On revocation:

- revoke sessions authenticated with that credential;
- invalidate assurances created by it and outstanding factor-management ceremonies;
- increment Root `security_version` and revoke all sessions when compromise, theft, cloning suspicion, or uncertain scope is selected;
- audit and notify independently; and
- recalculate policy using server-trusted evidence.

WebAuthn Level 3's `signalUnknownCredential()` and `signalAllAcceptedCredentials()` may help authenticators synchronize removed credentials, but these are optional client UX signals, not server revocation. Call them only after authenticated server state changes; use the complete current credential list for `signalAllAcceptedCredentials()` because omission can hide a legitimate credential ([W3C WebAuthn Level 3, reporting credential status](https://www.w3.org/TR/webauthn-3/#sctn-reporting-credential-status)).

### Hardware-key claim and counter anomalies

Choose one explicit policy:

- **Recommended near-term:** name the requirement “non-backup-eligible cross-platform credential,” validate the attachment value against an allowlist, and document that it is not proof of a particular hardware device.
- **Higher-assurance alternative:** request attestation, store AAGUID and attestation result, operate a reviewed trust-anchor/metadata policy, define supported key models and replacement procedures, and accept the added privacy and operational burden.

Do not infer compromise solely from a signature-counter regression. W3C calls it a signal, not proof, because authenticators may have no counter, malfunction, or be used concurrently. Persist and audit the anomaly, apply versioned risk policy, and allow an operator to revoke when appropriate ([W3C WebAuthn Level 3, signature counters](https://www.w3.org/TR/webauthn-3/#sctn-sign-counter)).

## P0 ceremony, replay, expiry, and session controls

1. Persist `target_id` (or a canonical target digest) in the ceremony before options are returned. Verification must derive the assurance target from that row, never a new request parameter.
2. Make the first server-side verification submission terminal. A robust pattern is an outer transaction/attempt record that atomically marks `verification_started_at` or increments `attempt_count` before cryptographic verification, with success/failure finalized separately. Do not allow transaction rollback to restore retryability.
3. Add per-ceremony and per-Root throttles in addition to IP throttles. Preserve the current fail-closed security rate-limit store and verify trusted-proxy configuration so `remote_ip` cannot be spoofed.
4. Record generic failure outcomes and reason classes without credentials, challenges, secrets, or personal authenticator data. Replayed, expired, wrong-purpose, wrong-session, wrong-target, unknown-credential, UV failure, signature failure, and counter anomaly need distinct internal audit categories but one safe external response.
5. Invalidate all outstanding ceremonies and assurances on factor revocation, session revocation, Root suspension/recovery, and security-policy version change.
6. Retain audit evidence but purge expired ceremony challenge material and expired assurances on a defined schedule.
7. Add revoke-all to Security Center using a Root version bump plus explicit session timestamps/reasons. Require action-bound step-up, except recovery/compromise handling where the isolated control plane owns the transition.

## Invitation email delivery decision

### Application boundary and secret handling

Use an Application port such as `InvitationDelivery` owned by the inviting workflow, with an Action Mailer/provider adapter in Infrastructure. Mail delivery is not a Domain rule. Commit invitation issuance and an outbox/delivery intent atomically, then deliver asynchronously. Rails supports `deliver_later` through Active Job, but production still needs a configured delivery method and a running queue worker ([Rails Action Mailer Basics](https://guides.rubyonrails.org/action_mailer_basics.html)).

The database currently stores only a digest, so a later job cannot reconstruct the raw token. Do not put the raw token in ordinary job arguments, logs, or audit metadata. Use a narrowly readable, encrypted outbox payload with short retention and managed-key rotation, or deliver after commit through an equivalently protected secret handoff. Delete the encrypted payload after terminal delivery or expiry.

For each attempt, store invitation ID, provider message ID, attempt number, queued/sent/delivered/bounced/complained state, timestamps, and a safe failure class. Provider callbacks must be authenticated, idempotent, and informational: a delivery event never accepts an invitation or grants authority. Revoke/resend must create a new token generation and permanently invalidate the old token.

Prefer an acceptance URL that keeps the secret out of the HTTP request path and referrer, such as a URL fragment read by the first-party frontend and POSTed in the body. The acceptance page needs `Referrer-Policy: no-referrer`, `Cache-Control: no-store`, no third-party content, exact-origin enforcement, generic errors, and IP-plus-invitation throttling. OWASP requires reset-style tokens to be random, sufficiently long, securely stored, single-use, expiring, and protected against automated submissions ([OWASP Forgot Password Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Forgot_Password_Cheat_Sheet.html)).

### Provider options

No provider is currently approved. Select one only after sender-domain ownership, DNS changes, data-processing terms/location, credential custody, budget, monitoring ownership, webhook authentication, retention, and bounce/complaint handling are approved.

| Option | Integration choice | Strengths | Operational limitations |
|---|---|---|---|
| Postmark | Action Mailer SMTP adds no gem; the official `postmark-rails` gem is available if API/message features justify it | Rails-specific official library, transactional streams, delivery/bounce/complaint webhooks, provider message IDs | Postmark documents that webhooks are not HMAC-signed; protect callbacks with HTTP Basic authentication, IP allowlisting, payload validation, replay/idempotency controls, and a dedicated secret. SMTP must use TLS. ([Postmark official libraries](https://postmarkapp.com/developer/integration/official-libraries), [SMTP](https://postmarkapp.com/developer/user-guide/send-email-with-smtp), [webhooks](https://postmarkapp.com/developer/api/webhooks-api)) |
| Amazon SES | Action Mailer SMTP needs no gem; use `aws-sdk-sesv2` only if API-specific features are selected | Fits an approved AWS operating model, TLS SMTP, verified identities, DKIM, regional controls | New accounts are region-specific and sandboxed; production access, IAM/SMTP credential rotation, DNS identity/DKIM, quotas, and bounce/complaint event plumbing must be operated. No AWS deployment baseline is approved in this repository. ([SES SMTP](https://docs.aws.amazon.com/ses/latest/dg/send-email-smtp.html), [production access](https://docs.aws.amazon.com/ses/latest/dg/request-production-access.html), [DKIM](https://docs.aws.amazon.com/ses/latest/dg/send-email-authentication-dkim.html)) |

**Recommendation:** keep the application provider-neutral and use Rails Action Mailer. Postmark is the simplest default candidate for a small transactional invitation stream; SES is preferable only if AFTER FOUR explicitly adopts AWS operations and owns the extra IAM, regional, and event-delivery work. Do not add a provider gem until that operational decision is approved. SMTP is adequate for sending, but provider APIs can justify a gem when message IDs, templates, or richer delivery metadata materially reduce custom integration.

## Operational completion gates

Before production activation, require evidence that:

- two independently stored Root credentials are enrolled and the policy wording matches the evidence actually verified;
- factor add, revoke, lost-key, suspected-clone, revoke-one, and revoke-all paths have passed concurrent and replay tests;
- step-up cannot change target between option and verification, and failed/expired ceremonies cannot be reused;
- total-factor-loss recovery has named distinct custodians, independent authentication, positive delay, multiple notification channels, managed secret custody, cancellation/denial, and a successful full drill;
- no raw bootstrap, recovery, session, WebAuthn challenge/response, approval, or invitation secret appears in logs, jobs, telemetry, UI history, tickets, or audit metadata;
- the selected mail provider is production-enabled, the sender domain is authenticated, workers are running, callbacks are authenticated and idempotent, and bounce/complaint alerts have an owner;
- invitation resend invalidates the old token and acceptance remains generic, rate-limited, single-use, and expiry-enforced; and
- failure-path audit events and security alerts are observed end to end.

Until these gates pass, keep the runbook's current statement: emergency recovery is non-executable and production recovery is blocked.
