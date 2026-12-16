import { useCallback, useEffect, useState } from "react"
import { CalendarCheck2, History, RefreshCw, ShieldCheck, TriangleAlert } from "lucide-react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { finalizeDailyClosing, prepareDailyClosing, readDailyClosing } from "@/features/pos/daily-closing-api"
import { formatVnd } from "@/features/pos/lib/format-vnd"

import type { DailyClosingReport, DailyClosingSnapshot } from "@/features/pos/types/daily-closing"

const blockerLabels: Record<string, string> = {
  cash_session_open: "Cash Session chưa đóng",
  cash_discrepancy_open: "Cash discrepancy chưa có disposition",
  cash_handover_open: "Handover đang chờ",
  payment_outcome_unknown: "Payment outcome chưa xác định",
  reconciliation_open: "Reconciliation Case chưa xử lý",
  refund_outstanding: "Refund chưa hoàn tất",
  cancellation_open: "Cancellation case chưa đóng",
  remake_open: "Remake chưa hoàn tất",
  cash_receipt_ledger_mismatch: "Cash receipt chưa khớp Cash ledger",
  cash_refund_ledger_mismatch: "Cash Refund chưa khớp Cash ledger",
  operating_day_incomplete: "Operating Day chưa kết thúc",
}

function dateInTimezone(timezone: string, offsetDays: number) {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone: timezone,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(new Date())
  const values = Object.fromEntries(parts.map((part) => [part.type, part.value]))
  const utc = new Date(Date.UTC(Number(values.year), Number(values.month) - 1, Number(values.day) + offsetDays))
  return utc.toISOString().slice(0, 10)
}

function requestKey(operation: string) {
  return `${operation}:${crypto.randomUUID()}`
}

function DailyClosingPage() {
  const { branch, loading: branchLoading, error: branchError } = useBranchScope()
  const [operatingDay, setOperatingDay] = useState("")
  const [snapshot, setSnapshot] = useState<DailyClosingSnapshot | null>(null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<unknown>(null)
  const [notice, setNotice] = useState<string | null>(null)
  const selectedDay = operatingDay || (branch ? dateInTimezone(branch.timezone_name, -1) : "")

  const reload = useCallback(async (signal?: AbortSignal) => {
    if (!branch || !selectedDay) return
    setLoading(true)
    setError(null)
    try {
      const nextSnapshot = await readDailyClosing(branch.id, selectedDay, signal)
      if (!signal?.aborted) setSnapshot(nextSnapshot)
    } catch (caught: unknown) {
      if (!(caught instanceof DOMException && caught.name === "AbortError")) setError(caught)
    } finally {
      if (!signal?.aborted) setLoading(false)
    }
  }, [branch, selectedDay])

  useEffect(() => {
    if (!selectedDay) return
    const controller = new AbortController()
    queueMicrotask(() => { void reload(controller.signal) })
    return () => controller.abort()
  }, [selectedDay, reload])

  async function run(label: string, operation: () => Promise<DailyClosingSnapshot>) {
    setLoading(true)
    setError(null)
    setNotice(null)
    try {
      setSnapshot(await operation())
      setNotice(label)
    } catch (caught: unknown) {
      setError(caught)
    } finally {
      setLoading(false)
    }
  }

  if (branchLoading) return <p role="status">Đang xác minh Branch…</p>
  if (branchError || !branch) return <OperationFeedback error={branchError ?? new Error("Không có Branch được cấp quyền.")} />

  const latest = snapshot?.latest ?? null
  return <div className="space-y-6">
    <header className="flex flex-col gap-3 lg:flex-row lg:items-end lg:justify-between">
      <div><p className="text-meta font-bold tracking-label text-brand-clay">DAILY CLOSING · {branch.name}</p><h1 className="mt-1 text-page font-bold tracking-heading">Đối soát Operating Day</h1><p className="mt-1 text-sm text-muted-foreground">Nguồn authoritative từ Payment, Refund, Cash và operational cases; lịch sử final không được sửa.</p></div>
      <div className="flex flex-wrap items-end gap-2">
        <div className="space-y-1"><Label htmlFor="operating-day">Operating Day</Label><Input id="operating-day" className="w-44" type="date" value={selectedDay} onChange={(event) => setOperatingDay(event.target.value)} /></div>
        <Button variant="outline" className="min-h-target" disabled={loading || !selectedDay} onClick={() => void reload()}><RefreshCw className={loading ? "animate-spin" : ""} />Làm mới</Button>
      </div>
    </header>
    <OperationFeedback error={error} />
    {notice && <Alert><ShieldCheck /><AlertTitle>Đã ghi nhận</AlertTitle><AlertDescription>{notice}</AlertDescription></Alert>}
    <Alert><CalendarCheck2 /><AlertTitle>Provisional và final là hai trạng thái khác nhau</AlertTitle><AlertDescription>Mỗi thao tác yêu cầu capability tương ứng trong Permission Profile tại Branch; final/correction chỉ được phát hành khi không còn blocker.</AlertDescription></Alert>
    <div className="flex flex-wrap gap-2">
      <Button disabled={loading || !selectedDay} onClick={() => void run("Provisional Daily Closing đã được lưu.", () => prepareDailyClosing(branch.id, selectedDay, { idempotencyKey: requestKey("daily-close-provisional") }))}>Tạo provisional</Button>
      <Button variant="secondary" disabled={loading || !selectedDay} onClick={() => void run("Official Daily Closing revision đã được lưu.", () => finalizeDailyClosing(branch.id, selectedDay, { idempotencyKey: requestKey("daily-close-final") }))}>Phát hành final</Button>
    </div>
    {!latest ? <Card><CardHeader><CardTitle>Chưa có revision</CardTitle><CardDescription>Chọn Operating Day rồi tạo provisional để kiểm tra blocker.</CardDescription></CardHeader></Card> : <ReportDetails report={latest} />}
    <Card>
      <CardHeader><div className="flex items-center gap-2"><History className="size-5 text-primary" /><CardTitle>Revision history</CardTitle></div><CardDescription>Correction supersede bản trước nhưng không xóa hoặc sửa history.</CardDescription></CardHeader>
      <CardContent className="space-y-2">
        {(snapshot?.history ?? []).length === 0 ? <p className="text-sm text-muted-foreground">Chưa có revision.</p> : snapshot!.history.map((report) => <div key={report.id} className="grid gap-1 rounded-lg border p-3 text-sm sm:grid-cols-[8rem_6rem_1fr]"><span className="font-semibold">Revision {report.revision}</span><span>{report.reportKind}</span><span className="break-all font-mono text-xs text-muted-foreground">{report.id}</span></div>)}
      </CardContent>
    </Card>
  </div>
}

function ReportDetails({ report }: { report: DailyClosingReport }) {
  const totals = report.totals
  return <div className="space-y-4">
    <Card>
      <CardHeader><CardTitle><h2>Revision {report.revision} · {report.reportKind}</h2></CardTitle><CardDescription>{report.timezoneName} · cutoff +{report.cutoffMinutes} phút · source cutoff {new Date(report.sourceCutoff).toLocaleString("vi-VN")}</CardDescription></CardHeader>
      <CardContent className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
        <Metric label="Gross settled" value={formatVnd(totals.grossSettledSales.amount)} />
        <Metric label="Successful Refunds" value={formatVnd(totals.successfulRefunds.amount)} />
        <Metric label="Net settled" value={formatVnd(totals.netSettledSales.amount)} />
        <Metric label="Verified bank" value={formatVnd(totals.verifiedBankReceipts.amount)} />
        <Metric label="Cash receipts" value={formatVnd(totals.cashReceipts.amount)} />
        <Metric label="Cash Refunds" value={formatVnd(totals.cashRefundPayouts.amount)} />
        <Metric label="Closing expected" value={formatVnd(totals.drawerClosingExpected.amount)} />
        <Metric label="Closing actual" value={formatVnd(totals.drawerClosingActual.amount)} />
        <Metric label="Drawer variance" value={formatVnd(totals.drawerVariance.amount)} />
        <Metric label="Top-ups (không phải revenue)" value={formatVnd(totals.cashTopUps.amount)} />
        <Metric label="Paid cancellations" value={String(totals.paidCancellations)} />
        <Metric label="Remakes / completed" value={`${totals.remakes} / ${totals.completedRemakes}`} />
      </CardContent>
    </Card>
    <Card>
      <CardHeader><CardTitle>Finalization blockers</CardTitle><CardDescription>{report.blockers.length === 0 ? "Authoritative guards không phát hiện blocker." : "Giải quyết bằng workflow gốc; không sửa report hoặc source fact."}</CardDescription></CardHeader>
      <CardContent>{report.blockers.length === 0 ? <div className="flex items-center gap-2 text-sm text-emerald-700"><ShieldCheck className="size-5" />Sẵn sàng theo nguồn tại cutoff này.</div> : <div className="space-y-2">{report.blockers.map((blocker) => <Alert key={blocker.code} variant="destructive"><TriangleAlert /><AlertTitle>{blockerLabels[blocker.code] ?? blocker.code}</AlertTitle><AlertDescription>Số lượng: {blocker.count}</AlertDescription></Alert>)}</div>}</CardContent>
    </Card>
    <Card>
      <CardHeader><CardTitle>Source evidence</CardTitle><CardDescription>Fingerprint và exact source references cho phép đối chiếu revision với facts đã lưu.</CardDescription></CardHeader>
      <CardContent className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
        <Metric label="Payment attempts" value={String(report.sourceCounts.successfulPaymentAttempts)} />
        <Metric label="Refunds" value={String(report.sourceCounts.successfulRefunds)} />
        <Metric label="Cash Sessions / movements" value={`${report.sourceCounts.cashSessions} / ${report.sourceCounts.cashMovements}`} />
        <Metric label="Cancellation cases" value={String(report.sourceCounts.cancellationCases)} />
        <Metric label="Remakes" value={String(report.sourceCounts.remakes)} />
        <div className="rounded-lg border p-3 sm:col-span-2 lg:col-span-3"><p className="text-xs text-muted-foreground">Source fingerprint</p><p className="mt-1 break-all font-mono text-xs">{report.sourceFingerprint}</p></div>
      </CardContent>
    </Card>
  </div>
}

function Metric({ label, value }: { label: string; value: string }) {
  return <div className="rounded-lg border p-3"><p className="text-xs text-muted-foreground">{label}</p><p className="mt-1 font-semibold">{value}</p></div>
}

export { DailyClosingPage }
