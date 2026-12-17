import { useCallback, useEffect, useState } from "react"
import { RotateCcw, ShieldAlert } from "lucide-react"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Textarea } from "@/components/ui/textarea"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import { operationalStatusLabel } from "@/lib/operational-status"
import {
  cancellationTransition,
  readCancellation,
  readRemakes,
  remakeTransition,
  requestCancellation,
  requestRemake,
} from "@/features/pos/operational-recovery-api"
import { useFormValidation } from "@/hooks/use-form-validation"
import { useBranchResponseGuard } from "@/features/pos/hooks/use-branch-response-guard"

import type { OrderSummary } from "@/features/pos/types/operations"
import type { CancellationEligibilityBlocker, OrderCancellationCase, PreparationRemake } from "@/features/pos/types/operational-recovery"
import type { FieldErrors } from "@/components/ui/form-validation"

type RecoveryField = "reason" | "itemId"

function key(name: string) { return `${name}:${crypto.randomUUID()}` }

const cancellationBlockerMessages: Record<CancellationEligibilityBlocker, string> = {
  refund_required: "Đơn có khoản thanh toán cần hoàn tiền hoặc đối soát trước khi hủy.",
  financial_outcome_unknown: "Kết quả thanh toán chưa rõ; cần đối soát trước khi hủy.",
  preparation_recovery_required: "Đơn đã chuyển sang pha chế; cần quy trình khôi phục thay vì hủy trực tiếp.",
  order_not_cancellable: "Đơn ở trạng thái hiện tại không thể hủy trực tiếp.",
}

function formatDateTime(value: string) {
  return new Intl.DateTimeFormat("vi-VN", { dateStyle: "short", timeStyle: "short" }).format(new Date(value))
}

function shortActor(value: string) { return value.slice(0, 8) }

function OperationalRecoveryCard({ branchId, order }: { branchId: string; order: OrderSummary }) {
  const [operationalCase, setOperationalCase] = useState<OrderCancellationCase | null>(null)
  const [cancellationEligibility, setCancellationEligibility] = useState<{
    cancellable: boolean
    blocker: CancellationEligibilityBlocker | null
  }>({ cancellable: false, blocker: "order_not_cancellable" })
  const [remakes, setRemakes] = useState<PreparationRemake[]>([])
  const [reason, setReason] = useState("")
  const [itemId, setItemId] = useState("")
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<unknown>(null)
  const fieldIds: Record<RecoveryField, string> = { reason: `cancel-reason-${order.id}`, itemId: `remake-item-${order.id}` }
  const validation = useFormValidation<RecoveryField>()
  const guardBranchResponse = useBranchResponseGuard()
  const reload = useCallback(async () => {
    setBusy(true); setError(null)
    try {
      const current = await guardBranchResponse(() => readCancellation(branchId, order.id))
      setOperationalCase(current.cancellationCase)
      setCancellationEligibility(current.eligibility)
      setRemakes(current.cancellationCase?.status === "executed"
        ? await guardBranchResponse(() => readRemakes(branchId, order.id, current.cancellationCase!.id))
        : [])
    } catch (caught: unknown) { setError(caught) } finally { setBusy(false) }
  }, [branchId, guardBranchResponse, order.id])

  useEffect(() => { queueMicrotask(() => { void reload() }) }, [reload])

  async function command(operation: () => Promise<OrderCancellationCase>) {
    setBusy(true); setError(null)
    try { setOperationalCase(await guardBranchResponse(operation)) } catch (caught: unknown) { setError(caught) } finally { setBusy(false) }
  }

  async function remakeCommand(operation: () => Promise<PreparationRemake>) {
    setBusy(true); setError(null)
    try {
      const result = await guardBranchResponse(operation)
      setRemakes((current) => [...current.filter((item) => item.id !== result.id), result])
    } catch (caught: unknown) { setError(caught) } finally { setBusy(false) }
  }

  function requestCancellationCase() {
    const errors: FieldErrors<RecoveryField> = {}
    if (!reason.trim()) errors.reason = messages.common.errors.reason_required
    if (validation.applyFieldErrors(errors)) void command(() => requestCancellation(branchId, order.id, reason.trim(), { idempotencyKey: key("cancel-request") }))
  }

  function requestCourtesyRemake() {
    const errors: FieldErrors<RecoveryField> = {}
    if (!reason.trim()) errors.reason = messages.common.errors.reason_required
    if (!itemId.trim()) errors.itemId = messages.preparation.errors.remake_item_required
    if (validation.applyFieldErrors(errors) && operationalCase) void remakeCommand(() => requestRemake(branchId, order.id, operationalCase.id, itemId.trim(), reason.trim(), { idempotencyKey: key("remake-request") }))
  }

  return <Card data-testid="operational-recovery-card">
    <CardHeader><CardTitle>Hủy và khôi phục dịch vụ</CardTitle><CardDescription>Việc hủy không tự xác nhận hoàn tiền; làm lại không tạo thêm khoản thu khách hàng.</CardDescription></CardHeader>
    <CardContent className="space-y-4">
      <OperationFeedback error={error} />
      {Object.keys(validation.fieldErrors).length > 0 && <FormValidationSummary errors={validation.fieldErrors} fieldIds={fieldIds} />}
      {operationalCase ? <div className="grid gap-2 text-sm sm:grid-cols-2">
        <p>Trạng thái: <strong>{operationalStatusLabel(operationalCase.status)}</strong></p><p>Thanh toán: <strong>{operationalStatusLabel(operationalCase.paymentStateSnapshot)}</strong></p>
        <p>Pha chế: <strong>{operationalStatusLabel(operationalCase.preparationStateSnapshot)}</strong></p><p>Nghĩa vụ hoàn tiền: <strong>{formatVnd(operationalCase.refundRequired.amount)}</strong></p>
        <p className="sm:col-span-2">Lý do hủy: <strong>{operationalCase.reason}</strong></p>
        <p>Người yêu cầu: <strong className="font-mono">{shortActor(operationalCase.requestedByActorId)}</strong></p><p>Thời điểm yêu cầu: <strong>{formatDateTime(operationalCase.requestedAt)}</strong></p>
        <p>Trạng thái đơn trước khi hủy: <strong>{operationalStatusLabel(operationalCase.orderStatusSnapshot)}</strong></p>
        {operationalCase.executedByActorId && <p>Người thực hiện: <strong className="font-mono">{shortActor(operationalCase.executedByActorId)}</strong></p>}
        {operationalCase.executedAt && <p>Thời điểm hủy: <strong>{formatDateTime(operationalCase.executedAt)}</strong></p>}
      </div> : <Alert><ShieldAlert /><AlertTitle>Không có hồ sơ hủy</AlertTitle><AlertDescription>Việc hủy cần lý do và được máy chủ phân loại theo dữ kiện thanh toán và pha chế.</AlertDescription></Alert>}
      {operationalCase?.status === "awaiting_approval" && <Alert variant="destructive"><ShieldAlert /><AlertTitle>Hồ sơ cũ đang chờ xử lý</AlertTitle><AlertDescription>Không thể phê duyệt hủy trực tiếp tại POS. Hãy xử lý đầy đủ hoàn tiền, đối soát hoặc khôi phục pha chế theo dữ kiện hiện tại.</AlertDescription></Alert>}
      <div className="space-y-1.5"><Label htmlFor={fieldIds.reason}>Lý do vận hành</Label><Textarea id={fieldIds.reason} value={reason} onChange={(event) => { setReason(event.target.value); validation.clearFieldError("reason") }} aria-invalid={Boolean(validation.fieldErrors.reason)} aria-describedby={validation.fieldErrors.reason ? `${fieldIds.reason}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.reason}-error`} error={validation.fieldErrors.reason} /></div>
      <div className="flex flex-wrap gap-2">
        {!operationalCase && cancellationEligibility.cancellable && <Button disabled={busy} onClick={requestCancellationCase}>Hủy đơn</Button>}
        {!operationalCase && !cancellationEligibility.cancellable && <p className="text-sm text-muted-foreground">{cancellationEligibility.blocker ? cancellationBlockerMessages[cancellationEligibility.blocker] : "Máy chủ chưa xác nhận đơn đủ điều kiện hủy."}</p>}
        {operationalCase?.status === "executed" && <Button variant="secondary" disabled={busy} onClick={() => void command(() => cancellationTransition(branchId, order.id, operationalCase.id, "closures", { idempotencyKey: key("case-close") }))}>Đóng hồ sơ đã giải quyết</Button>}
        <Button variant="outline" disabled={busy} onClick={() => void reload()}>Tải lại trạng thái</Button>
      </div>
      {operationalCase?.status === "executed" && <div className="space-y-3 border-t pt-4">
        <div><h3 className="font-semibold">Làm lại hỗ trợ khách</h3><p className="text-xs text-muted-foreground">Chỉ áp dụng cho món đã bắt đầu hoặc hoàn tất; bắt buộc có quyền phê duyệt riêng.</p></div>
        <div className="space-y-1.5"><Label htmlFor={fieldIds.itemId}>UUID món pha chế ban đầu</Label><Input id={fieldIds.itemId} value={itemId} onChange={(event) => { setItemId(event.target.value); validation.clearFieldError("itemId") }} aria-invalid={Boolean(validation.fieldErrors.itemId)} aria-describedby={validation.fieldErrors.itemId ? `${fieldIds.itemId}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.itemId}-error`} error={validation.fieldErrors.itemId} /></div>
        <Button disabled={busy} onClick={requestCourtesyRemake}><RotateCcw />Yêu cầu làm lại</Button>
        <div className="space-y-2">{remakes.map((remake) => <div key={remake.id} className="rounded-lg border p-3 text-sm"><div className="flex flex-wrap items-center justify-between gap-2"><span className="font-mono text-xs">{remake.id}</span><strong>{operationalStatusLabel(remake.status)}</strong></div><p className="mt-1">{remake.reason}</p><div className="mt-2 flex flex-wrap gap-2">{remake.status === "requested" && <Button size="sm" disabled={busy} onClick={() => void remakeCommand(() => remakeTransition(branchId, order.id, operationalCase.id, remake.id, "approvals", { idempotencyKey: key("remake-approve") }))}>Phê duyệt làm lại</Button>}{remake.status === "approved" && <Button size="sm" disabled={busy} onClick={() => void remakeCommand(() => remakeTransition(branchId, order.id, operationalCase.id, remake.id, "queues", { idempotencyKey: key("remake-queue") }))}>Xếp hàng món thay thế</Button>}{remake.status === "queued" && <Button size="sm" disabled={busy} onClick={() => void remakeCommand(() => remakeTransition(branchId, order.id, operationalCase.id, remake.id, "completions", { idempotencyKey: key("remake-complete") }))}>Hoàn tất món làm lại</Button>}</div></div>)}</div>
      </div>}
    </CardContent>
  </Card>
}

export { OperationalRecoveryCard }
