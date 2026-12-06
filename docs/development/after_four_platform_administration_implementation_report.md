# AFTER FOUR Platform Administration Implementation Report

> **2026-12-06 remediation addendum:** This report is the earlier Production Readiness implementation record. Its Layered-DDD/frontend/WebAuthn debt and normal-test database assertions were superseded by the later [Architecture Debt and Governance Remediation Completion Report](after_four_platform_administration_architecture_debt_remediation_completion_report.md). That campaign implemented context-owned Application contracts, bounded synchronization hooks, the shared verifier and governance edge-case corrections. During its verification Rails automatic schema maintenance advanced the normal `after_four_test` database to `20261206154000`; therefore the current campaign outcome is `PARTIALLY_COMPLETE`, not the historical completion label below. The body is retained as evidence of the state when this report was issued.

**Document status:** ACTIVE  
**Completion status:** `COMPLETE_WITH_RECORDED_LIMITATIONS`  
**Document ID:** `AF-PLATFORM-ADMIN-IMPL-001`  
**Date:** 2026-12-06  
**Architecture:** [ADR-0020](../architecture/adr/0020-platform-administration-identity-and-governance.md) · [ADR-0021](../architecture/adr/0021-qualified-majority-owner-governance.md)

## 1. Outcome

The Owner-authorized Platform Administration workstream is complete in the repository. Root has an executable total-factor-loss recovery path and factor lifecycle; Owner identity, membership, recovery, factor, departure, and removal lifecycles are implemented; workforce provisioning, bounded Manager delegation, recovery, suspension, deactivation, invitation cancellation/expiry, and session revocation are implemented; and the real React application is connected to the real Rails/PostgreSQL paths.

The completion status is `COMPLETE_WITH_RECORDED_LIMITATIONS` because production token delivery, named human recovery custody and notification channels, physical authenticator testing, and a real Redis outage drill depend on infrastructure or people not available in this environment. The final standards review also records an internal Layered-DDD integration-seam debt described below. None is represented as completed.

## 2. Implemented capability inventory

- **Root identity and access:** singleton identity, offline one-time bootstrap, two-factor activation, WebAuthn-only sign-in, opaque sessions and CSRF, action/target-bound step-up, factor add/revoke, session inventory/revocation, and expiry enforcement.
- **Root recovery:** two independently custodied one-time offline codes, immediate recovery lock and all-session revocation, distinct second-code approval, positive delay, short-lived single-use enrollment token, two replacement factors, old-factor replacement only after policy satisfaction, recovery-material rotation, replay/expiry denial, cancellation and restoration, and secret-free audit evidence.
- **Brands and directory:** atomic Brand plus first Organization creation, canonical `Brand → Organization → Branch` scope, lifecycle status, and Root/Owner administration without physical deletes.
- **Equal Owners:** global Owner Identity separated from historical Brand memberships; initial and additional invitation; equal access; factor add/revoke; Root-issued recovery; metadata/status administration; voluntary departure; suspension/removal governance; final-active-Owner protection; and session invalidation.
- **Workforce:** exact Organization/Branch Manager or Staff invitation, acceptance, cancellation/expiry, password recovery, suspension/deactivation, effective access termination, session revocation, and exact-Branch Manager delegation that can invite Staff but never another Manager.
- **Support and audit:** Owner approval plus Root step-up activation for bounded support grants; immutable Platform events and governance decisions; and real audit views.
- **UI and browser integration:** public bootstrap/recovery/acceptance pages, protected Root and Owner consoles, protected delegated Manager page, desktop/tablet handling, and real-backend Playwright coverage with virtual WebAuthn authenticators.
- **Database security:** all new tables are classified in the production privilege manifest; `structure.sql` restores the retired v1 and approved v2 policy records and is semantically equivalent to the migration chain.

## 3. Root recovery security design

Bootstrap creates two unrelated random recovery codes, stores only digests, and shows each code once. Each code is labelled for a different offline custodian. Possession proves separate offline custody; it does not prove a person's legal identity, employment, or intent.

The first valid code opens a request, changes the existing singleton Root to `recovery_locked`, increments its security version, and revokes all sessions and assurances. A different valid code must approve the same unexpired request. Authorization requires both codes again after the configured positive delay and returns one short-lived enrollment token once. The public recovery page accepts only that token, creates no session, and must enroll two replacement credentials satisfying the normal Root factor policy, including recorded cross-platform/non-backup coverage. Only then are old factors revoked, Root reactivated, the enrollment token consumed, and both offline codes rotated.

Cancellation requires both codes. It revokes partial replacement factors, restores the old factors, clears the lock, and leaves every pre-recovery session revoked. Invalid, expired, replayed, same-code, wrong-request, or early evidence fails closed and is audited without raw secrets.

Authenticator attachment and backup flags are client/WebAuthn evidence, not cryptographic proof of a particular hardware model or physical custodian. Production procedure must therefore combine the technical controls with independent custody, notifications, incident review, and physical-key inventory.

## 4. Equal-Owner governance policy

The Owner approved `qualified-majority-v2` on 2026-12-06. New proposals use action-specific thresholds and immutable voter snapshots: two-thirds for addition; non-target simple majority for routine suspension and restoration; non-target two-thirds plus Root countersign for permanent removal; signed, cancellable 72-hour voluntary departure; and immediate temporary emergency containment after one non-target Owner plus Root security countersign, with majority ratification or automatic restoration within 72 hours. Addition, routine suspension and removal have 48-hour, 24-hour and 72-hour notices respectively. Ordinary proposals expire after seven days; silence is abstention.

All active Owners remain equal. The target is excluded from decisions about their membership. Root participates only in the exact recorded security/permanence countersign states, is not counted in thresholds, cannot appoint itself or create an additional-Owner proposal, and receives no default Brand business-data access. The final active Owner cannot depart, be suspended or be removed. Root identity locking and recovery remain available without rewriting membership.

`provisional-v1` is retired for new proposals. Existing v1 proposals, decisions and membership evidence are not migrated or reinterpreted and continue to resolve only under their snapshotted unanimous v1 rules. [ADR-0021](../architecture/adr/0021-qualified-majority-owner-governance.md) records the exact policy and rationale.

## 5. Database integration status

The five Platform Administration, lifecycle, Notifications and governance migrations are represented in the checked-in structure. The final schema was verified at `20261206154000` / 66 migrations in disposable databases. The normal development database remains at `20261204104000`; the normal test database retains the earlier local Platform-readiness head `20261206153000` / 65 migrations. Neither normal database was advanced by the governance activation.

The known historical Price-provenance gate remains untouched. Because the normal databases cannot safely traverse unrelated pending Price work without its required evidence, Platform Administration was integrated and verified through the isolated database and current `structure.sql` rather than by bypassing that safeguard.

During early foundation-phase isolation setup, `DATABASE_URL` was incorrectly assumed to select the test database even though this repository intentionally ignores it in favor of `POSTGRES_TEST_DATABASE`. The first three Platform migrations briefly reached the normal test database and were immediately rolled back before test data was created. Later local Platform-readiness work advanced that test database through Notifications. This incident, the later state, and the corrective checks are retained in the verification report.

## 6. Recorded external limitations and remaining risks

| Limitation | Current treatment |
|---|---|
| Resend credentials and sender DNS are not activated | The selected adapter, encrypted outbox, webhook verification and recipient routing are implemented and locally tested. Immediate command tokens remain available once at their creation boundary. A delayed v2 additional-Owner invitation is created by reconciliation after 48 hours and therefore requires provider activation for real delivery; no UI/API path decrypts it for manual recovery. |
| No physical authenticator available | Automated WebAuthn coverage used Chromium virtual internal and USB authenticators. Physical model, PIN/UV behavior, firmware, attestation, backup behavior, and custody were not proven. |
| No real security Redis outage environment | Unit coverage proves the dedicated security rate-limit store returns an over-limit sentinel and reports an error on connection failure; the isolated topology proves one real private Redis counter shared across runtime/authentication processes. A managed-service outage and monitoring drill remain external. |
| Production custodians and notification channels are not configured | The executable ceremony exists, but production use still requires two named custodians, separate storage, positive delay, incident notification, monitoring, and an accepted drill. |
| Governance operating evidence | `qualified-majority-v2` is approved and implemented locally, but no Production governance action or human operational drill has occurred. |
| Layered-DDD integration seam | The final two-axis review found no policy/specification gap, but found that top-level Platform/Owner composition repositories and the governance lifecycle directly coordinate several contexts' Infrastructure records behind broad repository ports. This is functional and fully tested, but it has not yet been decomposed into the context-owned Organization, Identity, Workforce and Audit Application contracts required by ADR-0011/ADR-0020. The related frontend pages also retain concentrated orchestration and the two WebAuthn adapters retain duplicated low-level helpers. These are recorded architecture/design debts, not unreported conformance. |

No production deployment or production database operation was performed. No commit, push, merge, pull, reset, clean, or branch switch was performed. Exact commands, results, Git state, and exclusions are in [AF-PLATFORM-ADMIN-VERIFY-001](after_four_platform_administration_verification.md).
