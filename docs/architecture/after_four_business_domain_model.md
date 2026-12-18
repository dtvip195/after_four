# AFTER FOUR — Business Domain Model

**Document status:** CANONICAL

**Last reconciled:** 2026-12-17

**Scope:** Current business vocabulary, ownership, boundaries, and invariants. Physical tables are
documented in the Data Dictionary.

## Business hierarchy

```mermaid
flowchart TD
  ROOT[Platform Root] -->|governs| BRAND[Brand]
  BRAND -->|contains| BRANCH[Branch]
  BRAND --> OWNER[Equal Owners]
  OWNER -->|OwnerBrandAssignment authority| OPS
  BRAND --> ACCOUNT[Workforce Accounts]
  ACCOUNT --> MEMBERSHIP[Branch Membership]
  BRANCH --> MEMBERSHIP
  MEMBERSHIP --> PROFILE[Published Role/Profile Revision]
  BRANCH --> OPS[POS & Operations]
```

Organization is not a current domain concept. Do not use it as a synonym for Brand, tenant, employer,
ownership, or authorization scope.

## Core terms

| Term | Meaning |
|---|---|
| Platform Root | Singleton platform-governance identity, isolated from business operations |
| Brand | Business ownership and server-side isolation boundary |
| Branch | Physical operating location owned directly by one Brand |
| Owner | Separate identity assigned to at most one Brand; ownership authority covers that Brand and its Branches |
| Workforce account | Manager/Staff credential identity belonging to one Brand |
| Employee | Workforce employment/profile record; not a credential or permission |
| Employee Branch Assignment | Effective-dated eligibility to work at a Branch; grants no capability |
| Workforce Branch Membership | Account/Branch relationship pinned to a Permission Profile revision |
| Default operational role | Brand-scoped `staff` or `manager` Permission Profile; Manager pins Staff as parent |
| Permission Profile | Named compatibility/custom policy with immutable revisions and explicit operation/report grants |
| Brand Operational Session | Opaque ordinary browser session category used by Owner, Manager and Staff; it never contains client-authoritative authority claims |

## Bounded contexts

| Context | Owns | Important exclusions |
|---|---|---|
| Brand Management | Brand, Branch, operational Branch profile, direct ancestry | Credentials and permissions |
| Identity | Root/Owner/workforce credentials and sessions; Root-authorized Owner admission; Owner assignment lifecycle/governance evidence | Employment and POS permission policy |
| Access Control | Permission Profiles/revisions/grants and workforce Branch memberships | Authentication credentials |
| Workforce | Employee, Employee Branch Assignment, invitations/delegation | Session and runtime authorization |
| Catalog | Category, Product, Variant, modifiers, Price versions, assortment, menu, availability | Sold snapshots |
| Orders | Order, Order Item, repricing acceptance, cancellation/recovery cases | Payment and preparation truth |
| Payments | Payment, attempts, reconciliation, refunds, review evidence | Cash drawer counts and preparation |
| Preparation | Dispatch, ticket/item execution, handoff, remake, cancellation consequence | Payment funding truth |
| Cash Management | Drawer/session/count/discrepancy/handover/movement | Provider settlement truth |
| Inventory | Materials, suppliers, recipes, receipts, positions, movements, stocktakes, waste | Sales price authority |
| Customers | Profile, phone admission, consent, service/privacy evidence | Workforce authentication |
| Loyalty | Account, append-only ledger, adjustments and redemption evidence | Payment mutation |
| Reporting | Daily Closing and Growth projections | Source transaction ownership |
| Operations | Print jobs/events and operational delivery evidence | Order/Payment state |
| Platform | Root administration audit, notifications, support grants, Brand audit evidence | Default business-data access |

Filesystem context names preserve established Ruby vocabulary (`Orders`, `Payments`, `Preparation`,
and so on). The collection directory `backend/app/contexts/` is not a `Contexts` Ruby namespace.

## Identity invariants

- Root credentials/session category are isolated. Owner and workforce credentials remain
  non-interchangeable actor adapters inside the shared Brand Operational Session category.
- One active Root record is enforced by PostgreSQL.
- Owner assignment is unique by Owner and may point to only one Brand.
- Only Platform Root may create an Owner identity or authorize an Owner Brand assignment; existing
  Owners have no admission vote or veto.
- Multiple Owners of one Brand have equal standing. Departure, suspension, emergency suspension,
  removal, and restoration remain governed separately from admission.
- Historical admission proposals, decisions, invitations, and policy snapshots remain attributable
  evidence and are not current admission authority.
- A workforce account has one immutable Brand parent.
- A workforce membership, its Branch, account, profile, and revision must share the same Brand.
- Every Brand owns exactly one `staff` and one `manager` default role definition. Manager inherits the
  pinned Staff revision; Owner authority is not represented by either role.
- A User–Employee link and Employee Branch Assignment never confer a POS capability.

## Sales and fulfillment

**Order** records commercial intent and immutable confirmed sales evidence. It does not own funding,
preparation, printing, or handoff state.

**Payment** records whole-Order funding. **Payment Attempt** records one method/provider attempt.
Unknown outcomes require reconciliation. **Refund** is a new financial fact; it does not rewrite the
successful payment.

**Preparation Dispatch** is the durable handoff created after full payment. **Preparation Ticket** and
**Preparation Item** own making progress. Any Preparation evidence makes ordinary Order cancellation
ineligible. Paid or financially unknown Orders also fail closed. Recovery, Refund, waste, remake, or
customer-exception workflows remain separate append-only facts and never turn those Orders into an
ordinary cancellation candidate or erase completed work.

**Print Job** is independent. A print failure never changes Order or Payment success.

## Cash, inventory, customers, and loyalty

- A Cash Session is an accountable drawer period, not an Employee shift. Counts and discrepancies are
  evidence; forced close and movements require their exact capabilities.
- Inventory movements are immutable source facts. Positions are constrained projections. Recipe
  versions and consumption preserve provenance.
- Customer phone admission and profiles are Brand-isolated. Purchase history preserves originating
  Branch. Anonymization preserves nonidentifying business history.
- Loyalty points are an append-only ledger. Redemptions and adjustments reference their source facts.

## Cross-context rules

1. Cross-context work uses Application contracts and composition adapters, never another context's
   Active Record class.
2. A transaction may coordinate local context adapters where atomicity is required, but business
   validation remains in its owning context.
3. Outbox/audit evidence is appended atomically when the operation contract requires it.
4. Every cross-Brand relationship fails closed at both application and database boundaries.
5. Clients request operations; they do not submit authoritative actors, permissions, prices, totals,
   lifecycle outcomes, or ancestry.

## Deliberately unresolved

Exact Price publication authority is the only known business-policy blocker in an otherwise implemented
Catalog preparation path. Production deployment, physical-device acceptance, legal review, and provider
activation are external readiness concerns, not missing domain entities.

## Historical link map

<a id="3-bounded-context-overview"></a>
<a id="6-workforce-and-payroll"></a>
<a id="7-catalog-prices-recipes-and-historical-snapshots"></a>
<a id="8-sales-payment-preparation-printing-and-delivery"></a>
<a id="82-order-lifecycle"></a>
<a id="9-inventory-and-procurement"></a>
<a id="10-cash-and-finance"></a>
<a id="11-customers-loyalty-and-promotions"></a>
<a id="12-other-operational-domains"></a>
