# AFTER FOUR — Permission Capability Inventory

**Document status:** CANONICAL

**Last reconciled:** 2026-12-17

**Scope:** Brand/POS capabilities used by workforce Permission Profile authority and Owner ownership
authority. Platform Root operations, Owner governance operations, audit event types, command names,
and the self-session capability are classified separately.

## Authority and flow

`AccessControl::Domain::PermissionCatalogue` is the executable Permission Profile registry. It composes
the registered `PosCapability` and `BrandCapability` value objects and supplies the domain, display label,
and description returned by `GET /api/v1/owner/settings/permissions/catalogue`. The Owner Permissions UI
renders that metadata but submits only the exact identifier. It has no fallback permission list.

Every active grant follows this path:

```text
Identity typed capability
  → AccessControl PermissionCatalogue metadata and validation
  → Permission Profile revision
  → permission_grants.capability_code
  → selected workforce Branch membership
  → BranchPermissionAuthority exact-match query
  → typed authorization contract and owning-context adapter
```

Unknown and inactive identifiers fail closed in the Application layer. PostgreSQL additionally rejects
the three reconciled inactive identifiers. Account classification and UI visibility grant nothing.
Owner authority requires a current session and active same-Brand ownership relationship; it is not a
Permission Profile grant.

## Shared layer references

| Concern | Authoritative implementation |
|---|---|
| POS definitions | `backend/app/contexts/identity/domain/value_objects/pos_capability.rb` |
| Brand-operation definitions | `backend/app/contexts/identity/domain/value_objects/brand_capability.rb` |
| Registry and display metadata | `backend/app/contexts/access_control/domain/permission_catalogue.rb` |
| Profile validation/API payload | `backend/app/contexts/access_control/application/use_cases/manage_permission_settings.rb` and `backend/app/controllers/api/v1/owner_permission_settings_controller.rb` |
| Persistence | `permission_profile_revisions` and `permission_grants.capability_code`; model in `backend/app/contexts/access_control/infrastructure/persistence/permission_grant_record.rb` |
| Exact runtime grant evaluation | `backend/app/contexts/access_control/infrastructure/adapters/active_record_branch_permission_authority.rb` |
| Owner UI and save | `frontend/src/features/owner-admin/pages/permission-settings-page.tsx` and `frontend/src/features/owner-admin/owner-api.ts` |

All active rows below are exposed through the catalogue endpoint, rendered by that Owner UI, stored as
an exact grant on an immutable revision, and kept. “Owner-defined” means a Brand Owner may include the
capability in a new revision. The migration-owned `Legacy Staff` and `Legacy Branch Manager` profiles
contain the exact POS subsets declared in
`backend/db/migrate/20261216170000_contract_permission_profile_authority.rb`; no title-based inference is
performed at runtime. New Brands instead receive `staff` and `manager` system profiles. Manager pins
the Staff revision as parent and stores only its management delta. Existing memberships are never
silently repointed.

## Active canonical Permission Profile capabilities

| Identifier | Domain | Canonical status | Backend enforcement | Profile association | Required action |
|---|---|---|---|---|---|
| `pos.catalog.menu.read` | POS catalogue menu | Canonical | Catalog/menu controllers through `AuthorizeBranchOperation` | Owner-defined; seeded Staff and Manager | Keep |
| `pos.catalog.availability.read`<br>`pos.catalog.availability.manage` | POS catalogue availability | Canonical | `branch_availability_controller.rb` and `catalog_availability_authorization_adapter.rb` | Owner-defined; read seeded Staff/Manager, manage seeded Manager | Keep |
| `pos.orders.read`<br>`pos.orders.history.read`<br>`pos.orders.create`<br>`pos.orders.update`<br>`pos.orders.confirm`<br>`pos.orders.hold`<br>`pos.orders.exceptions.read`<br>`pos.orders.cancel`<br>`pos.orders.cancel.approve`<br>`pos.orders.exceptions.close` | POS orders | Canonical | Order controllers, Orders-owned read scopes, and ordering/cancellation adapters through exact Branch authority | Owner-defined; base set seeded Staff/Manager, historical read and approval/close seeded Manager | Keep; historical read is the exact capability that removes the Staff current-business-day bound |
| `pos.payments.read`<br>`pos.payments.cash.confirm`<br>`pos.payments.evidence.submit`<br>`pos.payments.bank.observe`<br>`pos.payments.review.read`<br>`pos.payments.reconciliation.approve`<br>`pos.payments.refund.request`<br>`pos.payments.refund.approve`<br>`pos.payments.refund.execute` | POS payments | Canonical | Payment controllers and command/financial adapters through exact Branch authority | Owner-defined; read/cash/evidence seeded Staff/Manager, remaining set seeded Manager | Keep |
| `pos.cash.sessions.read`<br>`pos.cash.sessions.open`<br>`pos.cash.sessions.count`<br>`pos.cash.sessions.handover`<br>`pos.cash.sessions.close`<br>`pos.cash.sessions.force_close`<br>`pos.cash.discrepancies.dispose`<br>`pos.cash.movements.authorize`<br>`pos.cash.movements.execute` | POS cash management | Canonical | Cash controllers and `cash_operation_authorization_adapter.rb` | Owner-defined; frontline subset seeded Staff, full set seeded Manager | Keep |
| `pos.preparation.dispatch.read`<br>`pos.preparation.dispatch.recover`<br>`pos.preparation.dispatch.retry`<br>`pos.preparation.work.read`<br>`pos.preparation.work.execute`<br>`pos.preparation.handoff.read`<br>`pos.preparation.handoff.execute`<br>`pos.preparation.remakes.read`<br>`pos.preparation.remakes.request`<br>`pos.preparation.remakes.approve`<br>`pos.preparation.remakes.execute` | POS preparation | Canonical | Preparation controllers and command/remake adapters through exact Branch authority | Owner-defined; frontline subset seeded Staff, recovery/approval seeded Manager | Keep |
| `pos.print_jobs.read`<br>`pos.print_jobs.execute` | POS print jobs | Canonical | `print_jobs_controller.rb` through exact Branch authority | Owner-defined; seeded Staff and Manager | Keep |
| `pos.reporting.daily_close.read`<br>`pos.reporting.daily_close.prepare`<br>`pos.reporting.daily_close.finalize` | POS reporting | Canonical | Daily Closing controller/adapter plus report-category, period, and Branch-scope intersection | Owner-defined; seeded Manager | Keep |
| `pos.inventory.read`<br>`pos.inventory.record`<br>`pos.inventory.manage`<br>`pos.inventory.approve`<br>`pos.inventory.cost.read` | POS inventory | Canonical | Inventory controller/adapter; cost read also requires report dimensions | Owner-defined; read/record seeded Staff/Manager, manage/approve/cost seeded Manager | Keep |
| `pos.customers.read`<br>`pos.customers.register`<br>`pos.customers.associate`<br>`pos.customers.service`<br>`pos.customers.manage` | POS customers | Canonical | Customer controller/adapter through exact Branch authority | Owner-defined; service subset seeded Staff/Manager, manage seeded Manager | Keep |
| `pos.loyalty.read`<br>`pos.loyalty.redeem`<br>`pos.loyalty.adjust.request`<br>`pos.loyalty.adjust.approve` | POS loyalty | Canonical | Loyalty controller/adapter through exact Branch authority | Owner-defined; read/redeem seeded Staff/Manager, adjustment set seeded Manager | Keep |
| `workforce.employee.create` | Workforce employees | Canonical | `AuthorizeBrandOperation`, `workforce_administration_authorization_adapter.rb`, and Workforce Application contracts | Owner-defined; not title-seeded | Keep; added to Owner catalogue |
| `workforce.assignment.create`<br>`workforce.assignment.terminate`<br>`workforce.assignment.supersede` | Workforce assignments | Canonical | Same typed Brand-operation path as Workforce employee creation | Owner-defined; not title-seeded | Keep; added to Owner catalogue |
| `workforce.staff.manage` | Workforce identity administration | Canonical current identifier; legacy-looking but actively enforced | `active_record_workforce_identity_administration.rb` exact membership-grant query | Owner-defined; not title-seeded | Keep until a separately approved semantic redesign; now typed, not a raw string |
| `audit.brand.read`<br>`audit.brand.export`<br>`audit.brand.integrity` | Brand audit evidence | Canonical | `AuthorizeBrandOperation` and `audit_access_authorization_adapter.rb` | Owner-defined; not title-seeded | Keep; added to Owner catalogue |
| `catalog.read`<br>`catalog.category.manage`<br>`catalog.product.manage`<br>`catalog.variant.manage`<br>`catalog.modifier.manage`<br>`catalog.price.manage`<br>`catalog.price.publish`<br>`catalog.branch_assortment.manage`<br>`catalog.branch_menu.publish` | Brand catalogue administration | Canonical | `AuthorizeBrandOperation`, Catalog operation registry, and Catalog administration adapter | Owner-defined; not title-seeded | Keep |

The table contains all 78 active identifiers: 61 POS capabilities and 17 Brand-operation capabilities.
The registry consistency spec asserts exact equality and uniqueness between these typed runtime values and
the Owner catalogue.

The row-by-row role/scope/risk reconciliation is canonical in the
[Brand Role Permission Mapping](after_four_brand_role_permission_mapping.md). It supersedes the older
“Owner-defined/title-seeded” summaries in this grouped table where role defaults differ.

## Inactive and historical Permission Profile identifiers

| Identifier | Domain | Canonical status | Prior exposure/enforcement | Profile/persistence treatment | Required action |
|---|---|---|---|---|---|
| `workforce.staff.read` | Workforce identity administration | Invalid for active grants | Previously exposed by the Owner catalogue; no production authorization consumer | Existing rows move, with original ID/revision/timestamps, to immutable `deprecated_permission_grant_evidence` | Remove from active use; no guessed mapping |
| `reports.view` | Generic reports | Invalid for active grants | Previously exposed and used only by isolated policy/spec fixtures; no production controller or adapter | Same evidence-preserving reconciliation | Remove from active use; use exact `pos.reporting.*` or `pos.inventory.cost.read` only when semantics actually match; no automatic mapping |
| `reports.export` | Generic reports | Invalid for active grants | Previously exposed; no production authorization consumer | Same evidence-preserving reconciliation | Remove from active use; no guessed mapping |

Migration `20261216180000_reconcile_inactive_permission_grants.rb` archives and removes these identifiers,
adds a database constraint preventing reactivation, and makes the archive immutable. It is deliberately
irreversible because rollback would convert evidence back into misleading active authority. The change
does not rewrite historical audit events.

There is no verified old-to-canonical mapping for these three identifiers. In particular, generic
reports do not map safely to Daily Closing or inventory-cost authority, and staff read does not map
safely to employee creation or assignment mutation.

## Permission-like values outside Permission Profiles

| Identifier/value family | Classification | Authority and treatment |
|---|---|---|
| `identity.session.read_self` | Canonical Identity self-session capability, not a Permission Profile grant | Defined by `Identity::Application::Contracts::CapabilityIdentifier`; usable only by the Identity self-session authorization use case. Keep separate. |
| report categories `sales`, `cashier_shift`, `preparation`, `staff`, `inventory_cost`, `all` | Canonical grant qualifiers, not capabilities | Intersected with an exact reporting capability; never independently authorize. |
| period scopes `daily`, `monthly`, `custom` | Canonical grant qualifiers, not capabilities | Same intersection rule. |
| Branch scopes `current_branch`, `assigned_branches`, `all_brand_branches` | Canonical grant qualifiers, not capabilities | Same intersection rule; `all` in another dimension never expands Branch scope. |
| `access_control.*`, `workforce.employee.created`, `catalog.*.changed`, payment/order audit values, and command operation codes | Audit event types or operation identifiers, not permission grants | Retain as historical/operational evidence. They must never be accepted by `PermissionCatalogue.capability?`. |
| Permission identifiers found only in superseded ADRs, ballots, plans, or Git history | Historical | Documentation provenance only. They do not enter the active registry, API, UI, or grant table. |

## Verification contract

- Catalogue entries must equal the union of registered POS and Brand capabilities exactly once.
- Every entry has non-empty identifier, domain, label, and description metadata.
- Creation/revision rejects unknown or inactive identifiers.
- Frontend parsing accepts only complete metadata whose domain matches its server group and otherwise
  renders no selectable permission.
- Workforce authorization always rechecks the selected same-Brand/same-Branch membership and exact
  pinned revision chain. Owner authorization separately rechecks current ownership and same-Brand
  resource ancestry. Account classification does not substitute for either authority.
