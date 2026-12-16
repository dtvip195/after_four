# AFTER FOUR Platform Administration Known Limitations

> **2026-12-16 historical notice:** This register describes the pre-contraction implementation and is
> superseded by ADR-0026, ADR-0027, the current capability inventory, and the current remediation
> reports. Its Organization-anchor and admission-governance statements are not current architecture.

**Document status:** SUPERSEDED
**Register state:** Post-remediation  
**Document ID:** `AF-PLATFORM-ADMIN-LIMITS-001`  
**Date:** 2026-12-06

## Application and architecture

1. The modular monolith uses one local Active Record transaction behind the Platform transaction-boundary port. The context contracts are not a distributed transaction protocol; a future service split requires an outbox/saga and failure-recovery design.
2. Platform and Owner operation facades remain intentionally broad control-plane interfaces. Their foreign persistence coupling is removed, but further UI/use-case decomposition should follow demonstrated consumers rather than speculative layers.
3. The two main administration pages still contain dense rendering and form markup. Server synchronization, selected-scope state, stale-response handling and command lifecycle are extracted into hooks; a broad visual rewrite was deliberately excluded.
4. General mutation idempotency keys are not universal across all Platform commands. Governance decisions and active targets have database uniqueness/replay protection, and notification publication has its own idempotency semantics.
5. `brands.organization_id` remains the accepted compatibility anchor for older operational contexts. Platform Administration does not use it as an authorization source.
6. A clean randomized full-suite run exposed one order-sensitive failure in the pre-existing PostgreSQL security-provisioning example. The exact example passed immediately on its own fresh database, and the final clean 1,138-example suite passed at the recorded seed. The interaction remains test-infrastructure debt even though it did not reproduce as an application failure.

## Governance and database

1. Governance activation migration `20261206154000` is intentionally irreversible because rollback would rewrite approved policy state and historical evidence. Its down path raises `ActiveRecord::IrreversibleMigration` atomically. The preceding four Platform migrations round-trip semantically; drop/re-add changes physical PostgreSQL column ordinal positions without changing column definitions or constraints. Corrective migrations `20261206155000` (emergency-review rejection) and `20261206156000` (unaccepted-invitation revocation) both round-trip on an empty isolated schema. Rolling `20261206156000` down after expired invitation memberships exist fails closed because the earlier constraint cannot represent that preserved evidence; no destructive cleanup is authorized or performed.
2. Final-Owner departure, suspension and removal remain unavailable until another equal Owner is active. This is an approved continuity precondition, not a Root veto or another Owner vote.
3. Scheduled reconciliation is operationally required for unattended proposal and invitation expiry. Command-time reconciliation also processes the exact Brand/Owner invitation before an initial appointment or add-target conflict check, so a due invitation does not remain blocking until the next worker tick. If the worker is unavailable, no timeout becomes consent; untouched records stay fail-closed until a command or scheduled reconciliation processes them.
4. Notification delivery failure does not affect authority. It can delay human awareness, so deployed queue-age and delivery-failure alerting remain necessary.
5. The normal development database remains behind the Platform migrations because the 57 retained Price rows preserve two verified and 55 intentionally unverified creator classifications. No historical creator was fabricated or inferred.

## External and Production dependencies

1. No physical security key, authenticator firmware/PIN behavior, attestation policy or human device-custody drill was verified. Browser proof uses Chromium virtual authenticators.
2. Resend credentials, sender domain, SPF/DKIM/DMARC, webhook endpoint and real delivery are not activated. No email-provider or DNS change was performed.
3. Managed hosting, private network, TLS/WAF, managed PostgreSQL HA/PITR, KMS/secret manager, SIEM/paging, image scanning and independent penetration/privacy review remain external.
4. Named Root recovery custodians, independent channels and a human recovery exercise remain Production activation prerequisites.
5. No Production deployment, database operation, provider activation or recovery drill occurred.

## Local environment incident

During the remediation full-suite run, Rails test schema maintenance advanced the normal local `after_four_test` database from the previously recorded migration `20261206153000` to `20261206154000` (66 migration versions). No explicit normal-database migration command was issued, but the result is still a normal test-database migration and therefore does not satisfy the campaign's database guardrail. The database now contains retired `provisional-v1` and approved `qualified-majority-v2` policy rows; corrective migrations `20261206155000` and `20261206156000` were not applied there. No rollback was attempted because the activation migration is deliberately irreversible and destructive normal-database restoration requires separate authorization. The normal development and Production databases were not migrated.

The final application verification is therefore run against an explicitly named disposable database. Any decision to restore or recreate the normal test database is outside this authorization and must preserve any local evidence the Owner wishes to retain.
