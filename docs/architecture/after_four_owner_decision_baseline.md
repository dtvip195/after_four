# AFTER FOUR — Owner Decision Baseline

**Document status:** CANONICAL

**Last reconciled:** 2026-12-17

**Scope:** Owner-confirmed business and architecture decisions. This baseline controls when older
workshops, ballots, plans, ADR bodies, prototypes, or implementation reports conflict with it.

## 1. Repository architecture

`ODB-ARCH-ROOT-01` — The active hierarchy is:

```text
Platform Root → Brand → Branch → POS & Operations
```

- Organization is not an active business entity, tenancy boundary, authorization scope, API resource,
  or database parent.
- A Branch belongs directly to exactly one Brand.
- Brand is the server-enforced business isolation boundary; Branch is the operational isolation boundary.
- Platform Root is a singleton governance identity and does not automatically receive business-data
  access.
- Layered DDD and inward dependencies follow ADR-0011.
- ADR-0026 is the accepted repository contract for this architecture.

This decision supersedes every earlier hierarchy, operational-tenant bridge, and compatibility-anchor
direction. Historical wording remains evidence only.

## 2. Identity and authentication

`ODB-ID-01` — Root is an isolated identity/session plane. Owner identity remains distinct from
workforce identity, but all ordinary browser users share the Brand Operational Session category.

- Platform Root uses isolated PIN and TOTP controls. Exactly one persistent reusable TOTP Recovery Key
  may recover/re-enrol TOTP only. It cannot reset or recover the Root PIN.
- Root PIN Reset and TOTP Recovery are separate ceremonies, credentials, verifiers, audit actions, and
  session-revocation paths.
- Root-only WebAuthn security/migration controls may remain. They cannot authenticate an ordinary
  account or bypass PIN/TOTP policy.
- Owner, Manager, and Staff authenticate with their own account credentials. Ordinary accounts do not
  require MFA.
- There are exactly two non-mobile session categories: the isolated Platform Root Session and the
  Brand Operational Session used by Owner, Manager, and Staff. Opaque server-side sessions remain.
- Owner may perform Brand and POS operations through current `OwnerBrandAssignment` authority. Owner
  never needs, receives, or edits a Manager/Staff grant, and ownership grants no Platform Root authority.
- Mobile session consolidation remains outside this decision.

## 3. Ownership

`ODB-OWNER-01` — `OwnerBrandAssignment` is the only Owner-to-Brand relationship.

- A Brand may have multiple equal active Owners.
- There is no primary, senior, creator, weighted, or tie-breaking Owner.
- An Owner may be assigned to at most one Brand.
- Platform Root is the sole authority for creating Owner accounts and assigning eligible accounts as
  Owners of a Brand. Neither operation requires voting, approval, consent, or authorization from
  existing Brand Owners.
- A Root-authorized assignment is completed through a Root-attributable, expiring, revocable,
  single-use invitation. Multiple valid Root assignment invitations may coexist for the same Brand.
- New Root admissions use `platform-root-owner-admission-v1`; historical admission evidence retains
  the policy and actor provenance recorded when it occurred.
- Owner assignment status is server-derived. A suspended assignment denies Owner Dashboard, Growth,
  and Brand administration access.
- `qualified-majority-v2` remains current for voluntary departure, routine suspension, emergency
  suspension/review, permanent removal, and restoration. It no longer authorizes new Owner admission,
  and new Owner Governance Proposals cannot use action `add`.
- Historical Owner invitations, proposals, decisions, assignment evidence, and policy snapshots remain
  immutable and attributable. They grant no new authority and are not rewritten as Root admissions.

## 4. Workforce authorization

`ODB-AUTHZ-01` — Brand ownership and pinned operational role revisions are the two runtime Brand/POS
authority sources.

- Every workforce account belongs to exactly one Brand.
- Every Brand has exactly two default operational role definitions: `staff` (Nhân viên) and `manager`
  (Quản lý). Owner is not an ordinary role definition.
- Manager explicitly inherits the pinned Staff revision and adds approved management capabilities.
  Role-name comparisons never authorize.
- Each workforce membership pins one published or superseded immutable Permission Profile revision.
- Authorization requires the authenticated workforce session, selected same-Brand active membership,
  eligible Branch/profile/revision state, and the exact operation capability.
- Legacy account classification remains descriptive. The membership's pinned default-role revision (or
  retained compatibility profile) is authoritative.
- Owner authorization requires a current Owner session, active same-Brand `OwnerBrandAssignment`, and
  same-Brand resource ancestry on every request. It is derived from ownership, not an editable grant.
- Branch assignment and Employee linkage provide workforce evidence, not authorization by themselves.
- Client-supplied actor, Brand, Branch, role, capability, or price facts are never authority.

Manager and Staff may retain multiple same-Brand Branch memberships and explicitly switch among active
assignments. Owner explicitly selects one active same-Brand Branch in server-side session state before
Brand operational or POS access and may switch among all active Branches in the owned Brand. Staff
Order reads are Branch-wide for the current calendar day in the Branch business timezone. Current
ownership and workforce authority with effective `pos.orders.history.read` remove that day bound for
the selected Branch; a Manager title alone never does. Orders are never hard-deleted. Eligible unpaid
Draft, confirmed, held, or expired Orders without Preparation evidence may instead be cancelled with
a required reason and immutable actor/time/state evidence; paid, financially unknown, Preparation-linked,
empty-Draft, and other-state cancellations fail closed.

## 5. Owner Dashboard and onboarding

`ODB-OWNER-UI-01` — Preserve the implemented Owner experience:

- `/owner/dashboard` is the default Owner landing page.
- Dashboard data is real Brand/Branch/workforce/permission data derived from the Owner session and active
  assignment.
- It shows Manager/Staff overview, Permission Profile and Branch assignments, unassigned accounts, and
  links to Brand Administration, Permission Settings, and Growth.
- Growth uses Owner-derived Brand context and real revenue, payment, refund, and Branch comparison data.
- A new Branch starts suspended. Its operational profile is created atomically.
- Manager onboarding assignment is supported. Staff assignment is blocked until Branch activation.
- Root-only controls never appear in Owner Dashboard.

## 6. Operational business invariants

The following established rules remain active unless a narrower canonical decision says otherwise:

- A fully successful persisted Payment precedes Preparation dispatch.
- Order, Payment, Preparation, printing, cash, inventory, customer, loyalty, and reporting lifecycles are
  independently owned and cannot overwrite one another's history.
- Confirmed commercial/financial evidence is immutable; correction uses explicit append, reversal,
  refund, supersession, or controlled case workflows.
- Idempotency conflicts fail closed. Unknown external outcomes enter recovery/reconciliation rather than
  fabricated success.
- Brand and Branch isolation applies to all operational reads and writes.
- Customer and Loyalty data may be shared across Branches of the same Brand where implemented policy
  allows; cross-Brand sharing and automatic profile merge are prohibited.
- Customer identity is the immutable internal UUID; no customer code is required or exposed. A name and
  current valid phone number are required. Phone is unique within a Brand and may change without changing
  the Customer UUID or historical Order associations. Customer lookup uses phone rather than UUID.
  Authorized POS users may see the full current phone within their permitted Brand and Branch scope;
  other contact information retains its existing policy.
- Inventory movements and loyalty entries are append-only ledger facts.

### Commercial management-reporting scope

AFTER FOUR is an operational POS and internal business-management system, not professional accounting software.
Current Commercial reporting is limited to internal management reporting and evidence-backed
unit economics. Missing Recipe/BOM, Ingredient or BUY price, conversion, yield/waste, allocation,
packaging, actual reporting-data, or review evidence keeps the affected result unavailable; it is never
invented or promoted to an approved cost.

Legal-entity management, tax calculation or filing, invoice/e-invoice workflows, general ledger,
statutory accounting, and professional accounting workflows remain outside current application scope.
The absence of the historical `CORE-OD-03/04` Tax/Accounting conclusions therefore does not block the current Commercial Milestone A
management-reporting scope. Those packages remain traceable and may be
reopened only by an explicit later scope decision. Commercial Milestone A remains incomplete, and this
scope decision grants no supplier contact, procurement, physical trial, evidence acceptance, runtime
capability, deployment, or Production authority.

## 7. Catalog and Price policy

- Catalog master data is Brand-scoped; Branch price, assortment, menu, and availability are
  Branch-scoped.
- Sold Order Items retain immutable product, variant, modifier, Price, and publication evidence.
- Published Price intervals use UTC half-open semantics and may not overlap for the same commercial key.
- Exact Price publication authority remains unresolved. Publication stays fail-closed with
  `policy_decision_required`; no launch Price or approval authority may be invented.

## 8. Status and production boundary

Repository implementation and test evidence do not grant deployment, operational acceptance, legal
approval, production data migration, provider activation, or Production Authorization. Production
actions remain separately gated. The current capability inventory distinguishes source implementation
from external readiness.

## 9. Precedence

1. This Owner Decision Baseline controls Owner-confirmed policy.
2. Accepted, non-superseded ADRs control technical architecture within that policy.
3. Executable source, migrations, and `structure.sql` control implementation state.
4. The Business Domain Model, API Contract, and data documents describe the current implementation.
5. Research, plans, ballots, workshops, completion reports, and superseded ADRs are historical or
   supporting evidence only.

Related sources: [ADR-0027](adr/0027-platform-root-owner-admission-authority.md),
[ADR-0026](adr/0026-brand-rooted-repository-architecture.md),
[Business Domain Model](after_four_business_domain_model.md),
[Capability Inventory](after_four_current_capability_inventory.md), and
[Legacy Cleanup Register](after_four_legacy_cleanup_register.md).

## Historical link map

These empty anchors keep historical research links navigable without restoring superseded policy text.

<a id="2-ordering-and-payment"></a>
<a id="3-cash-management-and-expenses"></a>
<a id="4-reporting"></a>
<a id="5-catalogpricing-mvp"></a>
<a id="5a-production-mvp-customer-loyalty-and-promotions-scope"></a>
<a id="6-global-data-retention-and-deletion"></a>
<a id="7-identity-and-authorization"></a>
<a id="commercial-workstream-03-decisions"></a>
<a id="consolidated-p1-owner-decisions"></a>
<a id="customer-management-decisions"></a>
<a id="identifier-format-and-allocation"></a>
<a id="odb-category-and-identifier-governance"></a>
<a id="package-c0-lifecycle-authority-and-prerequisite-decisions"></a>
<a id="project-wide-architecture"></a>
<a id="wave-1-semantic-design-gate-and-portfolio-decisions"></a>
<a id="wave-2-cash-owner-decisions"></a>
<a id="wave-2-conditional-direction-and-clarification-responses"></a>
<a id="wave-2-consolidated-owner-decisions"></a>
