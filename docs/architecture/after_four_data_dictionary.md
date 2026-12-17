# AFTER FOUR — Data Dictionary

**Document status:** CANONICAL

**Last reconciled:** 2026-12-17

`backend/db/structure.sql` and active migrations are the column-level authority. This dictionary groups
the current application-owned relations by domain and records the keys that matter architecturally.

## Platform and Brand

| Relation | Purpose | Scope/integrity |
|---|---|---|
| `platform_root_identities` | singleton Root credential/security state | singleton PostgreSQL constraint |
| `platform_root_authentication_sessions` | opaque Root sessions | Root-only |
| `platform_root_recovery_*` | isolated PIN/TOTP recovery evidence | separate ceremony/credential purposes |
| `platform_root_webauthn_*` | Root-only WebAuthn security/migration evidence | never ordinary-account authority |
| `brands` | business isolation root | no Organization parent |
| `branches` | operating locations | required direct `brand_id` |
| `branch_operational_profiles` | timezone/onboarding/local readiness | one per Branch |
| `owner_identities` | Owner credentials/lifecycle | separate from workforce users |
| `owner_brand_assignments` | sole Owner-to-Brand relation | unique Owner; many equal Owners per Brand |
| `owner_invitations` | Root-authorized assignment lifecycle | Root/Owner/Brand provenance; expiring, revocable, single-use |
| `owner_assignment_history` | immutable assignment lifecycle evidence | retains historical policy and actor provenance |
| `owner_governance_policies` | versioned governance policy evidence | historical and current lifecycle policy records |
| `owner_assignment_proposals` | departure/suspension/removal/restore workflow and historical admissions | new `add` commands rejected; legacy evidence retained |
| `owner_assignment_decisions` | immutable proposal decisions | exact actor/assurance/assignment evidence |
| `owner_recovery_grants` | governed Owner recovery evidence | proposal-bound where required |
| `owner_authentication_sessions` | Owner adapter for opaque Brand Operational Sessions | active assignment revalidated |
| `owner_password_reauthentications` | action/session-bound Owner step-up | password reauthentication, not MFA |
| `platform_administration_events` | append-only administration evidence | trusted platform actor/action |
| `platform_support_access_grants` | controlled support workflow | grants no implicit endpoint access |

## Workforce access

| Relation | Purpose | Scope/integrity |
|---|---|---|
| `users` | Manager/Staff credential account | required single `brand_id` |
| `authentication_sessions` | workforce adapter for opaque Brand Operational Sessions | trusted selected Branch evidence |
| `employees` | employment/person record | required `brand_id` |
| `employee_branch_assignments` | effective-dated work eligibility | same-Brand Branch; no capability |
| `user_employee_links` | credential-to-employee evidence | same Brand |
| `permission_profiles` | named Brand policy or stable `staff`/`manager` role definition | Brand-scoped; unique non-null `system_key` |
| `permission_profile_revisions` | immutable policy/role versions | lifecycle; optional pinned same-Brand parent; exactly one Owner/Root creator |
| `permission_grants` | exact operation capabilities | unique per revision/capability |
| `report_permission_grants` | category/period/Branch report dimensions | intersects capability authority |
| `workforce_branch_memberships` | account/Branch/revision authorization | composite same-Brand constraints |
| `workforce_access_invitations` | bounded account invitation | Brand-scoped |
| `workforce_invitation_delegations` | Manager invitation delegation | explicit capability and bounds |

There is no separate Role or Role Assignment table. The two default operational role definitions are
special Permission Profiles with stable system keys; workforce Branch membership is the assignment.
Owner is never a role row and derives authority from `owner_brand_assignments`.

## Catalog and Orders

| Family | Relations | Notes |
|---|---|---|
| Master data | `categories`, `products`, `product_variants`, modifier tables | Brand-scoped lifecycle data |
| Commercial terms | `catalog_price_versions` | Brand/Branch scope, effective intervals, publication evidence |
| Branch offer | `catalog_branch_assortments`, `catalog_branch_menus`, `catalog_branch_availability_events` | Branch-specific sellability |
| Catalog audit boundary | `catalog_runtime_mutation_contexts`, `catalog_runtime_pending_audits`, `brand_audit_*` | atomic Brand-scoped evidence |
| Orders | `orders`, `order_items`, ownership/transition/receipt tables | Branch scope and immutable sold evidence |
| Operational recovery | `order_cancellation_cases`, `order_operational_case_events`, repricing/table-change tables | capability-neutral approval evidence |

Cancellation states are `awaiting_approval`, `executed`, and `closed`.

## Payments, cash, preparation, and operations

| Family | Relations | Notes |
|---|---|---|
| Payments | `payments`, `payment_attempts`, reconciliation/review/refund tables | funding and attempt axes remain separate |
| Cash | `cash_drawers`, `cash_sessions`, counts/discrepancies/handovers/movements | append-only/accountable operational evidence |
| Preparation | dispatch/ticket/item/handoff/remake/cancellation tables | paid handoff and execution provenance |
| Daily Closing | `daily_closing_reports` | immutable revision history |
| Printing | `operations_print_jobs`, `operations_print_job_events` | independent of payment/order success |

All operational roots carry direct Brand/Branch scope where required for safe composite enforcement.

## Customers, Loyalty, and Inventory

| Family | Relations | Notes |
|---|---|---|
| Customers | profiles, phone admissions, consent, notes, privacy/access events | Brand-isolated; Branch-attributed activity |
| Loyalty | accounts, ledger entries, adjustment requests, Order redemptions | append-only point evidence |
| Inventory | materials, suppliers, recipes/components, receipts/lines, positions/movements, stocktakes/lines, waste/consumption/audit | Brand/Branch isolation and immutable movement provenance |

## Shared technical relations

- `outbox_events`: durable post-commit delivery work.
- `audit_events` and `brand_audit_events`: append-only trusted evidence.
- `platform_notifications` plus delivery/provider/suppression relations: notification lifecycle.
- `solid_queue_*`: framework-owned background-job tables.
- `schema_migrations` and `ar_internal_metadata`: Rails schema metadata.

## Removed schema

Organization, business WebAuthn, ordinary Session MFA/action assurance, Role Assignment, and
notification-store compatibility relations are absent. Legacy Brand Owner membership rows were
preserved as `owner_assignment_history`; governance proposals, decisions, policies, invitations, and
recovery evidence remain current history stores. Their historical `add` actions are evidence only and
cannot authorize a new admission.

## Historical link map

<a id="4-workforce-and-payroll"></a>
<a id="5-catalog-and-recipes"></a>
<a id="6-customers-loyalty-and-promotions"></a>
<a id="8-inventory-and-procurement"></a>
<a id="9-cash-and-finance"></a>
<a id="10-service-and-operations"></a>
<a id="13-deferred-dictionary-items"></a>

