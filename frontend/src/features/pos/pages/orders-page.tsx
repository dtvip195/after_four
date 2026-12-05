import { useCallback, useEffect, useState } from "react"
import { ClipboardList, RefreshCw } from "lucide-react"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { OperationalStatusBadge } from "@/features/pos/components/operational-status-badge"
import { operationalStatusLabel } from "@/features/pos/lib/operational-status"
import { PaymentWorkspace } from "@/features/pos/components/payment-workspace"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import { readOrders } from "@/features/pos/order-api"

import type { OrderSummary } from "@/features/pos/types/operations"

const statuses = ["all", "draft", "confirmed", "held", "expired", "cancelled", "closed"] as const

function OrdersPage() {
  const { branch, loading: branchLoading, error: branchError } = useBranchScope()
  const [orders, setOrders] = useState<OrderSummary[]>([])
  const [status, setStatus] = useState<(typeof statuses)[number]>("all")
  const [selected, setSelected] = useState<OrderSummary | null>(null)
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
      setSelected((current) => current && page.items.find((item) => item.id === current.id) || null)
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

  if (branchLoading) return <p role="status">Đang xác minh Branch…</p>
  if (branchError || !branch) return <OperationFeedback error={branchError ?? new Error("Không có Branch được cấp quyền.")} />

  return <div className="space-y-5">
    <header className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
      <div><p className="text-meta font-bold tracking-label text-brand-clay">ORDERS · {branch.name}</p><h1 className="mt-1 text-page font-bold tracking-heading">Đơn hàng & tài chính</h1><p className="mt-1 text-sm text-muted-foreground">Danh sách server-side; mở một đơn để kiểm tra payment, settlement và audit activity.</p></div>
      <div className="flex flex-wrap gap-2">
        <Select value={status} onValueChange={(value) => setStatus(value as typeof status)}><SelectTrigger className="min-h-target w-44" aria-label="Lọc trạng thái"><SelectValue /></SelectTrigger><SelectContent>{statuses.map((value) => <SelectItem key={value} value={value}>{value === "all" ? "Tất cả trạng thái" : operationalStatusLabel(value)}</SelectItem>)}</SelectContent></Select>
        <Button variant="outline" className="min-h-target" disabled={loading} aria-busy={loading} onClick={() => void reload()}><RefreshCw className={loading ? "animate-spin" : ""} />Làm mới</Button>
      </div>
    </header>
    <OperationFeedback error={error} />
    <div className="grid gap-5 xl:grid-cols-[22rem_minmax(0,1fr)]">
      <section aria-label="Danh sách đơn" className="space-y-2">
        {orders.length === 0 && !loading ? <Card><CardContent className="py-10 text-center text-muted-foreground">Không có đơn phù hợp.</CardContent></Card> : orders.map((order) => <button key={order.id} type="button" onClick={() => setSelected(order)} className="block w-full rounded-xl text-left outline-none focus-visible:ring-2 focus-visible:ring-ring">
          <Card className={selected?.id === order.id ? "ring-2 ring-primary" : "hover:bg-accent/40"} size="sm">
            <CardHeader><div className="flex items-start justify-between gap-2"><div><CardTitle>{order.orderNumber}</CardTitle><CardDescription>{order.channel === "takeaway" ? "Mang đi" : order.channel === "dine_in" ? "Tại quán" : order.channel} · {formatDateTime(order.createdAt)}</CardDescription></div><OperationalStatusBadge status={order.status} /></div></CardHeader>
            <CardContent className="flex items-center justify-between"><span className="font-mono text-xs text-muted-foreground">{order.id.slice(0, 8)}…</span><strong>{formatVnd(order.total.amount)}</strong></CardContent>
          </Card>
        </button>)}
        {nextCursor && <Button variant="outline" className="min-h-target w-full" disabled={loading} aria-busy={loading} onClick={() => void loadMore()}>Tải thêm đơn</Button>}
      </section>
      <section aria-label="Chi tiết tài chính">
        {selected ? <PaymentWorkspace key={`${branch.id}:${selected.id}`} branchId={branch.id} order={selected} /> : <Card><CardContent className="grid min-h-64 place-items-center text-center text-muted-foreground"><div><ClipboardList className="mx-auto mb-3 size-8" /><p>Chọn một đơn để xem trạng thái authoritative.</p><p className="mt-1 text-xs">Read model hiện không trả lại items/version của draft.</p></div></CardContent></Card>}
      </section>
    </div>
  </div>
}

function formatDateTime(value: string) { return new Intl.DateTimeFormat("vi-VN", { dateStyle: "short", timeStyle: "short" }).format(new Date(value)) }

export { OrdersPage }
