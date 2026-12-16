# AFTER FOUR Organization Transitional Bridge Inventory

**Document status:** SUPERSEDED
**Inventory status:** CONTRACTED AND REMOVED — historical migration inventory
**Reviewed:** 2026-12-15 JST
**Target model:** `Platform Root → Brand → Branch`
**Authority:** [ADR-0025](../architecture/adr/0025-brand-authentication-and-permission-profiles.md)

> The contraction recorded by ADR-0026 removed every bridge artifact below from active source and
> schema on 2026-12-16. This file is historical migration evidence only.

This inventory described target business authority versus formerly retained Organization-shaped persistence. Nothing here authorizes a current runtime or production migration.

## Target surfaces with no Organization contract

- Root creates Brands and Owner identities independently, then assigns an existing Owner to at most one Brand.
- Assigned Owners create Branches directly under their authenticated Brand through `/api/v1/owner/brand/branches`.
- Assigned Owners create Manager/Staff accounts through `/api/v1/owner/brand/accounts`; classification grants no capability.
- Permission Profile, workforce Branch membership, Brand sign-in, Branch selection, web administration, and mobile target contracts use Brand and Branch identifiers.
- Ordinary `/api/v1/platform/administration/organizations` and `/api/v1/owner/administration/organizations` routes do not exist. Legacy directory operations are isolated below `/api/v1/platform/migration/organization/...` and `/api/v1/owner/migration/organization/...`.
- Active target UI contains no Organization navigation, selector, creation form, or Organization-bound Branch form.

## Runtime bridge mechanics

| Artifact | Classification | Current purpose | Contraction condition |
|---|---|---|---|
| `organizations` table | `TRANSITIONAL_RETENTION` | Supplies retained operational-tenant keys required by existing rows, constraints, SQL functions, and audit history. | Every referencing table/function is migrated or classified as immutable historical evidence. |
| `brands.organization_id` | `TRANSITIONAL_RETENTION` | Compatibility anchor for pre-target Brand rows; nullable for target-created Brands. | Brand ancestry and retained export/restore checks no longer depend on the anchor. |
| `branches.organization_id` | `TRANSITIONAL_RETENTION` | Compatibility key for operational records; `branches.brand_id` is authoritative target ancestry. | All Branch consumers use direct Brand scope and historical joins remain reconstructable. |
| `users.organization_id` | `TRANSITIONAL_RETENTION` | Compatibility key for older workforce/session/operational functions; `users.brand_id` is authoritative for target authentication. | Identity, Workforce, MFA, audit, and operational authorization functions are Brand/Branch-native. |
| `BrandManagement::Infrastructure::Persistence::OperationalTenantRecord` | `MIGRATION_INFRASTRUCTURE` | Reuses the one unambiguous retained tenant or creates one hidden `brand_runtime_bridge` row. Multiple retained tenants fail closed. | No new target or retained row needs an Organization foreign key. |
| `Organization` Bounded Context package | `TRANSITIONAL_RETENTION` | Serves older ancestry, onboarding, directory, and historical operational contracts. | Callers are migrated by owning context and Packwerk/architecture checks prove no runtime dependency remains. |
| `BrandOwnerAdministrationRepository` and older administration controller operations | `TRANSITIONAL_RETENTION` | Preserve Stage E and pre-target workflows whose records still carry Organization evidence. | Each operation has a Brand/Branch-native Application contract or is retired with historical evidence preserved. |

The hidden bridge row has `platform_metadata.technical_scope = "brand_runtime_bridge"`. It must never be presented as a real business entity. The database permits at most one marked bridge row per Brand, and creation/reuse occurs inside the same transaction as the target Branch or account mutation.

## Database reference inventory

The following tables contain an `organization_id` column in the reviewed `backend/db/structure.sql`. Their presence is migration scope, not proof that Organization remains target authority.

| Area | Retained tables |
|---|---|
| Core, Identity, Workforce, audit | `brands`, `branches`, `users`, `role_assignments`, `employees`, `employee_branch_assignments`, `user_employee_links`, `workforce_access_invitations`, `workforce_invitation_delegations`, `business_action_assurances`, `business_authentication_events`, `business_webauthn_ceremonies`, `session_mfa_assurances`, `organization_audit_events`, `branch_operational_profiles` |
| Catalog and operations | `catalog_branch_assortments`, `catalog_branch_availability_events`, `catalog_branch_menus`, `catalog_price_versions`, `catalog_runtime_mutation_contexts`, `operations_print_jobs`, `operations_print_job_events` |
| Ordering, payment, preparation | `order_items`, `order_loyalty_redemptions`, `order_cancellation_cases`, `order_commercial_transition_contexts`, `order_operational_case_events`, `order_repricing_acceptances`, `order_table_reference_changes`, `bank_transfer_beneficiary_configurations`, `payment_reconciliation_beneficiary_contexts`, `payment_reconciliation_cases`, `payment_reconciliation_evidence`, `payment_refunds`, `payment_settlement_transition_contexts`, `preparation_tickets`, `preparation_handoffs`, `preparation_handoff_events`, `preparation_execution_receipts`, `preparation_transition_contexts`, `preparation_settlement_contexts`, `preparation_cancellation_fences`, `preparation_cancellation_consequences`, `preparation_remakes` |
| Cash, inventory, reporting | `cash_drawers`, `cash_sessions`, `cash_counts`, `cash_discrepancies`, `cash_handovers`, `cash_movement_authorizations`, `cash_movements`, `daily_closing_reports`, `inventory_audit_events`, `inventory_consumptions`, `inventory_goods_receipts`, `inventory_materials`, `inventory_movements`, `inventory_positions`, `inventory_recipe_versions`, `inventory_stocktakes`, `inventory_suppliers`, `inventory_waste_events` |
| Customer and Loyalty | `customer_profiles`, `customer_phone_admissions`, `customer_consent_events`, `customer_data_access_events`, `customer_privacy_cases`, `customer_service_notes`, `loyalty_accounts`, `loyalty_adjustment_requests`, `loyalty_ledger_entries` |

Reviewed PostgreSQL functions with explicit Organization or Brand compatibility responsibilities include `audit_evidence_append_organization_event`, `audit_evidence_append_system_organization_event`, `identity_authenticate_brand_credentials`, `identity_authenticate_brand_session`, `identity_validate_brand_session`, `identity_verify_brand_session_csrf`, `platform_protect_brand_owner_membership`, `platform_validate_brand_anchor`, and `validate_preparation_ticket_organization`.

## Contraction proof required

Contraction must be a separately authorized expand–migrate–contract change. Before removing any retained artifact, its change must provide:

1. a complete table/column/function/trigger/foreign-key dependency query and a zero-ambiguity Brand/Branch mapping;
2. migration preflight that fails before the first schema mutation for orphaned, cross-Brand, or multi-tenant ambiguity;
3. transactionally atomic migration with disposable-database rollback and `structure.sql` equivalence evidence;
4. preserved append-only audit, financial, customer/privacy, preparation, workforce, and recovery history;
5. updated backup/restore, exports, jobs, mobile command reconciliation, reporting, and PostgreSQL security functions;
6. authorization and cross-Brand regression evidence proving no Organization key can widen scope;
7. client/API evidence showing no target input or representation depends on Organization;
8. a production-specific migration plan, backup, restore rehearsal, maintenance window, monitoring, and explicit Owner authorization.

Until all eight proofs exist for a specific artifact, it remains retained. New business behavior must not add Organization dependencies or treat the bridge as authority.
