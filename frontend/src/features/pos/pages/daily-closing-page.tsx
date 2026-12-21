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
import { useBranchResponseGuard } from "@/features/pos/hooks/use-branch-response-guard"

import type { DailyClosingReport, DailyClosingSnapshot } from "@/features/pos/types/daily-closing"

const blockerLabels: Record<string, string> = {
  cash_session_open: "Ca tiền mặt chưa đóng",
  cash_discrepancy_open: "Chênh lệch tiền mặt chưa có quyết định xử lý",
  cash_handover_open: "Bàn giao tiền mặt đang chờ",
  payment_outcome_unknown: "Kết quả thanh toán chưa xác định",
  reconciliation_open: "Hồ sơ đối soát chưa xử lý",
  refund_outstanding: "Hoàn tiền chưa hoàn tất",
  cancellation_open: "Hồ sơ hủy chưa đóng",
  remake_open: "Làm lại món chưa hoàn tất",
  cash_receipt_ledger_mismatch: "Biên nhận tiền mặt chưa khớp sổ cái tiền mặt",
  cash_refund_ledger_mismatch: "Hoàn tiền mặt chưa khớp sổ cái tiền mặt",
  operating_day_incomplete: "Ngày vận hành chưa kết thúc",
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
  const guardBranchResponse = useBranchResponseGuard()
  const selectedDay = operatingDay || (branch ? dateInTimezone(branch.timezone_name, -1) : "")

  const reload = useCallback(async (signal?: AbortSignal) => {
    if (!branch || !selectedDay) return
    setLoading(true)
    setError(null)
    try {
      const nextSnapshot = await guardBranchResponse(
        () => readDailyClosing(branch.id, selectedDay, signal)
      )
      if (!signal?.aborted) setSnapshot(nextSnapshot)
    } catch (caught: unknown) {
      if (!(caught instanceof DOMException && caught.name === "AbortError")) setError(caught)
    } finally {
      if (!signal?.aborted) setLoading(false)
    }
  }, [branch, guardBranchResponse, selectedDay])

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
      setSnapshot(await guardBranchResponse(operation))
      setNotice(label)
    } catch (caught: unknown) {
      setError(caught)
    } finally {
      setLoading(false)
    }
  }

  if (branchLoading) return <p role="status">Đang xác minh Chi nhánh…</p>
  if (branchError || !branch) return <OperationFeedback error={branchError ?? new Error("Không có chi nhánh được cấp quyền.")} />

  const latest = snapshot?.latest ?? null
  return <div className="space-y-6">
    <header className="flex flex-col gap-3 lg:flex-row lg:items-end lg:justify-between">
      <div><p className="text-meta font-bold tracking-label text-brand-clay">CHỐT NGÀY · {branch.name}</p><h1 className="mt-1 text-page font-bold tracking-heading">Đối soát ngày vận hành</h1><p className="mt-1 text-sm text-muted-foreground">Nguồn chính thức từ thanh toán, hoàn tiền, tiền mặt và hồ sơ vận hành; lịch sử cuối cùng không được sửa.</p></div>
      <div className="flex flex-wrap items-end gap-2">
        <div className="space-y-1"><Label htmlFor="operating-day">Ngày vận hành</Label><Input id="operating-day" className="w-44" type="date" value={selectedDay} onChange={(event) => setOperatingDay(event.target.value)} /></div>
        <Button variant="outline" className="min-h-target" disabled={loading || !selectedDay} onClick={() => void reload()}><RefreshCw className={loading ? "animate-spin" : ""} />Làm mới</Button>
      </div>
    </header>
    <OperationFeedback error={error} />
    {notice && <Alert><ShieldCheck /><AlertTitle>Đã ghi nhận</AlertTitle><AlertDescription>{notice}</AlertDescription></Alert>}
    <Alert><CalendarCheck2 /><AlertTitle>Bản tạm và bản chính thức là hai trạng thái khác nhau</AlertTitle><AlertDescription>Mỗi thao tác yêu cầu quyền tương ứng trong Hồ sơ quyền tại chi nhánh; bản chính thức hoặc bản điều chỉnh chỉ được phát hành khi không còn yếu tố chặn.</AlertDescription></Alert>
    <div className="flex flex-wrap gap-2">
      <Button disabled={loading || !selectedDay} onClick={() => void run("Bản chốt ngày tạm đã được lưu.", () => prepareDailyClosing(branch.id, selectedDay, { idempotencyKey: requestKey("daily-close-provisional") }))}>Tạo bản tạm</Button>
      <Button variant="secondary" disabled={loading || !selectedDay} onClick={() => void run("Phiên bản chốt ngày chính thức đã được lưu.", () => finalizeDailyClosing(branch.id, selectedDay, { idempotencyKey: requestKey("daily-close-final") }))}>Phát hành bản chính thức</Button>
    </div>
    {!latest ? <Card><CardHeader><CardTitle>Chưa có phiên bản</CardTitle><CardDescription>Chọn Ngày Vận hành rồi tạo bản tạm để kiểm tra yếu tố chặn.</CardDescription></CardHeader></Card> : <ReportDetails report={latest} />}
    <Card>
      <CardHeader><div className="flex items-center gap-2"><History className="size-5 text-primary" /><CardTitle>Lịch sử phiên bản</CardTitle></div><CardDescription>Bản điều chỉnh thay thế bản trước nhưng không xóa hoặc sửa lịch sử.</CardDescription></CardHeader>
      <CardContent className="space-y-2">
        {(snapshot?.history ?? []).length === 0 ? <p className="text-sm text-muted-foreground">Chưa có phiên bản.</p> : snapshot!.history.map((report) => <div key={report.id} className="grid gap-1 rounded-lg border p-3 text-sm sm:grid-cols-[8rem_6rem_1fr]"><span className="font-semibold">Phiên bản {report.revision}</span><span>{reportKindLabel(report.reportKind)}</span><span className="text-xs text-muted-foreground">Đã lưu trong phạm vi Chi nhánh</span></div>)}
      </CardContent>
    </Card>
  </div>
}

function ReportDetails({ report }: { report: DailyClosingReport }) {
  const totals = report.totals
  return <div className="space-y-4">
    <Card>
      <CardHeader><CardTitle><h2>Phiên bản {report.revision} · {reportKindLabel(report.reportKind)}</h2></CardTitle><CardDescription>{report.timezoneName} · thời điểm chốt +{report.cutoffMinutes} phút · dữ liệu nguồn chốt lúc {new Date(report.sourceCutoff).toLocaleString("vi-VN")}</CardDescription></CardHeader>
      <CardContent className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
        <Metric label="Tổng doanh thu đã quyết toán" value={formatVnd(totals.grossSettledSales.amount)} />
        <Metric label="Hoàn tiền thành công" value={formatVnd(totals.successfulRefunds.amount)} />
        <Metric label="Doanh thu thuần đã quyết toán" value={formatVnd(totals.netSettledSales.amount)} />
        <Metric label="Ngân hàng đã xác minh" value={formatVnd(totals.verifiedBankReceipts.amount)} />
        <Metric label="Biên nhận tiền mặt" value={formatVnd(totals.cashReceipts.amount)} />
        <Metric label="Hoàn tiền mặt" value={formatVnd(totals.cashRefundPayouts.amount)} />
        <Metric label="Số dư đóng ca dự kiến" value={formatVnd(totals.drawerClosingExpected.amount)} />
        <Metric label="Số dư đóng ca thực tế" value={formatVnd(totals.drawerClosingActual.amount)} />
        <Metric label="Chênh lệch ngăn kéo" value={formatVnd(totals.drawerVariance.amount)} />
        <Metric label="Nạp thêm (không phải doanh thu)" value={formatVnd(totals.cashTopUps.amount)} />
        <Metric label="Đơn hủy đã thanh toán" value={String(totals.paidCancellations)} />
        <Metric label="Món làm lại / đã hoàn tất" value={`${totals.remakes} / ${totals.completedRemakes}`} />
      </CardContent>
    </Card>
    <Card>
      <CardHeader><CardTitle>Yếu tố chặn hoàn tất</CardTitle><CardDescription>{report.blockers.length === 0 ? "Kiểm soát chính thức không phát hiện yếu tố chặn." : "Giải quyết bằng quy trình gốc; không sửa báo cáo hoặc dữ kiện nguồn."}</CardDescription></CardHeader>
      <CardContent>{report.blockers.length === 0 ? <div className="flex items-center gap-2 text-sm text-emerald-700"><ShieldCheck className="size-5" />Sẵn sàng theo nguồn tại thời điểm chốt này.</div> : <div className="space-y-2">{report.blockers.map((blocker) => <Alert key={blocker.code} variant="destructive"><TriangleAlert /><AlertTitle>{blockerLabels[blocker.code] ?? "Yếu tố chặn không xác định"}</AlertTitle><AlertDescription>Số lượng: {blocker.count}</AlertDescription></Alert>)}</div>}</CardContent>
    </Card>
    <Card>
      <CardHeader><CardTitle>Bằng chứng nguồn</CardTitle><CardDescription>Dấu vân tay và tham chiếu nguồn chính xác cho phép đối chiếu phiên bản với dữ kiện đã lưu.</CardDescription></CardHeader>
      <CardContent className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
        <Metric label="Lần thử thanh toán" value={String(report.sourceCounts.successfulPaymentAttempts)} />
        <Metric label="Hoàn tiền" value={String(report.sourceCounts.successfulRefunds)} />
        <Metric label="Ca tiền mặt / biến động" value={`${report.sourceCounts.cashSessions} / ${report.sourceCounts.cashMovements}`} />
        <Metric label="Hồ sơ hủy" value={String(report.sourceCounts.cancellationCases)} />
        <Metric label="Món làm lại" value={String(report.sourceCounts.remakes)} />
        <div className="rounded-lg border p-3 sm:col-span-2 lg:col-span-3"><p className="text-xs text-muted-foreground">Dấu vân tay nguồn</p><p className="mt-1 text-xs text-muted-foreground">Được bảo vệ để đối chiếu nội bộ trong phạm vi Chi nhánh.</p></div>
      </CardContent>
    </Card>
  </div>
}

function Metric({ label, value }: { label: string; value: string }) {
  return <div className="rounded-lg border p-3"><p className="text-xs text-muted-foreground">{label}</p><p className="mt-1 font-semibold">{value}</p></div>
}

function reportKindLabel(value: string) {
  return ({ provisional: "Bản tạm", final: "Bản chính thức", correction: "Bản điều chỉnh" } as Record<string, string>)[value] ?? "Loại báo cáo không xác định"
}

export { DailyClosingPage }
