# AFTER FOUR Platform Root Bootstrap and Recovery Runbook

**Document status:** ACTIVE  
**Runbook state:** Active control-plane procedure  
**Document ID:** `AF-PLATFORM-ROOT-RUNBOOK-001`  
**Date:** 2026-12-06

The human ownership, separation, communication, evidence and drill model is canonical in [AF-PLATFORM-ROOT-OPS-001](../architecture/after_four_platform_root_operational_recovery.md). This runbook is the command procedure and must be used with that architecture.

## Safety boundary

This runbook describes implemented commands. It is not production deployment authorization. Never put a bootstrap grant, recovery code, enrollment token, WebAuthn challenge, session cookie, or credential response in source, shell history, tickets, logs, screenshots, or chat. Recovery commands read codes interactively without terminal echo; do not pass codes as environment variables or command arguments.

Production use additionally requires the exact release/database to be identified, two named custodians, independent offline storage, incident and notification channels, a positive delay, monitoring, and an accepted drill. Set `CONFIRM_PLATFORM_ROOT_RECOVERY=yes` only after that checklist is complete.

## Ceremony ownership checklist

Before bootstrap, rotation, recovery or cancellation, record the non-secret identities of the Incident Commander, Recovery Operator, Custodian A, Custodian B, Security Observer, Root Factor Holder and Release/Database Operator. Confirm:

- neither custodian can retrieve the other code and neither is using a shared vault or team account;
- the operator will not copy a code and the terminal/session is not being recorded;
- the incident channel and both custodian contact channels are current and independent;
- the fixed Root notification mailbox is `dat.tlt.1208@gmail.com`, with no substitute or cross-user fallback;
- email possession is not being treated as recovery authority;
- the database, environment and immutable release SHA are exact; and
- evidence collection excludes codes, tokens, challenges, assertions, cookies and provider credentials.

## Initial bootstrap

1. Verify the environment, database, branch/release SHA, `PLATFORM_WEBAUTHN_RP_ID`, and exact `PLATFORM_WEBAUTHN_ORIGINS`.
2. Issue the one-time grant:

   ```bash
   PLATFORM_ROOT_EMAIL=operator@example.com \
   PLATFORM_ROOT_DISPLAY_NAME="Platform Root" \
   bin/rails platform_root:issue_bootstrap
   ```

   Production also requires `CONFIRM_PLATFORM_ROOT_BOOTSTRAP=yes`.
3. Deliver the printed grant through the approved out-of-band channel. Store only the event/incident reference.
4. Open `/platform/bootstrap`, enter the grant, and register two distinct user-verifying credentials. At least one must be a non-backup-eligible cross-platform credential.
5. Activation shows two different recovery codes once. Give each labelled code to a different custodian and store it offline in separate custody. Do not copy both into one vault, envelope, person, or ticket.
6. Verify Root is active, the bootstrap grant cannot be reused, both factors are listed, sign-in and step-up work, and Root credentials do not authorize Organization/POS endpoints.

## Add or revoke a factor

- Add: sign in, open Security Center, supply a label, and complete `platform.root.factor.manage` step-up before browser registration.
- Revoke: select the active factor, record a bounded reason, and complete target-bound `platform.root.factor.revoke` step-up.
- Revocation is refused if the remaining active set would violate the two-factor/cross-platform policy. Successful revocation preserves history and revokes every Root session and assurance; sign in again with a remaining factor.
- For a suspected compromise, revoke the factor before ordinary replacement. If no trusted factor remains, use total-factor-loss recovery below.

## Rotate offline custody while Root is healthy

Use Security Center **Rotate offline recovery codes** after a custodian change, suspected code exposure or approved scheduled rotation. Enter a bounded security reason and complete `platform.root.recovery_material.rotate` step-up.

The response shows two replacement codes once. Existing codes are revoked atomically before replacements are returned. Give each labelled code to a different eligible custodian through independent in-person/out-of-band handling, record only custody acknowledgements and the audit event reference, and dismiss the on-screen codes after both acknowledgements. If the response does not contain exactly two labelled codes, stop and escalate; do not rotate again reflexively because that would invalidate any replacement already delivered.

Rotation requires a healthy authenticated Root. It is not available after all Root factors are lost. Rotate proactively when a custodian may become unavailable.

## Total-factor-loss recovery

1. Open an incident, identify the environment/database/release, freeze unrelated administrative work, and notify both custodians through independent channels.
2. Custodian A initiates. The command immediately locks Root and revokes every Root session, including a session controlled by an attacker:

   ```bash
   RECOVERY_REASON="Total loss of registered Root factors; incident INC-1234" \
   bin/rails platform_root:recovery:initiate
   ```

   Enter Custodian A's code only at the prompt. Record the returned request ID, availability time, and expiry; never the code.
3. Custodian B records the independent approval:

   ```bash
   RECOVERY_REQUEST_ID=<request-uuid> \
   bin/rails platform_root:recovery:approve
   ```

   Enter Custodian B's different code at the prompt. The initiating code is rejected here.
4. Wait until the recorded `Available at` time. Early authorization fails closed.
5. With both custodians present, authorize one short-lived enrollment token:

   ```bash
   RECOVERY_REQUEST_ID=<request-uuid> \
   bin/rails platform_root:recovery:authorize
   ```

   Enter A's and B's codes at their separate prompts. Deliver the printed token out of band; it is shown once.
6. Open `/platform/recovery` and paste the token into the form. Do not place it in the URL. Register two new distinct credentials, including cross-platform/non-backup coverage. The page creates no Root session.
7. When the second replacement satisfies policy, record the completion event. Old factors are then revoked, the token and old codes are unusable, Root becomes active, and two replacement offline codes are shown once.
8. Separate the replacement codes into the two custody locations. Sign in with a replacement factor; verify old factor denial, old session denial, step-up, new session inventory, audit completeness, and Organization/POS denial.

### When a custodian, mailbox or communication system is unavailable

- **One custodian unavailable:** do not continue authorization or cancellation. Root remains locked after initiation. Wait for the same authorized second custodian; do not substitute a person without a prior healthy-Root custody rotation.
- **One code suspected compromised while Root is healthy:** rotate both codes immediately under Root step-up, revoke suspect sessions/factors as applicable, and open an incident.
- **One code suspected compromised after recovery starts:** assume the request is hostile until independently verified. A single code cannot approve or authorize; preserve the lock and evidence.
- **Both custodians unavailable plus total factor loss:** recovery is intentionally unavailable. Do not edit the database or create another Root. Escalate as a fail-closed service continuity incident.
- **Root email unavailable/compromised:** continue only through verified offline codes and independent incident channels. The mailbox is detection, never proof. Secure it as a separate incident and verify notification delivery afterward.
- **Provider/network outage:** continue the database-backed control-plane ceremony if the incident commander confirms command access and independent communications. Record notification impairment; queued notices may deliver later but cannot authorize a transition.

## Cancel and restore a failed ceremony

If the incident is rejected, enrollment cannot be completed, a replacement factor is suspect, or the ceremony must be abandoned, both custodians cancel:

```bash
RECOVERY_REQUEST_ID=<request-uuid> \
RECOVERY_REASON="Cancel recovery; replacement device failed custody review" \
bin/rails platform_root:recovery:cancel
```

Enter both original codes. Cancellation revokes any partially enrolled replacement factor, restores the pre-recovery factors, clears the recovery lock, consumes the request, and leaves all earlier sessions revoked. Sign in again with a restored trusted factor. If both codes are unavailable or cancellation is denied, do not edit the database or create a second Root; preserve evidence and escalate the incident.

## Failure and verification rules

- A consumed, expired, wrong-request, or replayed artifact is never made reusable. Start a new controlled ceremony where policy permits.
- Do not delete the Root row, credential history, recovery rows, or audit evidence to retry.
- Audit append failure rolls back the sensitive transition.
- Security rate-limit storage failure is treated as over limit and reported; authentication/recovery fails closed.
- Offline code possession proves separate custody, not human identity. Operators must verify identity and authority through the approved incident process.
- Client-reported authenticator attachment is not hardware provenance. Maintain a separate approved physical-key inventory and execute a physical-device drill before production reliance.

## Repeatable drill

Run the automated recovery suite against a disposable PostgreSQL database:

```bash
DATABASE_URL=postgresql:///after_four_platform_recovery_drill \
RBENV_VERSION=3.4.13 rbenv exec bundle exec rspec \
  spec/domains/identity/infrastructure/platform_root_recovery_spec.rb \
  spec/requests/platform_administration_authentication_spec.rb
```

The disposable database must be created and loaded through the normal PostgreSQL structure/migration process; never point this command at a shared or Production database. Record the seed, example/failure count, database identity and release SHA.

The non-Production physical drill repeats the total-loss and cancellation paths with two real devices and two human custodians, explicitly simulates Root-email unavailability and one unavailable custodian, and verifies the evidence package in AF-PLATFORM-ROOT-OPS-001. Never accelerate the positive delay by changing Production configuration.
