import { useCallback, useEffect, useState } from "react"
import { ClipboardList, Printer, RefreshCw } from "lucide-react"
import { Link, useSearchParams } from "react-router"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { OperationalStatusBadge } from "@/features/pos/components/operational-status-badge"
import { operationalStatusLabel } from "@/lib/operational-status"
import { PaymentWorkspace } from "@/features/pos/components/payment-workspace"
import { OperationalRecoveryCard } from "@/features/pos/components/operational-recovery-card"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import { modifierSummary } from "@/features/pos/lib/modifier-summary"
import { readOrder, readOrders } from "@/features/pos/order-api"

import type { OrderOperation, OrderSummary } from "@/features/pos/types/operations"

const statuses = ["all", "draft", "confirmed", "held", "expired", "cancelled", "closed"] as const

function OrdersPage() {
  const [searchParams, setSearchParams] = useSearchParams()
  const { branch, loading: branchLoading, error: branchError } = useBranchScope()
  const [orders, setOrders] = useState<OrderSummary[]>([])
  const [status, setStatus] = useState<(typeof statuses)[number]>("all")
  const [selected, setSelected] = useState<OrderOperation | null>(null)
  const [detailLoading, setDetailLoading] = useState(false)
  const [detailError, setDetailError] = useState<unknown>(null)
  const [nextCursor, setNextCursor] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<unknown>(null)

  const reload = useCallback(async (signal?: AbortSignal) => {
    if (!branch) return
    setLoading(true)
    setError(null)
    try {
      const page = await readOrders(branch.id, { status: status === "all" ? undefined : status, signal })
      setOrders(page.items)
      setNextCursor(page.nextCursor)
    } catch (caught: unknown) {
      if (!(caught instanceof DOMException && caught.name === "AbortError")) setError(caught)
    } finally { if (!signal?.aborted) setLoading(false) }
  }, [branch, status])

  async function loadMore() {
    if (!branch || !nextCursor) return
    setLoading(true)
    setError(null)
    try {
      const page = await readOrders(branch.id, {
        after: nextCursor,
        status: status === "all" ? undefined : status,
      })
      setOrders((current) => {
        const known = new Set(current.map((item) => item.id))
        return [...current, ...page.items.filter((item) => !known.has(item.id))]
      })
      setNextCursor(page.nextCursor)
    } catch (caught: unknown) {
      setError(caught)
    } finally {
      setLoading(false)
    }
  }

  useEffect(() => {
    const controller = new AbortController()
    queueMicrotask(() => { void reload(controller.signal) })
    return () => controller.abort()
  }, [reload])

  const selectedOrderId = searchParams.get("order")

  useEffect(() => {
    const controller = new AbortController()
    queueMicrotask(() => {
      setSelected(null)
      setDetailError(null)
      if (!branch || !selectedOrderId) {
        setDetailLoading(false)
        return
      }
      setDetailLoading(true)
      void readOrder(branch.id, selectedOrderId, controller.signal)
        .then((detail) => { if (!controller.signal.aborted) setSelected(detail) })
        .catch((caught: unknown) => {
          if (!(caught instanceof DOMException && caught.name === "AbortError")) setDetailError(caught)
        })
        .finally(() => { if (!controller.signal.aborted) setDetailLoading(false) })
    })
    return () => controller.abort()
  }, [branch, selectedOrderId])

  if (branchLoading) return <p role="status">Đang xác minh Chi nhánh…</p>
  if (branchError || !branch) return <OperationFeedback error={branchError ?? new Error("Không có chi nhánh được cấp quyền.")} />

  return <div className="space-y-5">
    <header className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
      <div><p className="text-meta font-bold tracking-label text-brand-clay">ĐƠN HÀNG · {branch.name}</p><h1 className="mt-1 text-page font-bold tracking-heading">Đơn hàng và tài chính</h1><p className="mt-1 text-sm text-muted-foreground">Danh sách từ máy chủ; mở một đơn để kiểm tra thanh toán, quyết toán và hoạt động kiểm toán.</p></div>
      <div className="flex flex-wrap gap-2">
        <Select value={status} onValueChange={(value) => setStatus(value as typeof status)}><SelectTrigger className="min-h-target w-44" aria-label="Lọc trạng thái"><SelectValue /></SelectTrigger><SelectContent>{statuses.map((value) => <SelectItem key={value} value={value}>{value === "all" ? "Tất cả trạng thái" : operationalStatusLabel(value)}</SelectItem>)}</SelectContent></Select>
        <Button variant="outline" className="min-h-target" disabled={loading} aria-busy={loading} onClick={() => void reload()}><RefreshCw className={loading ? "animate-spin" : ""} />Làm mới</Button>
      </div>
    </header>
    <OperationFeedback error={error} />
    <OperationFeedback error={detailError} />
    <div className="grid gap-5 xl:grid-cols-[22rem_minmax(0,1fr)]">
      <section aria-label="Danh sách đơn" className="space-y-2">
        {orders.length === 0 && !loading ? <Card><CardContent className="py-10 text-center text-muted-foreground">Không có đơn phù hợp.</CardContent></Card> : orders.map((order) => <button key={order.id} type="button" onClick={() => setSearchParams({ order: order.id })} className="block min-h-target w-full rounded-xl text-left outline-none focus-visible:ring-2 focus-visible:ring-ring">
          <Card className={selectedOrderId === order.id ? "ring-2 ring-primary" : "hover:bg-accent/40"} size="sm">
            <CardHeader><div className="flex items-start justify-between gap-2"><div><CardTitle>{order.orderNumber}</CardTitle><CardDescription>{order.channel === "takeaway" ? "Mang đi" : order.channel === "dine_in" ? "Tại quán" : order.channel} · {formatDateTime(order.createdAt)}</CardDescription></div><OperationalStatusBadge status={order.status} /></div></CardHeader>
            <CardContent className="flex items-center justify-between"><span className="font-mono text-xs text-muted-foreground">{order.id.slice(0, 8)}…</span><strong>{formatVnd(order.total.amount)}</strong></CardContent>
          </Card>
        </button>)}
        {nextCursor && <Button variant="outline" className="min-h-target w-full" disabled={loading} aria-busy={loading} onClick={() => void loadMore()}>Tải thêm đơn</Button>}
      </section>
      <section aria-label="Chi tiết đơn và tài chính" className="space-y-4">
        {detailLoading ? <p role="status" className="py-8 text-sm text-muted-foreground">Đang tải chi tiết đơn chính thức…</p> : selected ? <>
          <OrderDetailCard order={selected} />
          {selected.status !== "draft" && <Link className="inline-flex min-h-target items-center gap-2 rounded-md border border-input bg-background px-4 py-2 text-sm font-medium outline-none hover:bg-accent focus-visible:ring-2 focus-visible:ring-ring" to={`/service?source_kind=customer_receipt&source_id=${selected.id}`}><Printer className="size-4" />Mở bản xem trước biên nhận</Link>}
          {selected.status === "draft" ? <Link className="inline-flex min-h-target items-center rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground outline-none focus-visible:ring-2 focus-visible:ring-ring" to={`/pos?order=${selected.id}`}>Tiếp tục trong POS</Link> : <PaymentWorkspace key={`${branch.id}:${selected.id}`} branchId={branch.id} order={selected} />}
          <OperationalRecoveryCard key={`recovery:${branch.id}:${selected.id}`} branchId={branch.id} order={selected} />
        </> : !detailError && <Card><CardContent className="grid min-h-64 place-items-center text-center text-muted-foreground"><div><ClipboardList className="mx-auto mb-3 size-8" /><p>Chọn một đơn để xem chi tiết chính thức.</p><p className="mt-1 text-xs">URL của đơn có thể được lưu và mở lại sau.</p></div></CardContent></Card>}
      </section>
    </div>
  </div>
}

function OrderDetailCard({ order }: { order: OrderOperation }) {
  return <Card>
    <CardHeader><div className="flex flex-wrap items-start justify-between gap-2"><div><CardTitle><h2>Chi tiết đơn</h2></CardTitle><CardDescription>{order.orderNumber} · phiên bản {order.version} · {order.channel === "takeaway" ? "Mang đi" : order.channel === "dine_in" ? "Tại quán" : "Kênh phục vụ không xác định"}{order.tableReference ? ` · ${order.tableReference}` : ""}</CardDescription></div><OperationalStatusBadge status={order.status} /></div></CardHeader>
    <CardContent className="space-y-3">
      {order.items.length === 0 ? <p className="text-sm text-muted-foreground">Đơn chưa có món.</p> : <ul className="divide-y" aria-label="Món trong đơn">
        {order.items.map((item) => {
          const modifiers = modifierSummary(item.modifiers)
          return <li key={item.id} className="flex justify-between gap-3 py-3 first:pt-0"><div className="min-w-0"><p className="break-words font-medium">{item.product.name} · {item.variant.name}</p>{modifiers && <p className="break-words text-xs text-muted-foreground">{modifiers}</p>}<p className="break-words text-xs text-muted-foreground">{formatVnd(item.unitPrice.amount)} × {item.quantity}{item.note ? ` · ${item.note}` : ""}</p></div><strong>{formatVnd(item.lineTotal.amount)}</strong></li>
        })}
      </ul>}
      <div className="flex items-center justify-between border-t pt-3"><span>Tổng chính thức</span><strong className="numeric-data text-lg">{formatVnd(order.total.amount)}</strong></div>
      <p className="font-mono text-xs text-muted-foreground">Mã đơn hàng: {order.id}</p>
    </CardContent>
  </Card>
}

function formatDateTime(value: string) { return new Intl.DateTimeFormat("vi-VN", { dateStyle: "short", timeStyle: "short" }).format(new Date(value)) }

export { OrdersPage }
