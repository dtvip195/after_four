# AFTER FOUR — Brand Role Permission Mapping

**Document status:** CANONICAL

**Last reconciled:** 2026-12-17

**Scope:** Complete mapping of the 78 active runtime identifiers to business-capability families,
enforcement, default roles, scope, risk, and compatibility treatment.

## Mapping rules

The identifier remains the exact backend decision seam. “Business capability” is the coherent group
shown to users and used to design roles; it does not collapse operations whose security or lifecycle
effects differ. Owner (`O`) receives registered Brand/POS capabilities through current ownership.
Manager (`M`) inherits Staff and receives listed management capabilities. Staff (`S`) receives only the
listed frontline capabilities. `—` means the default role does not receive the identifier. Custom and
historical profiles retain exact grants.

Enforcement abbreviations:

- `POS-CAT`: POS catalogue/menu controller plus `AuthorizeBranchOperation`.
- `POS-ORD`: Order controllers and ordering/cancellation adapters plus `AuthorizeBranchOperation`.
- `POS-PAY`: Payment controllers and payment/reconciliation/refund adapters.
- `POS-CASH`: Cash controllers and `CashOperationAuthorizationAdapter`.
- `POS-PREP`: Preparation/remake controllers and authorization adapters.
- `POS-PRINT`: `PrintJobsController` and exact Branch authorization.
- `POS-REPORT`: Daily Closing controller/adapter plus report dimensions.
- `POS-INV`: Inventory controller/adapter; cost also intersects report dimensions.
- `POS-CUST`: Customer controller/adapter.
- `POS-LOY`: Loyalty controller/adapter.
- `BR-WF`: `AuthorizeBrandOperation` plus Workforce administration adapter/application contract.
- `BR-AUD`: `AuthorizeBrandOperation` plus `AuditAccessAuthorizationAdapter`.
- `BR-CAT`: `AuthorizeBrandOperation`, Catalog operation registry and Catalog authorization adapter.

All POS paths additionally validate session, account/Owner authority, Brand, Branch/resource ancestry,
lifecycle and exact capability. Database-guarded commands revalidate their recorded authority context.

## Complete active mapping

| Existing identifier | Enforcement | Canonical business capability | Included operation | Defaults | Scope | Risk | Migration/compatibility |
|---|---|---|---|---|---|---|---|
| `pos.catalog.menu.read` | POS-CAT | Truy cập thực đơn POS | Read effective menu | O/M/S | Branch | Low | Retain; inherited by M from S. |
| `pos.catalog.availability.read` | POS-CAT | Tình trạng bán | Read Branch availability | O/M/S | Branch | Low | Retain; inherited by M from S. |
| `pos.catalog.availability.manage` | POS-CAT | Tình trạng bán | Change Branch availability | O/M/— | Branch | High | Retain as separate mutation. |
| `pos.orders.read` | POS-ORD | Quản lý đơn hàng | Read permitted Orders | O/M/S | Branch | Medium | Current-business-day read unless ownership or the separate historical-read capability authorizes more. |
| `pos.orders.history.read` | POS-ORD | Lịch sử đơn hàng | Remove the current-business-day bound for Order-derived reads | O/M/— | Branch | High | Manager direct; Owner through ownership; never inferred from a role key. Applies to detail, customer history, print, search, export, and report consumers. |
| `pos.orders.create` | POS-ORD | Quản lý đơn hàng | Create Draft Order | O/M/S | Branch | Medium | Retain; inherited by M from S. |
| `pos.orders.update` | POS-ORD | Quản lý đơn hàng | Change eligible Draft content | O/M/S | Branch | Medium | Retain; state guards remain separate. |
| `pos.orders.confirm` | POS-ORD | Quản lý đơn hàng | Confirm commercial snapshot | O/M/S | Branch | High | Retain exact irreversible boundary. |
| `pos.orders.hold` | POS-ORD | Quản lý đơn hàng | Place eligible Order on hold | O/M/S | Branch | Medium | Retain. |
| `pos.orders.exceptions.read` | POS-ORD | Ngoại lệ đơn hàng | Read operational exceptions | O/M/S | Branch | Medium | Retain; inherited by M from S. |
| `pos.orders.cancel` | POS-ORD | Hủy đơn hàng | Perform eligible audited cancellation | O/M/S | Branch | High | Retain; never deletion; reason and immutable provenance required. |
| `pos.orders.cancel.approve` | POS-ORD | Hủy đơn hàng | Resolve retained historical approval cases | O/M/— | Branch | Critical | Compatibility only; new eligible cancellation does not create an approval case. |
| `pos.orders.exceptions.close` | POS-ORD | Ngoại lệ đơn hàng | Close resolved exception | O/M/— | Branch | High | Retain separate disposition. |
| `pos.payments.read` | POS-PAY | Quản lý thanh toán | Read permitted Payment evidence | O/M/S | Branch | Medium | Retain. |
| `pos.payments.cash.confirm` | POS-PAY | Quản lý thanh toán | Confirm exact cash settlement | O/M/S | Branch | Critical | Retain exact settlement boundary. |
| `pos.payments.evidence.submit` | POS-PAY | Quản lý thanh toán | Submit payment evidence | O/M/S | Branch | High | Retain; does not approve. |
| `pos.payments.bank.observe` | POS-PAY | Đối soát thanh toán | Observe bank transfer state | O/M/— | Branch | High | Retain; Manager direct. |
| `pos.payments.review.read` | POS-PAY | Rà soát thanh toán | Read protected review queue | O/M/— | Branch | High | Retain. |
| `pos.payments.reconciliation.approve` | POS-PAY | Đối soát thanh toán | Approve reconciled settlement | O/M/— | Branch | Critical | Retain separate approval. |
| `pos.payments.refund.request` | POS-PAY | Hoàn tiền | Request Refund | O/M/— | Branch | High | Retain; no execution implication. |
| `pos.payments.refund.approve` | POS-PAY | Hoàn tiền | Approve Refund | O/M/— | Branch | Critical | Retain separate approval. |
| `pos.payments.refund.execute` | POS-PAY | Hoàn tiền | Execute approved Refund | O/M/— | Branch | Critical | Retain separate execution. |
| `pos.cash.sessions.read` | POS-CASH | Quản lý ca tiền mặt | Read cash session | O/M/S | Branch | Medium | Retain. |
| `pos.cash.sessions.open` | POS-CASH | Quản lý ca tiền mặt | Open cash session | O/M/S | Branch | High | Retain. |
| `pos.cash.sessions.count` | POS-CASH | Quản lý ca tiền mặt | Record count | O/M/S | Branch | High | Retain. |
| `pos.cash.sessions.handover` | POS-CASH | Quản lý ca tiền mặt | Hand over custody | O/M/S | Branch | High | Retain. |
| `pos.cash.sessions.close` | POS-CASH | Quản lý ca tiền mặt | Close reconciled session | O/M/— | Branch | Critical | Retain; Manager direct. |
| `pos.cash.sessions.force_close` | POS-CASH | Quản lý ca tiền mặt | Force close exceptional session | O/M/— | Branch | Critical | Retain separate exception. |
| `pos.cash.discrepancies.dispose` | POS-CASH | Xử lý chênh lệch tiền mặt | Record controlled disposition | O/M/— | Branch | Critical | Retain; no silent reconciliation. |
| `pos.cash.movements.authorize` | POS-CASH | Giao dịch tiền mặt | Authorize controlled movement | O/M/— | Branch | Critical | Retain separate authorization. |
| `pos.cash.movements.execute` | POS-CASH | Giao dịch tiền mặt | Execute movement | O/M/S | Branch | High | Retain; source/state guards still apply. |
| `pos.preparation.dispatch.read` | POS-PREP | Điều phối chuẩn bị món | Read dispatch state | O/M/S | Branch | Low | Retain. |
| `pos.preparation.dispatch.recover` | POS-PREP | Phục hồi điều phối | Recover failed dispatch | O/M/— | Branch | High | Retain recovery-only operation. |
| `pos.preparation.dispatch.retry` | POS-PREP | Phục hồi điều phối | Retry failed dispatch | O/M/— | Branch | High | Retain replay/lease controls. |
| `pos.preparation.work.read` | POS-PREP | Chuẩn bị món | Read preparation work | O/M/S | Branch | Low | Retain. |
| `pos.preparation.work.execute` | POS-PREP | Chuẩn bị món | Start/complete work | O/M/S | Branch | Medium | Retain. |
| `pos.preparation.handoff.read` | POS-PREP | Bàn giao món | Read handoff queue | O/M/S | Branch | Low | Retain. |
| `pos.preparation.handoff.execute` | POS-PREP | Bàn giao món | Execute handoff | O/M/S | Branch | Medium | Retain. |
| `pos.print_jobs.read` | POS-PRINT | In chứng từ | Read print jobs | O/M/S | Branch | Low | Retain. |
| `pos.print_jobs.execute` | POS-PRINT | In chứng từ | Execute/retry print | O/M/S | Branch | Medium | Retain. |
| `pos.preparation.remakes.read` | POS-PREP | Làm lại món | Read remake cases | O/M/S | Branch | Medium | Retain. |
| `pos.preparation.remakes.request` | POS-PREP | Làm lại món | Request remake | O/M/S | Branch | High | Retain. |
| `pos.preparation.remakes.approve` | POS-PREP | Làm lại món | Approve remake | O/M/— | Branch | High | Retain separate approval. |
| `pos.preparation.remakes.execute` | POS-PREP | Làm lại món | Execute approved remake | O/M/S | Branch | High | Retain state/approval guards. |
| `pos.reporting.daily_close.read` | POS-REPORT | Chốt ngày | Read close evidence | O/M/— | Branch + dimensions | High | Retain with `all/daily/current_branch`. |
| `pos.reporting.daily_close.prepare` | POS-REPORT | Chốt ngày | Prepare daily close | O/M/— | Branch + dimensions | Critical | Retain separate preparation. |
| `pos.reporting.daily_close.finalize` | POS-REPORT | Chốt ngày | Finalize daily close | O/M/— | Branch + dimensions | Critical | Retain irreversible boundary. |
| `pos.inventory.read` | POS-INV | Quản lý kho | Read inventory | O/M/S | Branch | Medium | Retain. |
| `pos.inventory.record` | POS-INV | Quản lý kho | Record ordinary movement/count | O/M/S | Branch | High | Retain append-only ledger rules. |
| `pos.inventory.manage` | POS-INV | Quản lý kho | Manage inventory configuration/operations | O/M/— | Branch | High | Retain. |
| `pos.inventory.approve` | POS-INV | Quản lý kho | Approve controlled inventory action | O/M/— | Branch | Critical | Retain separate approval. |
| `pos.inventory.cost.read` | POS-INV | Giá vốn kho | Read cost evidence | O/M/— | Branch + dimensions | High | Retain with `inventory_cost/custom/current_branch`. |
| `pos.customers.read` | POS-CUST | Chăm sóc khách hàng | Read permitted Customer profile | O/M/S | Brand data via Branch context | High | Retain privacy boundary. |
| `pos.customers.register` | POS-CUST | Chăm sóc khách hàng | Register Customer | O/M/S | Brand via Branch | High | Retain. |
| `pos.customers.associate` | POS-CUST | Chăm sóc khách hàng | Associate Customer to sale | O/M/S | Brand via Branch | High | Retain. |
| `pos.customers.service` | POS-CUST | Chăm sóc khách hàng | Perform ordinary service action | O/M/S | Brand via Branch | High | Retain. |
| `pos.customers.manage` | POS-CUST | Quản lý khách hàng | Perform elevated Customer management | O/M/— | Brand via Branch | Critical | Retain separate elevated path. |
| `pos.loyalty.read` | POS-LOY | Khách hàng thân thiết | Read balance/ledger | O/M/S | Brand via Branch | High | Retain. |
| `pos.loyalty.redeem` | POS-LOY | Khách hàng thân thiết | Redeem approved value | O/M/S | Brand via Branch | Critical | Retain exact value movement. |
| `pos.loyalty.adjust.request` | POS-LOY | Điều chỉnh điểm | Request adjustment | O/M/— | Brand via Branch | High | Retain separate request. |
| `pos.loyalty.adjust.approve` | POS-LOY | Điều chỉnh điểm | Approve adjustment | O/M/— | Brand via Branch | Critical | Retain separate approval. |
| `workforce.employee.create` | BR-WF | Quản lý nhân sự | Create Employee record | O/—/— | Brand | High | Retain Owner-only default. |
| `workforce.assignment.create` | BR-WF | Phân công nhân sự | Create assignment | O/—/— | Brand/Branch | High | Retain Owner-only default. |
| `workforce.assignment.terminate` | BR-WF | Phân công nhân sự | Terminate assignment | O/—/— | Brand/Branch | Critical | Retain Owner-only default. |
| `workforce.assignment.supersede` | BR-WF | Phân công nhân sự | Supersede assignment | O/—/— | Brand/Branch | Critical | Retain Owner-only default. |
| `workforce.staff.manage` | BR-WF | Quản trị tài khoản nhân sự | Manage workforce identity | O/—/— | Brand | Critical | Retain active compatibility identifier; no title inference. |
| `audit.brand.read` | BR-AUD | Kiểm toán Thương hiệu | Read audit evidence | O/—/— | Brand | High | Retain Owner-only default. |
| `audit.brand.export` | BR-AUD | Kiểm toán Thương hiệu | Export audit evidence | O/—/— | Brand | Critical | Retain separate export. |
| `audit.brand.integrity` | BR-AUD | Kiểm toán Thương hiệu | Verify integrity | O/—/— | Brand | Critical | Retain separate integrity operation. |
| `catalog.read` | BR-CAT | Quản lý danh mục | Read catalogue administration data | O/M/— | Brand | Medium | Retain; Manager direct. |
| `catalog.category.manage` | BR-CAT | Quản lý nhóm sản phẩm | View/create/update/delete eligible Category | O/M/— | Brand | High | Retain consolidated management operation. |
| `catalog.product.manage` | BR-CAT | Quản lý sản phẩm | View/create/update/delete eligible Product | O/M/— | Brand | High | Retain consolidated management operation. |
| `catalog.variant.manage` | BR-CAT | Quản lý biến thể | View/create/update/delete eligible Variant | O/M/— | Brand | High | Retain consolidated management operation. |
| `catalog.modifier.manage` | BR-CAT | Quản lý tùy chọn | View/create/update/delete eligible Modifier | O/M/— | Brand | High | Retain consolidated management operation. |
| `catalog.price.manage` | BR-CAT | Quản lý giá nháp | Create/edit eligible unpublished Price | O/M/— | Brand/Branch | Critical | Retain; does not publish. |
| `catalog.price.publish` | BR-CAT | Xuất bản giá | Publish controlled Price interval | O/—/— | Brand/Branch | Critical | Identifier retained; policy remains `policy_decision_required`, so catalogue presence is not sufficient. |
| `catalog.branch_assortment.manage` | BR-CAT | Danh mục bán theo Chi nhánh | Manage Branch assortment | O/M/— | Branch | High | Retain; Manager direct. |
| `catalog.branch_menu.publish` | BR-CAT | Thực đơn theo Chi nhánh | Publish Branch menu | O/M/— | Branch | Critical | Retain separate publication. |

The table has exactly 78 rows: 61 POS identifiers and 17 Brand-operation identifiers. There is no
active `pos.orders.delete` identifier. Delete, cancellation and refund remain different business
operations; no mapping treats one as another.

Cancellation permits only Draft (with a positive total), confirmed, held, or expired Orders whose
financial state is known unpaid and whose Preparation state is `none`. Paid or unknown financial
evidence, any queued/in-progress/completed Preparation evidence, an empty Draft, and every other Order
state fail closed. The persisted Vietnamese state label is `Đã hủy`.

## Inactive compatibility evidence

`workforce.staff.read`, `reports.view`, and `reports.export` remain invalid active grants and are
preserved only in `deprecated_permission_grant_evidence` under the existing reconciliation migration.
They have no safe automatic mapping to the 78 active identifiers.

## Consumer completeness

The executable equality spec requires the catalogue to equal the union of the typed POS and Brand
capability value objects exactly once. Application input rejects identifiers outside that registry,
PostgreSQL rejects the three inactive identifiers, and runtime authorization requires an exact active
grant or current ownership evidence. Dynamic consumers use typed value objects or exact capability
strings at composition boundaries; no wildcard or role-name fallback is accepted.
