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
import {
  cancellationTransition,
  readCancellation,
  readRemakes,
  remakeTransition,
  requestCancellation,
  requestRemake,
} from "@/features/pos/operational-recovery-api"
import { useFormValidation } from "@/hooks/use-form-validation"

import type { OrderSummary } from "@/features/pos/types/operations"
import type { OrderCancellationCase, PreparationRemake } from "@/features/pos/types/operational-recovery"
import type { FieldErrors } from "@/components/ui/form-validation"

type RecoveryField = "reason" | "itemId"

function key(name: string) { return `${name}:${crypto.randomUUID()}` }

function OperationalRecoveryCard({ branchId, order }: { branchId: string; order: OrderSummary }) {
  const [operationalCase, setOperationalCase] = useState<OrderCancellationCase | null>(null)
  const [remakes, setRemakes] = useState<PreparationRemake[]>([])
  const [reason, setReason] = useState("")
  const [itemId, setItemId] = useState("")
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<unknown>(null)
  const fieldIds: Record<RecoveryField, string> = { reason: `cancel-reason-${order.id}`, itemId: `remake-item-${order.id}` }
  const validation = useFormValidation<RecoveryField>()

  const reload = useCallback(async () => {
    setBusy(true); setError(null)
    try {
      const current = await readCancellation(branchId, order.id)
      setOperationalCase(current)
      setRemakes(current?.status === "executed" ? await readRemakes(branchId, order.id, current.id) : [])
    } catch (caught: unknown) { setError(caught) } finally { setBusy(false) }
  }, [branchId, order.id])

  useEffect(() => { queueMicrotask(() => { void reload() }) }, [reload])

  async function command(operation: () => Promise<OrderCancellationCase>) {
    setBusy(true); setError(null)
    try { setOperationalCase(await operation()) } catch (caught: unknown) { setError(caught) } finally { setBusy(false) }
  }

  async function remakeCommand(operation: () => Promise<PreparationRemake>) {
    setBusy(true); setError(null)
    try {
      const result = await operation()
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
    <CardHeader><CardTitle>Cancellation & service recovery</CardTitle><CardDescription>Cancellation không tự xác nhận Refund; remake không tạo thêm customer charge.</CardDescription></CardHeader>
    <CardContent className="space-y-4">
      <OperationFeedback error={error} />
      {Object.keys(validation.fieldErrors).length > 0 && <FormValidationSummary errors={validation.fieldErrors} fieldIds={fieldIds} />}
      {operationalCase ? <div className="grid gap-2 text-sm sm:grid-cols-2">
        <p>Status: <strong>{operationalCase.status}</strong></p><p>Payment: <strong>{operationalCase.paymentStateSnapshot}</strong></p>
        <p>Preparation: <strong>{operationalCase.preparationStateSnapshot}</strong></p><p>Refund obligation: <strong>{formatVnd(operationalCase.refundRequired.amount)}</strong></p>
      </div> : <Alert><ShieldAlert /><AlertTitle>Không có cancellation case</AlertTitle><AlertDescription>Cancellation cần reason và được backend phân loại theo Payment/Preparation facts.</AlertDescription></Alert>}
      <div className="space-y-1.5"><Label htmlFor={fieldIds.reason}>Operational reason</Label><Textarea id={fieldIds.reason} value={reason} onChange={(event) => { setReason(event.target.value); validation.clearFieldError("reason") }} aria-invalid={Boolean(validation.fieldErrors.reason)} aria-describedby={validation.fieldErrors.reason ? `${fieldIds.reason}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.reason}-error`} error={validation.fieldErrors.reason} /></div>
      <div className="flex flex-wrap gap-2">
        {!operationalCase && <Button disabled={busy} onClick={requestCancellationCase}>Request cancellation</Button>}
        {operationalCase?.status === "awaiting_approval" && <Button disabled={busy} onClick={() => void command(() => cancellationTransition(branchId, order.id, operationalCase.id, "approvals", { idempotencyKey: key("cancel-approve") }))}>Approve cancellation</Button>}
        {operationalCase?.status === "executed" && <Button variant="secondary" disabled={busy} onClick={() => void command(() => cancellationTransition(branchId, order.id, operationalCase.id, "closures", { idempotencyKey: key("case-close") }))}>Close resolved case</Button>}
        <Button variant="outline" disabled={busy} onClick={() => void reload()}>Reload state</Button>
      </div>
      {operationalCase?.status === "executed" && <div className="space-y-3 border-t pt-4">
        <div><h3 className="font-semibold">Courtesy remake</h3><p className="text-xs text-muted-foreground">Chỉ item đã start/completed; capability phê duyệt riêng là bắt buộc.</p></div>
        <div className="space-y-1.5"><Label htmlFor={fieldIds.itemId}>Original Preparation Item UUID</Label><Input id={fieldIds.itemId} value={itemId} onChange={(event) => { setItemId(event.target.value); validation.clearFieldError("itemId") }} aria-invalid={Boolean(validation.fieldErrors.itemId)} aria-describedby={validation.fieldErrors.itemId ? `${fieldIds.itemId}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.itemId}-error`} error={validation.fieldErrors.itemId} /></div>
        <Button disabled={busy} onClick={requestCourtesyRemake}><RotateCcw />Request remake</Button>
        <div className="space-y-2">{remakes.map((remake) => <div key={remake.id} className="rounded-lg border p-3 text-sm"><div className="flex flex-wrap items-center justify-between gap-2"><span className="font-mono text-xs">{remake.id}</span><strong>{remake.status}</strong></div><p className="mt-1">{remake.reason}</p><div className="mt-2 flex flex-wrap gap-2">{remake.status === "requested" && <Button size="sm" disabled={busy} onClick={() => void remakeCommand(() => remakeTransition(branchId, order.id, operationalCase.id, remake.id, "approvals", { idempotencyKey: key("remake-approve") }))}>Approve remake</Button>}{remake.status === "approved" && <Button size="sm" disabled={busy} onClick={() => void remakeCommand(() => remakeTransition(branchId, order.id, operationalCase.id, remake.id, "queues", { idempotencyKey: key("remake-queue") }))}>Queue replacement</Button>}{remake.status === "queued" && <Button size="sm" disabled={busy} onClick={() => void remakeCommand(() => remakeTransition(branchId, order.id, operationalCase.id, remake.id, "completions", { idempotencyKey: key("remake-complete") }))}>Complete remake</Button>}</div></div>)}</div>
      </div>}
    </CardContent>
  </Card>
}

export { OperationalRecoveryCard }
