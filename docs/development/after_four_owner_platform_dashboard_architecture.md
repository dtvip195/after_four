# AFTER FOUR Owner Platform dashboard architecture

**Status:** Implemented source architecture; no Production activation  
**Date:** 2026-12-16 (Asia/Tokyo)  
**Canonical policy:** [Owner Decision Baseline](../architecture/after_four_owner_decision_baseline.md), [ADR-0025](../architecture/adr/0025-brand-authentication-and-permission-profiles.md), [ADR-0011](../architecture/adr/0011-project-wide-layered-ddd.md)

## 1. Outcome and boundary

`/owner/dashboard` is the primary Owner landing route. It summarizes the authenticated Owner's one active Brand and links to detailed Brand administration, Permission Settings, and Growth & Platform Maturity. The dashboard is an aggregation and navigation surface; it does not duplicate creation forms or turn visibility into mutation authority.

The target hierarchy remains `Platform Root → Brand → Branch → POS & Operations`. Organization identifiers retained in operational rows are migration keys only. The dashboard neither displays nor accepts an Organization identifier.

Platform Root remains responsible for independent Owner and Brand creation and assigning an existing Owner in Brand Detail. It does not create Branches, provision workforce accounts, assign Permission Profiles, or execute Brand operations. None of those Root functions appears on the Owner dashboard.

## 2. Owner capability inventory

| Classification | Capability | Scope and authority | Implemented evidence | Dashboard placement |
|---|---|---|---|---|
| A — manage | Branch directory | Owner creates direct Brand Branches. New Branches are `suspended` and receive real onboarding evidence in the same transaction. | `/api/v1/owner/brand/branches`, Brand Management repository | Brand summary, Branch list, Administration link |
| A — manage | Manager/Staff accounts | Create and change accounts within the session Brand. Classification grants no capability. | `/api/v1/owner/brand/accounts` | Workforce counts, Administration link |
| A — manage | Permission Profiles | Create immutable revisions, publish, archive, and assign a published revision to an account/Branch membership. | `/api/v1/owner/settings/permissions/*` | Profile/assignment counts, Permission Settings link |
| A — manage | Branch onboarding | Configure settings and activate/suspend only after authoritative prerequisites. Legacy Branches receive no fabricated onboarding history. | Owner administration onboarding API and `BranchOnboardingService` | Growth detail link; suspended Branch attention count |
| A — manage | Account/assignment lifecycle | Account status and explicit Branch membership/profile assignment are separate. | Owner Brand account and Permission Settings APIs | Administration and Permission Settings links |
| B — monitor | Brand and Branch state | Brand-wide status and bounded Branch directory. | `GET /api/v1/owner/dashboard` | Brand header, counts, up to 12 Branch summaries |
| B — monitor | Customer/privacy/Loyalty totals | Aggregated authoritative totals without customer PII. | Reporting Growth projection | Growth detail, not duplicated in the first dashboard summary |
| B — monitor | Branch performance | Orders, gross sales, Loyalty redemption, successful payments and refunds by Branch. | Reporting Application query behind `/owner/administration/growth-overview` | Growth detail link |
| B — monitor | Named integration health | Resend configuration-presence and delivery-ledger health only; no secrets and no false worker readiness. | `/owner/administration/integrations` | Growth detail link, marked monitoring |
| C — delegate | POS and Orders | Executed by workforce only after active Branch membership and exact capability. | Permission catalogue and operational APIs | Execution-boundary notice; no Owner action |
| C — delegate | Payments/refunds, Cash, Preparation, Customers, Daily Closing, Inventory | Owner controls explicit Permission Profile grants; workforce sessions execute within Branch/report dimensions. | Access Control profile grants and operational controllers | Not exposed as direct Owner commands |
| D — Root only | Create Brand/Owner and assign Owner | Global platform administration, independent of Brand operations. | Platform Administration target routes | Excluded |
| D — Root only | Root bootstrap, PIN/TOTP recovery and platform security | Singleton platform security boundary. | Platform Root authentication APIs | Excluded |
| E — gated/read-only | Customer marketing SMS, e-invoice and accounting export | No named provider/consumer or required review; cannot execute. | Stage E integration projection | Growth shows gated status only |
| E — transitional | Legacy Owner governance/membership and Organization-shaped workflows | Historical/migration evidence, not target authorization. | `brand_owner_memberships` and `/owner/migration/organization/*` | Excluded from target dashboard authority |

## 3. Audit findings and remediation

The old Administration page used target `OwnerBrandAssignment` APIs, while Growth first called the legacy administration dashboard and searched `memberships[0].brand`. A valid password Owner session contains `brand_id` and `owner_brand_assignment_id`, but it does not require a legacy `BrandOwnerMembership`. Growth therefore rejected a valid Owner with `Không có Brand membership đang active.`

The corrected flow is:

```text
Owner session cookie
  → Identity authenticates the session and revalidates active OwnerBrandAssignment
  → TrustedOwnerContext(Owner ID, Brand ID, assignment ID)
  → server-side Owner use case / query
  → Brand-scoped repositories and Reporting projection
```

Growth reads no longer accept `brand_id`. The frontend no longer loads the legacy administration dashboard to infer a Brand. Dashboard, Administration target APIs, Permission Settings, and Growth now use the same trusted session Brand. Suspending or ending the assignment invalidates access on the next request. Query parameters cannot switch Brand scope.

A second inconsistency was corrected: target Branch creation previously marked a Branch active and created no onboarding profile. Production composition now creates a suspended Branch and its versioned onboarding profile atomically. It does not fabricate profiles for existing legacy Branches.

## 4. Routes and information architecture

| Route | Purpose |
|---|---|
| `/owner/sign-in` | Owner Brand ID + Owner ID + password; redirects to dashboard |
| `/owner/dashboard` | Primary Brand overview and navigation |
| `/owner/administration` | Detailed Branch and Manager/Staff provisioning forms |
| `/owner/settings/permissions` | Permission Profile revisions and Branch assignments |
| `/owner/growth` | Branch onboarding, authoritative comparison and safe integration visibility |

The dashboard presents summary first, attention count second, management categories third, then bounded Branch visibility. Large forms remain on detailed pages. Layouts are mobile-first and tested at 390, 768 and 1440 pixels without horizontal overflow.

## 5. Dashboard API

`GET /api/v1/owner/dashboard` is `no-store`, accepts no Brand scope, and returns:

- Brand identity and lifecycle status;
- Branch totals grouped by actual status and a bounded 12-row directory;
- Manager/Staff and account-status counts;
- Permission Profile, published Profile, active membership, and unassigned-account counts.

The query uses database `COUNT`/`GROUP BY` and bounded ordering rather than loading complete tables. It does not return customer identity, financial detail, secrets, Organization keys, Root controls, roadmap metrics, or fabricated targets. Refresh performs one bounded summary request. Detailed Growth data remains lazy on `/owner/growth` because it crosses Reporting and integration-health seams and is not required for initial navigation.

Brand Management owns the dashboard application coordinator. Its injected read seams are implemented by the owning Brand Management, Identity, and Access Control infrastructure. Composition wires them; Presentation only adapts the request/response. Reporting continues to own the Growth projection, so Owner Administration does not query Reporting persistence directly.

## 6. Authorization and status semantics

Dashboard visibility is not an authorization grant. Every linked API reauthorizes independently. Owner identity cannot sign into the workforce POS merely because it can monitor Brand data. To execute POS operations, the person needs a separately provisioned workforce account, active Branch membership, pinned published Permission Profile revision, selected Branch session, and exact capability/report dimensions.

Dashboard statuses are stored facts: `active`, `suspended`, and `closed`. “Needs attention” is the transparent sum of suspended Branches and workforce accounts without an active Branch assignment; it is not a business-health score. Growth provider states remain `configuration required`, monitoring-only, or gated according to actual adapters and evidence.

## 7. Remaining boundaries and risks

- The initial dashboard deliberately omits daily sales and financial totals. Those are available in the existing Reporting-owned Growth projection; adding a period-aware dashboard financial tile requires an explicit time window and freshness contract.
- Existing legacy Branches have no invented onboarding checklist. Only newly created target Branches receive a profile.
- The legacy Owner Administration repository still supports migration-era governance, workforce invitation and support workflows based on historical membership identifiers. Those workflows require a separate target-model contraction; they are not used as dashboard Brand authority.
- Resend worker readiness still requires independent process-health evidence. Configuration presence is not delivery readiness.
- Production deployment, data migration, credentials, provider activation and operating rehearsal remain separately authorized work.
