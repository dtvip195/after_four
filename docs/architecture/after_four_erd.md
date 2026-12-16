# AFTER FOUR — Current Logical ERD

**Document status:** CANONICAL

**Last reconciled:** 2026-12-16

This ERD shows architectural ownership and high-value relationships. The complete physical relation and
column authority is `backend/db/structure.sql`.

## Identity, Brand, and access

```mermaid
erDiagram
  PLATFORM_ROOT_IDENTITIES ||--o{ PLATFORM_ROOT_AUTHENTICATION_SESSIONS : opens
  BRANDS ||--o{ BRANCHES : contains
  OWNER_IDENTITIES ||--o| OWNER_BRAND_ASSIGNMENTS : assigned_once
  BRANDS ||--o{ OWNER_BRAND_ASSIGNMENTS : governed_by
  OWNER_IDENTITIES ||--o{ OWNER_AUTHENTICATION_SESSIONS : opens
  BRANDS ||--o{ USERS : authenticates
  BRANDS ||--o{ EMPLOYEES : employs
  USERS o|--o| USER_EMPLOYEE_LINKS : represented_by
  EMPLOYEES o|--o| USER_EMPLOYEE_LINKS : linked_from
  EMPLOYEES ||--o{ EMPLOYEE_BRANCH_ASSIGNMENTS : eligible_at
  BRANCHES ||--o{ EMPLOYEE_BRANCH_ASSIGNMENTS : receives
  BRANDS ||--o{ PERMISSION_PROFILES : defines
  PERMISSION_PROFILES ||--|{ PERMISSION_PROFILE_REVISIONS : versions
  PERMISSION_PROFILE_REVISIONS ||--o{ PERMISSION_GRANTS : grants
  USERS ||--o{ WORKFORCE_BRANCH_MEMBERSHIPS : holds
  BRANCHES ||--o{ WORKFORCE_BRANCH_MEMBERSHIPS : scopes
  PERMISSION_PROFILE_REVISIONS ||--o{ WORKFORCE_BRANCH_MEMBERSHIPS : pins
```

No Owner-to-workforce inheritance and no Organization/Role Assignment relationship exists.

## Commercial and operational core

```mermaid
erDiagram
  BRANDS ||--o{ CATEGORIES : owns
  CATEGORIES ||--o{ PRODUCTS : groups
  PRODUCTS ||--o{ PRODUCT_VARIANTS : offers
  BRANCHES ||--o{ CATALOG_PRICE_VERSIONS : prices
  PRODUCT_VARIANTS ||--o{ CATALOG_PRICE_VERSIONS : priced_by
  BRANCHES ||--o{ ORDERS : receives
  ORDERS ||--|{ ORDER_ITEMS : contains
  ORDERS ||--o| PAYMENTS : funded_by
  PAYMENTS ||--o{ PAYMENT_ATTEMPTS : attempted_by
  PAYMENTS ||--o{ PAYMENT_REFUNDS : corrected_by
  ORDERS ||--o| PREPARATION_DISPATCHES : dispatches
  PREPARATION_DISPATCHES ||--o| PREPARATION_TICKETS : creates
  PREPARATION_TICKETS ||--|{ PREPARATION_ITEMS : contains
  ORDERS ||--o| ORDER_CANCELLATION_CASES : recovered_by
  BRANCHES ||--o{ CASH_SESSIONS : operates
  BRANCHES ||--o{ DAILY_CLOSING_REPORTS : closes
```

## Customer, loyalty, and inventory

```mermaid
erDiagram
  BRANDS ||--o{ CUSTOMER_PROFILES : serves
  CUSTOMER_PROFILES ||--o| LOYALTY_ACCOUNTS : holds
  LOYALTY_ACCOUNTS ||--o{ LOYALTY_LEDGER_ENTRIES : records
  ORDERS o|--o| CUSTOMER_PROFILES : associates
  BRANCHES ||--o{ INVENTORY_MATERIALS : stocks
  INVENTORY_MATERIALS ||--o{ INVENTORY_MOVEMENTS : moves
  INVENTORY_MATERIALS ||--o| INVENTORY_POSITIONS : projects
  BRANCHES ||--o{ INVENTORY_GOODS_RECEIPTS : receives
  BRANCHES ||--o{ INVENTORY_STOCKTAKES : counts
```

## Scope rule

Direct Brand/Branch keys may be repeated where a composite constraint proves same-scope relationships or
preserves immutable historical attribution. This is deliberate enforcement, not a second tenancy model.

## Historical link map

<a id="6-product-and-recipe-erd"></a>
<a id="7-customer-and-loyalty-erd"></a>

