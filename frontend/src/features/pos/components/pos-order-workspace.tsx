import { useCallback, useEffect, useId, useLayoutEffect, useRef, useState, useSyncExternalStore } from "react"
import { Check, Minus, Plus, Printer, RefreshCw, Trash2 } from "lucide-react"
import { Link } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Checkbox } from "@/components/ui/checkbox"
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/components/ui/dialog"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Textarea } from "@/components/ui/textarea"
import { CustomerOrderPanel } from "@/features/customers/components/customer-order-panel"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import { ConfirmCommandButton } from "@/features/pos/components/confirm-command-button"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { OperationalStatusBadge } from "@/features/pos/components/operational-status-badge"
import { useOrderMutationQueue } from "@/features/pos/hooks/use-order-mutation-queue"
import { usePosOrderCommands } from "@/features/pos/hooks/use-pos-order-commands"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import { modifierSummary } from "@/features/pos/lib/modifier-summary"
import { commandOutcomeStore } from "@/features/pos/lib/command-outcome-store"
import { reconcileCommand } from "@/features/pos/command-reconciliation-api"
import { readOrder } from "@/features/pos/order-api"
import { createPrintJob, readPrintJobs, recordPrintEvent } from "@/features/pos/frontline-api"
import { readPaymentStatus } from "@/features/pos/payment-api"

import type { CommercialMenuItem } from "@/features/catalog/types/catalog"
import type { OrderTaskQueues } from "@/features/pos/lib/order-task-queues"
import type { OrderOperation, PaymentStatus, PrintJob, Settlement } from "@/features/pos/types/operations"

type OrderChannel = "takeaway" | "dine_in"
type Workspace = { key: string; orderId: string | null; channel: OrderChannel; startDraft?: boolean; createAttempted?: boolean }
type WorkspaceHandler = { pick: (item: CommercialMenuItem) => void; refresh: () => Promise<void> }
const QUICK_CASH_AMOUNTS = ["50000", "100000", "200000", "500000"] as const

function PosOrderWorkspace({ workspace, branch, active, commandReady, customize, queues, onPersist, onPatch, onState, register }: {
  workspace: Workspace
  branch: { id: string; name: string }
  active: boolean
  commandReady: boolean
  customize: boolean
  queues: OrderTaskQueues
  onPersist: (key: string, order: OrderOperation) => void
  onPatch: (key: string, patch: Partial<Pick<Workspace, "channel" | "createAttempted">>) => void
  onState: (key: string, state: { busy: boolean; editable: boolean; number?: string }) => void
  register: (key: string, handler: WorkspaceHandler) => () => void
}) {
  const { captureBranchScope, isBranchScopeCurrent } = useBranchScope()
  const { order, acceptOrder, busy, commandError, unknownOutcome, runOrderMutation } = useOrderMutationQueue(workspace.key, queues)
  const outcomes = useSyncExternalStore(commandOutcomeStore.subscribe, commandOutcomeStore.snapshot)
  const draftKey = `web-${workspace.key}`
  const draftOutcome = outcomes.find((outcome) => outcome.idempotencyKey === draftKey && outcome.branchId === branch.id)
  const [channelDialogOpen, setChannelDialogOpen] = useState(false)
  const [pendingChannel, setPendingChannel] = useState(workspace.channel)
  const channelName = useId()
  const [initialOrderId] = useState(workspace.orderId)
  const [restoreCreate] = useState(Boolean(workspace.orderId === null && workspace.createAttempted && !workspace.startDraft))
  const [restoredUnknown, setRestoredUnknown] = useState(false)
  const [loading, setLoading] = useState(Boolean(initialOrderId) || restoreCreate)
  const [loadError, setLoadError] = useState<unknown>(null)
  const [payment, setPayment] = useState<PaymentStatus | null>(null)
  const [paymentError, setPaymentError] = useState<unknown>(null)
  const [settlement, setSettlement] = useState<Settlement | null>(null)
  const [configuration, setConfiguration] = useState<{
    item: CommercialMenuItem; selections: Record<string, string[]>; note: string
  } | null>(null)
  const [focusVersion, setFocusVersion] = useState(0)
  const root = useRef<HTMLDivElement>(null)
  const alive = useRef(false)
  const draftPromise = useRef<Promise<OrderOperation> | null>(null)
  const started = useRef(false)
  const lastReconciled = useRef<string | null>(null)
  const { createDraftCommand, addItemCommand, changeQuantityCommand, removeItemCommand,
    repriceCommand, confirmOrderCommand, confirmCashCommand } = usePosOrderCommands({
    branch,
    channel: workspace.channel,
    tableReference: null,
    draftKey,
    runOrderMutation,
  })

  useLayoutEffect(() => {
    alive.current = true
    return () => { alive.current = false }
  }, [])

  const editable = !loading && !restoredUnknown && !loadError && (!order || order.status === "draft")
  useLayoutEffect(() => {
    onState(workspace.key, { busy: busy || loading, editable, number: order?.orderNumber })
  }, [busy, editable, loading, onState, order?.orderNumber, workspace.key])

  useEffect(() => {
    if (!initialOrderId) return
    const controller = new AbortController()
    const scope = captureBranchScope()
    const valid = () => !controller.signal.aborted && isBranchScopeCurrent(scope)
    void readOrder(branch.id, initialOrderId, controller.signal).then((value) => {
      if (valid()) acceptOrder(value, initialOrderId)
    }).catch((error: unknown) => {
      if (valid()) setLoadError(error)
    }).finally(() => {
      if (valid()) setLoading(false)
    })
    return () => controller.abort()
  }, [acceptOrder, branch.id, captureBranchScope, initialOrderId, isBranchScopeCurrent])

  const ensureDraft = useCallback(async () => {
    if (order) return order
    if (draftPromise.current) return draftPromise.current
    const pending = (async () => {
      onPatch(workspace.key, { createAttempted: true })
      const draft = await createDraftCommand()
      if (alive.current) onPersist(workspace.key, draft)
      return draft
    })()
    draftPromise.current = pending
    try {
      return await pending
    } finally {
      if (draftPromise.current === pending) draftPromise.current = null
    }
  }, [createDraftCommand, onPatch, onPersist, order, workspace.key])

  useEffect(() => {
    if (!workspace.startDraft || started.current || !commandReady) return
    const wire = { cancelled: false }
    queueMicrotask(() => {
      if (wire.cancelled || started.current) return
      started.current = true
      void ensureDraft().catch(() => undefined)
    })
    return () => { wire.cancelled = true }
  }, [commandReady, ensureDraft, workspace.startDraft])

  const recoverDraft = useCallback(async (resultId?: string | null) => {
    if (order || !workspace.createAttempted || !commandReady) return null
    const scope = captureBranchScope()
    const valid = () => alive.current && isBranchScopeCurrent(scope)
    const recoveredId = resultId ?? (await reconcileCommand(branch.id, draftKey, {
      operation: "order.create", target: { kind: "branch", branch_id: branch.id },
    })).resultReference
    if (!valid()) return null
    setRestoredUnknown(!recoveredId)
    if (!recoveredId) return null
    const restored = await readOrder(branch.id, recoveredId)
    if (!valid()) return null
    acceptOrder(restored, recoveredId)
    onPersist(workspace.key, restored)
    return restored
  }, [acceptOrder, branch.id, captureBranchScope, commandReady, draftKey, isBranchScopeCurrent,
    onPersist, order, workspace.createAttempted, workspace.key])

  useEffect(() => {
    if (!restoreCreate || !commandReady) return
    let disposed = false
    void recoverDraft().catch(() => {
      if (!disposed) setRestoredUnknown(true)
    }).finally(() => {
      if (!disposed) setLoading(false)
    })
    return () => { disposed = true }
  }, [commandReady, recoverDraft, restoreCreate])

  useEffect(() => {
    if (draftOutcome?.reconciledOutcome === "committed") {
      void recoverDraft(draftOutcome.resultReference).catch(() => undefined)
    }
  }, [draftOutcome, recoverDraft])

  const add = useCallback(async (item: CommercialMenuItem, selections: Record<string, string[]>, note: string) => {
    if (!editable || !commandReady) return
    try {
      const target = await ensureDraft()
      if (!alive.current) return
      await addItemCommand(target, item, selections, note)
      if (alive.current) {
        setConfiguration(null)
        setFocusVersion((version) => version + 1)
      }
    } catch {
      // The order command panel displays the outcome and retains the draft.
    }
  }, [addItemCommand, commandReady, editable, ensureDraft])

  const readPayment = useCallback(async (orderId: string) => {
    const scope = captureBranchScope()
    const valid = () => alive.current && isBranchScopeCurrent(scope)
    try {
      const result = await readPaymentStatus(branch.id, orderId)
      if (valid() && result.orderId === orderId) {
        setPayment((previous) => {
          if (!previous) return result
          const nextTimestamp = Date.parse(result.updatedAt)
          const previousTimestamp = Date.parse(previous.updatedAt)
          if (!Number.isFinite(nextTimestamp) || !Number.isFinite(previousTimestamp)) return previous
          return nextTimestamp >= previousTimestamp ? result : previous
        })
        setPaymentError(null)
      }
    } catch (error: unknown) {
      if (valid()) setPaymentError(error)
    }
  }, [branch.id, captureBranchScope, isBranchScopeCurrent])

  const confirmedOrderId = order?.status === "confirmed" ? order.id : null
  useEffect(() => {
    if (confirmedOrderId) void readPayment(confirmedOrderId)
  }, [confirmedOrderId, readPayment])

  const orderId = order?.id
  const refreshOrder = useCallback(async () => {
    if (!orderId) { await recoverDraft(); return }
    const scope = captureBranchScope()
    const next = await readOrder(branch.id, orderId)
    if (!alive.current || !isBranchScopeCurrent(scope)) return
    acceptOrder(next, orderId)
    if (next.status === "confirmed") await readPayment(next.id)
  }, [acceptOrder, branch.id, captureBranchScope, isBranchScopeCurrent, orderId, readPayment, recoverDraft])

  const orderOutcomes = outcomes.filter((outcome) => outcome.branchId === branch.id &&
    (outcome.idempotencyKey === draftKey || (orderId && outcome.slot.startsWith(`${orderId}:`))))
  const reconciled = orderOutcomes.findLast((outcome) => outcome.reconciledOutcome === "committed")
  useEffect(() => {
    if (!orderId || !reconciled || busy || lastReconciled.current === reconciled.idempotencyKey) return
    lastReconciled.current = reconciled.idempotencyKey
    void refreshOrder().catch(() => undefined)
  }, [busy, orderId, reconciled, refreshOrder])

  useLayoutEffect(() => register(workspace.key, {
    pick: (item) => {
      if (!editable || !commandReady) return
      if (customize || item.modifier_groups.length > 0) {
        setConfiguration({ item, selections: {}, note: "" })
        return
      }
      void add(item, {}, "")
    },
    refresh: async () => {
      if (!busy) await refreshOrder()
    },
  }), [add, busy, commandReady, customize, editable, refreshOrder, register, workspace.key])

  const configuring = configuration !== null
  useLayoutEffect(() => {
    if (!active || !root.current || (!configuring && !focusVersion)) return
    const target = configuring
      ? root.current.querySelector<HTMLElement>("textarea")
      : Array.from(root.current.querySelectorAll<HTMLElement>("[data-order-item]")).at(-1)
    target?.focus({ preventScroll: true })
    target?.scrollIntoView({ block: "nearest" })
  }, [active, configuring, focusVersion])

  const activeChannel = order?.channel ?? workspace.channel

  const updateItemNote = useCallback(async (item: OrderOperation["items"][number], note: string, temperature: "Nóng" | "Lạnh" | null) => {
    if (!order || order.status !== "draft") return
    const nextNote = encodeItemNote(note, temperature)
    if (nextNote === item.note) return
    const replacement = orderItemAsMenuItem(item, branch.id)
    const updated = await addItemCommand(order, replacement, selectionsFromModifiers(item.modifiers), nextNote ?? "", item.quantity)
    await removeItemCommand(updated, item.id)
    if (alive.current) setFocusVersion((version) => version + 1)
  }, [addItemCommand, branch.id, order, removeItemCommand])

  const addItemWithDifferentNote = useCallback(async (item: OrderOperation["items"][number], note: string, temperature: "Nóng" | "Lạnh" | null) => {
    if (!order || order.status !== "draft") return
    const replacement = orderItemAsMenuItem(item, branch.id)
    await addItemCommand(order, replacement, selectionsFromModifiers(item.modifiers), encodeItemNote(note, temperature) ?? "", 1)
    if (alive.current) setFocusVersion((version) => version + 1)
  }, [addItemCommand, branch.id, order])

  return <div ref={root} hidden={!active} className="pos-order-workspace flex min-h-full min-w-0 flex-col gap-3" aria-label="Nội dung đơn đang chọn">
    <div className="pos-order-context space-y-2">
      <div className="flex flex-col items-stretch gap-2 sm:flex-row sm:items-start">
        <div className="flex shrink-0 items-center">
          <Button variant="outline" className="pos-channel-button min-h-target shrink-0" onClick={() => {
          setPendingChannel(workspace.channel)
          setChannelDialogOpen(true)
          }}>{activeChannel === "dine_in" ? "Ngồi tại bàn" : "Mang về"}</Button>
        </div>
      {order && <div className="min-w-0 flex-1">
        <CustomerOrderPanel branchId={branch.id} order={order} commandReady={commandReady && !busy && active}
          active={active} runOrderMutation={runOrderMutation} />
      </div>}
      </div>
    </div>
    <Dialog open={channelDialogOpen && active} onOpenChange={setChannelDialogOpen}>
      <DialogContent>
        <DialogHeader>
          <DialogTitle>Loại đơn</DialogTitle>
          <DialogDescription>{order ? "Không thể đổi loại của đơn đã tạo." : "Chọn loại phục vụ trước khi tạo đơn."}</DialogDescription>
        </DialogHeader>
        <fieldset className="space-y-3" disabled={Boolean(order) || workspace.createAttempted}>
          <legend className="sr-only">Loại phục vụ</legend>
          {(["dine_in", "takeaway"] as const).map((channel) => <label key={channel} className="flex items-center gap-2">
            <input type="radio" name={channelName} checked={(order?.channel ?? pendingChannel) === channel}
              onChange={() => setPendingChannel(channel)} />
            {channel === "dine_in" ? "Ngồi tại bàn" : "Mang về"}
          </label>)}
        </fieldset>
        <div className="flex flex-wrap justify-end gap-2">
          <Button variant="outline" onClick={() => setChannelDialogOpen(false)}>Bỏ qua</Button>
          <Button disabled={Boolean(order) || workspace.createAttempted} onClick={() => {
            onPatch(workspace.key, { channel: pendingChannel })
            setChannelDialogOpen(false)
          }}>Cập nhật</Button>
        </div>
      </DialogContent>
    </Dialog>
    {loading && <p role="status">Đang khôi phục đơn…</p>}
    <OperationFeedback error={loadError} />
    <OperationFeedback error={paymentError} />
    <OperationFeedback error={commandError} unknownOutcome={unknownOutcome} />
    {!order && workspace.createAttempted && !busy && Boolean(commandError) &&
      <Button variant="outline" onClick={() => void ensureDraft().catch(() => undefined)}>Thử tạo lại đơn</Button>}
    {restoredUnknown && <Alert role="status"><AlertTitle>Chưa xác định kết quả tạo đơn</AlertTitle>
      <AlertDescription>Hãy dùng nút làm mới trong thanh POS để đối chiếu đơn với máy chủ.</AlertDescription></Alert>}
    {unknownOutcome && <p className="text-sm text-muted-foreground">Kiểm tra kết quả trong Thông báo trước khi tiếp tục.</p>}
    {configuration && editable && <ProductConfiguration item={configuration.item}
      selections={configuration.selections} note={configuration.note}
      onSelections={(selections) => setConfiguration((value) => value && { ...value, selections })}
      onNote={(note) => setConfiguration((value) => value && { ...value, note })}
      disabled={busy} onAdd={() => void add(configuration.item, configuration.selections, configuration.note)} />}
    {!loading && !loadError && <OrderPanel branchId={branch.id} order={order} payment={payment} settlement={settlement} busy={busy ? "pending" : null} commandReady={commandReady}
      onQuantity={(itemId, quantity) => { if (order) void changeQuantityCommand(order, itemId, quantity).catch(() => undefined) }}
      onRemove={(itemId) => { if (order) void removeItemCommand(order, itemId).catch(() => undefined) }}
      onNote={(item, note, temperature) => updateItemNote(item, note, temperature).catch(() => undefined)}
      onDuplicate={(item, note, temperature) => addItemWithDifferentNote(item, note, temperature).catch(() => undefined)}
      onReprice={() => { if (order) void repriceCommand(order).catch(() => undefined) }}
      onConfirm={() => { if (order) void confirmOrderCommand(order).catch(() => undefined) }}
      onConfirmAndCash={() => {
        if (!order) return
        void (async () => {
          try {
            const confirmed = await confirmOrderCommand(order)
            const result = await confirmCashCommand(confirmed)
            setSettlement(result)
          } catch {
            // Command feedback surfaces whichever step failed; if confirm succeeded, retry cash directly.
          }
        })()
      }}
      onCash={() => { if (order) void confirmCashCommand(order).then(setSettlement).catch(() => undefined) }} />}
  </div>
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
  const noteId = useId()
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
      <div className="space-y-2"><Label htmlFor={noteId}>Ghi chú</Label><Textarea id={noteId} value={note} maxLength={500} onChange={(event) => onNote(event.target.value)} /></div>
      <Button className="min-h-target w-full" disabled={disabled} onClick={onAdd}><Plus aria-hidden="true" />Xác minh & thêm món</Button>
    </CardContent>
  </Card>
}

function OrderPanel({ branchId, order, payment, settlement, busy, commandReady, onQuantity, onRemove, onNote, onDuplicate, onReprice, onConfirm, onConfirmAndCash, onCash }: {
  branchId: string
  order: OrderOperation | null
  payment: PaymentStatus | null
  settlement: Settlement | null
  busy: string | null
  commandReady: boolean
  onQuantity: (itemId: string, quantity: number) => void
  onRemove: (itemId: string) => void
  onNote: (item: OrderOperation["items"][number], note: string, temperature: "Nóng" | "Lạnh" | null) => Promise<void> | void
  onDuplicate: (item: OrderOperation["items"][number], note: string, temperature: "Nóng" | "Lạnh" | null) => Promise<void> | void
  onReprice: () => void
  onConfirm: () => void
  onConfirmAndCash: () => void
  onCash: () => void
}) {
  const cashReceivedId = useId()
  const [cashReceived, setCashReceived] = useState("")
  const [noteItem, setNoteItem] = useState<OrderOperation["items"][number] | null>(null)
  const [duplicateItem, setDuplicateItem] = useState<OrderOperation["items"][number] | null>(null)
  const [noteText, setNoteText] = useState("")
  const [temperature, setTemperature] = useState<"Nóng" | "Lạnh" | null>(null)
  if (!order) return <p className="rounded-xl border p-4 text-sm text-muted-foreground">Chọn món trong thực đơn để bắt đầu.</p>
  const editable = order.status === "draft"
  const totalAmount = BigInt(parseWholeVnd(order.total.amount) ?? "0")
  const cashReceivedParsed = parseWholeVnd(cashReceived)
  const cashReceivedBigInt = cashReceivedParsed !== null ? BigInt(cashReceivedParsed) : null
  const cashDelta = cashReceivedBigInt !== null ? cashReceivedBigInt - totalAmount : null
  const cashInsufficient = cashDelta !== null && cashDelta < 0n
  const isSettled = Boolean(settlement || payment?.fullySettledAt)
  const showCashTender = (editable && order.items.length > 0) || (order.status === "confirmed" && !settlement && payment?.fundingStatus === "unpaid")
  const cashTenderBlock = (
    <div className="space-y-2 rounded-xl bg-muted/60 p-3.5">
      <div className="flex items-center justify-between gap-2">
        <Label htmlFor={cashReceivedId}>Tiền khách đưa (VND)</Label>
        <Button type="button" size="sm" variant="ghost" className="h-auto px-2 py-0.5 text-xs" onClick={() => setCashReceived(parseWholeVnd(order.total.amount) ?? "")}>Đúng số tiền</Button>
      </div>
      <Input
        id={cashReceivedId}
        inputMode="numeric"
        placeholder={`Tối thiểu ${formatVnd(order.total.amount)}`}
        value={cashReceived}
        onChange={(event) => setCashReceived(event.target.value)}
      />
      <div className="flex flex-wrap gap-1.5" role="group" aria-label="Gợi ý mệnh giá nhanh">
        {QUICK_CASH_AMOUNTS.map((value) => (
          <Button
            key={value}
            type="button"
            size="sm"
            variant={cashReceivedParsed === value ? "secondary" : "ghost"}
            className="min-h-target border-transparent bg-muted px-3 text-xs hover:bg-accent hover:text-primary"
            onClick={() => setCashReceived(value)}
          >{formatVnd(value)}</Button>
        ))}
      </div>
      {cashDelta !== null && (
        <p className={cashDelta >= 0n ? "text-sm font-medium text-success-foreground" : "text-sm font-medium text-destructive"}>
          {cashDelta >= 0n
            ? `Tiền thối lại: ${formatVnd(cashDelta.toString())}`
            : `Còn thiếu: ${formatVnd((-cashDelta).toString())}`}
        </p>
      )}
    </div>
  )
  return <Card>
    <CardHeader className="pb-2"><div className="flex justify-end"><OperationalStatusBadge status={order.status} /></div></CardHeader>
    <CardContent className="space-y-4">
      {order.items.length === 0 ? <p className="text-sm text-muted-foreground">Đơn chưa có món.</p> : <ul className="divide-y">
        {order.items.map((item) => {
          const modifiers = modifierSummary(item.modifiers)
          return <li key={item.id} data-order-item tabIndex={-1} className="group grid min-w-0 grid-cols-1 items-center gap-2 py-3 first:pt-0 sm:grid-cols-[minmax(0,1fr)_auto_minmax(8rem,auto)_auto]">
            <div className="min-w-0"><p className="break-words font-medium">{item.product.name} · {item.variant.name}</p>{modifiers && <p className="break-words text-xs text-muted-foreground">{modifiers}</p>}{item.note && <p className="break-words text-xs text-muted-foreground">{item.note}</p>}{editable && <button type="button" className="mt-1 inline-flex min-h-8 items-center text-xs font-medium text-primary underline-offset-4 hover:underline focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring" onClick={() => { const parsed = parseItemNote(item.note); setNoteItem(item); setNoteText(parsed.note); setTemperature(parsed.temperature) }}>Ghi chú/Món thêm</button>}</div>
            {editable && <div className="flex items-center gap-1">
              <Button size="icon-sm" className="min-h-target min-w-target" variant="outline" aria-label={`Giảm ${item.product.name}`} disabled={busy !== null || item.quantity <= 1} onClick={() => onQuantity(item.id, item.quantity - 1)}><Minus /></Button>
              <output aria-label={`Số lượng ${item.product.name}`} className="numeric-data min-w-8 text-center font-semibold">{item.quantity}</output>
              <Button size="icon-sm" className="min-h-target min-w-target" variant="outline" aria-label={`Tăng ${item.product.name}`} disabled={busy !== null} onClick={() => onQuantity(item.id, item.quantity + 1)}><Plus /></Button>
            </div>}
            <div className="min-w-0 break-words text-right"><span className="block text-xs text-muted-foreground">{formatVnd(item.unitPrice.amount)} / món</span><strong>{formatVnd(item.lineTotal.amount)}</strong></div>
            {editable && <div className="flex shrink-0 items-center gap-1 sm:pointer-events-none sm:opacity-0 sm:transition-opacity sm:group-focus-within:pointer-events-auto sm:group-focus-within:opacity-100 sm:group-hover:pointer-events-auto sm:group-hover:opacity-100">
              <Button size="icon-sm" className="min-h-target min-w-target" variant="outline" aria-label={`Thêm lại ${item.product.name} với ghi chú khác`} title="Thêm lại với ghi chú khác" disabled={busy !== null} onClick={() => { setDuplicateItem(item); setNoteItem(item); setNoteText(""); setTemperature(null) }}><Plus /></Button>
              <Button size="icon-sm" className="min-h-target min-w-target" variant="destructive" aria-label={`Xóa ${item.product.name}`} title="Xóa món" disabled={busy !== null} onClick={() => onRemove(item.id)}><Trash2 /></Button>
            </div>}
          </li>
        })}
      </ul>}
      <div className="space-y-2 rounded-xl bg-muted/60 p-3.5"><div className="flex items-center justify-between"><span className="text-sm text-muted-foreground">Số lượng</span><span className="numeric-data">{order.items.reduce((total, item) => total + item.quantity, 0).toLocaleString("vi-VN")}</span></div><div className="flex items-center justify-between"><span className="text-sm text-muted-foreground">Tổng trước điều chỉnh</span><span className="numeric-data">{formatVnd(order.grossTotal.amount)}</span></div>{Number(order.loyaltyRedemption.amount) > 0 && <div className="flex items-center justify-between text-sm text-primary"><span>Khách hàng thân thiết</span><span className="numeric-data">−{formatVnd(order.loyaltyRedemption.amount)}</span></div>}<div className="flex items-center justify-between gap-3"><span className="font-medium">Tổng chính thức</span><strong className="numeric-data text-right text-lg font-bold text-foreground [overflow-wrap:anywhere] sm:text-xl">{formatVnd(order.total.amount)}</strong></div></div>
      {editable && <>
        {showCashTender && <div className="space-y-3 border-t border-border/70 pt-4">
          {cashTenderBlock}
          <Button
            className="min-h-target w-full"
            disabled={!commandReady || busy !== null || order.items.length === 0 || cashInsufficient}
            onClick={onConfirmAndCash}
          ><Check />Xác nhận & Thu tiền mặt</Button>
        </div>}
        <div className="pos-order-actions space-y-3">
          <div className="grid grid-cols-1 gap-2 sm:grid-cols-2">
            <Button variant="outline" className="min-h-target" disabled={!commandReady || busy !== null || order.items.length === 0} onClick={onReprice}><RefreshCw />Định giá lại</Button>
            <ConfirmCommandButton
              className="min-h-target"
              disabled={!commandReady || busy !== null || order.items.length === 0}
              title="Xác nhận đơn và khóa điều khoản?"
              description={`Đơn ${order.orderNumber} sẽ được xác nhận. Sau bước này không thể sửa món trong giao diện hiện tại.`}
              confirmLabel="Xác nhận đơn"
              onConfirm={onConfirm}
            ><Check />Xác nhận đơn</ConfirmCommandButton>
          </div>
        </div>
      </>}
      {order.status === "confirmed" && !settlement && payment?.fundingStatus === "unpaid" && <div className="space-y-3 border-t border-border/70 pt-4">
        {cashTenderBlock}
        <ConfirmCommandButton
          className="min-h-target w-full"
          disabled={!commandReady || busy !== null || cashInsufficient}
          title="Xác nhận đã nhận đủ tiền mặt?"
          description={cashDelta !== null && cashDelta > 0n
            ? `Khách đưa ${formatVnd(cashReceivedBigInt!.toString())} · Thối lại ${formatVnd(cashDelta.toString())}. Xác nhận ghi nhận ${formatVnd(order.total.amount)}.`
            : `Hành động này ghi nhận ${formatVnd(order.total.amount)} đã được thu và có thể cho phép chuyển đơn sang pha chế.`}
          confirmLabel="Xác nhận đã thu tiền"
          onConfirm={onCash}
        ><Check />Xác nhận đủ tiền mặt</ConfirmCommandButton>
      </div>}
      {!settlement && payment?.fullySettledAt && <Alert role="status"><Check aria-hidden="true" /><AlertTitle>Thanh toán được xác nhận</AlertTitle><AlertDescription>Đã ghi nhận {formatVnd(payment.amounts.successful.amount)}.</AlertDescription></Alert>}
      {settlement && <Alert role="status"><Check aria-hidden="true" /><AlertTitle>Thanh toán được xác nhận</AlertTitle><AlertDescription>{settlementMethodLabel(settlement.method)} · {formatVnd(settlement.amount.amount)} · Pha chế {settlement.preparationStatus ? <OperationalStatusBadge status={settlement.preparationStatus} className="ml-1" /> : "đang chờ"}</AlertDescription></Alert>}
      {isSettled && <PrintStatusWidget branchId={branchId} orderId={order.id} commandReady={commandReady} />}
      {isSettled && <Link
        className="inline-flex min-h-target w-full items-center justify-center gap-2 rounded-md border border-input bg-background px-4 py-2 text-sm font-medium outline-none hover:bg-accent focus-visible:ring-2 focus-visible:ring-ring"
        to={`/service?source_kind=customer_receipt&source_id=${order.id}`}
      ><Printer className="size-4" aria-hidden="true" />Mở trung tâm in</Link>}
      <Dialog open={noteItem !== null} onOpenChange={(open) => { if (!open) { setNoteItem(null); setDuplicateItem(null) } }}>
        <DialogContent className="max-h-[calc(100svh-2rem)] overflow-y-auto sm:max-w-2xl">
          <DialogHeader><DialogTitle>{noteItem?.product.name ?? "Ghi chú món"}</DialogTitle><DialogDescription>{duplicateItem ? "Nhập ghi chú khác để thêm một dòng món mới trong đơn đang chọn." : "Thêm hướng dẫn pha chế cho món này trong đơn đang chọn."}</DialogDescription></DialogHeader>
          <div className="space-y-4">
            <div className="space-y-2"><Label htmlFor={`${cashReceivedId}-item-note`}>Ghi chú</Label><Textarea id={`${cashReceivedId}-item-note`} value={noteText} maxLength={500} placeholder="Nhập ghi chú" onChange={(event) => setNoteText(event.target.value)} /></div>
            <fieldset className="flex flex-wrap items-center gap-2"><legend className="mr-2 text-sm font-medium">Nhiệt độ</legend>{(["Nóng", "Lạnh"] as const).map((value) => <Button key={value} type="button" variant={temperature === value ? "default" : "outline"} aria-pressed={temperature === value} onClick={() => setTemperature((current) => current === value ? null : value)}>{value}</Button>)}</fieldset>
          </div>
          <div className="flex flex-wrap justify-end gap-2"><Button type="button" variant="outline" onClick={() => { setNoteItem(null); setDuplicateItem(null) }}>Bỏ qua</Button><Button type="button" disabled={!commandReady || busy !== null || !noteItem || (duplicateItem !== null && (encodeItemNote(noteText, temperature) ?? "") === (duplicateItem.note ?? ""))} onClick={async () => { if (!noteItem) return; if (duplicateItem) await onDuplicate(noteItem, noteText, temperature); else await onNote(noteItem, noteText, temperature); setNoteItem(null); setDuplicateItem(null) }}>Xác nhận</Button></div>
        </DialogContent>
      </Dialog>
    </CardContent>
  </Card>
}

function PrintStatusWidget({ branchId, orderId, commandReady }: { branchId: string; orderId: string; commandReady: boolean }) {
  const [job, setJob] = useState<PrintJob | null>(null)
  const [reason, setReason] = useState("")
  const [loading, setLoading] = useState(true)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<unknown>(null)

  const reload = useCallback(async () => {
    setLoading(true)
    setError(null)
    try {
      const jobs = await readPrintJobs(branchId)
      setJob(jobs.findLast((item) => item.sourceKind === "customer_receipt" && item.sourceId === orderId) ?? null)
    } catch (caught: unknown) {
      setError(caught)
    } finally {
      setLoading(false)
    }
  }, [branchId, orderId])

  useEffect(() => { void reload() }, [reload])

  const command = useCallback(async (action: "submit" | "confirm" | "failed" | "fallback", current: PrintJob) => {
    if (!commandReady || busy) return
    if (["failed", "fallback"].includes(action) && !reason.trim()) {
      setError(new Error("Nhập lý do xử lý lần in."))
      return
    }
    setBusy(true)
    setError(null)
    try {
      const next = await recordPrintEvent(branchId, current, action === "failed" ? "failed" : action === "fallback" ? "fallback_used" : action === "submit" ? "submitted_to_browser" : "operator_confirmed", action === "failed" || action === "fallback" ? reason.trim() : null, { idempotencyKey: `web-print-${crypto.randomUUID()}` })
      setJob(next)
      setReason("")
      if (action === "submit") window.requestAnimationFrame(() => window.print())
    } catch (caught: unknown) {
      setError(caught)
    } finally {
      setBusy(false)
    }
  }, [branchId, busy, commandReady, reason])

  const create = useCallback(async () => {
    if (!commandReady || busy) return
    setBusy(true)
    setError(null)
    try {
      const next = await createPrintJob(branchId, { sourceKind: "customer_receipt", sourceId: orderId }, { idempotencyKey: `web-print-create-${crypto.randomUUID()}` })
      setJob(next)
    } catch (caught: unknown) {
      setError(caught)
    } finally {
      setBusy(false)
    }
  }, [branchId, busy, commandReady, orderId])

  const reprint = useCallback(async () => {
    if (!job || !commandReady || busy) return
    if (!reason.trim()) {
      setError(new Error("Nhập lý do in lại."))
      return
    }
    setBusy(true)
    setError(null)
    try {
      const next = await createPrintJob(branchId, {
        sourceKind: "customer_receipt",
        sourceId: orderId,
        originalPrintJobId: job.id,
        reprintReason: reason.trim(),
      }, { idempotencyKey: `web-print-reprint-${crypto.randomUUID()}` })
      setJob(next)
      setReason("")
    } catch (caught: unknown) {
      setError(caught)
    } finally {
      setBusy(false)
    }
  }, [branchId, busy, commandReady, job, orderId, reason])

  const status = job ? printStatusLabel(job.status) : "Chưa tạo phiếu"
  return <Card className="border-dashed" aria-label="Trạng thái in hóa đơn">
    <CardHeader className="pb-3"><CardTitle className="text-base">Trạng thái in</CardTitle><CardDescription>{loading ? "Đang kiểm tra lần in gần nhất…" : status}</CardDescription></CardHeader>
    <CardContent className="space-y-2">
      {Boolean(error) && <p role="alert" className="text-sm text-destructive">Không thể cập nhật trạng thái in. Hãy thử lại hoặc dùng phiếu tay có lý do.</p>}
      {!job && !loading && <Button className="min-h-target w-full" disabled={!commandReady || busy} onClick={() => void create()}><Printer />Tạo lần in</Button>}
      {job && <>
        {job.status === "requested" && <Button className="min-h-target w-full" disabled={!commandReady || busy} onClick={() => void command("submit", job)}><Printer />Mở hộp thoại in</Button>}
        {job.status === "submitted_to_browser" && <div className="grid gap-2 sm:grid-cols-2"><Button className="min-h-target" disabled={!commandReady || busy} onClick={() => void command("confirm", job)}>Đã in</Button><Button variant="outline" className="min-h-target" disabled={!commandReady || busy} onClick={() => void command("failed", job)}>In lỗi</Button></div>}
        {["failed", "unknown"].includes(job.status) && <Button className="min-h-target w-full" disabled={!commandReady || busy || !reason.trim()} onClick={() => void reprint()}><Printer />Tạo lần in lại</Button>}
        {job.status !== "operator_confirmed" && <div className="space-y-2"><Label htmlFor={`print-reason-${orderId}`}>Lý do in lỗi hoặc dùng phiếu tay</Label><Input id={`print-reason-${orderId}`} value={reason} maxLength={500} onChange={(event) => setReason(event.target.value)} placeholder="Ví dụ: máy in hết giấy" /><Button variant="outline" className="min-h-target w-full" disabled={!commandReady || busy} onClick={() => void command("fallback", job)}>Dùng phiếu tay có đánh số</Button></div>}
      </>}
      <p className="text-xs text-muted-foreground">Hộp thoại trình duyệt không xác nhận máy in vật lý. Chỉ đánh dấu “Đã in” sau khi kiểm tra giấy.</p>
    </CardContent>
  </Card>
}

function printStatusLabel(value: PrintJob["status"]) {
  return value === "requested" ? "Đang chờ mở hộp thoại in" :
    value === "submitted_to_browser" ? "Đã gửi tới trình duyệt, chờ xác nhận" :
    value === "operator_confirmed" ? "Đã được nhân viên xác nhận" :
    value === "failed" ? "In lỗi" : value === "unknown" ? "Chưa xác định kết quả" : "Đã dùng phiếu tay"
}

function parseItemNote(value: string | null): { note: string; temperature: "Nóng" | "Lạnh" | null } {
  if (!value) return { note: "", temperature: null }
  if (value.startsWith("Nóng · ")) return { note: value.slice("Nóng · ".length), temperature: "Nóng" }
  if (value.startsWith("Lạnh · ")) return { note: value.slice("Lạnh · ".length), temperature: "Lạnh" }
  if (value === "Nóng" || value === "Lạnh") return { note: "", temperature: value }
  return { note: value, temperature: null }
}

function encodeItemNote(note: string, temperature: "Nóng" | "Lạnh" | null): string | null {
  const normalized = note.trim()
  if (!temperature && !normalized) return null
  return [temperature, normalized].filter(Boolean).join(" · ")
}

function selectionsFromModifiers(value: unknown): Record<string, string[]> {
  if (!Array.isArray(value)) return {}
  const selections: Record<string, string[]> = {}
  for (const entry of value) {
    if (!entry || typeof entry !== "object" || Array.isArray(entry)) continue
    const record = entry as Record<string, unknown>
    if (typeof record.group_id !== "string" || typeof record.option_id !== "string") continue
    selections[record.group_id] = [...(selections[record.group_id] ?? []), record.option_id]
  }
  return selections
}

function orderItemAsMenuItem(item: OrderOperation["items"][number], branchId: string): CommercialMenuItem {
  return {
    branch_id: branchId,
    variant_id: item.variant.id,
    category: item.category,
    product: item.product,
    variant_name: item.variant.name,
    sellable: true,
    accepted: true,
    rejection_reasons: [],
    price: null,
    modifier_groups: [],
    selections_valid: true,
    selection_reasons: [],
    menu_revision: 0,
    evaluated_at: new Date().toISOString(),
  }
}

function parseWholeVnd(value: string): string | null {
  const normalized = value.replace(/[.,\s]/g, "")
  if (!/^(?:0|[1-9]\d*)$/.test(normalized)) return null
  return normalized
}

function settlementMethodLabel(method: string) {
  return method === "cash_manual" ? "Tiền mặt" : method === "bank_transfer_manual" ? "Chuyển khoản ngân hàng" : "Phương thức không xác định"
}

export { PosOrderWorkspace }
export type { Workspace, WorkspaceHandler }
