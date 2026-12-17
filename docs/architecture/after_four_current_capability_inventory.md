# AFTER FOUR — Current Capability Inventory

**Document status:** CANONICAL

**Last reconciled:** 2026-12-17

**Meaning:** `Implemented` means present in repository source and covered by relevant automated tests.
It does not mean deployed, operationally accepted, or Production-authorized.

## Identity planes

| Plane | Authentication | Scope source | Runtime authority |
|---|---|---|---|
| Platform Root | singleton account, PIN, TOTP; isolated Root WebAuthn/security controls | Root session | Explicit Platform Administration operation |
| Owner | Owner ID, Brand assignment, password; password reauthentication for protected commands | active `owner_brand_assignment` plus server-selected active same-Brand Branch | Every registered Brand/POS capability through current ownership; operation-specific state and policy gates still apply |
| Workforce | Brand, account ID, password | selected active workforce Branch membership | exact grant on pinned Permission Profile revision |

## Implemented capability areas

| Area | Current capability |
|---|---|
| Platform Administration | Brand/Owner creation, Root-only expiring/revocable one-Brand Owner assignment invitations, lifecycle security/audit views, controlled support-access workflow |
| Owner governance | Equal-Owner departure, suspension, emergency review, removal, and restoration under `qualified-majority-v2`; historical admission evidence retained |
| Owner Dashboard | Brand/Branch/workforce/permission summaries, unassigned accounts, navigation to Brand Administration, permissions, and Growth |
| Branch onboarding | suspended initial Branch, atomic operational profile, Manager onboarding assignment, activation gates, Staff restriction until activation |
| Permission settings | immutable profile revisions, exact capability/report grants, publication, explicit Branch membership assignment |
| Catalog | Brand master data, Branch prices/assortment/menu, Branch availability, authoritative quoting; exact Price publication remains policy-gated |
| POS Orders | draft/items/repricing/confirmation, reads, table-reference changes, operational cancellation/recovery |
| Payments | cash confirmation, bank evidence/reconciliation, refund approval/execution/recovery |
| Preparation | dispatch, tickets/items, execution, handoff, cancellation fences, remakes |
| Cash | drawer/session/count/close, discrepancy, handover, controlled movements |
| Daily Closing | provisional/final immutable revisions and blocker evaluation |
| Customers/Loyalty | Brand-isolated profiles, history, consent/privacy, loyalty ledger/adjustment/redemption |
| Inventory | materials, suppliers, recipes, receipts, stocktake, waste, append-only movements, cost visibility |
| Growth/Reporting | Owner-derived Brand context, revenue/payment/refund totals, Branch comparison |
| Mobile | workforce session, command intents/recovery, core POS reads/commands, secure session transport |
| Notifications | Root/Owner/workforce in-app delivery and Resend webhook evidence |

## Explicitly unavailable or separate

- Organization resources and identifiers.
- Owner-to-workforce permission inheritance or a synthetic Owner Permission Profile. Owner POS authority
  is instead derived from current active Brand ownership.
- Role Assignment or title-derived runtime authorization.
- Mandatory MFA for Owner, Manager, or Staff.
- Business/Owner WebAuthn.
- Cross-Brand workforce membership, customer sharing, or operational access.
- Production migration/deployment authority.

The capability-code catalogue is executable source in
`backend/app/contexts/access_control/domain/permission_catalogue.rb`. The complete active, inactive, and
non-profile classification is maintained in the
[Permission Capability Inventory](after_four_permission_capability_inventory.md).

