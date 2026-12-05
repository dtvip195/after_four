import { useCallback, useEffect, useRef, useState } from "react"
import { Banknote, Check, FileCheck2, RefreshCw, RotateCcw, ShieldCheck, X } from "lucide-react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { useAuth } from "@/features/auth/auth-context"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { CommandIntentRegistry } from "@/features/pos/lib/command-intent"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import {
  approveRefund,
  confirmCash,
  decideReconciliation,
  executeRefund,
  failRefund,
  readPaymentActivity,
  readPaymentStatus,
  readPreparationDispatch,
  recordPaymentEvidence,
  requestRefund,
} from "@/features/pos/pos-api"
import { ApiError, ApiTransportError } from "@/lib/api-client"

import type { OrderSummary, PaymentActivity, PaymentStatus, PreparationDispatch, ReconciliationCase, Refund } from "@/features/pos/types/operations"

function PaymentWorkspace({ branchId, order }: { branchId: string; order: OrderSummary }) {
  const { commandReady } = useAuth()
  const [payment, setPayment] = useState<PaymentStatus | null>(null)
  const [dispatch, setDispatch] = useState<PreparationDispatch | null>(null)
  const [activity, setActivity] = useState<PaymentActivity[]>([])
  const [loading, setLoading] = useState(false)
  const [readError, setReadError] = useState<unknown>(null)
  const [reviewUnavailable, setReviewUnavailable] = useState(false)
  const [commandError, setCommandError] = useState<unknown>(null)
  const [unknownOutcome, setUnknownOutcome] = useState(false)
  const [busy, setBusy] = useState(false)
  const [evidenceSource, setEvidenceSource] = useState<"customer-claims" | "bank-observations">("customer-claims")
  const [amount, setAmount] = useState(order.total.amount)
  const [externalReference, setExternalReference] = useState("")
  const [evidenceDigest, setEvidenceDigest] = useState("")
  const [observedAt, setObservedAt] = useState(() => localDateTimeValue(new Date()))
  const [reconciliation, setReconciliation] = useState<ReconciliationCase | null>(null)
  const [reasonCode, setReasonCode] = useState("operator_review")
  const [refund, setRefund] = useState<Refund | null>(null)
  const [refundId, setRefundId] = useState("")
  const [refundAmount, setRefundAmount] = useState(order.total.amount)
  const [failureReason, setFailureReason] = useState("manual_execution_failed")
  const intents = useRef(new CommandIntentRegistry())

  const reload = useCallback(async () => {
    setLoading(true)
    setReadError(null)
    setReviewUnavailable(false)
    try {
      const nextPayment = await readPaymentStatus(branchId, order.id)
      setPayment(nextPayment)
      const [dispatchResult, activityResult] = await Promise.allSettled([
        readPreparationDispatch(branchId, order.id),
        readPaymentActivity(branchId, order.id),
      ])
      if (dispatchResult.status === "fulfilled") setDispatch(dispatchResult.value)
      else {
        setDispatch(null)
        if (!(dispatchResult.reason instanceof ApiError && dispatchResult.reason.status === 404)) {
          setReadError(dispatchResult.reason)
        }
      }
      if (activityResult.status === "fulfilled") setActivity(activityResult.value.items)
      else {
        setActivity([])
        const forbidden = activityResult.reason instanceof ApiError && activityResult.reason.status === 403
        setReviewUnavailable(forbidden)
        if (!forbidden) setReadError(activityResult.reason)
      }
    } catch (caught: unknown) {
      setPayment(null)
      setReadError(caught)
    } finally {
      setLoading(false)
    }
  }, [branchId, order.id])

  useEffect(() => {
    queueMicrotask(() => { void reload() })
  }, [reload])

  async function command<T>(slot: string, fingerprint: string, operation: (key: string) => Promise<T>) {
    setBusy(true)
    setCommandError(null)
    setUnknownOutcome(false)
    try {
      const result = await operation(intents.current.key(slot, fingerprint))
      intents.current.resolved(slot)
      await reload()
      return result
    } catch (caught: unknown) {
      intents.current.failed(slot, caught)
      setCommandError(caught)
      setUnknownOutcome(caught instanceof ApiTransportError)
      throw caught
    } finally { setBusy(false) }
  }

  return <div className="space-y-4">
    <div className="flex flex-wrap items-center justify-between gap-2">
      <div><h2 className="text-lg font-semibold">Payment & settlement</h2><p className="text-sm text-muted-foreground">Order {order.orderNumber}</p></div>
      <Button variant="outline" className="min-h-target" disabled={loading} onClick={() => void reload()}><RefreshCw className={loading ? "animate-spin" : ""} />Làm mới authoritative</Button>
    </div>
    <OperationFeedback error={readError} />
    <OperationFeedback error={commandError} unknownOutcome={unknownOutcome} />
    {unknownOutcome && <Alert><AlertTitle>Không gửi một ý định mới</AlertTitle><AlertDescription>Thử lại đúng nút để tái sử dụng Idempotency-Key, hoặc làm mới trạng thái trước.</AlertDescription></Alert>}

    {payment && <div className="grid gap-3 sm:grid-cols-3">
      <Metric label="Trạng thái" value={payment.fundingStatus} />
      <Metric label="Đã thu" value={formatVnd(payment.amounts.successful.amount)} />
      <Metric label="Đã hoàn" value={formatVnd(payment.amounts.refunded.amount)} />
    </div>}

    {payment?.fundingStatus === "unpaid" && <Button className="min-h-target" disabled={!commandReady || busy} onClick={() => void command("cash", order.id, (key) => confirmCash(branchId, order.id, { idempotencyKey: key })).catch(() => undefined)}><Banknote />Xác nhận đủ tiền mặt</Button>}

    {dispatch && <Alert><FileCheck2 aria-hidden="true" /><AlertTitle>Preparation handoff: {dispatch.status}</AlertTitle><AlertDescription>Dispatch {dispatch.id} · tạo từ settlement thành công.</AlertDescription></Alert>}

    <div className="grid gap-4 xl:grid-cols-2">
      <Card>
        <CardHeader><CardTitle>Bằng chứng thanh toán</CardTitle><CardDescription>Ghi nhận bằng chứng, không tự coi là tiền đã thu.</CardDescription></CardHeader>
        <CardContent className="space-y-3">
          <Field label="Nguồn" id="evidence-source"><Select value={evidenceSource} onValueChange={(value) => setEvidenceSource(value as typeof evidenceSource)}><SelectTrigger id="evidence-source" className="min-h-target w-full"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="customer-claims">Khách hàng khai báo</SelectItem><SelectItem value="bank-observations">Quan sát ngân hàng</SelectItem></SelectContent></Select></Field>
          <Field label="Số tiền minor units" id="evidence-amount"><Input id="evidence-amount" inputMode="numeric" value={amount} onChange={(event) => setAmount(event.target.value)} /></Field>
          <Field label="Tham chiếu ngoài" id="external-reference"><Input id="external-reference" value={externalReference} onChange={(event) => setExternalReference(event.target.value)} /></Field>
          <Field label="Evidence digest (SHA-256 hex)" id="evidence-digest"><Input id="evidence-digest" value={evidenceDigest} onChange={(event) => setEvidenceDigest(event.target.value.trim().toLowerCase())} aria-invalid={Boolean(evidenceDigest) && !validDigest(evidenceDigest)} /></Field>
          <Field label="Thời điểm quan sát" id="observed-at"><Input id="observed-at" type="datetime-local" value={observedAt} onChange={(event) => setObservedAt(event.target.value)} /></Field>
          <Button className="min-h-target w-full" disabled={!commandReady || busy || !validAmount(amount) || !externalReference || !validDigest(evidenceDigest) || !observedAt}
            onClick={() => void command("evidence", JSON.stringify({ evidenceSource, amount, externalReference, evidenceDigest, observedAt }), (key) => recordPaymentEvidence(evidenceSource, branchId, order.id, {
              amount, currencyCode: "VND", externalReference, evidenceDigest, observedAt: new Date(observedAt).toISOString(),
            }, { idempotencyKey: key })).then(setReconciliation).catch(() => undefined)}><FileCheck2 />Ghi nhận bằng chứng</Button>
        </CardContent>
      </Card>

      <Card>
        <CardHeader><CardTitle>Reconciliation</CardTitle><CardDescription>Quyết định review chỉ khả dụng khi backend cấp quyền.</CardDescription></CardHeader>
        <CardContent className="space-y-3">
          {reconciliation ? <>
            <div className="flex items-center gap-2"><Badge>{reconciliation.status}</Badge><Badge variant="secondary">{reconciliation.classification}</Badge></div>
            <p className="text-sm">Case <span className="font-mono text-xs">{reconciliation.id}</span></p>
            <Field label="Reason code" id="reconciliation-reason"><Input id="reconciliation-reason" value={reasonCode} onChange={(event) => setReasonCode(event.target.value)} /></Field>
            <div className="flex flex-wrap gap-2">
              <Button disabled={!commandReady || busy || reconciliation.status !== "open"} onClick={() => void command("reconcile-approve", reconciliation.id, (key) => decideReconciliation("approvals", branchId, order.id, reconciliation.id, null, { idempotencyKey: key })).then(setReconciliation).catch(() => undefined)}><ShieldCheck />Phê duyệt</Button>
              <Button variant="destructive" disabled={!commandReady || busy || reconciliation.status !== "open" || !reasonCode} onClick={() => void command("reconcile-reject", `${reconciliation.id}:${reasonCode}`, (key) => decideReconciliation("rejections", branchId, order.id, reconciliation.id, reasonCode, { idempotencyKey: key })).then(setReconciliation).catch(() => undefined)}><X />Từ chối</Button>
              <Button variant="outline" disabled={!commandReady || busy || reconciliation.status === "open" || !reasonCode} onClick={() => void command("reconcile-reopen", `${reconciliation.id}:${reasonCode}`, (key) => decideReconciliation("reopenings", branchId, order.id, reconciliation.id, reasonCode, { idempotencyKey: key })).then(setReconciliation).catch(() => undefined)}><RotateCcw />Mở lại</Button>
            </div>
          </> : <p className="text-sm text-muted-foreground">Ghi nhận bằng chứng trong phiên này để thao tác Case. API hiện không có endpoint đọc chi tiết Case sau reload.</p>}
        </CardContent>
      </Card>
    </div>

    <Card>
      <CardHeader><CardTitle>Refund</CardTitle><CardDescription>Request → approval → execution; mọi bước đều do backend phân quyền và ghi audit.</CardDescription></CardHeader>
      <CardContent className="grid gap-3 lg:grid-cols-2">
        <div className="space-y-3">
          <Field label="Số tiền hoàn minor units" id="refund-amount"><Input id="refund-amount" inputMode="numeric" value={refundAmount} onChange={(event) => setRefundAmount(event.target.value)} /></Field>
          <Button className="min-h-target" disabled={!commandReady || busy || !validAmount(refundAmount)} onClick={() => void command("refund-request", `${order.id}:${refundAmount}`, (key) => requestRefund(branchId, order.id, refundAmount, { idempotencyKey: key })).then((next) => { setRefund(next); setRefundId(next.id) }).catch(() => undefined)}>Yêu cầu hoàn tiền</Button>
        </div>
        <div className="space-y-3">
          <Field label="Refund ID" id="refund-id"><Input id="refund-id" value={refundId} onChange={(event) => setRefundId(event.target.value)} placeholder="Từ activity hoặc request hiện tại" /></Field>
          <Field label="Execution failure code" id="refund-failure"><Input id="refund-failure" value={failureReason} onChange={(event) => setFailureReason(event.target.value)} /></Field>
          <div className="flex flex-wrap gap-2">
            <Button variant="outline" disabled={!commandReady || busy || !refundId} onClick={() => void command("refund-approve", refundId, (key) => approveRefund(branchId, order.id, refundId, { idempotencyKey: key })).then(setRefund).catch(() => undefined)}><Check />Phê duyệt</Button>
            <Button disabled={!commandReady || busy || !refundId || !validExecutionEvidence(refund, evidenceDigest, externalReference)} onClick={() => void command("refund-execute", `${refundId}:${evidenceDigest}:${externalReference}`, (key) => executeRefund(branchId, order.id, refundId, { evidenceDigest: evidenceDigest || undefined, externalReference: externalReference || undefined }, { idempotencyKey: key })).then(setRefund).catch(() => undefined)}>Thực thi</Button>
            <Button variant="destructive" disabled={!commandReady || busy || !refundId || !failureReason} onClick={() => void command("refund-fail", `${refundId}:${failureReason}`, (key) => failRefund(branchId, order.id, refundId, failureReason, { idempotencyKey: key })).then(setRefund).catch(() => undefined)}>Ghi nhận thất bại</Button>
          </div>
          {refund && <p className="text-sm">Refund <span className="font-mono text-xs">{refund.id}</span> · <strong>{refund.status}</strong> · {refund.method}</p>}
        </div>
      </CardContent>
    </Card>

    <Card>
      <CardHeader><CardTitle>Hoạt động tài chính đã che dữ liệu</CardTitle><CardDescription>Không hiển thị evidence digest hoặc external reference.</CardDescription></CardHeader>
      <CardContent>
        {reviewUnavailable ? <p className="text-sm text-muted-foreground">Backend không cấp quyền đọc review activity cho phiên này.</p> : activity.length === 0 ? <p className="text-sm text-muted-foreground">Chưa có hoạt động có thể đọc.</p> : <ol className="divide-y">
          {activity.map((item) => <li key={`${item.type}:${item.id}`} className="grid gap-1 py-3 sm:grid-cols-[1fr_auto]">
            <div><p className="font-medium">{item.type}</p><p className="text-xs text-muted-foreground">{item.status ?? "—"} · {item.method ?? "—"} · related {item.relatedId ?? "—"}</p></div>
            <div className="text-left text-xs text-muted-foreground sm:text-right">{item.amount ? formatVnd(item.amount.amount) : ""}<br />{formatDateTime(item.occurredAt)}</div>
          </li>)}
        </ol>}
      </CardContent>
    </Card>
  </div>
}

function Field({ label, id, children }: { label: string; id: string; children: React.ReactNode }) { return <div className="space-y-1.5"><Label htmlFor={id}>{label}</Label>{children}</div> }
function Metric({ label, value }: { label: string; value: string }) { return <Card size="sm"><CardContent><p className="text-xs text-muted-foreground">{label}</p><p className="mt-1 font-semibold">{value}</p></CardContent></Card> }
function validAmount(value: string) { return /^[1-9]\d*$/.test(value) }
function validDigest(value: string) { return /^[a-f0-9]{64}$/.test(value) }
function validExecutionEvidence(refund: Refund | null, digest: string, reference: string) {
  if (!refund) return false
  if (refund.method === "cash_manual") return validDigest(digest)
  if (refund.method === "bank_transfer_manual") return validDigest(digest) && reference.trim().length > 0
  return true
}
function localDateTimeValue(date: Date) { const offset = date.getTimezoneOffset() * 60_000; return new Date(date.getTime() - offset).toISOString().slice(0, 16) }
function formatDateTime(value: string) { return new Intl.DateTimeFormat("vi-VN", { dateStyle: "short", timeStyle: "short" }).format(new Date(value)) }

export { PaymentWorkspace }
