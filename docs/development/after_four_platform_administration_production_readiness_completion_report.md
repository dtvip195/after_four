# AFTER FOUR Platform Administration Production Readiness Completion Report

> **2026-12-06 remediation addendum:** A later architecture-debt/governance-edge campaign supersedes the architecture-debt limitation recorded in this report. During that campaign, Rails test schema maintenance advanced the normal local test database to `20261206154000`; the development database remained unchanged. See [the remediation completion report](after_four_platform_administration_architecture_debt_remediation_completion_report.md) for current evidence and guardrail status. The body below remains the original Production Readiness Program record.

**Document status:** ACTIVE  
**Overall outcome:** `COMPLETE_WITH_EXTERNAL_ACTIVATION_PENDING`  
**Document ID:** `AF-PLATFORM-PROD-COMPLETE-001`  
**Date:** 2026-12-06  
**Repository:** `/Users/tad/project/after_four`  
**Git:** branch `development`; HEAD `8078afaa6dc244d655d04e5bb0e6018b45aa5489`; staged files `0`

## 1. Executive summary

All independently executable repository work in the authorized program is implemented and locally verified. The result adds a stable database/release foundation, the approved `qualified-majority-v2` governance policy, operational Root recovery controls, production-oriented email and isolated in-app notifications, hardened local deployment evidence, security assessment, backup/restore rehearsal, incident/DR/deployment runbooks and integrated regression/browser proof.

The outcome is not Production-verified. The Owner approved `qualified-majority-v2` on 2026-12-06 and its repository activation is complete. Real Resend/DNS activation, managed Production infrastructure, named human custodians and physical drills still require external authority. The final standards review also records an internal ADR-0011/ADR-0020 composition-contract debt; policy/specification review found no missing or incorrect behavior.

## 2. Workstream status

| Workstream | Status | Evidence |
|---|---|---|
| Platform Administration/database | Complete locally, upstream Price gate preserved | [database readiness](after_four_platform_administration_database_readiness.md) |
| Owner governance | Approved and implemented locally; Production operating evidence pending | [ADR-0021](../architecture/adr/0021-qualified-majority-owner-governance.md), [research](../research/after_four_owner_governance_policy_research.md) |
| Root operational recovery | Technical/operational design and automated drills complete; human activation pending | [architecture](../architecture/after_four_platform_root_operational_recovery.md), [runbook](after_four_platform_root_bootstrap_and_recovery.md) |
| Email and notifications | Complete locally; external provider/DNS activation pending | [architecture](../architecture/after_four_email_delivery_architecture.md), [catalog](../architecture/after_four_notification_event_catalog.md), [routing](../architecture/after_four_notification_recipient_routing_policy.md), [activation](after_four_production_email_activation_runbook.md) |
| Security/infrastructure/DR | Local assessment, topology proof and restore rehearsal complete; managed controls pending | [security](../architecture/after_four_production_security_assessment.md), [infrastructure](../architecture/after_four_production_infrastructure_architecture.md), [DR](after_four_backup_disaster_recovery_runbook.md), [incident response](after_four_security_incident_response_runbook.md), [deployment](after_four_production_deployment_checklist.md) |
| Cross-workstream integration | Complete subject to the gates above | [verification](after_four_cross_workstream_integration_verification.md) |

## 3. Technical decisions and architecture

- Platform Notifications is a Layered-DDD bounded context. PostgreSQL owns notification history, the encrypted delivery outbox, attempts, webhook replay evidence and suppressions.
- Solid Queue remains the accepted job system. Redis was not introduced for email or queue durability.
- Resend is the selected provider behind an adapter; the maintained `resend ~> 1.19` constraint resolves to 1.22.0.
- One isolated Redis 8.10.4 service is justified only for shared security-rate-limit counters. It is private, authenticated, non-authoritative, non-persistent and fail-closed; the existing `redis 6.1.1` client is reused.
- Root/Owner/Workforce inbox endpoints and React centers remain identity-specific. Cross-context notification publication uses explicit Application contracts/composition rather than direct Infrastructure coupling.
- File-backed secrets cover database, Rails, notification encryption/digest, provider and security Redis credentials. Production configuration fails closed when required values are absent.

## 4. Database and migration status

The Platform, notification and governance migrations are represented in `structure.sql` and pass isolated PostgreSQL 18 migration, structure, privilege and restore tests. The normal development database was not advanced. The normal test database retains its earlier local Platform-readiness head `20261206153000`; governance migration `20261206154000` was not applied to it. The 57 development Price rows and their two verified/55 unverified provenance states remain intact; no fabricated actor or bypass was introduced.

Latest disposable equivalence: migration `20261206154000`, 66 migrations, 94 tables and 1,620 constraints. Historical-state equivalence: 34 migrations, 46 tables, 655 constraints and 57 Price rows. Detailed commands/checksums are in the DR and database-readiness reports.

## 5. Governance decision and activation

The Owner approved `qualified-majority-v2`, which uses action-specific thresholds, excludes affected members where conflicts exist, permits voluntary departure without hostage veto, adds bounded notice/review paths, protects the final Owner and limits Root to security/permanence countersign rather than Brand ownership. New proposals use v2. `provisional-v1` is retired and preserved only for existing v1 evidence and resolution.

## 6. Root recovery readiness

The technical ceremony covers distinct custodians, delay, expiry, replay, cancellation, interruption, session/factor invalidation, replacement factor policy, material rotation, audit evidence and notification detection. The runbook defines eligibility, separation, independent channels, unavailable/compromised-custodian handling, Root-email-loss response and drills. Production still needs named custodians/channels and a controlled physical-device exercise; email is never a recovery factor.

## 7. Email, routing and notifications

Root events always resolve to `dat.tlt.1208@gmail.com`. Every non-Root event resolves from the exact intended server-side identity/account, with no Root fallback. The implementation includes responsive escaped HTML, plain text, time-limited workflow links, encrypted payload/address storage, idempotent scheduling, bounded retry, uncertain/permanent outcomes, signed raw-body webhook verification, replay resistance, bounce/complaint suppression and safe health metrics.

Real network delivery remains disabled. The activation runbook covers provider account, SPF/DKIM/DMARC, sender verification, credentials, webhook, exact-recipient canaries, monitoring, outage and rollback.

## 8. Security, infrastructure and DR

The local production proof builds the actual production image, provisions least-privilege PostgreSQL roles, migrates/restores control schema, boots separate runtime/authentication/worker services, validates a shared security Redis counter and inspects user/rootfs/capability/network/port/secret boundaries. It publishes only a loopback edge endpoint and cleans all proof containers/volumes.

Brakeman, Bundler Audit, npm audit, RuboCop, Packwerk and Zeitwerk are clean. The logical backup/restore rehearsal is successful. Cloud IAM, KMS, TLS/WAF, managed database/HA/PITR, SIEM/paging, image scanning and independent penetration/privacy review remain external controls.

## 9. Test evidence

- Rails: **1,099 examples, 0 failures**, seed `56953`; **89.88% line**, **65.46% branch**.
- Browser: **1 Playwright test, 0 failures, 22.2 seconds** (21.2-second scenario), real React/Rails/PostgreSQL lifecycle.
- Frontend: typecheck, lint and production build pass; npm audit reports 0 vulnerabilities.
- Deployment topology: pass, including migration/runtime/authentication identities, exact secret mounts, unpublished database/Redis and shared security counter.
- Static/security: RuboCop 1,066/0; Packwerk 1,054/0/0 stale; Zeitwerk pass; Brakeman 0 warnings; Bundler Audit 0 vulnerabilities.

## 10. External activation requirements and limitations

1. Assign Root recovery custodians, independent channels and named incident/release/database/backup owners; run physical drills.
2. Provision managed hosting, TLS/WAF/private networks, PostgreSQL/HA/PITR, audited secret manager, security Redis, logs/metrics/paging and backup retention/RPO/RTO.
3. Provision Resend and DNS, complete privacy/deliverability review, then execute the disabled-by-default email activation canaries.
4. Run independent penetration/privacy review and an authorized staging release rehearsal, including a governance operating drill.
5. Obtain explicit Production deployment/migration authorization before any Production action.
6. Decompose the broad cross-context composition repositories/governance lifecycle into context-owned Organization, Identity, Workforce and Audit Application contracts, then split concentrated frontend orchestration and consolidate duplicated WebAuthn Infrastructure helpers where the demonstrated seams warrant it.

## 11. Worktree preservation and file inventory

The inherited dirty worktree was preserved. No file was staged, committed, pushed, merged, pulled, reset, cleaned or discarded. Git records 67 tracked worktree modifications and 187 individual untracked files at final inventory time. Because the baseline was already dirty and uncommitted, Git cannot prove author-level ownership for overlapping paths. The conservative ownership label is therefore: **shared preserved worktree** for all pre-existing/overlapping paths, and **Production Readiness Program** only for clearly new program documents/notification/topology files. No exclusive ownership is claimed where the path was shared.

### 11.1 Tracked modified files (67)

```text
M  GLOSSARY.md
M  backend/.env.example
M  backend/Dockerfile.production
M  backend/Gemfile
M  backend/Gemfile.lock
M  backend/app/contexts/identity/infrastructure/persistence/role_assignment_record.rb
M  backend/app/contexts/identity/infrastructure/persistence/user_employee_link_record.rb
M  backend/app/contexts/organization/domain/entities/branch.rb
M  backend/app/contexts/organization/domain/entities/brand.rb
M  backend/app/contexts/organization/domain/entities/organization.rb
M  backend/app/contexts/organization/infrastructure/persistence/branch_record.rb
M  backend/app/contexts/organization/infrastructure/persistence/brand_record.rb
M  backend/app/contexts/organization/infrastructure/persistence/organization_record.rb
M  backend/app/contexts/platform/audit_evidence/infrastructure/structure_sql_security_supplement.rb
M  backend/app/contexts/platform/database_security/infrastructure/provisioner.rb
M  backend/app/contexts/platform/database_security/infrastructure/verifier.rb
M  backend/app/contexts/platform/package.yml
M  backend/bin/container-entrypoint
M  backend/compose.production-proof.yml
M  backend/config/application.rb
M  backend/config/environments/production.rb
M  backend/config/production-proof-nginx.conf
M  backend/config/recurring.yml
M  backend/config/routes.rb
M  backend/db/structure.sql
M  backend/script/verify_deployment_topology
M  backend/spec/architecture/i1_dependency_spec.rb
M  backend/spec/deployment/container_entrypoint_spec.rb
M  backend/spec/deployment/deployment_topology_spec.rb
M  backend/spec/domains/catalog/infrastructure/persistence/active_record_commercial_terms_reader_spec.rb
M  backend/spec/domains/orders/infrastructure/transactions/create_draft_concurrency_spec.rb
M  backend/spec/domains/organization/infrastructure/persistence/reference_foundation_spec.rb
M  backend/spec/domains/platform/pagination/infrastructure/active_record_page_reader_spec.rb
M  backend/spec/domains/workforce/infrastructure/employee_persistence_spec.rb
M  backend/spec/domains/workforce/infrastructure/workforce_administration_persistence_spec.rb
M  backend/spec/factories/reference_foundation.rb
M  backend/spec/integration/audited_catalog_administration_spec.rb
M  backend/spec/integration/audited_employee_creation_spec.rb
M  backend/spec/integration/catalog_concurrency_spec.rb
M  backend/spec/integration/catalog_isolation_spec.rb
M  backend/spec/integration/catalog_price_publication_concurrency_spec.rb
M  backend/spec/integration/catalog_schema_equivalence_spec.rb
M  backend/spec/integration/identity_authorization_schema_spec.rb
M  backend/spec/integration/organization_audit_access_spec.rb
M  backend/spec/integration/postgresql_security_provisioning_spec.rb
M  backend/spec/integration/preparation_execution_concurrency_spec.rb
M  backend/spec/integration/reference_foundation_schema_spec.rb
M  backend/spec/integration/restore_classes_acceptance_spec.rb
M  backend/spec/integration/unified_restore_classes_acceptance_spec.rb
M  backend/spec/requests/catalog_administration_spec.rb
M  backend/spec/requests/pos_order_operations_spec.rb
M  backend/spec/requests/pos_order_reads_spec.rb
M  backend/spec/requests/pos_order_reads_staff_spec.rb
M  backend/spec/requests/pos_payment_operations_spec.rb
M  backend/spec/support/disposable_migration_database.rb
M  backend/spec/support/ordering_application_test_support.rb
M  docs/architecture/after_four_api_contract.md
M  docs/architecture/after_four_architecture_and_adr_index.md
M  docs/architecture/after_four_business_domain_model.md
M  docs/architecture/after_four_core_platform_dependencies.md
M  docs/architecture/after_four_data_dictionary.md
M  docs/architecture/after_four_erd.md
M  docs/architecture/after_four_owner_decision_baseline.md
M  frontend/package-lock.json
M  frontend/src/App.tsx
M  frontend/src/app/navigation/navigation-config.ts
M  frontend/src/main.tsx
```

### 11.2 Untracked files (183)

```text
?? backend/app/composition/brand_owner_administration_repository.rb
?? backend/app/composition/delegated_workforce_invitation_provisioning.rb
?? backend/app/composition/owner_administration_composition.rb
?? backend/app/composition/owner_identity_composition.rb
?? backend/app/composition/owner_security_notification_relay.rb
?? backend/app/composition/platform_administration_audit_log.rb
?? backend/app/composition/platform_administration_composition.rb
?? backend/app/composition/platform_administration_repository.rb
?? backend/app/composition/platform_notification_publisher.rb
?? backend/app/composition/platform_notifications_composition.rb
?? backend/app/composition/platform_root_authorization.rb
?? backend/app/composition/platform_root_identity_composition.rb
?? backend/app/composition/platform_root_security_notification_relay.rb
?? backend/app/composition/workforce_access_invitation_acceptance.rb
?? backend/app/composition/workforce_access_invitation_composition.rb
?? backend/app/composition/workforce_account_recovery.rb
?? backend/app/composition/workforce_security_notification_relay.rb
?? backend/app/contexts/identity/application/contracts/privileged_authentication_result.rb
?? backend/app/contexts/identity/application/contracts/trusted_owner_context.rb
?? backend/app/contexts/identity/application/contracts/trusted_platform_context.rb
?? backend/app/contexts/identity/application/owner_administration_errors.rb
?? backend/app/contexts/identity/application/owner_administration_result.rb
?? backend/app/contexts/identity/application/ports/owner_administration_repository.rb
?? backend/app/contexts/identity/application/ports/platform_security_audit_log.rb
?? backend/app/contexts/identity/application/ports/privileged_authentication.rb
?? backend/app/contexts/identity/application/use_cases/owner_administration.rb
?? backend/app/contexts/identity/application/use_cases/owner_authentication.rb
?? backend/app/contexts/identity/application/use_cases/platform_root_authentication.rb
?? backend/app/contexts/identity/domain/policies/equal_owner_governance_policy.rb
?? backend/app/contexts/identity/domain/policies/platform_root_factor_policy.rb
?? backend/app/contexts/identity/infrastructure/adapters/webauthn_owner_authentication.rb
?? backend/app/contexts/identity/infrastructure/adapters/webauthn_platform_root_authentication.rb
?? backend/app/contexts/identity/infrastructure/persistence/brand_owner_membership_record.rb
?? backend/app/contexts/identity/infrastructure/persistence/owner_authentication_session_record.rb
?? backend/app/contexts/identity/infrastructure/persistence/owner_governance_policy_record.rb
?? backend/app/contexts/identity/infrastructure/persistence/owner_identity_record.rb
?? backend/app/contexts/identity/infrastructure/persistence/owner_invitation_record.rb
?? backend/app/contexts/identity/infrastructure/persistence/owner_membership_decision_record.rb
?? backend/app/contexts/identity/infrastructure/persistence/owner_membership_proposal_record.rb
?? backend/app/contexts/identity/infrastructure/persistence/owner_recovery_grant_record.rb
?? backend/app/contexts/identity/infrastructure/persistence/owner_webauthn_ceremony_record.rb
?? backend/app/contexts/identity/infrastructure/persistence/owner_webauthn_credential_record.rb
?? backend/app/contexts/identity/infrastructure/persistence/platform_root_authentication_session_record.rb
?? backend/app/contexts/identity/infrastructure/persistence/platform_root_identity_record.rb
?? backend/app/contexts/identity/infrastructure/persistence/platform_root_recovery_approval_record.rb
?? backend/app/contexts/identity/infrastructure/persistence/platform_root_recovery_material_record.rb
?? backend/app/contexts/identity/infrastructure/persistence/platform_root_recovery_request_record.rb
?? backend/app/contexts/identity/infrastructure/persistence/platform_root_step_up_assurance_record.rb
?? backend/app/contexts/identity/infrastructure/persistence/platform_root_webauthn_ceremony_record.rb
?? backend/app/contexts/identity/infrastructure/persistence/platform_root_webauthn_credential_record.rb
?? backend/app/contexts/platform/administration/application/console.rb
?? backend/app/contexts/platform/administration/application/console_result.rb
?? backend/app/contexts/platform/administration/application/errors.rb
?? backend/app/contexts/platform/administration/application/ports/administration_repository.rb
?? backend/app/contexts/platform/administration/application/ports/root_authorization.rb
?? backend/app/contexts/platform/administration/infrastructure/persistence/event_record.rb
?? backend/app/contexts/platform/administration/infrastructure/persistence/support_access_grant_record.rb
?? backend/app/contexts/platform/notifications/application/contracts/delivery_claim.rb
?? backend/app/contexts/platform/notifications/application/contracts/delivery_receipt.rb
?? backend/app/contexts/platform/notifications/application/contracts/inbox_page.rb
?? backend/app/contexts/platform/notifications/application/contracts/operational_snapshot.rb
?? backend/app/contexts/platform/notifications/application/contracts/provider_event.rb
?? backend/app/contexts/platform/notifications/application/contracts/published_notification.rb
?? backend/app/contexts/platform/notifications/application/dispatch_email_delivery.rb
?? backend/app/contexts/platform/notifications/application/errors.rb
?? backend/app/contexts/platform/notifications/application/inspect_delivery_health.rb
?? backend/app/contexts/platform/notifications/application/mark_notification_read.rb
?? backend/app/contexts/platform/notifications/application/ports/email_provider.rb
?? backend/app/contexts/platform/notifications/application/ports/notification_store.rb
?? backend/app/contexts/platform/notifications/application/ports/webhook_verifier.rb
?? backend/app/contexts/platform/notifications/application/process_provider_webhook.rb
?? backend/app/contexts/platform/notifications/application/publish_notification.rb
?? backend/app/contexts/platform/notifications/application/read_inbox.rb
?? backend/app/contexts/platform/notifications/application/schedule_email_deliveries.rb
?? backend/app/contexts/platform/notifications/domain/email_message.rb
?? backend/app/contexts/platform/notifications/domain/notification_intent.rb
?? backend/app/contexts/platform/notifications/domain/recipient.rb
?? backend/app/contexts/platform/notifications/infrastructure/active_record_notification_store.rb
?? backend/app/contexts/platform/notifications/infrastructure/email_renderer.rb
?? backend/app/contexts/platform/notifications/infrastructure/payload_cipher.rb
?? backend/app/contexts/platform/notifications/infrastructure/persistence/delivery_attempt_record.rb
?? backend/app/contexts/platform/notifications/infrastructure/persistence/email_delivery_record.rb
?? backend/app/contexts/platform/notifications/infrastructure/persistence/notification_record.rb
?? backend/app/contexts/platform/notifications/infrastructure/persistence/provider_event_record.rb
?? backend/app/contexts/platform/notifications/infrastructure/persistence/suppression_record.rb
?? backend/app/contexts/platform/notifications/infrastructure/resend_email_provider.rb
?? backend/app/contexts/platform/notifications/infrastructure/resend_webhook_verifier.rb
?? backend/app/contexts/workforce/application/access_invitation_result.rb
?? backend/app/contexts/workforce/application/ports/access_invitation_acceptance.rb
?? backend/app/contexts/workforce/application/use_cases/accept_access_invitation.rb
?? backend/app/contexts/workforce/infrastructure/persistence/access_invitation_record.rb
?? backend/app/contexts/workforce/infrastructure/persistence/invitation_delegation_record.rb
?? backend/app/controllers/api/v1/manager_workforce_invitations_controller.rb
?? backend/app/controllers/api/v1/owner_administration_controller.rb
?? backend/app/controllers/api/v1/owner_authentication_controller.rb
?? backend/app/controllers/api/v1/owner_notifications_controller.rb
?? backend/app/controllers/api/v1/platform_administration_controller.rb
?? backend/app/controllers/api/v1/platform_notifications_controller.rb
?? backend/app/controllers/api/v1/platform_root_authentication_controller.rb
?? backend/app/controllers/api/v1/resend_webhooks_controller.rb
?? backend/app/controllers/api/v1/workforce_invitations_controller.rb
?? backend/app/controllers/api/v1/workforce_notifications_controller.rb
?? backend/app/controllers/api/v1/workforce_recoveries_controller.rb
?? backend/app/controllers/concerns/notification_inbox_rendering.rb
?? backend/app/controllers/concerns/owner_session_authentication.rb
?? backend/app/controllers/concerns/platform_root_session_authentication.rb
?? backend/app/jobs/dispatch_platform_notification_email_job.rb
?? backend/app/jobs/schedule_platform_notification_emails_job.rb
?? backend/app/mailers/application_mailer.rb
?? backend/app/mailers/platform_notification_mailer.rb
?? backend/app/views/platform_notification_mailer/event_message.html.erb
?? backend/app/views/platform_notification_mailer/event_message.text.erb
?? backend/config/initializers/platform_webauthn.rb
?? backend/config/initializers/resend.rb
?? backend/db/migrate/20261206150000_create_platform_administration_foundation.rb
?? backend/db/migrate/20261206151000_link_root_recovery_credentials.rb
?? backend/db/migrate/20261206152000_complete_owner_and_workforce_lifecycles.rb
?? backend/db/migrate/20261206153000_create_platform_notifications.rb
?? backend/lib/platform/notification_email_configuration.rb
?? backend/lib/platform/security_rate_limit_store.rb
?? backend/lib/tasks/platform_root.rake
?? backend/script/platform_administration_e2e.rb
?? backend/spec/domains/identity/domain/platform_administration_policies_spec.rb
?? backend/spec/domains/identity/infrastructure/owner_and_workforce_lifecycle_spec.rb
?? backend/spec/domains/identity/infrastructure/platform_root_recovery_spec.rb
?? backend/spec/domains/platform/administration/application/console_spec.rb
?? backend/spec/domains/platform/notifications/notification_delivery_spec.rb
?? backend/spec/domains/platform/notifications/resend_webhook_verifier_spec.rb
?? backend/spec/integration/platform_administration_schema_spec.rb
?? backend/spec/lib/platform/security_rate_limit_store_spec.rb
?? backend/spec/requests/platform_administration_authentication_spec.rb
?? docs/architecture/adr/0020-platform-administration-identity-and-governance.md
?? docs/architecture/adr/proposals/0020-owner-governance-policy-v2-proposal.md
?? docs/architecture/after_four_email_delivery_architecture.md
?? docs/architecture/after_four_notification_event_catalog.md
?? docs/architecture/after_four_notification_recipient_routing_policy.md
?? docs/architecture/after_four_platform_administration.md
?? docs/architecture/after_four_platform_administration_api.md
?? docs/architecture/after_four_platform_administration_ui.md
?? docs/architecture/after_four_platform_root_operational_recovery.md
?? docs/architecture/after_four_production_infrastructure_architecture.md
?? docs/architecture/after_four_production_security_assessment.md
?? docs/development/after_four_backup_disaster_recovery_runbook.md
?? docs/development/after_four_cross_workstream_integration_verification.md
?? docs/development/after_four_platform_administration_database_readiness.md
?? docs/development/after_four_platform_administration_implementation_report.md
?? docs/development/after_four_platform_administration_production_readiness_completion_report.md
?? docs/development/after_four_platform_administration_production_readiness_program_report.md
?? docs/development/after_four_platform_administration_verification.md
?? docs/development/after_four_platform_root_bootstrap_and_recovery.md
?? docs/development/after_four_production_deployment_checklist.md
?? docs/development/after_four_production_email_activation_runbook.md
?? docs/development/after_four_security_incident_response_runbook.md
?? docs/research/after_four_owner_governance_policy_research.md
?? docs/research/after_four_platform_administration_completion_security_research.md
?? docs/research/after_four_platform_root_authentication_dependency_research.md
?? docs/research/after_four_production_email_provider_research.md
?? frontend/src/features/notifications/notification-api.ts
?? frontend/src/features/notifications/notification-center.tsx
?? frontend/src/features/notifications/workforce-notifications-page.tsx
?? frontend/src/features/owner-admin/components/owner-protected-route.tsx
?? frontend/src/features/owner-admin/owner-api.ts
?? frontend/src/features/owner-admin/owner-auth-context.ts
?? frontend/src/features/owner-admin/owner-auth-provider.tsx
?? frontend/src/features/owner-admin/pages/manager-workforce-invitation-page.tsx
?? frontend/src/features/owner-admin/pages/owner-administration-page.tsx
?? frontend/src/features/owner-admin/pages/owner-invitation-page.tsx
?? frontend/src/features/owner-admin/pages/owner-recovery-page.tsx
?? frontend/src/features/owner-admin/pages/owner-sign-in-page.tsx
?? frontend/src/features/owner-admin/pages/workforce-invitation-page.tsx
?? frontend/src/features/owner-admin/pages/workforce-recovery-page.tsx
?? frontend/src/features/platform-admin/components/platform-admin-shell.tsx
?? frontend/src/features/platform-admin/components/platform-protected-route.tsx
?? frontend/src/features/platform-admin/pages/platform-administration-page.tsx
?? frontend/src/features/platform-admin/pages/platform-bootstrap-page.tsx
?? frontend/src/features/platform-admin/pages/platform-recovery-page.tsx
?? frontend/src/features/platform-admin/pages/platform-sign-in-page.tsx
?? frontend/src/features/platform-admin/platform-api.ts
?? frontend/src/features/platform-admin/platform-auth-context.ts
?? frontend/src/features/platform-admin/platform-auth-provider.tsx
?? frontend/src/features/platform-admin/platform-navigation.ts
?? frontend/tests/e2e/platform-administration-real-api.spec.ts
?? frontend/tests/e2e/platform-administration-test-support.ts
```

Program-primary additions are the Platform Notifications context/composition/controllers/jobs/mailers/views, notification migration and tests, notification UI, governance-v2 proposal/research, operational-recovery material, Production infrastructure/security/email/DR/incident/deployment documents, and this program's execution/verification/completion reports. Platform Administration foundation paths and every tracked overlap are conservatively classified as shared preserved worktree because they predated or overlapped this program's uncommitted baseline.

## 12. Recommended next action

Authorize a staging activation window, when ready, to provision external controls and execute the email, governance, recovery-custody, TLS/database/PITR and deployment runbooks. Production remains out of scope until those gates have evidence and explicit authorization.
