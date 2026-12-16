# AFTER FOUR Platform Administration Production Readiness Program

> **2026-12-16 historical notice:** This program record predates the Brand-rooted contraction and
> ADR-0027. Its admission-voting, Organization, and execution-count claims are historical only.

**Document status:** SUPERSEDED
**Program state:** Phases 0–5 and governance activation complete locally; external activation pending  
**Document ID:** `AF-PLATFORM-PROD-READY-001`  
**Baseline date:** 2026-12-06  
**Repository:** `/Users/tad/project/after_four`  
**Branch:** `development`  
**HEAD:** `8078afaa6dc244d655d04e5bb0e6018b45aa5489`  
**Authority:** Owner-issued Platform Administration Production Readiness Program; no Production deployment or Production database authority

## 1. Verified starting state

The program starts from the completed local Platform Administration campaign rather than replacing it. The inherited worktree contains 54 unstaged tracked modifications and 112 untracked files, with no staged entries. The earlier checkpoint's 52 tracked modifications and 91 untracked files remain present. No file is assumed to belong to this program merely because it is modified or untracked; existing POS, Commercial, security-program, architecture and Platform Administration changes remain preserved parallel work.

The current local Platform Administration implementation already provides:

- one dedicated singleton Platform Root, WebAuthn bootstrap/sign-in/step-up, opaque sessions, factor lifecycle and delayed dual-custodian recovery;
- distinct global Owner Identities, historical Brand Owner Memberships, equal-Owner access and approved versioned qualified-majority governance;
- the canonical `Brand → Organization → Branch` administration hierarchy while retaining the explicitly named compatibility anchor;
- Organization-scoped Workforce identities, exact Branch Manager delegation, Staff invitation, recovery, suspension and deactivation;
- controlled support-grant evidence without a generic business-data bypass;
- immutable Platform administration events and production database privilege classification;
- real React-to-Rails integration and a passing real-PostgreSQL Playwright lifecycle; and
- PostgreSQL-specific migration, structure-load and local security-topology evidence.

The previous completion evidence is [AF-PLATFORM-ADMIN-IMPL-001](after_four_platform_administration_implementation_report.md) and [AF-PLATFORM-ADMIN-VERIFY-001](after_four_platform_administration_verification.md).

## 2. Canonical boundaries

This program preserves ADR-0011's Layered DDD dependency rule, ADR-0007's Active Job/Solid Queue plus transactional-outbox direction, ADR-0010's PostgreSQL migration/`structure.sql` contract, ADR-0013's integrated security boundaries and ADR-0020's Platform identity model.

The owning responsibilities are:

| Responsibility | Owner |
|---|---|
| Root, Owner and Workforce identity/account facts | Identity / Workforce Bounded Contexts |
| Brand, Organization and Branch directory facts | Organization Bounded Context |
| notification policy, in-app history and external delivery lifecycle | Platform Notifications Bounded Context |
| immutable security and administration evidence | Platform Administration / Audit Evidence |
| HTTP adaptation and recipient-specific notification views | Presentation |
| provider API, encrypted delivery payloads, jobs and webhook verification | Notifications Infrastructure |
| external composition between identity workflows and notifications | Application composition |

Platform Notifications may receive only server-resolved recipient evidence from an owning workflow. It does not infer a recipient from a client email, Brand compatibility anchor or unrelated identity. Platform Root delivery resolves independently to `dat.tlt.1208@gmail.com`; that fixed destination is never a fallback for another user.

## 3. Gap and risk register

| Area | Verified current state | Required program result |
|---|---|---|
| Database integration | Three Platform Administration migrations are structure-represented and isolated-database verified; normal development/test databases intentionally do not contain them | Re-audit constraints/order/locking, keep the Price gate intact, and provide release-safe migration evidence and instructions |
| Price provenance | 57 retained Price versions exist; the known actor-provenance migration blocks unsafe advancement | Preserve the two verified and 55 unverified historical states; never fabricate or bypass evidence |
| Governance | `provisional-v1` unanimity was a temporary deadlock risk | Owner approved `qualified-majority-v2`; activate it for new proposals, retain v1 evidence and resolve existing v1 proposals under v1 |
| Root recovery operations | Technical ceremony and runbook exist | Add custody eligibility, separation, unavailable/compromised-custodian, communication, drill, evidence and Root-email-loss procedures |
| Email | Action Mailer is loaded but no production delivery configuration, provider adapter, mailers or webhook receiver exists | Select a provider, implement an adapter, responsive HTML/text messages, delivery status and exact activation instructions |
| Delivery durability | Solid Queue is the default; the existing `outbox_events` relation is Preparation-specific | Add a Notifications-owned encrypted delivery outbox, idempotent scheduling, bounded retry and explicit uncertain/permanent failure states |
| Recipient routing | Invitation/recovery tokens are returned for manual delivery | Resolve Root to the fixed Root destination and all other recipients from the exact server-side account; prove no cross-recipient fallback |
| In-app notifications | No notification records, endpoints, unread state or UI exist | Implement isolated Root, Owner and Workforce notification centers with pagination, unread state and authorization |
| Provider outage | No provider exists to fail | Prove durable persistence, bounded retry, idempotent event creation, no token regeneration/duplication and recovery after a fake outage |
| Production security | Strong local security foundations exist; Production edge/IAM/secrets/monitoring remain external | Complete the application/configuration assessment and prepare executable provider-neutral controls/checklists without claiming deployment evidence |
| Backup/DR | Restore Control and local topology proofs exist; no current backup schedule, retention decision, named owners or Production restore evidence exists | Add a safe local logical-backup/restore rehearsal and an external provider runbook; leave RPO/RTO/retention and Production custody explicit |
| Monitoring/IR | Structured logs and health endpoints exist; queue/email/security alert ownership is absent | Add bounded operational signals and incident procedures; external dashboard/alert routing remains activation work |

## 4. Database baseline

- Normal development migration head: `20261204104000`.
- Normal test migration head: `20261205107000`.
- Neither normal database contains `20261206150000`, `20261206151000` or `20261206152000`.
- The normal development database retains 57 `catalog_price_versions` rows.
- The historical Price provenance guard remains a deliberate dependency barrier, not a migration defect to bypass.
- PostgreSQL 18 client tools are required for dump and restore equivalence against the local PostgreSQL 18 server.
- Destructive migration, recovery and backup tests will use explicitly named disposable databases only.

## 5. Dependency-aware execution map

```text
Phase 1: Platform/DB foundation audit
   ├── establishes migration and authorization safety
   ├── leaves the Price provenance gate intact
   └── enables Notifications schema work

Phase 2: Governance recommendation
   ├── produces proposed policy-v2 matrices and decision request
   └── activated only after the recorded 2026-12-06 Owner approval

Phase 3: Root operational recovery
   ├── completes human custody/drill architecture
   └── defines notification events consumed by Phase 4

Phase 4: Email + in-app Notifications
   ├── uses Solid Queue and a Notifications-owned encrypted delivery outbox
   ├── integrates Phase 3 security events and existing account workflows
   └── remains externally inactive without provider/DNS credentials

Phase 5: Security, infrastructure, backup and incident readiness
   ├── validates the integrated worker/provider/health/security shape
   └── produces deployment and external activation gates

Integrated scenarios consume all preceding phases.
```

Provider research runs in parallel with Phases 0–3 because it changes no repository runtime state and shortens the dependency path to Phase 4. Notification migration work remains sequenced after the Platform database audit. Final recovery readiness is revisited after notification integration because notification is detection evidence, not recovery authority.

## 6. Dependency decisions

- Keep Rails Action Mailer rather than introducing a second mail framework.
- Keep Active Job with the already accepted/default Solid Queue adapter. Sidekiq remains staged and is not activated by this program.
- Add no Redis requirement for email durability; PostgreSQL remains the durable queue/outbox authority. Use the already installed Redis client only for the demonstrated multi-process security-rate-limit seam, with fail-closed behavior and an isolated private service.
- Reuse Rails, Ruby/OpenSSL and existing pagination capabilities where they meet the requirement. A provider SDK is adopted only if official-source research shows it materially improves correctness or webhook/delivery support over a small provider adapter.
- Do not reuse Preparation's `outbox_events`: its schema, triggers and worker authority are Preparation-specific.

## 7. External dependencies and approval gates

The repository can implement and locally verify provider adapters, signed or credential-verified webhooks, templates, delivery state, fake outage behavior, UI, backup rehearsal and configuration validation. The following remain external:

- provider account, verified sender/domain, DNS, API/webhook credentials and real delivery tests;
- production/staging hosting, edge/TLS, firewall, IAM, secret manager and monitoring destinations;
- named recovery custodians, independent communication channels and physical authenticator drill;
- named release, database, backup, restore, security and incident owners;
- approved backup retention, RPO and RTO; and
- separately authorized external Production activation and operating evidence for the approved governance policy.

The program continued through every independent implementation and test. Its final status cannot be `COMPLETE_AND_PRODUCTION_VERIFIED` without real external evidence. The recorded 2026-12-06 Owner decision makes policy v2 authoritative for new proposals; it does not authorize Production deployment.

## 8. Phase status

| Phase | Status | Evidence / remaining boundary |
|---|---|---|
| 0 — Discovery and baseline | `COMPLETE` | This report records the verified starting state, risks, ownership and dependency map |
| 1 — Platform/DB readiness | `COMPLETE_LOCAL_WITH_UPSTREAM_PRICE_GATE` | [AF-PLATFORM-DB-READY-001](after_four_platform_administration_database_readiness.md); isolated schema, lifecycle and privilege checks pass; normal development remains unchanged and normal test remains at its pre-governance Notifications head |
| 2 — Governance finalization | `APPROVED_AND_IMPLEMENTED_LOCALLY` | [`qualified-majority-v2`](../architecture/adr/0021-qualified-majority-owner-governance.md) is authoritative for new proposals; v1 is retired but preserved for existing evidence |
| 3 — Root operational recovery | `COMPLETE_LOCAL — HUMAN_ASSIGNMENT_AND_PHYSICAL_DRILL_REQUIRED` | [AF-PLATFORM-ROOT-OPS-001](../architecture/after_four_platform_root_operational_recovery.md); healthy-Root custody rotation, fail-closed loss cases, communication/evidence model and repeatable automated drill are implemented; named custodians/channels and a physical drill remain external |
| 4 — Email and Notifications | `COMPLETE_LOCAL — PROVIDER/DNS ACTIVATION PENDING` | Resend adapter, encrypted PostgreSQL outbox, exact recipient resolution, signed/replay-safe webhooks, bounce/complaint suppression, operational metrics and isolated Root/Owner/Workforce inboxes are implemented; real account/domain delivery remains external |
| 5 — Security/infrastructure/DR | `COMPLETE_LOCAL — EXTERNAL CONTROL VERIFICATION PENDING` | Application/security scans, hardened disposable deployment topology, shared fail-closed security Redis, logical backup/restore, incident/DR/deployment runbooks and integrated regression/browser evidence pass; no Production infrastructure was accessed |

## 9. Program result

All authorized policy behavior and executable local verification are complete. The final local result and the remaining Layered-DDD composition debt are recorded in [AF-PLATFORM-PROD-VERIFY-001](after_four_cross_workstream_integration_verification.md) and [AF-PLATFORM-PROD-COMPLETE-001](after_four_platform_administration_production_readiness_completion_report.md).

The outcome is `COMPLETE_WITH_EXTERNAL_ACTIVATION_PENDING`. `qualified-majority-v2` is approved and implemented for new proposals; `provisional-v1` remains only as immutable history and the resolver for existing v1 proposals. Provider/DNS, managed infrastructure, named human recovery custody, physical drills and Production deployment remain external activation gates.
