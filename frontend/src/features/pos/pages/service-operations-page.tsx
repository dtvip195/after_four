import { useCallback, useEffect, useMemo, useState } from "react"
import { AlertTriangle, Check, CircleHelp, HandPlatter, Printer, RefreshCw, RotateCcw, TicketCheck, X } from "lucide-react"
import { messages } from "@after-four/contracts"
import { useSearchParams } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { Textarea } from "@/components/ui/textarea"
import { useBrandOperationalAuth } from "@/features/auth/use-brand-operational-auth"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import {
  completeHandoff,
  createPrintJob,
  markHandoffReady,
  readHandoffs,
  readPrintJobs,
  recordPrintEvent,
  reportHandoffIssue,
} from "@/features/pos/frontline-api"
import { useCommandIntent } from "@/features/pos/hooks/use-command-intent"
import { useOperationalEventStream } from "@/features/pos/hooks/use-operational-event-stream"
import { modifierSummary } from "@/features/pos/lib/modifier-summary"
import { readOrders } from "@/features/pos/order-api"
import { useFormValidation } from "@/hooks/use-form-validation"

import type { OrderSummary, PreparationHandoff, PrintJob, PrintJobStatus } from "@/features/pos/types/operations"
import type { FieldErrors } from "@/components/ui/form-validation"

type ServiceField = "sourceId" | "outcomeReason" | "reprintReason"
const serviceFieldIds: Record<ServiceField, string> = { sourceId: "print-source-id", outcomeReason: "print-outcome-reason", reprintReason: "reprint-reason" }
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

function ServiceOperationsPage() {
  const [searchParams] = useSearchParams()
  const { branch, loading: branchLoading, error: branchError } = useBranchScope()
  const { commandReady } = useBrandOperationalAuth()
  const [handoffs, setHandoffs] = useState<PreparationHandoff[]>([])
  const [recentOrders, setRecentOrders] = useState<OrderSummary[]>([])
  const [jobs, setJobs] = useState<PrintJob[]>([])
  const [selectedJob, setSelectedJob] = useState<PrintJob | null>(null)
  const [sourceKind, setSourceKind] = useState<PrintJob["sourceKind"]>(() => searchParams.get("source_kind") === "preparation_ticket" ? "preparation_ticket" : "customer_receipt")
  const [sourceId, setSourceId] = useState(() => searchParams.get("source_id") ?? "")
  const [issueReasons, setIssueReasons] = useState<Record<string, string>>({})
  const [outcomeReason, setOutcomeReason] = useState("")
  const [reprintReason, setReprintReason] = useState("")
  const [loading, setLoading] = useState(false)
  const [readError, setReadError] = useState<unknown>(null)
  const [issueErrors, setIssueErrors] = useState<Record<string, string>>({})
  const { busySlot, commandError, runCommand, unknownOutcome } = useCommandIntent()
  const validation = useFormValidation<ServiceField>()
  const branchId = branch?.id

  const reload = useCallback(async (signal?: AbortSignal) => {
    if (!branchId) return
    setLoading(true)
    setReadError(null)
    try {
      const [nextHandoffs, nextJobs, nextOrders] = await Promise.all([
        readHandoffs(branchId, signal),
        readPrintJobs(branchId, signal),
        readOrders(branchId, { signal }).catch(() => ({ items: [] as OrderSummary[], nextCursor: null })),
      ])
      setHandoffs(nextHandoffs)
      setJobs(nextJobs)
      setRecentOrders(nextOrders.items)
      setSelectedJob((current) => current ? nextJobs.find((job) => job.id === current.id) ?? current : null)
    } catch (caught: unknown) {
      if (!(caught instanceof DOMException && caught.name === "AbortError")) setReadError(caught)
    } finally {
      if (!signal?.aborted) setLoading(false)
    }
  }, [branchId])

  const streamStatus = useOperationalEventStream(branchId, useCallback(() => {
    if (document.visibilityState === "visible") void reload()
  }, [reload]))

  useEffect(() => {
    const controller = new AbortController()
    queueMicrotask(() => { void reload(controller.signal) })
    return () => controller.abort()
  }, [reload])

  useEffect(() => {
    if (!branchId) return
    const timer = window.setInterval(() => {
      if (document.visibilityState === "visible" && busySlot === null) void reload()
    }, 60_000)
    return () => window.clearInterval(timer)
  }, [branchId, busySlot, reload, streamStatus])

  async function handoffCommand(slot: string, fingerprint: string, operation: (key: string) => Promise<PreparationHandoff>) {
    try {
      const result = await runCommand(slot, fingerprint, operation)
      setHandoffs((current) => current.map((item) => item.ticketId === result.ticketId ? result : item))
      return result
    } catch {
      return null
    }
  }

  async function printCommand(slot: string, fingerprint: string, operation: (key: string) => Promise<PrintJob>) {
    try {
      const result = await runCommand(slot, fingerprint, operation)
      setJobs((current) => [result, ...current.filter((job) => job.id !== result.id)])
      setSelectedJob(result)
      return result
    } catch {
      return null
    }
  }

  async function createJob(kind = sourceKind, id = sourceId) {
    if (!branchId) return
    if (id === sourceId) {
      const errors: FieldErrors<ServiceField> = {}
      if (!id.trim()) errors.sourceId = messages.preparation.errors.print_source_required
      else if (!uuidPattern.test(id.trim())) errors.sourceId = messages.preparation.errors.print_source_invalid
      if (!validation.applyFieldErrors(errors)) return
    }
    const result = await printCommand(
      "print-create",
      `${kind}:${id.trim()}`,
      (key) => createPrintJob(branchId, { sourceKind: kind, sourceId: id.trim() }, { idempotencyKey: key })
    )
    if (result) setSourceId("")
  }

  async function recordOutcome(status: Exclude<PrintJobStatus, "requested">, reason: string | null = null) {
    if (!branchId || !selectedJob) return null
    return printCommand(
      `print:${status}`,
      `${selectedJob.id}:${selectedJob.version}:${status}:${reason ?? ""}`,
      (key) => recordPrintEvent(branchId, selectedJob, status, reason, { idempotencyKey: key })
    )
  }

  async function openPrintDialog() {
    const submitted = await recordOutcome("submitted_to_browser")
    if (!submitted) return
    setSelectedJob(submitted)
    window.requestAnimationFrame(() => window.print())
  }

  async function reprint() {
    if (!branchId || !selectedJob) return
    const errors: FieldErrors<ServiceField> = {}
    if (!reprintReason.trim()) errors.reprintReason = messages.preparation.errors.reprint_reason_required
    if (!validation.applyFieldErrors(errors)) return
    const result = await printCommand(
      "print-reprint",
      `${selectedJob.id}:${reprintReason.trim()}`,
      (key) => createPrintJob(branchId, {
        sourceKind: selectedJob.sourceKind,
        sourceId: selectedJob.sourceId,
        originalPrintJobId: selectedJob.id,
        reprintReason: reprintReason.trim(),
      }, { idempotencyKey: key })
    )
    if (result) setReprintReason("")
  }

  function selectPrintJob(job: PrintJob) {
    setSelectedJob(job)
    setOutcomeReason("")
    setReprintReason("")
    validation.applyFieldErrors({})
  }

  function recordReasonedOutcome(status: "failed" | "unknown" | "fallback_used") {
    const errors: FieldErrors<ServiceField> = {}
    if (!outcomeReason.trim()) errors.outcomeReason = messages.preparation.errors.print_outcome_reason_required
    if (!validation.applyFieldErrors(errors)) return
    void recordOutcome(status, outcomeReason.trim()).then((result) => { if (result) setOutcomeReason("") })
  }

  function reportIssue(handoff: PreparationHandoff) {
    if (!branchId) return
    const reason = (issueReasons[handoff.id] ?? "").trim()
    if (!reason) {
      setIssueErrors((current) => ({ ...current, [handoff.id]: messages.preparation.errors.handoff_issue_reason_required }))
      return
    }
    void handoffCommand(`issue:${handoff.id}`, `${handoff.id}:${reason}`, (key) => reportHandoffIssue(branchId, handoff.id, reason, { idempotencyKey: key })).then((result) => {
      if (result) setIssueReasons((current) => ({ ...current, [handoff.id]: "" }))
    })
  }

  const openHandoffs = useMemo(() => handoffs.filter((item) => item.status !== "handed_over"), [handoffs])

  if (branchLoading) return <p role="status">Đang xác minh Chi nhánh…</p>
  if (branchError || !branch) return <OperationFeedback error={branchError ?? new Error("Không có chi nhánh được cấp quyền.")} />

  return <div className="space-y-6">
    <header className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
      <div><p className="text-meta font-bold tracking-label text-primary">BÀN GIAO & IN · {branch.name}</p><h1 className="mt-1 text-page font-bold tracking-heading">Bàn giao và in vận hành</h1><p className="mt-1 text-sm text-muted-foreground">Pha chế hoàn tất, sẵn sàng, bàn giao và kết quả in là các dữ kiện riêng biệt.</p></div>
      <Button variant="outline" className="min-h-target" disabled={loading} onClick={() => void reload()}><RefreshCw className={loading ? "animate-spin" : ""} />Làm mới</Button>
    </header>
    {!commandReady && <Alert role="status"><AlertTitle>Phiên chỉ đọc</AlertTitle><AlertDescription>Đăng nhập lại để có CSRF trước khi bàn giao hoặc tạo lần in.</AlertDescription></Alert>}
    <OperationFeedback error={readError} />
    <OperationFeedback error={commandError} unknownOutcome={unknownOutcome} />
    {Object.keys(validation.fieldErrors).length > 0 && <FormValidationSummary errors={validation.fieldErrors} fieldIds={serviceFieldIds} />}
    {loading && <p role="status" className="text-sm text-muted-foreground">Đang tải hàng đợi bàn giao và lịch sử in…</p>}
    {unknownOutcome && <Alert role="status"><AlertTriangle /><AlertTitle>Kết quả chưa xác định</AlertTitle><AlertDescription>Làm mới trước khi thử lại. Không tạo lần in hoặc bàn giao mới chỉ vì phản hồi mạng bị mất.</AlertDescription></Alert>}

    <section className="space-y-3" aria-labelledby="handoff-heading">
      <div><h2 id="handoff-heading" className="text-section font-bold tracking-heading">Hàng đợi bàn giao</h2><p className="text-sm text-muted-foreground">Bàn giao toàn bộ phiếu · cảnh báo chưa nhận sau 10 phút.</p></div>
      {openHandoffs.length === 0 && !loading ? <Card><CardContent className="py-10 text-center text-muted-foreground">Không có phiếu đang chuẩn bị hoặc chờ bàn giao.</CardContent></Card> : <div className="grid gap-3 lg:grid-cols-2">{openHandoffs.map((handoff) => <Card key={handoff.ticketId} className={handoff.unclaimed ? "border-amber-500" : undefined}>
        <CardHeader><div className="flex items-start justify-between gap-3"><div><CardTitle>{handoff.orderNumber}</CardTitle><CardDescription>{handoff.serviceChannel === "dine_in" ? "Tại quán" : "Mang đi"}{handoff.tableReference ? ` · ${handoff.tableReference}` : ""}</CardDescription></div><Badge variant={handoff.unclaimed ? "destructive" : handoff.status === "ready" ? "default" : "secondary"}>{handoff.unclaimed ? "Chờ nhận >10 phút" : handoff.status === "ready" ? "Sẵn sàng" : handoff.status === "preparing" ? `Đang pha ${handoff.completedItemCount}/${handoff.itemCount}` : "Chờ xác nhận sẵn sàng"}</Badge></div></CardHeader>
        <CardContent className="space-y-3">
          <ul className="divide-y rounded-lg border" aria-label={`Món của ${handoff.orderNumber}`}>{handoff.items.map((item, index) => <li key={`${item.productName}-${item.variantName}-${index}`} className="flex items-start justify-between gap-3 px-3 py-2 text-sm"><span><strong>{item.quantity}× {item.productName}</strong><span className="block text-muted-foreground">{[item.variantName, modifierSummary(item.modifiers), item.note].filter(Boolean).join(" · ")}</span></span><Badge variant="outline">{item.status === "completed" ? "Đã xong" : item.status === "in_progress" ? "Đang pha" : "Chờ pha"}</Badge></li>)}</ul>
          {handoff.status === "awaiting_ready" && <Button className="min-h-target w-full" disabled={!commandReady || busySlot !== null} onClick={() => void handoffCommand(`ready:${handoff.ticketId}`, handoff.ticketId, (key) => markHandoffReady(branch.id, handoff.ticketId, { idempotencyKey: key }))}><TicketCheck />Xác nhận đủ món & sẵn sàng</Button>}
          {handoff.status === "ready" && <div className="grid gap-2 sm:grid-cols-2">
            <Button className="min-h-target" disabled={!commandReady || busySlot !== null} onClick={() => void handoffCommand(`handoff:${handoff.id}`, `${handoff.id}:${handoff.version}:order`, (key) => completeHandoff(branch.id, handoff, "order_reference", { idempotencyKey: key }))}><HandPlatter />Khớp mã đơn & đã nhận</Button>
            <Button variant="secondary" className="min-h-target" disabled={!commandReady || busySlot !== null || !handoff.tableReference} onClick={() => void handoffCommand(`handoff:${handoff.id}`, `${handoff.id}:${handoff.version}:table`, (key) => completeHandoff(branch.id, handoff, "table_reference", { idempotencyKey: key }))}><HandPlatter />Đúng bàn & đã nhận</Button>
          </div>}
          <Button variant="outline" className="min-h-target w-full" disabled={!commandReady || busySlot !== null} onClick={() => void createJob("preparation_ticket", handoff.ticketId)}><Printer />Tạo phiếu pha chế</Button>
          {handoff.status === "ready" && <div className="space-y-2 rounded-lg border p-3"><Label htmlFor={`handoff-issue-${handoff.id}`}>Ghi nhận vấn đề (không hoàn tác history)</Label><Textarea id={`handoff-issue-${handoff.id}`} maxLength={500} value={issueReasons[handoff.id] ?? ""} onChange={(event) => { setIssueReasons((current) => ({ ...current, [handoff.id]: event.target.value })); setIssueErrors((current) => { const next = { ...current }; delete next[handoff.id]; return next }) }} aria-invalid={Boolean(issueErrors[handoff.id])} aria-describedby={issueErrors[handoff.id] ? `handoff-issue-${handoff.id}-error` : undefined} /><FieldErrorMessage id={`handoff-issue-${handoff.id}-error`} error={issueErrors[handoff.id]} /><Button variant="destructive" className="min-h-target w-full" disabled={!commandReady || busySlot !== null} onClick={() => reportIssue(handoff)}>Ghi sự cố</Button></div>}
        </CardContent>
      </Card>)}</div>}
    </section>

    <section className="space-y-3" aria-labelledby="print-heading">
      <div><h2 id="print-heading" className="text-section font-bold tracking-heading">Trung tâm in</h2><p className="text-sm text-muted-foreground">Phương án dự phòng qua trình duyệt hoặc thao tác thủ công. Mở hộp thoại không đồng nghĩa đã in ra giấy.</p></div>
      <div className="grid gap-5 xl:grid-cols-[20rem_minmax(0,1fr)_22rem]">
        <Card><CardHeader><CardTitle>Tạo lần in</CardTitle><CardDescription>Mỗi lần thử là một Tác vụ In riêng.</CardDescription></CardHeader><CardContent className="space-y-3">
          <div className="space-y-2"><Label>Loại chứng từ</Label><Select value={sourceKind} onValueChange={(value) => { setSourceKind(value as PrintJob["sourceKind"]); setSourceId(""); validation.clearFieldError("sourceId") }}><SelectTrigger className="min-h-target"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="customer_receipt">Biên nhận khách hàng</SelectItem><SelectItem value="preparation_ticket">Phiếu pha chế</SelectItem></SelectContent></Select></div>
          <div className="space-y-2">
            <Label htmlFor={serviceFieldIds.sourceId}>{sourceKind === "customer_receipt" ? "Chọn đơn hàng" : "Chọn phiếu pha chế"}</Label>
            <Select
              value={sourceId || undefined}
              onValueChange={(value) => { setSourceId(value); validation.clearFieldError("sourceId") }}
            >
              <SelectTrigger
                id={serviceFieldIds.sourceId}
                className="min-h-target"
                aria-invalid={Boolean(validation.fieldErrors.sourceId)}
                aria-describedby={validation.fieldErrors.sourceId ? `${serviceFieldIds.sourceId}-error` : undefined}
              >
                <SelectValue placeholder={sourceKind === "customer_receipt" ? "Chọn đơn hàng gần đây" : "Chọn phiếu pha chế"} />
              </SelectTrigger>
              <SelectContent>
                {sourceKind === "customer_receipt"
                  ? recentOrders.map((order) => (
                    <SelectItem key={order.id} value={order.id}>
                      {order.orderNumber} · {order.channel === "dine_in" ? "Tại quán" : "Mang đi"}{order.tableReference ? ` · ${order.tableReference}` : ""}
                    </SelectItem>
                  ))
                  : handoffs.map((handoff) => (
                    <SelectItem key={handoff.ticketId} value={handoff.ticketId}>
                      {handoff.orderNumber} · {handoff.serviceChannel === "dine_in" ? "Tại quán" : "Mang đi"}{handoff.tableReference ? ` · ${handoff.tableReference}` : ""}
                    </SelectItem>
                  ))}
              </SelectContent>
            </Select>
            <FieldErrorMessage id={`${serviceFieldIds.sourceId}-error`} error={validation.fieldErrors.sourceId} />
          </div>
          <Button className="min-h-target w-full" disabled={!commandReady || busySlot !== null} onClick={() => void createJob()}><Printer />Tạo bản xem trước</Button>
          <div className="border-t pt-3"><p className="mb-2 text-xs font-semibold uppercase tracking-label text-muted-foreground">50 lần gần nhất</p><div className="max-h-80 space-y-2 overflow-auto">{jobs.map((job) => <button key={job.id} type="button" className="block min-h-target w-full rounded-lg border p-2 text-left text-sm focus-visible:ring-2 focus-visible:ring-ring" onClick={() => selectPrintJob(job)}><span className="font-medium">{job.sourceNumber}</span><span className="block text-xs text-muted-foreground">{printSourceLabel(job.sourceKind)} · {printJobStatusLabel(job.status)}</span></button>)}</div></div>
        </CardContent></Card>

        <PrintPreview job={selectedJob} />

        <Card><CardHeader><CardTitle>Điều khiển lần in</CardTitle><CardDescription>{selectedJob ? `Lệnh đang chọn · phiên bản ${selectedJob.version}` : "Chọn một lệnh in"}</CardDescription></CardHeader><CardContent className="space-y-3">
          {!selectedJob ? <p className="text-sm text-muted-foreground">Bản xem trước và thao tác sẽ xuất hiện tại đây.</p> : <>
            <Alert><AlertTitle>Trạng thái: {printJobStatusLabel(selectedJob.status)}</AlertTitle><AlertDescription>{selectedJob.status === "submitted_to_browser" ? "Đang chờ nhân viên xác nhận kết quả vật lý." : selectedJob.latestReason ?? "Không có ghi chú kết quả."}</AlertDescription></Alert>
            {selectedJob.status === "requested" && <Button className="min-h-target w-full" disabled={!commandReady || busySlot !== null} onClick={() => void openPrintDialog()}><Printer />Mở hộp thoại in</Button>}
            {selectedJob.status === "submitted_to_browser" && <div className="grid gap-2">
              <Button className="min-h-target" disabled={!commandReady || busySlot !== null} onClick={() => void recordOutcome("operator_confirmed")}><Check />Đã kiểm tra giấy in thành công</Button>
              <div className="space-y-2"><Label htmlFor={serviceFieldIds.outcomeReason}>Lý do lỗi / không rõ</Label><Textarea id={serviceFieldIds.outcomeReason} maxLength={500} value={outcomeReason} onChange={(event) => { setOutcomeReason(event.target.value); validation.clearFieldError("outcomeReason") }} aria-invalid={Boolean(validation.fieldErrors.outcomeReason)} aria-describedby={validation.fieldErrors.outcomeReason ? `${serviceFieldIds.outcomeReason}-error` : undefined} /><FieldErrorMessage id={`${serviceFieldIds.outcomeReason}-error`} error={validation.fieldErrors.outcomeReason} /></div>
              <Button variant="destructive" className="min-h-target" disabled={!commandReady || busySlot !== null} onClick={() => recordReasonedOutcome("failed")}><X />In thất bại</Button>
              <Button variant="secondary" className="min-h-target" disabled={!commandReady || busySlot !== null} onClick={() => recordReasonedOutcome("unknown")}><CircleHelp />Không rõ kết quả</Button>
            </div>}
            {["requested", "submitted_to_browser", "failed", "unknown"].includes(selectedJob.status) && <Button variant="outline" className="min-h-target w-full" disabled={!commandReady || busySlot !== null} onClick={() => recordReasonedOutcome("fallback_used")}>Dùng phiếu tay có đánh số</Button>}
            <div className="space-y-2 border-t pt-3"><Label htmlFor={serviceFieldIds.reprintReason}>Lý do reprint bắt buộc</Label><Textarea id={serviceFieldIds.reprintReason} maxLength={500} value={reprintReason} onChange={(event) => { setReprintReason(event.target.value); validation.clearFieldError("reprintReason") }} aria-invalid={Boolean(validation.fieldErrors.reprintReason)} aria-describedby={validation.fieldErrors.reprintReason ? `${serviceFieldIds.reprintReason}-error` : undefined} /><FieldErrorMessage id={`${serviceFieldIds.reprintReason}-error`} error={validation.fieldErrors.reprintReason} /><Button variant="outline" className="min-h-target w-full" disabled={!commandReady || busySlot !== null} onClick={() => void reprint()}><RotateCcw />Tạo Reprint Job</Button></div>
          </>}
        </CardContent></Card>
      </div>
    </section>
  </div>
}

function PrintPreview({ job }: { job: PrintJob | null }) {
  if (!job) return <Card><CardContent className="grid min-h-80 place-items-center text-center text-muted-foreground"><div><Printer className="mx-auto mb-3 size-8" /><p>Chưa có bản xem trước.</p></div></CardContent></Card>
  const items = Array.isArray(job.document.items) ? job.document.items : []
  return <Card className="print-document"><CardHeader><p className="text-center text-sm font-bold">AFTER FOUR</p><CardTitle className="text-center">{job.sourceKind === "customer_receipt" ? "BIÊN NHẬN" : "PHIẾU PHA CHẾ"}</CardTitle><CardDescription className="text-center">{text(job.document.order_number) ?? job.sourceNumber}{text(job.document.table_reference) ? ` · ${text(job.document.table_reference)}` : ""}</CardDescription></CardHeader><CardContent className="space-y-3">
    <ul className="divide-y border-y">{items.map((value, index) => {
      const item = typeof value === "object" && value !== null && !Array.isArray(value) ? value as Record<string, unknown> : {}
      const detail = [modifierSummary(item.modifiers), text(item.note)].filter(Boolean).join(" · ")
      return <li key={`${text(item.name) ?? "item"}-${index}`} className="flex justify-between gap-3 py-2"><span>{text(item.name) ?? "Món"}{detail ? <small className="block text-muted-foreground">{detail}</small> : null}</span><strong>{number(item.quantity) ?? 1}×</strong></li>
    })}</ul>
    {number(job.document.total_amount) !== null && <p className="flex justify-between text-lg font-bold"><span>Tổng</span><span>{new Intl.NumberFormat("vi-VN").format(number(job.document.total_amount) ?? 0)} ₫</span></p>}
    {job.sourceKind === "customer_receipt" && <p className="flex justify-between text-sm"><span>Trạng thái thanh toán</span><strong>{text(job.document.funding_status) === "fully_paid" ? "Đã thanh toán" : text(job.document.funding_status) === "partially_refunded" ? "Đã hoàn một phần" : text(job.document.funding_status) === "fully_refunded" ? "Đã hoàn toàn bộ" : "Không xác định"}</strong></p>}
    <p className="text-center text-xs text-muted-foreground">Bằng chứng bản in được bảo vệ trong phạm vi Chi nhánh.</p>
  </CardContent></Card>
}

function text(value: unknown) { return typeof value === "string" && value.length > 0 ? value : null }
function number(value: unknown) { return typeof value === "number" && Number.isFinite(value) ? value : null }

function printSourceLabel(value: PrintJob["sourceKind"]) {
  return value === "customer_receipt" ? "Biên nhận khách hàng" : "Phiếu pha chế"
}

function printJobStatusLabel(value: PrintJobStatus) {
  return {
    requested: "Đã yêu cầu",
    submitted_to_browser: "Đã gửi tới trình duyệt",
    operator_confirmed: "Đã xác nhận bản giấy",
    failed: "Thất bại",
    unknown: "Không rõ kết quả",
    fallback_used: "Đã dùng phiếu tay",
  }[value]
}

export { ServiceOperationsPage }
