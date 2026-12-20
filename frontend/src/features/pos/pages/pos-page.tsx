import { useCallback, useEffect, useMemo, useRef, useState } from "react"
import { Check, Coffee, Minus, Plus, RefreshCw, Search, ShoppingBag, Trash2 } from "lucide-react"
import { useSearchParams } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Checkbox } from "@/components/ui/checkbox"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Textarea } from "@/components/ui/textarea"
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/components/ui/dialog"
import { readBranchMenu } from "@/features/catalog/catalog-api"
import { CustomerOrderPanel } from "@/features/customers/components/customer-order-panel"
import { useBrandOperationalAuth } from "@/features/auth/use-brand-operational-auth"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import { ConfirmCommandButton } from "@/features/pos/components/confirm-command-button"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { OperationalStatusBadge } from "@/features/pos/components/operational-status-badge"
import { useOrderMutationQueue } from "@/features/pos/hooks/use-order-mutation-queue"
import { usePosOrderCommands } from "@/features/pos/hooks/use-pos-order-commands"
import { usePosRefresh } from "@/features/pos/pos-refresh-context"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import {
  readOrder,
} from "@/features/pos/order-api"

import type { BranchCommercialMenu, CommercialMenuItem } from "@/features/catalog/types/catalog"
import type { OrderOperation, Settlement } from "@/features/pos/types/operations"

function PosPage() {
  const [searchParams, setSearchParams] = useSearchParams()
  const { branch, loading: branchLoading, error: branchError, captureBranchScope, isBranchScopeCurrent } = useBranchScope()
  const { register: registerRefresh } = usePosRefresh()
  const { commandReady } = useBrandOperationalAuth()
  const [menu, setMenu] = useState<BranchCommercialMenu | null>(null)
  const [menuError, setMenuError] = useState<unknown>(null)
  const [menuLoading, setMenuLoading] = useState(false)
  const [query, setQuery] = useState("")
  const [category, setCategory] = useState("all")
  const searchRef = useRef<HTMLInputElement>(null)
  const [channel, setChannel] = useState("takeaway")
  const [channelDialogOpen, setChannelDialogOpen] = useState(false)
  const [pendingChannel, setPendingChannel] = useState("takeaway")
  const [tableReference, setTableReference] = useState("")
  const [order, setOrder] = useState<OrderOperation | null>(null)
  const currentOrderRef = useRef<OrderOperation | null>(null)
  const [orderLoading, setOrderLoading] = useState(false)
  const [orderError, setOrderError] = useState<unknown>(null)
  const [selected, setSelected] = useState<CommercialMenuItem | null>(null)
  const [selections, setSelections] = useState<Record<string, string[]>>({})
  const [note, setNote] = useState("")
  const commitOrder = useCallback((next: OrderOperation | null) => {
    currentOrderRef.current = next
    setOrder(next)
  }, [])
  const {
    busySlot: busy,
    clearCommandState,
    commandError,
    runCommand,
    runOrderMutation,
    setCurrentOrder,
    unknownOutcome,
  } = useOrderMutationQueue(commitOrder)
  const selectOrder = useCallback((next: OrderOperation) => {
    setCurrentOrder(next)
    setSearchParams({ order: next.id }, { replace: true })
  }, [setCurrentOrder, setSearchParams])
  const [settlement, setSettlement] = useState<Settlement | null>(null)
  const {
    addItemCommand,
    changeQuantityCommand,
    confirmCashCommand,
    confirmOrderCommand,
    createDraftCommand,
    removeItemCommand,
    repriceCommand,
  } = usePosOrderCommands({
    branch,
    channel,
    tableReference,
    order,
    selected,
    selections,
    note,
    runOrderMutation,
    runCommand,
    onDraftCreated: selectOrder,
    onItemAdded: () => setSelected(null),
    onSettlement: setSettlement,
  })
  const branchId = branch?.id
  const orderId = searchParams.get("order")
  const previousBranchId = useRef<string | undefined>(branchId)

  useEffect(() => registerRefresh(async () => {
    if (!branchId || busy !== null) throw new Error("Chưa thể làm mới dữ liệu POS.")
    const scope = captureBranchScope()
    const current = currentOrderRef.current
    const [nextMenu, nextOrder] = await Promise.all([
      readBranchMenu(branchId),
      current ? readOrder(branchId, current.id) : Promise.resolve(null),
    ])
    if (!isBranchScopeCurrent(scope)) return
    if (nextMenu.branchId === branchId) setMenu(nextMenu)
    if (nextOrder && currentOrderRef.current === current) setCurrentOrder(nextOrder)
  }), [branchId, busy, captureBranchScope, isBranchScopeCurrent, registerRefresh, setCurrentOrder])

  useEffect(() => {
    function focusSearch(event: KeyboardEvent) {
      if (event.key !== "F3") return
      event.preventDefault()
      searchRef.current?.focus()
    }
    window.addEventListener("keydown", focusSearch)
    return () => window.removeEventListener("keydown", focusSearch)
  }, [])

  useEffect(() => {
    if (previousBranchId.current && branchId && previousBranchId.current !== branchId) {
      setSearchParams({}, { replace: true })
      setCurrentOrder(null)
      setSettlement(null)
      setSelected(null)
      setMenu(null)
      setQuery("")
      setCategory("all")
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
      if (controller.signal.aborted) return
      // Creating a draft already returns the authoritative order. Do not unmount
      // the customer form while re-fetching that same order after the URL changes.
      if (branchId && orderId && currentOrderRef.current?.id === orderId) return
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

  const items = useMemo(() => {
    const normalized = query.trim().toLocaleLowerCase("vi")
    return (menu?.items ?? []).filter((item) => (category === "all" || item.category.id === category) && (!normalized ||
      `${item.product.name} ${item.variant_name} ${item.category.name}`.toLocaleLowerCase("vi").includes(normalized)))
  }, [menu, query, category])
  const categories = useMemo(() => Array.from(new Map((menu?.items ?? []).map((item) => [item.category.id, item.category])).values()), [menu])

  if (branchLoading) return <PageStatus label="Đang xác minh phạm vi Chi nhánh…" />
  if (branchError || !branch) return <OperationFeedback error={branchError ?? new Error("Không có chi nhánh được cấp quyền.")} />

  const editable = order?.status === "draft"

  return (
    <div className="flex min-h-0 flex-1 flex-col gap-3">
      <h1 className="sr-only">Bán hàng tại quầy</h1>

      {(!commandReady || Boolean(commandError) || unknownOutcome || orderLoading || Boolean(orderError)) && (
        <div className="max-h-[30dvh] shrink-0 space-y-3 overflow-y-auto">
          {!commandReady && (
            <Alert role="status"><AlertTitle>Phiên chỉ đọc</AlertTitle><AlertDescription>Phiên khôi phục không có bằng chứng CSRF. Đăng xuất thành công rồi đăng nhập lại để gửi lệnh.</AlertDescription></Alert>
          )}
          <OperationFeedback error={commandError} unknownOutcome={unknownOutcome} />
          {unknownOutcome && <p className="text-sm text-muted-foreground">Làm mới đơn chính thức trước. Chỉ thử lại đúng nút nếu trạng thái chưa thay đổi; hệ thống sẽ giữ cùng mã chống trùng lặp cho ý định này.</p>}
          {orderLoading && <PageStatus label="Đang khôi phục đơn chính thức…" />}
          <OperationFeedback error={orderError} />
          {Boolean(orderError) && <Button variant="outline" className="min-h-target" onClick={() => setSearchParams({}, { replace: true })}>Bỏ liên kết đơn lỗi</Button>}
        </div>
      )}

      <div className="grid min-h-0 min-w-0 flex-1 grid-rows-2 gap-3 lg:grid-cols-[minmax(0,1fr)_minmax(22rem,38%)] lg:grid-rows-1">
        <section className="min-h-0 min-w-0 space-y-4 overflow-y-auto rounded-xl border bg-card p-4" aria-label="Thực đơn thương mại">
          <h2 className="text-xl font-semibold">Thực đơn</h2>
          <div className="relative max-w-lg">
            <Search aria-hidden="true" className="absolute top-1/2 left-3 size-4 -translate-y-1/2 text-muted-foreground" />
            <Label htmlFor="pos-menu-search" className="sr-only">Tìm món</Label>
            <Input ref={searchRef} id="pos-menu-search" className="min-h-target pl-9" value={query} onChange={(event) => setQuery(event.target.value)} placeholder="Tìm sản phẩm, biến thể hoặc danh mục (F3)" />
          </div>
          <div className="flex flex-wrap gap-2" aria-label="Danh mục món">
            <Button type="button" size="sm" variant={category === "all" ? "default" : "outline"} aria-pressed={category === "all"} onClick={() => setCategory("all")}>Tất cả</Button>
            {categories.map((item) => <Button key={item.id} type="button" size="sm" variant={category === item.id ? "default" : "outline"} aria-pressed={category === item.id} onClick={() => setCategory(item.id)}>{item.name}</Button>)}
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

        <aside className="min-h-0 min-w-0 space-y-4 overflow-y-auto rounded-xl border bg-card p-4" aria-label="Đơn hiện tại">
          <div className="flex flex-wrap items-center gap-2">
            <Button variant="outline" className="min-h-target" onClick={() => { setPendingChannel(channel); setChannelDialogOpen(true) }}>{channel === "takeaway" ? "Mang về" : "Ngồi tại bàn"}</Button>
            <Dialog open={channelDialogOpen} onOpenChange={setChannelDialogOpen}><DialogContent><DialogHeader><DialogTitle>Loại đơn</DialogTitle><DialogDescription>{orderId ? "Không thể đổi loại của đơn đã tạo." : "Chọn loại phục vụ trước khi tạo đơn nháp."}</DialogDescription></DialogHeader><fieldset className="space-y-3" disabled={Boolean(orderId)}><legend className="sr-only">Loại phục vụ</legend><label className="flex items-center gap-2"><input type="radio" name="pos-channel" checked={pendingChannel === "dine_in"} onChange={() => setPendingChannel("dine_in")} />Ngồi tại bàn</label><label className="flex items-center gap-2"><input type="radio" name="pos-channel" checked={pendingChannel === "takeaway"} onChange={() => setPendingChannel("takeaway")} />Mang về</label></fieldset><div className="flex flex-wrap justify-end gap-2"><Button variant="outline" onClick={() => setChannelDialogOpen(false)}>Bỏ qua</Button><Button disabled={Boolean(orderId)} onClick={() => { setChannel(pendingChannel); if (pendingChannel !== "dine_in") setTableReference(""); setChannelDialogOpen(false) }}>Cập nhật</Button></div></DialogContent></Dialog>
          </div>
          {order && <CustomerOrderPanel branchId={branch.id} order={order} commandReady={commandReady && busy === null} onOrder={setCurrentOrder} />}
          {selected && editable && order && (
            <ProductConfiguration item={selected} selections={selections} onSelections={setSelections} note={note} onNote={setNote}
              disabled={busy !== null}
              onAdd={() => { void addItemCommand().catch(() => undefined) }} />
          )}
          <OrderPanel key={`${order?.id ?? "none"}:${order?.tableReference ?? "none"}`} order={order} settlement={settlement} busy={busy} commandReady={commandReady} hasOrderReference={Boolean(orderId)}
            onCreate={() => { void createDraftCommand().catch(() => undefined) }}
            onQuantity={(itemId, quantity) => { void changeQuantityCommand(itemId, quantity).catch(() => undefined) }}
            onRemove={(itemId) => { void removeItemCommand(itemId).catch(() => undefined) }}
            onReprice={() => { void repriceCommand().catch(() => undefined) }}
            onConfirm={() => { void confirmOrderCommand().catch(() => undefined) }}
            onCash={() => { void confirmCashCommand().catch(() => undefined) }} />
        </aside>
      </div>
      <footer className="flex shrink-0 flex-wrap items-center justify-between gap-2 border-t border-border/70 pt-2 text-xs text-muted-foreground"><span>{branch.name}</span><span>F3 · Tìm món</span></footer>
    </div>
  )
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

function OrderPanel({ order, settlement, busy, commandReady, hasOrderReference, onCreate, onQuantity, onRemove, onReprice, onConfirm, onCash }: {
  order: OrderOperation | null
  settlement: Settlement | null
  busy: string | null
  commandReady: boolean
  hasOrderReference: boolean
  onCreate: () => void
  onQuantity: (itemId: string, quantity: number) => void
  onRemove: (itemId: string) => void
  onReprice: () => void
  onConfirm: () => void
  onCash: () => void
}) {
  if (!order) return <Card><CardContent className="space-y-4 py-6"><p className="text-center text-sm text-muted-foreground">Tạo một đơn nháp để bắt đầu.</p><Button className="min-h-target w-full" disabled={!commandReady || hasOrderReference || busy !== null} onClick={onCreate}><ShoppingBag aria-hidden="true" />Tạo đơn nháp</Button></CardContent></Card>
  const editable = order.status === "draft"
  return <Card>
    <CardHeader><div className="flex items-center justify-between gap-2"><div><CardTitle>Đơn {order.orderNumber}</CardTitle><CardDescription>Phiên bản {order.version} · {order.channel === "takeaway" ? "Mang đi" : order.channel === "dine_in" ? "Tại quán" : "Kênh phục vụ không xác định"}</CardDescription></div><OperationalStatusBadge status={order.status} /></div></CardHeader>
    <CardContent className="space-y-4">
      {order.items.length === 0 ? <p className="text-sm text-muted-foreground">Đơn chưa có món.</p> : <ul className="divide-y">
        {order.items.map((item) => <li key={item.id} className="grid min-w-0 grid-cols-1 items-center gap-2 py-3 first:pt-0 sm:grid-cols-[minmax(0,1fr)_auto_auto]">
          <div className="min-w-0"><p className="break-words font-medium">{item.product.name} · {item.variant.name}</p>{item.note && <p className="break-words text-xs text-muted-foreground">{item.note}</p>}</div>
          {editable && <div className="flex items-center gap-1">
            <Button size="icon-sm" className="min-h-target min-w-target" variant="outline" aria-label={`Giảm ${item.product.name}`} disabled={busy !== null || item.quantity <= 1} onClick={() => onQuantity(item.id, item.quantity - 1)}><Minus /></Button>
            <output aria-label={`Số lượng ${item.product.name}`} className="min-w-8 text-center">{item.quantity}</output>
            <Button size="icon-sm" className="min-h-target min-w-target" variant="outline" aria-label={`Tăng ${item.product.name}`} disabled={busy !== null} onClick={() => onQuantity(item.id, item.quantity + 1)}><Plus /></Button>
            <Button size="icon-sm" className="min-h-target min-w-target" variant="destructive" aria-label={`Xóa ${item.product.name}`} disabled={busy !== null} onClick={() => onRemove(item.id)}><Trash2 /></Button>
          </div>}
          <div className="min-w-0 break-words text-right"><span className="block text-xs text-muted-foreground">{formatVnd(item.unitPrice.amount)} / món</span><strong>{formatVnd(item.lineTotal.amount)}</strong></div>
        </li>)}
      </ul>}
      <div className="space-y-1 border-t pt-4"><div className="flex items-center justify-between"><span className="text-sm text-muted-foreground">Số lượng</span><span>{order.items.reduce((total, item) => total + item.quantity, 0).toLocaleString("vi-VN")}</span></div><div className="flex items-center justify-between"><span className="text-sm text-muted-foreground">Tổng trước điều chỉnh</span><span>{formatVnd(order.grossTotal.amount)}</span></div>{Number(order.loyaltyRedemption.amount) > 0 && <div className="flex items-center justify-between text-sm text-brand-clay"><span>Khách hàng thân thiết</span><span>−{formatVnd(order.loyaltyRedemption.amount)}</span></div>}<div className="flex items-center justify-between"><span className="font-medium">Tổng chính thức</span><strong className="numeric-data text-xl">{formatVnd(order.total.amount)}</strong></div></div>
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
