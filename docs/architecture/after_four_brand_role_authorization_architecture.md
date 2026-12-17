# AFTER FOUR — Brand Role and Authorization Architecture

**Document status:** CANONICAL

**Last reconciled:** 2026-12-17

**Decision source:** ADR-0028 and the Owner's 2026-12-17 authorization

## Scope and implementation status

This document records the repository audit, implemented design, compatibility boundary, confirmed
Branch/Order policies, and database enforcement. Mobile session refactoring is excluded.

Implemented settled foundation:

- Vietnamese `staff` and `manager` default roles and deterministic Manager → Staff inheritance;
- transactional, idempotent and concurrency-safe default-role provisioning during Brand creation;
- database uniqueness, creator provenance, and same-Brand parent-revision integrity;
- inheritance-aware exact runtime capability resolution for workforce operations;
- ownership-derived Owner Branch authorization resolution, with no editable Owner grant;
- one browser cookie category for newly issued Owner/Manager/Staff Brand Operational Sessions, with
  transition reads for the two legacy cookie names;
- explicit server-side Branch selection for Owner and workforce sessions, with Owner access to every
  active same-Brand Branch and workforce access only to active assigned Branches;
- Owner access to Brand Catalog and POS paths through current ownership, retaining the
  `OwnerBrandAssignment` as the operational actor without a synthetic workforce row;
- Staff current-business-day Order visibility and unrestricted selected-Branch history for Manager
  and Owner, enforced across direct and internal Order reads;
- audited Order cancellation with no deletion path, immutable database evidence, idempotent replay and
  fail-closed financial/Preparation eligibility;
- Vietnamese capability domains, labels, and descriptions; and
- evidence tests for provisioning, rollback, retry, concurrency, isolation, inheritance, Owner scope,
  session-category isolation, Owner Catalog/POS entry, Branch switching, Order visibility and
  cancellation integrity.

## Current architecture audit

### Identity and sessions before this change

| Concern | Previous authority and implementation | Finding |
|---|---|---|
| Platform Root | `platform_root_identities`, `platform_root_authentication_sessions`, `PlatformRootSessionAuthentication` | Correctly isolated; retained unchanged. |
| Owner | `owner_identities`, `owner_brand_assignments`, `owner_authentication_sessions`, `OwnerSessionAuthentication` | Secure opaque session and current ownership checks existed, but Owner was barred from POS. |
| Manager/Staff | `users`, `authentication_sessions`, selected `workforce_branch_membership_id`, `IdentitySessionAuthentication` | Secure opaque session and Branch context existed. Manager/Staff classification was not authority. |
| Browser transport | distinct Owner and workforce cookie names | Violated the target single Brand Operational Session category. |
| Mobile | bearer/cookie workforce adapter under `/api/v1/mobile` | Depends on workforce context and Permission Profile authority; excluded from session consolidation. |

The new browser cookie is `after_four_brand_operational` in development and
`__Host-after_four_brand_operational` in production. Platform Root continues to use its separate Root
cookie. The existing Owner and workforce session tables are retained as actor-specific persistence
adapters; they no longer define separate browser session categories. Newly issued ordinary sessions
replace a presented ordinary session. Legacy cookie names are accepted only for compatibility and are
deleted on logout.

### Authorization and role storage before this change

- `users.classification` stored `manager` or `staff` but was descriptive.
- `permission_profiles` had Brand scope and mutable metadata but no stable system-role key.
- immutable `permission_profile_revisions` could be created only by an Owner and had no inheritance.
- `workforce_branch_memberships` pinned a revision for one account/Branch pair.
- `ActiveRecordBranchPermissionAuthority` required current session/account/membership/Branch/profile,
  then checked one exact direct grant.
- Brand-level workforce operations used the same authority through `AuthorizeBrandOperation`.
- Owner administration used `TrustedOwnerContext` and the active `OwnerBrandAssignment`, but the POS
  request contract accepted only `TrustedAuthorizationContext`.
- migration `20261216170000_contract_permission_profile_authority.rb` created `Legacy Staff` and
  `Legacy Branch Manager` only where historical rows required them. New Brand creation created no role
  definitions.

### Enforcement-point inventory

| Boundary | Authoritative path |
|---|---|
| POS request admission | controller `PosBusinessAuthorization` concern → `BusinessAuthorizationRequest` → `AccessControl::Application::UseCases::AuthorizeBranchOperation` |
| Workforce Brand operation | typed controller/composition adapter → `BrandAuthorizationRequest` → `Identity::Application::UseCases::AuthorizeBrandOperation` |
| Workforce evidence query | `AccessControl::Infrastructure::Adapters::ActiveRecordBranchPermissionAuthority` |
| Owner administration | `OwnerSessionAuthentication` → `TrustedOwnerContext` → owning Application workflow/repository |
| Owner Branch ownership resolution | `AuthorizeOwnerBranchOperation` → `ActiveRecordOwnerBranchAuthority` |
| Database guarded transitions | PostgreSQL functions and constraints require current session, membership/authority reference, exact capability, Brand/Branch ancestry, state and replay evidence |
| Permission administration | `ManagePermissionSettings` → `ActiveRecordPermissionSettingsRepository`; mutation and audit append share a transaction |
| Branch selection | `ManageWorkforceBranchContext` → `BrandSessionStore` → PostgreSQL authenticated selection function |

No client role, capability, actor, Brand, Branch, hidden menu, or URL is authoritative.

## Target model

```text
Platform Root Session (isolated)

Brand Operational Session
├── Owner identity ── current OwnerBrandAssignment ── all same-Brand Branches
└── Workforce identity
    └── active Branch membership ── pinned role/profile revision
        ├── staff revision: direct frontline grants
        └── manager revision: pinned staff parent + direct management grants
```

### Owner

Owner is an ownership authority, not a role row. Each decision verifies the opaque Owner session,
active equal-owner assignment, Owner security version, active Brand, and same-Brand active Branch.
`RoleCatalogue.owner_capabilities` is the complete registered Brand/POS catalogue. This does not grant
Root capability and does not bypass domain state guards, exact Price publication policy, audit, or
database transition checks.

The browser session stores an explicitly selected Branch. Selection accepts only an active Branch in
the currently owned Brand and is revalidated on every request. The Owner Branch directory returns all
active same-Brand Branches; POS and Catalog paths fail closed until a Branch is selected and reject a
resource URL for any other Branch.

### Manager and Staff

`permission_profiles.system_key` is nullable for compatibility profiles and is unique per Brand when
present. Only `staff` and `manager` are valid system keys. Display metadata is Vietnamese:

| Key | Name | Direct/inherited behavior |
|---|---|---|
| `staff` | Nhân viên | Direct frontline sales, payment, cash, preparation, printing, inventory, customer and loyalty grants. |
| `manager` | Quản lý | Pinned Staff revision plus direct elevated POS and Catalog management grants. |

Manager deliberately excludes workforce governance, Brand audit export/integrity, exact Price
publication, Owner admission and every Platform Root operation. A legacy account classification alone
still authorizes nothing. For a system role, runtime classification evidence is derived from the
pinned profile's `system_key`; compatibility profiles retain the account classification only as
descriptive evidence.

### Inheritance and scope

`permission_profile_revisions.parent_permission_profile_revision_id` pins an immutable same-Brand
revision. Runtime resolution walks the pinned chain, rejects cycles or invalid lifecycle/Brand state,
and unions exact grants. It never looks up a parent by role name and never follows a later published
revision. Report dimensions are evaluated across that same pinned chain. Membership Brand/Branch
scope is checked before inheritance, so inheritance cannot expand tenancy.

## Brand creation and provisioning

`AdministrationWorkflow#create_brand` already owns a database transaction covering the Brand and
platform audit event. It now invokes the `BrandRoleProvisioner` port inside that transaction. The
composition adapter delegates to Access Control's `ProvisionDefaultRoles` use case and
`ActiveRecordDefaultRoleRepository`.

The repository locks the Brand row, finds or creates each unique system key, publishes revision 1,
creates direct grants/report dimensions, verifies any existing rows exactly, and returns the two
revision identifiers. Failure raises through the Platform transaction boundary and rolls the Brand
back. Row locking plus the partial unique index makes retry and concurrent calls converge without
duplicates.

## Data migration and compatibility

Migration `20261217120000_provision_brand_default_roles.rb`:

1. adds the nullable system key and unique Brand/system-key index;
2. adds pinned parent revision and same-Brand composite foreign key;
3. permits revision provenance from exactly one of Owner or Platform Root and adds the Root foreign key;
4. preflights for exactly one active Root when Brands exist and for conflicting active Vietnamese role
   names;
5. backfills two deterministic profiles and revisions for every existing Brand without repointing any
   membership;
6. inserts Staff direct grants, Manager direct grants, and Manager report dimensions; and
7. supports rollback only while no membership references a system role, otherwise raises rather than
   silently remove authority.

Historical profiles, grants, memberships, invitations, sessions, and audit records are unchanged.
`Legacy Staff`, `Legacy Branch Manager`, and custom profiles retain exact revision pinning. No existing
user is elevated or demoted automatically. An active name conflict or missing singleton Root stops the
migration for manual reconciliation.

Role or profile changes take effect at the next server authorization check because the membership's
current revision reference and lifecycle are reloaded per request. Ending or suspending membership
denies immediately. Account password/status security changes revoke sessions under the existing model.
Changing a membership role does not need to rotate the opaque session because no role claim is stored
in the cookie; it replaces the server-side reference and is audited transactionally.

## Session behavior and compatibility

The two session categories are represented by two browser cookie authorities: Root and Brand
Operational. Owner/workforce credential verification remains actor-specific, preserving current secure
password, lockout, CSRF and reauthentication controls. A cookie valid for one actor adapter cannot be
treated as the other actor kind. Root authentication does not inspect the Brand Operational cookie,
and Brand handlers do not inspect the Root cookie.

This compatibility slice does not merge Owner and workforce identity tables. It also does not weaken
Owner password reauthentication or introduce JWT. A later physical consolidation of session tables is
unnecessary unless operations evidence shows a benefit; it must preserve audit provenance and actor
foreign keys.

## Mobile impact

Mobile authentication and session transport are unchanged. Existing mobile workforce sessions still
resolve their selected membership and Permission Profile revision. The inheritance-aware resolver is
backward compatible: profiles without a parent behave exactly as before, and a Manager system profile
adds its pinned Staff parent. No mobile Owner session or Owner POS behavior is introduced. Mobile
clients that display server permission labels receive Vietnamese labels, but identifiers and response
shape remain compatible. Future Owner mobile access is separate scope.

## Confirmed Branch and Order policies

### Multiple Branches

Manager and Staff retain multiple same-Brand memberships. The upper-corner selector lists only active
assigned Branches and writes the selection to the server session. Owner uses the same operational
selector but receives every active Branch in the owned Brand. Browser memory and URL parameters are
never authority; every request must match the current server selection.

### Order read scope

Staff reads are Branch-wide to support handoff, but bounded to the current calendar day calculated in
the selected Branch's IANA timezone. Current ownership and workforce authority with effective
`pos.orders.history.read` may read all history in the selected Branch; Manager classification alone
never removes the day bound.
The sealed `OrderReadScope` is applied to list, detail, search/export consumers and internal reads used
by Payment, Preparation, printing and inventory projections, preventing a direct-ID bypass.

### Cancellation and deletion

There is no `pos.orders.delete` capability, route, repository operation or UI. PostgreSQL rejects
deletion of any Order. Cancellation is a separate audited state transition displayed as `Đã hủy`.

The request requires a trimmed reason of 1–500 characters and an idempotency key. Draft (with a
positive total), confirmed, held and expired Orders are cancellable only when financial evidence is
known unpaid and Preparation state is `none`. Empty Drafts, paid or financially unknown Orders,
queued/in-progress/completed Preparation and every other lifecycle state fail closed. The transaction
locks the Order and dependent evidence, rechecks after the lock, writes the cancellation case and event,
and retains immutable requester/executor, timestamps, Order, Branch and previous-state evidence.
New eligible requests execute without approval. `pos.orders.cancel.approve` remains only to process a
retained historical awaiting-approval case after revalidating the same eligibility rules.

### Operational actor provenance

`operational_actor_references` is the common foreign-key target for workforce users and Brand Owner
assignments. Owner commands record the `OwnerBrandAssignment` identifier and its Owner/Brand ancestry;
they never fabricate a workforce identity. Guarded PostgreSQL transitions accept
`permission_profile` or `brand_ownership` authority, validate the exact actor shape, current session,
selected Branch and capability, and retain existing lifecycle/idempotency controls.

## Change impact

| Area | Impact |
|---|---|
| Database schema | Default-role inheritance, Owner selected-Branch context, Order cancellation integrity, common operational actor references, and dual Permission Profile/ownership database guards; canonical structure regenerated from PostgreSQL 18.7. |
| Existing data | Adds two unassigned default role definitions per Brand; does not repoint memberships or rewrite history. |
| Authentication/session | One newly issued Brand Operational cookie for Owner/Manager/Staff; legacy names read during transition; Root unchanged. |
| API | Existing identifiers and primary shapes retained; permission snapshots add `system_key`, `profile_system_key`, and `role_key`; Owner Branch selection and audited cancellation are explicit resources. |
| Frontend | Vietnamese role labels remain; the consolidated browser session supports Owner/workforce Brand operations, the selected-Branch control, current capability navigation and reason-required cancellation. No Order deletion UI exists. |
| Mobile | No session refactor; inherited permission resolution only; identifiers unchanged. |
| Dependencies | No gem, npm package, or service added. Rails/PostgreSQL capabilities are sufficient. |
| Docker | No Compose, image, container, or volume change. The disposable structure dumper now uses its loopback database connection so both Docker and local-runner modes work. |

## Verification and production boundary

Focused evidence is recorded in the final implementation handoff. Passing repository tests proves
source behavior only. Production deployment, existing-data preflight results, operational acceptance,
and migration execution remain separately authorized.
