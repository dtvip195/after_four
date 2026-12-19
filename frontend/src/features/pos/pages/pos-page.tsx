import { useCallback, useEffect, useMemo, useRef, useState } from "react"
import { Check, Coffee, MapPin, Minus, Plus, RefreshCw, Search, ShoppingBag, Trash2 } from "lucide-react"
import { useSearchParams } from "react-router"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Checkbox } from "@/components/ui/checkbox"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { Textarea } from "@/components/ui/textarea"
import { quoteVariant, readBranchMenu } from "@/features/catalog/catalog-api"
import { CustomerOrderPanel } from "@/features/customers/components/customer-order-panel"
import { useBrandOperationalAuth } from "@/features/auth/use-brand-operational-auth"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import { ConfirmCommandButton } from "@/features/pos/components/confirm-command-button"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { OperationalStatusBadge } from "@/features/pos/components/operational-status-badge"
import { useOrderMutationQueue } from "@/features/pos/hooks/use-order-mutation-queue"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import {
  addOrderItem,
  changeTableReference,
  changeItemQuantity,
  confirmOrder,
  createDraft,
  readOrder,
  removeOrderItem,
  repriceOrder,
} from "@/features/pos/order-api"
import { confirmCash } from "@/features/pos/payment-api"
import { useFormValidation } from "@/hooks/use-form-validation"

import type { BranchCommercialMenu, CommercialMenuItem } from "@/features/catalog/types/catalog"
import type { OrderOperation, Settlement } from "@/features/pos/types/operations"
import type { FieldErrors } from "@/components/ui/form-validation"

function PosPage() {
  const [searchParams, setSearchParams] = useSearchParams()
  const { branch, loading: branchLoading, error: branchError } = useBranchScope()
  const { commandReady } = useBrandOperationalAuth()
  const [menu, setMenu] = useState<BranchCommercialMenu | null>(null)
  const [menuError, setMenuError] = useState<unknown>(null)
  const [menuLoading, setMenuLoading] = useState(false)
  const [query, setQuery] = useState("")
  const [channel, setChannel] = useState("takeaway")
  const [tableReference, setTableReference] = useState("")
  const [order, setOrder] = useState<OrderOperation | null>(null)
  const [orderLoading, setOrderLoading] = useState(false)
  const [orderError, setOrderError] = useState<unknown>(null)
  const [selected, setSelected] = useState<CommercialMenuItem | null>(null)
  const [selections, setSelections] = useState<Record<string, string[]>>({})
  const [note, setNote] = useState("")
  const commitOrder = useCallback((next: OrderOperation | null) => setOrder(next), [])
  const {
    busySlot: busy,
    clearCommandState,
    commandError,
    runCommand,
    runOrderMutation,
    setCurrentOrder,
    unknownOutcome,
  } = useOrderMutationQueue(commitOrder)
  const [settlement, setSettlement] = useState<Settlement | null>(null)
  const branchId = branch?.id
  const orderId = searchParams.get("order")
  const previousBranchId = useRef<string | undefined>(branchId)

  useEffect(() => {
    if (previousBranchId.current && branchId && previousBranchId.current !== branchId) {
      setSearchParams({}, { replace: true })
      setCurrentOrder(null)
      setSettlement(null)
      setSelected(null)
      setMenu(null)
      setQuery("")
    }
    previousBranchId.current = branchId
  }, [branchId, setCurrentOrder, setSearchParams])

  useEffect(() => {
    const controller = new AbortController()
    queueMicrotask(() => {
      if (controller.signal.aborted) return
      clearCommandState()
      if (!branchId) return
      setMenuLoading(true)
      setMenuError(null)
      void readBranchMenu(branchId, controller.signal)
        .then((next) => { if (!controller.signal.aborted && next.branchId === branchId) setMenu(next) })
        .catch((caught: unknown) => {
          if (!controller.signal.aborted) setMenuError(caught)
        })
        .finally(() => { if (!controller.signal.aborted) setMenuLoading(false) })
    })
    return () => controller.abort()
  }, [branchId, clearCommandState, setCurrentOrder])

  useEffect(() => {
    const controller = new AbortController()
    queueMicrotask(() => {
      setCurrentOrder(null)
      setSettlement(null)
      setOrderError(null)
      if (!branchId || !orderId) {
        setOrderLoading(false)
        return
      }
      setOrderLoading(true)
      void readOrder(branchId, orderId, controller.signal)
        .then((next) => { if (!controller.signal.aborted) setCurrentOrder(next) })
        .catch((caught: unknown) => {
          if (!(caught instanceof DOMException && caught.name === "AbortError")) setOrderError(caught)
        })
        .finally(() => { if (!controller.signal.aborted) setOrderLoading(false) })
    })
    return () => controller.abort()
  }, [branchId, orderId, setCurrentOrder])

  function selectOrder(next: OrderOperation) {
    setCurrentOrder(next)
    setSearchParams({ order: next.id }, { replace: true })
  }

  const items = useMemo(() => {
    const normalized = query.trim().toLocaleLowerCase("vi")
    return (menu?.items ?? []).filter((item) => !normalized ||
      `${item.product.name} ${item.variant_name} ${item.category.name}`.toLocaleLowerCase("vi").includes(normalized))
  }, [menu, query])

  if (branchLoading) return <PageStatus label="Đang xác minh phạm vi Chi nhánh…" />
  if (branchError || !branch) return <OperationFeedback error={branchError ?? new Error("Không có chi nhánh được cấp quyền.")} />

  const editable = order?.status === "draft"

  return (
    <div className="space-y-5">
      <header className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
        <div>
          <p className="text-meta font-bold tracking-label text-brand-clay">POS · {branch.name}</p>
          <h1 className="mt-1 text-page font-bold tracking-heading">Bán hàng tại quầy</h1>
          <p className="mt-1 text-sm text-muted-foreground">Thực đơn đã công bố, đơn nháp và thanh toán chính thức theo Chi nhánh.</p>
        </div>
        <div className="flex items-center gap-2">
          <Select value={channel} onValueChange={(value) => { setChannel(value); if (value !== "dine_in") setTableReference("") }} disabled={Boolean(orderId)}>
            <SelectTrigger className="min-h-target w-40" aria-label="Kênh phục vụ"><SelectValue /></SelectTrigger>
            <SelectContent><SelectItem value="takeaway">Mang đi</SelectItem><SelectItem value="dine_in">Tại quán</SelectItem></SelectContent>
          </Select>
          {channel === "dine_in" && !orderId && <div className="relative">
            <MapPin aria-hidden="true" className="absolute top-1/2 left-3 size-4 -translate-y-1/2 text-muted-foreground" />
            <Label htmlFor="pos-table-reference" className="sr-only">Vị trí bàn tùy chọn</Label>
            <Input id="pos-table-reference" className="min-h-target w-40 pl-9" maxLength={32} value={tableReference} onChange={(event) => setTableReference(event.target.value)} placeholder="Bàn / vị trí" />
          </div>}
          <Button
            className="min-h-target"
            disabled={!commandReady || Boolean(orderId) || busy !== null}
            onClick={() => void runOrderMutation({
              slot: "create",
              orderId: null,
              fingerprint: `${branch.id}:${channel}:${tableReference.trim()}`,
              commandLabel: "Tạo đơn nháp",
              resourceReference: branch.name,
              reconciliation: { operation: "order.create", target: { kind: "branch", branch_id: branch.id } },
              operation: ({ branchId: currentBranchId, idempotencyKey }) => createDraft(
                currentBranchId, channel, tableReference.trim() || null, { idempotencyKey }
              ),
            })
              .then(selectOrder).catch(() => undefined)}
          >
            <ShoppingBag aria-hidden="true" />Tạo đơn nháp
          </Button>
        </div>
      </header>

      {!commandReady && (
        <Alert role="status"><AlertTitle>Phiên chỉ đọc</AlertTitle><AlertDescription>Phiên khôi phục không có bằng chứng CSRF. Đăng xuất thành công rồi đăng nhập lại để gửi lệnh.</AlertDescription></Alert>
      )}
      <OperationFeedback error={commandError} unknownOutcome={unknownOutcome} />
      {unknownOutcome && <p className="text-sm text-muted-foreground">Làm mới đơn chính thức trước. Chỉ thử lại đúng nút nếu trạng thái chưa thay đổi; hệ thống sẽ giữ cùng mã chống trùng lặp cho ý định này.</p>}
      {orderLoading && <PageStatus label="Đang khôi phục đơn chính thức…" />}
      <OperationFeedback error={orderError} />
      {Boolean(orderError) && <Button variant="outline" className="min-h-target" onClick={() => setSearchParams({}, { replace: true })}>Bỏ liên kết đơn lỗi</Button>}

      <div className="grid gap-5 xl:grid-cols-[minmax(0,1fr)_25rem]">
        <section className="space-y-4" aria-label="Thực đơn thương mại">
          <div className="relative max-w-lg">
            <Search aria-hidden="true" className="absolute top-1/2 left-3 size-4 -translate-y-1/2 text-muted-foreground" />
            <Label htmlFor="pos-menu-search" className="sr-only">Tìm món</Label>
            <Input id="pos-menu-search" className="min-h-target pl-9" value={query} onChange={(event) => setQuery(event.target.value)} placeholder="Tìm sản phẩm, biến thể hoặc danh mục" />
          </div>
          {menuLoading && <PageStatus label="Đang tải thực đơn đã công bố…" />}
          <OperationFeedback error={menuError} />
          {!menuLoading && items.length === 0 && !menuError && <EmptyState label="Không có món phù hợp trong thực đơn Chi nhánh." />}
          <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
            {items.map((item) => (
              <button
                key={item.variant_id}
                type="button"
                disabled={!item.sellable || !editable}
                className="rounded-xl text-left outline-none focus-visible:ring-2 focus-visible:ring-ring disabled:cursor-not-allowed disabled:opacity-55"
                onClick={() => { setSelected(item); setSelections({}); setNote("") }}
              >
                <Card className="h-full transition-colors hover:bg-accent/40">
                  <CardHeader>
                    <div className="flex items-center justify-between gap-2"><Coffee aria-hidden="true" className="size-5 text-primary" /><Badge variant={item.sellable ? "default" : "secondary"}>{item.sellable ? "Có thể bán" : "Không khả dụng"}</Badge></div>
                    <CardTitle>{item.product.name}</CardTitle>
                    <CardDescription>{item.variant_name} · {item.category.name}</CardDescription>
                  </CardHeader>
                  <CardContent>{item.price ? <strong className="numeric-data text-lg">{formatVnd(item.price.amount_minor)}</strong> : <span className="text-destructive">Chưa có giá</span>}</CardContent>
                </Card>
              </button>
            ))}
          </div>
        </section>

        <aside className="space-y-4 xl:sticky xl:top-24 xl:self-start" aria-label="Đơn hiện tại">
          {order && <CustomerOrderPanel branchId={branch.id} order={order} commandReady={commandReady} onOrder={setCurrentOrder} />}
          {selected && editable && order && (
            <ProductConfiguration item={selected} selections={selections} onSelections={setSelections} note={note} onNote={setNote}
              disabled={busy !== null}
              onAdd={() => void runOrderMutation({
                slot: `add:${selected.variant_id}`,
                orderId: order.id,
                fingerprint: JSON.stringify({ order: order.id, variant: selected.variant_id, selections, note }),
                commandLabel: "Thêm món vào đơn",
                resourceReference: order.orderNumber,
                reconciliation: { operation: "order.item.add", target: { kind: "order", order_id: order.id } },
                operation: async ({ branchId: currentBranchId, order: currentOrder, idempotencyKey }) => {
                  if (!currentOrder) throw new Error("Không tìm thấy đơn nháp hiện tại.")
                  const quoted = await quoteVariant(currentBranchId, selected.variant_id, selections)
                  if (!quoted.accepted || !quoted.selections_valid) {
                    throw new Error(quoted.selection_reasons.join(" · ") || messages.pos.errors.quote_rejected)
                  }
                  return addOrderItem(currentBranchId, currentOrder, {
                    variantId: selected.variant_id,
                    selections,
                    quantity: 1,
                    note: note.trim() || null,
                  }, { idempotencyKey })
                },
              }).then(() => setSelected(null)).catch(() => undefined)} />
          )}
          <OrderPanel key={`${order?.id ?? "none"}:${order?.tableReference ?? "none"}`} order={order} settlement={settlement} busy={busy} commandReady={commandReady}
            onTableReference={(next, reason) => order && void runOrderMutation({
              slot: "table-reference",
              orderId: order.id,
              fingerprint: `${order.id}:${order.version}:${next}:${reason}`,
              commandLabel: "Cập nhật bàn",
              resourceReference: order.orderNumber,
              reconciliation: { operation: "order.table_reference.change", target: { kind: "order", order_id: order.id } },
              operation: ({ branchId: currentBranchId, order: currentOrder, idempotencyKey }) => {
                if (!currentOrder) throw new Error("Không tìm thấy đơn nháp hiện tại.")
                return changeTableReference(currentBranchId, currentOrder, next, reason, { idempotencyKey })
              },
            }).catch(() => undefined)}
            onQuantity={(itemId, quantity) => order && void runOrderMutation({
              slot: `quantity:${itemId}`,
              orderId: order.id,
              fingerprint: `${order.id}:${itemId}:${quantity}`,
              commandLabel: "Cập nhật số lượng món",
              resourceReference: order.orderNumber,
              reconciliation: { operation: "order.item.quantity.change", target: { kind: "order_item", order_id: order.id, item_id: itemId } },
              operation: ({ branchId: currentBranchId, order: currentOrder, idempotencyKey }) => {
                if (!currentOrder) throw new Error("Không tìm thấy đơn nháp hiện tại.")
                return changeItemQuantity(currentBranchId, currentOrder, itemId, quantity, { idempotencyKey })
              },
            }).catch(() => undefined)}
            onRemove={(itemId) => order && void runOrderMutation({
              slot: `remove:${itemId}`,
              orderId: order.id,
              fingerprint: `${order.id}:${itemId}`,
              commandLabel: "Xóa món khỏi đơn",
              resourceReference: order.orderNumber,
              reconciliation: { operation: "order.item.remove", target: { kind: "order_item", order_id: order.id, item_id: itemId } },
              operation: ({ branchId: currentBranchId, order: currentOrder, idempotencyKey }) => {
                if (!currentOrder) throw new Error("Không tìm thấy đơn nháp hiện tại.")
                return removeOrderItem(currentBranchId, currentOrder, itemId, { idempotencyKey })
              },
            }).catch(() => undefined)}
            onReprice={() => order && void runOrderMutation({
              slot: "reprice",
              orderId: order.id,
              fingerprint: `${order.id}:${order.version}`,
              commandLabel: "Tính lại giá đơn",
              resourceReference: order.orderNumber,
              reconciliation: { operation: "order.reprice", target: { kind: "order", order_id: order.id } },
              operation: ({ branchId: currentBranchId, order: currentOrder, idempotencyKey }) => {
                if (!currentOrder) throw new Error("Không tìm thấy đơn nháp hiện tại.")
                return repriceOrder(currentBranchId, currentOrder, { idempotencyKey })
              },
            }).catch(() => undefined)}
            onConfirm={() => order && void runOrderMutation({
              slot: "confirm",
              orderId: order.id,
              fingerprint: `${order.id}:${order.version}`,
              commandLabel: "Xác nhận đơn",
              resourceReference: order.orderNumber,
              reconciliation: { operation: "order.confirm", target: { kind: "order", order_id: order.id } },
              operation: ({ branchId: currentBranchId, order: currentOrder, idempotencyKey }) => {
                if (!currentOrder) throw new Error("Không tìm thấy đơn nháp hiện tại.")
                return confirmOrder(currentBranchId, currentOrder, { idempotencyKey })
              },
            }).catch(() => undefined)}
            onCash={() => order && void runCommand("cash", order.id, (key) => confirmCash(branch.id, order.id, { idempotencyKey: key }), commandEvidence("Xác nhận thanh toán tiền mặt", order.orderNumber, "payment.cash.confirm", { kind: "order", order_id: order.id })).then(setSettlement).catch(() => undefined)} />
        </aside>
      </div>
    </div>
  )
}

function commandEvidence(
  commandLabel: string,
  resourceReference: string,
  operation: string,
  target: Record<string, string>,
) {
  return { commandLabel, resourceReference, reconciliation: { operation, target } }
}

function ProductConfiguration({ item, selections, onSelections, note, onNote, onAdd, disabled }: {
  item: CommercialMenuItem
  selections: Record<string, string[]>
  onSelections: (value: Record<string, string[]>) => void
  note: string
  onNote: (value: string) => void
  onAdd: () => void
  disabled: boolean
}) {
  return <Card>
    <CardHeader><CardTitle>{item.product.name}</CardTitle><CardDescription>{item.variant_name} · báo giá sẽ được xác minh lại khi thêm</CardDescription></CardHeader>
    <CardContent className="space-y-4">
      {item.modifier_groups.map((group) => <fieldset key={group.id} className="space-y-2 rounded-lg border p-3">
        <legend className="px-1 font-semibold">{group.name}</legend>
        <p className="text-xs text-muted-foreground">Chọn {group.minimum_selections}–{group.maximum_selections}</p>
        {group.options.map((option) => {
          const active = selections[group.id]?.includes(option.id) ?? false
          return <label key={option.id} className="flex min-h-target items-center gap-2">
            <Checkbox checked={active} onCheckedChange={(checked) => {
              const current = selections[group.id] ?? []
              const next = checked === true ? [...current, option.id] : current.filter((id) => id !== option.id)
              onSelections({ ...selections, [group.id]: next })
            }} />{option.name}
          </label>
        })}
      </fieldset>)}
      <div className="space-y-2"><Label htmlFor="line-note">Ghi chú</Label><Textarea id="line-note" value={note} maxLength={500} onChange={(event) => onNote(event.target.value)} /></div>
      <Button className="min-h-target w-full" disabled={disabled} onClick={onAdd}><Plus aria-hidden="true" />Xác minh & thêm món</Button>
    </CardContent>
  </Card>
}

function OrderPanel({ order, settlement, busy, commandReady, onTableReference, onQuantity, onRemove, onReprice, onConfirm, onCash }: {
  order: OrderOperation | null
  settlement: Settlement | null
  busy: string | null
  commandReady: boolean
  onTableReference: (reference: string | null, reason: string | null) => void
  onQuantity: (itemId: string, quantity: number) => void
  onRemove: (itemId: string) => void
  onReprice: () => void
  onConfirm: () => void
  onCash: () => void
}) {
  const [nextTableReference, setNextTableReference] = useState(order?.tableReference ?? "")
  const [tableReferenceReason, setTableReferenceReason] = useState("")
  type TableField = "reason"
  const fieldIds: Record<TableField, string> = { reason: "table-reference-reason" }
  const validation = useFormValidation<TableField>()
  if (!order) return <EmptyState label="Tạo một đơn nháp để bắt đầu." />
  const editable = order.status === "draft"
  function saveTableReference() {
    const errors: FieldErrors<TableField> = {}
    if (order?.tableReference && !tableReferenceReason.trim()) errors.reason = messages.common.errors.reason_required
    if (validation.applyFieldErrors(errors)) onTableReference(nextTableReference.trim() || null, tableReferenceReason.trim() || null)
  }
  return <Card>
    <CardHeader><div className="flex items-center justify-between gap-2"><div><CardTitle>Đơn {order.orderNumber}</CardTitle><CardDescription>Phiên bản {order.version} · {order.channel === "takeaway" ? "Mang đi" : order.channel === "dine_in" ? "Tại quán" : "Kênh phục vụ không xác định"}{order.tableReference ? ` · ${order.tableReference}` : ""}</CardDescription></div><OperationalStatusBadge status={order.status} /></div></CardHeader>
    <CardContent className="space-y-4">
      {editable && order.channel === "dine_in" && <div className="space-y-3 rounded-lg border p-3">
        {Object.keys(validation.fieldErrors).length > 0 && <FormValidationSummary errors={validation.fieldErrors} fieldIds={fieldIds} />}
        <div className="space-y-2"><Label htmlFor="draft-table-reference">Bàn / vị trí tùy chọn</Label><Input id="draft-table-reference" className="min-h-target" maxLength={32} value={nextTableReference} onChange={(event) => setNextTableReference(event.target.value)} /></div>
        {order.tableReference && <div className="space-y-2"><Label htmlFor={fieldIds.reason}>Lý do sửa / xóa</Label><Input id={fieldIds.reason} className="min-h-target" maxLength={500} value={tableReferenceReason} onChange={(event) => { setTableReferenceReason(event.target.value); validation.clearFieldError("reason") }} aria-invalid={Boolean(validation.fieldErrors.reason)} aria-describedby={validation.fieldErrors.reason ? `${fieldIds.reason}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.reason}-error`} error={validation.fieldErrors.reason} /></div>}
        <Button variant="outline" className="min-h-target w-full" disabled={!commandReady || busy !== null || (nextTableReference.trim() || null) === order.tableReference} onClick={saveTableReference}><MapPin />Lưu vị trí</Button>
      </div>}
      {order.items.length === 0 ? <p className="text-sm text-muted-foreground">Đơn chưa có món.</p> : <ul className="divide-y">
        {order.items.map((item) => <li key={item.id} className="space-y-2 py-3 first:pt-0">
          <div className="flex justify-between gap-3"><div><p className="font-medium">{item.product.name} · {item.variant.name}</p><p className="text-xs text-muted-foreground">{formatVnd(item.unitPrice.amount)} × {item.quantity}{item.note ? ` · ${item.note}` : ""}</p></div><strong>{formatVnd(item.lineTotal.amount)}</strong></div>
          {editable && <div className="flex gap-1">
            <Button size="icon-sm" className="min-h-target min-w-target" variant="outline" aria-label={`Giảm ${item.product.name}`} disabled={busy !== null || item.quantity <= 1} onClick={() => onQuantity(item.id, item.quantity - 1)}><Minus /></Button>
            <Button size="icon-sm" className="min-h-target min-w-target" variant="outline" aria-label={`Tăng ${item.product.name}`} disabled={busy !== null} onClick={() => onQuantity(item.id, item.quantity + 1)}><Plus /></Button>
            <Button size="icon-sm" className="min-h-target min-w-target" variant="destructive" aria-label={`Xóa ${item.product.name}`} disabled={busy !== null} onClick={() => onRemove(item.id)}><Trash2 /></Button>
          </div>}
        </li>)}
      </ul>}
      <div className="space-y-1 border-t pt-4"><div className="flex items-center justify-between"><span className="text-sm text-muted-foreground">Tổng trước điều chỉnh</span><span>{formatVnd(order.grossTotal.amount)}</span></div>{Number(order.loyaltyRedemption.amount) > 0 && <div className="flex items-center justify-between text-sm text-brand-clay"><span>Khách hàng thân thiết</span><span>−{formatVnd(order.loyaltyRedemption.amount)}</span></div>}<div className="flex items-center justify-between"><span className="font-medium">Tổng chính thức</span><strong className="numeric-data text-xl">{formatVnd(order.total.amount)}</strong></div></div>
      {editable && <div className="grid grid-cols-2 gap-2">
        <Button variant="outline" className="min-h-target" disabled={!commandReady || busy !== null || order.items.length === 0} onClick={onReprice}><RefreshCw />Định giá lại</Button>
        <ConfirmCommandButton
          className="min-h-target"
          disabled={!commandReady || busy !== null || order.items.length === 0}
          title="Xác nhận đơn và khóa điều khoản?"
          description={`Đơn ${order.orderNumber} sẽ được máy chủ xác nhận với phiên bản ${order.version}. Sau bước này không thể sửa món trong giao diện hiện tại.`}
          confirmLabel="Xác nhận đơn"
          onConfirm={onConfirm}
        ><Check />Xác nhận đơn</ConfirmCommandButton>
      </div>}
      {order.status === "confirmed" && !settlement && <ConfirmCommandButton
        className="min-h-target w-full"
        disabled={!commandReady || busy !== null}
        title="Xác nhận đã nhận đủ tiền mặt?"
        description={`Hành động này ghi nhận ${formatVnd(order.total.amount)} đã được thu và có thể cho phép chuyển đơn sang pha chế.`}
        confirmLabel="Xác nhận đã thu tiền"
        onConfirm={onCash}
      ><Check />Xác nhận đủ tiền mặt</ConfirmCommandButton>}
      {settlement && <Alert role="status"><Check aria-hidden="true" /><AlertTitle>Thanh toán được xác nhận</AlertTitle><AlertDescription>{settlementMethodLabel(settlement.method)} · {formatVnd(settlement.amount.amount)} · Pha chế {settlement.preparationStatus ? <OperationalStatusBadge status={settlement.preparationStatus} className="ml-1" /> : "đang chờ"}</AlertDescription></Alert>}
    </CardContent>
  </Card>
}

function PageStatus({ label }: { label: string }) { return <div role="status" className="flex items-center gap-2 py-8 text-sm text-muted-foreground"><RefreshCw className="size-4 animate-spin" />{label}</div> }
function EmptyState({ label }: { label: string }) { return <Card><CardContent className="py-10 text-center text-muted-foreground">{label}</CardContent></Card> }

function settlementMethodLabel(method: string) {
  return method === "cash_manual" ? "Tiền mặt" : method === "bank_transfer_manual" ? "Chuyển khoản ngân hàng" : "Phương thức không xác định"
}

export { PosPage }
