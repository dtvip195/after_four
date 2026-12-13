import { useCallback, useEffect, useState } from "react"
import { RotateCcw, ShieldAlert } from "lucide-react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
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

import type { OrderSummary } from "@/features/pos/types/operations"
import type { OrderCancellationCase, PreparationRemake } from "@/features/pos/types/operational-recovery"

function key(name: string) { return `${name}:${crypto.randomUUID()}` }

function OperationalRecoveryCard({ branchId, order }: { branchId: string; order: OrderSummary }) {
  const [operationalCase, setOperationalCase] = useState<OrderCancellationCase | null>(null)
  const [remakes, setRemakes] = useState<PreparationRemake[]>([])
  const [reason, setReason] = useState("")
  const [itemId, setItemId] = useState("")
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<unknown>(null)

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

  return <Card data-testid="operational-recovery-card">
    <CardHeader><CardTitle>Cancellation & service recovery</CardTitle><CardDescription>Cancellation không tự xác nhận Refund; remake không tạo thêm customer charge.</CardDescription></CardHeader>
    <CardContent className="space-y-4">
      <OperationFeedback error={error} />
      {operationalCase ? <div className="grid gap-2 text-sm sm:grid-cols-2">
        <p>Status: <strong>{operationalCase.status}</strong></p><p>Payment: <strong>{operationalCase.paymentStateSnapshot}</strong></p>
        <p>Preparation: <strong>{operationalCase.preparationStateSnapshot}</strong></p><p>Refund obligation: <strong>{formatVnd(operationalCase.refundRequired.amount)}</strong></p>
      </div> : <Alert><ShieldAlert /><AlertTitle>Không có cancellation case</AlertTitle><AlertDescription>Cancellation cần reason và được backend phân loại theo Payment/Preparation facts.</AlertDescription></Alert>}
      <div className="space-y-1.5"><Label htmlFor={`cancel-reason-${order.id}`}>Operational reason</Label><Textarea id={`cancel-reason-${order.id}`} value={reason} onChange={(event) => setReason(event.target.value)} /></div>
      <div className="flex flex-wrap gap-2">
        {!operationalCase && <Button disabled={busy || !reason.trim()} onClick={() => void command(() => requestCancellation(branchId, order.id, reason.trim(), { idempotencyKey: key("cancel-request") }))}>Request cancellation</Button>}
        {operationalCase?.status === "awaiting_owner" && <Button disabled={busy} onClick={() => void command(() => cancellationTransition(branchId, order.id, operationalCase.id, "approvals", { idempotencyKey: key("cancel-approve") }))}>Owner approve</Button>}
        {operationalCase?.status === "executed" && <Button variant="secondary" disabled={busy} onClick={() => void command(() => cancellationTransition(branchId, order.id, operationalCase.id, "closures", { idempotencyKey: key("case-close") }))}>Close resolved case</Button>}
        <Button variant="outline" disabled={busy} onClick={() => void reload()}>Reload state</Button>
      </div>
      {operationalCase?.status === "executed" && <div className="space-y-3 border-t pt-4">
        <div><h3 className="font-semibold">Courtesy remake</h3><p className="text-xs text-muted-foreground">Chỉ item đã start/completed; Owner approval bắt buộc.</p></div>
        <div className="space-y-1.5"><Label htmlFor={`remake-item-${order.id}`}>Original Preparation Item UUID</Label><Input id={`remake-item-${order.id}`} value={itemId} onChange={(event) => setItemId(event.target.value)} /></div>
        <Button disabled={busy || !itemId || !reason.trim()} onClick={() => void remakeCommand(() => requestRemake(branchId, order.id, operationalCase.id, itemId, reason.trim(), { idempotencyKey: key("remake-request") }))}><RotateCcw />Request remake</Button>
        <div className="space-y-2">{remakes.map((remake) => <div key={remake.id} className="rounded-lg border p-3 text-sm"><div className="flex flex-wrap items-center justify-between gap-2"><span className="font-mono text-xs">{remake.id}</span><strong>{remake.status}</strong></div><p className="mt-1">{remake.reason}</p><div className="mt-2 flex flex-wrap gap-2">{remake.status === "requested" && <Button size="sm" disabled={busy} onClick={() => void remakeCommand(() => remakeTransition(branchId, order.id, operationalCase.id, remake.id, "approvals", { idempotencyKey: key("remake-approve") }))}>Owner approve</Button>}{remake.status === "approved" && <Button size="sm" disabled={busy} onClick={() => void remakeCommand(() => remakeTransition(branchId, order.id, operationalCase.id, remake.id, "queues", { idempotencyKey: key("remake-queue") }))}>Queue replacement</Button>}{remake.status === "queued" && <Button size="sm" disabled={busy} onClick={() => void remakeCommand(() => remakeTransition(branchId, order.id, operationalCase.id, remake.id, "completions", { idempotencyKey: key("remake-complete") }))}>Complete remake</Button>}</div></div>)}</div>
      </div>}
    </CardContent>
  </Card>
}

export { OperationalRecoveryCard }
