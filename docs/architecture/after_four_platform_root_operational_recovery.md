# AFTER FOUR Platform Root Operational Recovery Architecture

**Document status:** ACTIVE  
**Implementation state:** Implemented locally; human assignment and physical drill required  
**Document ID:** `AF-PLATFORM-ROOT-OPS-001`  
**Date:** 2026-12-06  
**Authority boundary:** This document does not authorize Production activation, name custodians, or relax the two-custodian control

## 1. Purpose and trust boundary

Platform Root recovery preserves one Root identity while replacing every lost Root factor. It is an Identity Bounded Context workflow, not an Owner-governance vote and not an email-account recovery flow. Root cannot use this mechanism to become an Owner or enter ordinary business workflows.

Root authentication, bootstrap and recovery are reachable only through the same-internal-LAN HTTPS ingress defined by [ADR-0023](adr/0023-public-private-ingress-and-cafe-server-runtime.md). LAN/DNS/TLS loss is a fail-closed availability event, never grounds for a public route, VPN exception or shared business origin.

The design has three independent proof planes:

1. two active Root WebAuthn factors protect normal operation and material rotation;
2. two separately held offline recovery codes protect total-factor-loss recovery; and
3. immutable Platform Administration events plus incident evidence establish what happened without storing any code, token, credential response or session secret.

Possession of an offline code is necessary but does not establish the human custodian's identity or current authority. The incident process supplies that verification. Email is detection and coordination only; email possession never authorizes recovery.

## 2. Human roles and separation

| Role | Responsibility | Separation rule |
|---|---|---|
| Incident Commander | Opens/closes the incident, controls communication, records go/no-go and coordinates evidence | Must not handle either recovery code during command entry |
| Recovery Operator | Runs the identified release/database commands and records non-secret output | Must not receive a durable copy of either code |
| Custodian A | Holds only `offline-custodian-a`; initiates and later enters that code | Must not hold or be able to retrieve Custodian B's code |
| Custodian B | Holds only `offline-custodian-b`; independently approves and enters that code | Must not hold or be able to retrieve Custodian A's code |
| Security Observer | Verifies identity, authority, release/database, delay, factor inventory and evidence completeness | Cannot waive a failed technical control |
| Root Factor Holder | Enrolls two replacement factors and verifies post-recovery access | Must not receive both offline codes |
| Release/Database Operator | Confirms environment, immutable release and database target | No authority to edit recovery state or bypass commands |

One person may not serve as both custodians. Both codes may not be placed in one vault, shared password manager, team inbox, ticket, chat, repository, database field or document. Human role combinations not prohibited above still require the incident commander to document why the combination is safe.

## 3. Custodian eligibility and lifecycle

A custodian must be a named, currently authorized person able to:

- maintain independent offline custody and use an independently controlled device/channel;
- appear synchronously for a recovery or cancellation ceremony;
- recognize and report suspected exposure, loss, coercion or unauthorized requests;
- follow the no-copy/no-chat/no-ticket rule; and
- participate in scheduled tabletop and physical-device drills.

Custody is reviewed after personnel changes, code exposure, Root factor changes, incidents and each drill. While Root is healthy, a step-up-authenticated Root rotates both codes from Security Center. Rotation revokes both prior codes atomically, shows two replacements once, and records only labels, reason and result in audit. A custodian handover is incomplete until both new custodians acknowledge separate receipt and the security observer records the non-secret event reference.

No emergency exception reduces the quorum to one. If one custodian is unavailable after total factor loss, Root stays `recovery_locked` and the incident remains blocked until the second valid custodian is present. Operators must not edit PostgreSQL, create a second Root, reuse a consumed code, shorten the delay or substitute email access.

## 4. State and ceremony model

```text
normal Root operation
  ├─ one factor lost ──> add replacement under step-up ──> revoke lost factor
  ├─ custodian/code risk ──> rotate both offline codes under step-up
  └─ all factors lost
       └─ code A initiates ──> Root locks + all sessions/assurances revoke
            └─ distinct code B approves
                 └─ positive delay elapses
                      └─ both codes authorize one short-lived enrollment token
                           ├─ two compliant replacements ──> old factors/codes revoked; Root active
                           └─ incomplete/rejected ──> both codes cancel; partial factors revoked;
                                                       old factors restored; prior sessions stay revoked
```

The server rejects wrong, expired, replayed, consumed, same-custodian and wrong-request evidence. An incomplete enrollment never revokes the old factor set. Cancellation requires both codes even after enrollment-token expiry. If cancellation cannot be authorized, Root remains locked; fail-closed availability loss is preferred to an unauthorized Root takeover.

## 5. Communication model

The approved incident channel, the Custodian A contact channel and Custodian B contact channel must be independent. Codes are typed only into the no-echo command prompts and are never transmitted through those channels.

The fixed Root security-notification email is `dat.tlt.1208@gmail.com`. It receives Root security notices but is not a recovery proof and is not a fallback recipient for any Owner or Workforce account. If the mailbox is unavailable or suspected compromised:

1. do not delay immediate session invalidation when valid offline recovery proof exists;
2. mark email detection unavailable in the incident record;
3. use the preverified independent incident/custodian channels;
4. treat delivery receipts to the mailbox as untrusted detection evidence;
5. complete Root recovery only through the same dual-custodian flow; and
6. recover/secure the mailbox separately, rotate provider credentials where applicable, then verify notification delivery.

During provider or network outage, database recovery commands remain authoritative. Notifications persist for later delivery but never hold, approve or cancel the security transition.

## 6. Root recovery notification catalog

These events are the Phase 4 integration contract. All are delivered to the Root notification subject only; external email resolves to the fixed Root address above. In-app history remains visible after Root access is restored.

| Event | Severity | Required safe content | Never include |
|---|---|---|---|
| `platform.root.factor.added` | high | factor label, time, event reference | credential ID/public key/attestation |
| `platform.root.factor.revoked` | critical | factor label, reason, time, event reference | session or factor secret |
| `platform.root.recovery_material.rotated` | critical | reason, time, event reference, both prior labels revoked | old/new codes |
| `platform.root.recovery.initiated` | critical | request reference, availability/expiry, sessions invalidated | initiating code or digest |
| `platform.root.recovery.approved` | critical | request reference, time, distinct-custodian proof accepted | approving code or identity secret |
| `platform.root.recovery.enrollment_authorized` | critical | request reference, token expiry | enrollment token |
| `platform.root.recovery.factor_registered` | high/critical | request reference, replacement count, whether activated | credential response/public key |
| `platform.root.recovery.completed` | critical | request reference, old factors/sessions/codes invalidated | replacement codes |
| `platform.root.recovery.cancelled` | critical | request reference, reason, partial factors revoked, old factors restored | either code |

Notification creation is idempotent by immutable source-event ID and recipient subject. Provider delivery may be delayed or fail; the Identity transition and audit append remain atomic and authoritative.

## 7. Evidence package

Retain only the minimum non-secret evidence permitted by the applicable policy:

- incident reference, environment, database identity, release SHA and operator identities;
- recovery request ID, audit event IDs/correlation IDs and recorded timestamps;
- availability, expiry, approval, cancellation/completion and post-check results;
- custody acknowledgement that A and B were separate—never the codes;
- factor inventory labels and physical inventory references—not WebAuthn secrets;
- notification record IDs, provider message IDs/status and webhook event IDs—not message tokens;
- command exit/result evidence with secret-bearing lines redacted; and
- deviations, unavailable systems and explicit incident-commander decisions.

Legal/privacy retention and disposition remain gated by [AF-PRIV-003](security-reviews/af-priv-003-recovery-evidence.md). This architecture does not set a Production retention period.

## 8. Drill model and acceptance

Use an isolated database and virtual authenticators for repeatable automation. Use non-Production physical devices for the human drill. Recommended cadence is quarterly and after any custodian, Root factor, communication-channel or material change; the Owner/operator must approve the actual Production cadence.

The automated drill must prove normal sign-in/step-up, one-factor replacement, material rotation, total-factor recovery, replay/expiry denial, attacker-session invalidation, incomplete enrollment, one-custodian failure and dual-custodian cancellation. The physical drill additionally proves device provenance, custody separation, independent communications, operator handoff, positive-delay observation, mailbox-unavailable procedure and evidence redaction.

Production reliance requires a dated accepted physical drill, named role holders, current communication channels and external notification-provider evidence. Local automated success alone is not Production recovery proof.

## 9. Implementation evidence and remaining gates

- Identity Application: `Identity::Application::UseCases::PlatformRootAuthentication`.
- Identity Infrastructure: `WebauthnPlatformRootAuthentication` with PostgreSQL transactions, one Root row, recovery material/history and session invalidation.
- Presentation: token-gated `/platform/recovery`, authenticated Security Center material rotation, same-origin/CSRF controls and no-cache privileged responses.
- Control plane: interactive no-echo Rake commands with a Production confirmation guard.
- Repeatable specs: `platform_root_recovery_spec.rb` and `platform_administration_authentication_spec.rb`.

Remaining external gates are named custodians, named operators, approved independent channels, physical authenticators/inventory, accepted physical drill, qualified recovery-evidence privacy review and real provider delivery/monitoring evidence.
