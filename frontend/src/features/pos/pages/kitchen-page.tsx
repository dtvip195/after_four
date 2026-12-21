import { useCallback, useEffect, useRef, useState } from "react"
import { Check, ChefHat, Play, RefreshCw } from "lucide-react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { useBrandOperationalAuth } from "@/features/auth/use-brand-operational-auth"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { ConfirmCommandButton } from "@/features/pos/components/confirm-command-button"
import { OperationalStatusBadge } from "@/features/pos/components/operational-status-badge"
import { useCommandIntent } from "@/features/pos/hooks/use-command-intent"
import { useOperationalEventStream } from "@/features/pos/hooks/use-operational-event-stream"
import { modifierSummary } from "@/features/pos/lib/modifier-summary"
import { operationalStatusLabel } from "@/lib/operational-status"
import {
  completePreparationItem,
  completePreparationTicket,
  readPreparationTicket,
  readPreparationTickets,
  startPreparationItem,
} from "@/features/pos/preparation-api"

import type { PreparationTicket, PreparationTicketSummary } from "@/features/pos/types/operations"

const statuses = ["all", "queued", "in_progress", "completed"] as const

function KitchenPage() {
  const { branch, loading: branchLoading, error: branchError } = useBranchScope()
  const { commandReady } = useBrandOperationalAuth()
  const [status, setStatus] = useState<(typeof statuses)[number]>("all")
  const [tickets, setTickets] = useState<PreparationTicketSummary[]>([])
  const [ticket, setTicket] = useState<PreparationTicket | null>(null)
  const [nextCursor, setNextCursor] = useState<string | null>(null)
  const [loading, setLoading] = useState(false)
  const { busySlot, commandError, runCommand, unknownOutcome } = useCommandIntent()
  const busy = busySlot !== null
  const [readError, setReadError] = useState<unknown>(null)
  const ticketRef = useRef<PreparationTicket | null>(null)
  const loadedPageCountRef = useRef(1)
  const updatedSinceRef = useRef<string | null>(null)
  const branchId = branch?.id

  const selectTicket = useCallback((nextTicket: PreparationTicket | null) => {
    ticketRef.current = nextTicket
    setTicket(nextTicket)
  }, [])

  const reloadList = useCallback(async (signal?: AbortSignal, restorePages = true) => {
    if (!branchId) return
    setLoading(true)
    setReadError(null)
    try {
      const filter = status === "all" ? undefined : status
      let page = await readPreparationTickets(branchId, { status: filter, updatedSince: restorePages ? undefined : updatedSinceRef.current, signal })
      const refreshed = [...page.items]
      if (restorePages) {
        for (let pageNumber = 1; pageNumber < loadedPageCountRef.current && page.nextCursor; pageNumber += 1) {
          page = await readPreparationTickets(branchId, { after: page.nextCursor, status: filter, signal })
          const known = new Set(refreshed.map((item) => item.id))
          refreshed.push(...page.items.filter((item) => !known.has(item.id)))
        }
      }
      setTickets((current) => {
        if (restorePages) return refreshed
        const incoming = new Map(refreshed.map((item) => [item.id, item]))
        return current.map((item) => incoming.get(item.id) ?? item).concat(
          refreshed.filter((item) => !current.some((known) => known.id === item.id))
        )
      })
      setNextCursor(page.nextCursor)
      if (restorePages || !updatedSinceRef.current) updatedSinceRef.current = new Date().toISOString()
    } catch (caught: unknown) {
      if (!(caught instanceof DOMException && caught.name === "AbortError")) setReadError(caught)
    } finally { if (!signal?.aborted) setLoading(false) }
  }, [branchId, status])

  async function loadMore() {
    if (!branchId || !nextCursor) return
    setLoading(true)
    setReadError(null)
    try {
      const page = await readPreparationTickets(branchId, {
        after: nextCursor,
        status: status === "all" ? undefined : status,
      })
      setTickets((current) => {
        const known = new Set(current.map((item) => item.id))
        return [...current, ...page.items.filter((item) => !known.has(item.id))]
      })
      loadedPageCountRef.current += 1
      setNextCursor(page.nextCursor)
    } catch (caught: unknown) {
      setReadError(caught)
    } finally {
      setLoading(false)
    }
  }

  const openTicket = useCallback(async (ticketId: string) => {
    if (!branchId) return
    setReadError(null)
    try { selectTicket(await readPreparationTicket(branchId, ticketId)) }
    catch (caught: unknown) { setReadError(caught) }
  }, [branchId, selectTicket])

  const streamStatus = useOperationalEventStream(branchId, useCallback(() => {
    if (document.visibilityState !== "visible") return
    void reloadList(undefined, false)
    const currentTicket = ticketRef.current
    if (currentTicket) void openTicket(currentTicket.id)
  }, [openTicket, reloadList]))

  useEffect(() => {
    const controller = new AbortController()
    queueMicrotask(() => {
      loadedPageCountRef.current = 1
      selectTicket(null)
      void reloadList(controller.signal)
    })
    return () => controller.abort()
  }, [reloadList, selectTicket])

  useEffect(() => {
    if (!branchId) return
    const timer = window.setInterval(() => {
      if (document.visibilityState === "visible" && !busy) {
        void reloadList()
        const currentTicket = ticketRef.current
        if (currentTicket && currentTicket.status !== "completed") void openTicket(currentTicket.id)
      }
    }, 60_000)
    return () => window.clearInterval(timer)
  }, [branchId, busy, openTicket, reloadList, streamStatus])

  async function command(slot: string, fingerprint: string, operation: (key: string) => Promise<PreparationTicket>) {
    try {
      const result = await runCommand(slot, fingerprint, operation)
      selectTicket(result)
      await reloadList()
    } catch { /* The shared hook preserves the command evidence for retry. */ }
  }

  if (branchLoading) return <p role="status">Đang xác minh Chi nhánh…</p>
  if (branchError || !branch) return <OperationFeedback error={branchError ?? new Error("Không có chi nhánh được cấp quyền.")} />

  return <div className="space-y-5">
    <header className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
      <div><p className="text-meta font-bold tracking-label text-brand-clay">PHA CHẾ · {branch.name}</p><h1 className="mt-1 text-page font-bold tracking-heading">Hàng đợi pha chế</h1><p className="mt-1 text-sm text-muted-foreground">Phiếu được tạo từ bàn giao sau thanh toán; màn hình không nhận quyền nhân sự nội bộ.</p></div>
      <div className="flex flex-wrap gap-2">
        <Select value={status} onValueChange={(value) => setStatus(value as typeof status)}><SelectTrigger className="min-h-target w-44" aria-label="Lọc phiếu"><SelectValue /></SelectTrigger><SelectContent>{statuses.map((value) => <SelectItem key={value} value={value}>{value === "all" ? "Tất cả trạng thái" : operationalStatusLabel(value)}</SelectItem>)}</SelectContent></Select>
        <Button variant="outline" className="min-h-target" disabled={loading} aria-busy={loading} onClick={() => { void reloadList(); if (ticket) void openTicket(ticket.id) }}><RefreshCw className={loading ? "animate-spin" : ""} />Làm mới</Button>
      </div>
    </header>
    {!commandReady && <Alert role="status"><AlertTitle>Phiên chỉ đọc</AlertTitle><AlertDescription>Đăng nhập lại để có bằng chứng CSRF trước khi xử lý phiếu.</AlertDescription></Alert>}
    <OperationFeedback error={readError} />
    {streamStatus === "disconnected" && <Alert role="status"><AlertTitle>Kết nối cập nhật trực tiếp đang gián đoạn</AlertTitle><AlertDescription>Hệ thống vẫn tự làm mới định kỳ; dữ liệu máy chủ là nguồn chính thức.</AlertDescription></Alert>}
    <OperationFeedback error={commandError} unknownOutcome={unknownOutcome} />
    {unknownOutcome && <Alert role="status"><AlertTitle>Kết quả thao tác chưa xác định</AlertTitle><AlertDescription>Làm mới phiếu để lấy phiên bản chính thức, hoặc thử lại cùng thao tác để giữ nguyên mã chống trùng lặp.</AlertDescription></Alert>}
    <div className="grid gap-5 lg:grid-cols-[22rem_minmax(0,1fr)]">
      <section className="space-y-2" aria-label="Phiếu pha chế">
        {tickets.length === 0 && !loading ? <Card><CardContent className="py-10 text-center text-muted-foreground">Không có phiếu phù hợp.</CardContent></Card> : tickets.map((item) => <button key={item.id} type="button" onClick={() => void openTicket(item.id)} className="block w-full rounded-xl text-left outline-none focus-visible:ring-2 focus-visible:ring-ring">
          <Card size="sm" className={ticket?.id === item.id ? "ring-2 ring-primary" : "hover:bg-accent/40"}><CardHeader><div className="flex items-start justify-between gap-2"><div><CardTitle>{item.orderNumber}</CardTitle><CardDescription>{item.completedItemCount}/{item.itemCount} món · v{item.version}{item.tableReference ? ` · ${item.tableReference}` : ""}</CardDescription></div><OperationalStatusBadge status={item.status} /></div></CardHeader></Card>
        </button>)}
        {nextCursor && <Button variant="outline" className="min-h-target w-full" disabled={loading} aria-busy={loading} onClick={() => void loadMore()}>Tải thêm phiếu</Button>}
      </section>
      <section aria-label="Thực hiện phiếu">
        {!ticket ? <Card><CardContent className="grid min-h-64 place-items-center text-center text-muted-foreground"><div><ChefHat className="mx-auto mb-3 size-8" /><p>Chọn phiếu để bắt đầu thực hiện.</p></div></CardContent></Card> : <Card>
          <CardHeader><div className="flex items-start justify-between gap-3"><div><CardTitle>{ticket.orderNumber}</CardTitle><CardDescription>Phiếu đang chọn · phiên bản {ticket.version} · {ticket.serviceChannel === "dine_in" ? "Tại quán" : "Mang đi"}{ticket.tableReference ? ` · ${ticket.tableReference}` : ""}</CardDescription></div><OperationalStatusBadge status={ticket.status} /></div></CardHeader>
          <CardContent className="space-y-4">
            <ol className="divide-y">{ticket.items.map((item) => <li key={item.id} className="grid gap-3 py-4 first:pt-0 sm:grid-cols-[1fr_auto] sm:items-center">
              <div><p className="font-medium">{item.quantity} × {item.productName} · {item.variantName}</p><p className="mt-1 text-xs text-muted-foreground">{[modifierSummary(item.modifiers), item.note].filter(Boolean).join(" · ") || "Không có modifier / ghi chú"}</p><OperationalStatusBadge status={item.status} className="mt-2" /></div>
              <div>
                {item.status === "queued" && <Button className="min-h-target" disabled={!commandReady || busy} onClick={() => void command(`start:${item.id}`, `${ticket.id}:${item.id}:${ticket.version}`, (key) => startPreparationItem(branch.id, ticket, item.id, { idempotencyKey: key }))}><Play />Bắt đầu</Button>}
                {item.status === "in_progress" && <Button className="min-h-target" disabled={!commandReady || busy} onClick={() => void command(`complete:${item.id}`, `${ticket.id}:${item.id}:${ticket.version}`, (key) => completePreparationItem(branch.id, ticket, item.id, { idempotencyKey: key }))}><Check />Hoàn tất món</Button>}
              </div>
            </li>)}</ol>
            {ticket.items.length > 0 && ticket.items.every((item) => item.status === "completed") && ticket.status !== "completed" && <ConfirmCommandButton
              className="min-h-target w-full"
              disabled={!commandReady || busy}
              title="Hoàn tất toàn bộ phiếu?"
              description={`Phiếu ${ticket.orderNumber} sẽ được đánh dấu hoàn tất với phiên bản ${ticket.version}. Hãy kiểm tra đủ tất cả món trước.`}
              confirmLabel="Hoàn tất phiếu"
              onConfirm={() => void command("ticket-complete", `${ticket.id}:${ticket.version}`, (key) => completePreparationTicket(branch.id, ticket, { idempotencyKey: key }))}
            ><Check />Hoàn tất phiếu</ConfirmCommandButton>}
          </CardContent>
        </Card>}
      </section>
    </div>
  </div>
}

export { KitchenPage }
