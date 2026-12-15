import { useCallback, useEffect, useState } from "react"
import { Banknote, RefreshCw, ShieldAlert } from "lucide-react"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { Textarea } from "@/components/ui/textarea"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import {
  acceptCashHandover,
  authorizeCashMovement,
  closeCashSession,
  countCashSession,
  disposeCashDiscrepancy,
  executeCashMovement,
  forceCloseCashSession,
  openCashSession,
  readCashSession,
  requestCashHandover,
} from "@/features/pos/cash-api"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import { sha256Hex } from "@/features/pos/lib/sha256"
import { useFormValidation } from "@/hooks/use-form-validation"

import type { CashMovementAuthorization, CashSession } from "@/features/pos/types/cash-management"
import type { FieldErrors } from "@/components/ui/form-validation"

type CashField = "actual" | "reason" | "incomingActor" | "sourceClassification" | "discrepancyId" | "evidence"
const cashFieldIds: Record<CashField, string> = {
  actual: "cash-actual", reason: "cash-reason", incomingActor: "incoming-actor",
  sourceClassification: "source-classification", discrepancyId: "discrepancy-id", evidence: "cash-evidence",
}

function idempotencyKey(operation: string) {
  return `${operation}:${crypto.randomUUID()}`
}

function amount(value: string) {
  const canonical = value.trim()
  if (!/^(?:0|[1-9]\d*)$/.test(canonical)) return null
  return BigInt(canonical) <= 9_223_372_036_854_775_807n ? canonical : null
}

function formatSignedVnd(value: string) {
  return value.startsWith("-") ? `−${formatVnd(value.slice(1))}` : formatVnd(value)
}

function CashSessionPage() {
  const { branch, loading: branchLoading, error: branchError } = useBranchScope()
  const [session, setSession] = useState<CashSession | null>(null)
  const [movementAuthorization, setMovementAuthorization] = useState<CashMovementAuthorization | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<unknown>(null)
  const [notice, setNotice] = useState<string | null>(null)
  const [actual, setActual] = useState("2000000")
  const [reason, setReason] = useState("")
  const [incomingActorId, setIncomingActorId] = useState("")
  const [classification, setClassification] = useState("count_confirmed")
  const [movementType, setMovementType] = useState<"top_up" | "correction">("top_up")
  const [direction, setDirection] = useState<"1" | "-1">("1")
  const [sourceClassification, setSourceClassification] = useState("approved_float_increase")
  const [evidenceReference, setEvidenceReference] = useState("")
  const [discrepancyId, setDiscrepancyId] = useState("")
  const { applyFieldErrors, clearFieldError, fieldErrors } = useFormValidation<CashField>()

  const reload = useCallback(async () => {
    if (!branch) return
    setLoading(true)
    setError(null)
    try {
      setSession(await readCashSession(branch.id))
    } catch (caught: unknown) {
      setError(caught)
    } finally {
      setLoading(false)
    }
  }, [branch])

  useEffect(() => { queueMicrotask(() => { void reload() }) }, [reload])

  async function run(label: string, operation: () => Promise<CashSession>) {
    setLoading(true)
    setError(null)
    setNotice(null)
    try {
      const result = await operation()
      setSession(result)
      setNotice(label)
    } catch (caught: unknown) {
      setError(caught)
    } finally {
      setLoading(false)
    }
  }

  function validate(fields: CashField[], requirePositiveAmount = false) {
    const errors: FieldErrors<CashField> = {}
    const validAmount = amount(actual)
    if (fields.includes("actual") && (validAmount === null || (requirePositiveAmount && validAmount === "0"))) errors.actual = messages.cashier.errors.amount_must_be_non_negative_integer
    if (fields.includes("reason") && !reason.trim()) errors.reason = messages.cashier.errors.cash_reason_required
    if (fields.includes("incomingActor") && !incomingActorId.trim()) errors.incomingActor = messages.cashier.errors.cash_handover_actor_required
    if (fields.includes("sourceClassification") && !sourceClassification.trim()) errors.sourceClassification = messages.cashier.errors.cash_source_classification_required
    if (fields.includes("discrepancyId") && !discrepancyId.trim()) errors.discrepancyId = messages.cashier.errors.cash_discrepancy_reference_required
    if (fields.includes("evidence") && !evidenceReference.trim()) errors.evidence = messages.cashier.errors.cash_evidence_required
    return applyFieldErrors(errors)
  }

  if (branchLoading) return <p role="status">Đang xác minh Branch…</p>
  if (branchError || !branch) return <OperationFeedback error={branchError ?? new Error("Không có Branch được cấp quyền.")} />
  const actualAmount = amount(actual)

  return <div className="space-y-6">
    <header className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
      <div><p className="text-meta font-bold tracking-label text-brand-clay">CASH · {branch.name}</p><h1 className="mt-1 text-page font-bold tracking-heading">Cash Session & drawer custody</h1><p className="mt-1 text-sm text-muted-foreground">Một Drawer dùng chung, một custodian tại một thời điểm. Mọi movement và discrepancy được giữ lại.</p></div>
      <Button variant="outline" className="min-h-target self-start" disabled={loading} onClick={() => void reload()}><RefreshCw className={loading ? "animate-spin" : ""} />Làm mới</Button>
    </header>
    <OperationFeedback error={error} />
    {Object.keys(fieldErrors).length > 0 && <FormValidationSummary errors={fieldErrors} fieldIds={cashFieldIds} />}
    {notice && <Alert><Banknote /><AlertTitle>Đã ghi nhận</AlertTitle><AlertDescription>{notice}</AlertDescription></Alert>}
    <Card>
      <CardHeader><CardTitle>Trạng thái authoritative</CardTitle><CardDescription>Dữ liệu từ Cash Management backend, không tính lại ở trình duyệt.</CardDescription></CardHeader>
      <CardContent className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
        <Metric label="Status" value={session?.status ?? "Chưa mở"} />
        <Metric label="Operating Day" value={session?.operatingDay ?? "—"} />
        <Metric label="Expected cash" value={session ? formatVnd(session.expectedCash.amount) : "—"} />
        <Metric label="Movements" value={String(session?.movementCount ?? 0)} />
        <Metric label="Custodian" value={session?.custodianActorId ?? "—"} mono />
        <Metric label="Variance" value={session?.variance ? formatSignedVnd(session.variance.amount) : "—"} />
        <Metric label="Disposition" value={session?.discrepancyDisposition ?? "—"} />
        <Metric label="Forced close" value={session?.forcedClose ? "Có" : "Không"} />
      </CardContent>
    </Card>
    <div className="grid gap-4 xl:grid-cols-2">
      <Card>
        <CardHeader><CardTitle>Count và lifecycle</CardTitle><CardDescription>Amount dùng VND minor units. Reason bắt buộc khi variance khác 0.</CardDescription></CardHeader>
        <CardContent className="space-y-4">
          <Field label="Số tiền thực đếm" id={cashFieldIds.actual} error={fieldErrors.actual}><Input id={cashFieldIds.actual} inputMode="numeric" value={actual} onChange={(event) => { setActual(event.target.value); clearFieldError("actual") }} aria-invalid={Boolean(fieldErrors.actual)} aria-describedby={fieldErrors.actual ? `${cashFieldIds.actual}-error` : undefined} /></Field>
          <Field label="Reason / evidence note" id={cashFieldIds.reason} error={fieldErrors.reason}><Textarea id={cashFieldIds.reason} value={reason} onChange={(event) => { setReason(event.target.value); clearFieldError("reason") }} aria-invalid={Boolean(fieldErrors.reason)} aria-describedby={fieldErrors.reason ? `${cashFieldIds.reason}-error` : undefined} /></Field>
          <div className="flex flex-wrap gap-2">
            {!session && <Button disabled={loading} onClick={() => { if (validate(["actual"])) void run("Cash Session đã mở.", () => openCashSession(branch.id, actualAmount!, reason.trim() || null, { idempotencyKey: idempotencyKey("cash-open") })) }}>Mở Session</Button>}
            {session?.status === "open" && <Button disabled={loading} onClick={() => { if (validate(["actual"])) void run("Count đã được lưu.", () => countCashSession(branch.id, actualAmount!, reason.trim() || null, { idempotencyKey: idempotencyKey("cash-count") })) }}>Ghi count</Button>}
            {session && ["counting", "discrepancy_review"].includes(session.status) && <Button disabled={loading} onClick={() => void run("Session đã đóng.", () => closeCashSession(branch.id, { idempotencyKey: idempotencyKey("cash-close") }))}>Đóng Session</Button>}
            {session && <Button variant="destructive" disabled={loading} onClick={() => { if (validate(["actual", "reason"])) void run("Owner forced close đã được lưu.", () => forceCloseCashSession(branch.id, actualAmount!, reason.trim(), { idempotencyKey: idempotencyKey("cash-force-close") })) }}>Owner forced close</Button>}
          </div>
        </CardContent>
      </Card>
      <Card>
        <CardHeader><CardTitle>Discrepancy disposition</CardTitle><CardDescription>Disposition giải thích exception; không xóa variance.</CardDescription></CardHeader>
        <CardContent className="space-y-4">
          <Field label="Classification" id="cash-disposition"><Select value={classification} onValueChange={setClassification}><SelectTrigger id="cash-disposition"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="count_confirmed">count_confirmed</SelectItem><SelectItem value="custody_exception">custody_exception</SelectItem><SelectItem value="source_evidence_missing">source_evidence_missing</SelectItem><SelectItem value="linked_correction_required">linked_correction_required</SelectItem></SelectContent></Select></Field>
          <Button disabled={loading} onClick={() => { if (validate(["reason"])) void run("Owner disposition đã được lưu.", () => disposeCashDiscrepancy(branch.id, classification, reason.trim(), { idempotencyKey: idempotencyKey("cash-disposition") })) }}>Lưu Owner disposition</Button>
        </CardContent>
      </Card>
      <Card>
        <CardHeader><CardTitle>Custody handover</CardTitle><CardDescription>Outgoing custodian yêu cầu; chính incoming actor phải accept.</CardDescription></CardHeader>
        <CardContent className="space-y-4">
          <Field label="Incoming actor UUID" id={cashFieldIds.incomingActor} error={fieldErrors.incomingActor}><Input id={cashFieldIds.incomingActor} value={incomingActorId} onChange={(event) => { setIncomingActorId(event.target.value); clearFieldError("incomingActor") }} aria-invalid={Boolean(fieldErrors.incomingActor)} aria-describedby={fieldErrors.incomingActor ? `${cashFieldIds.incomingActor}-error` : undefined} /></Field>
          <div className="flex flex-wrap gap-2">
            <Button disabled={loading} onClick={() => { if (validate(["actual", "incomingActor"])) void run("Handover đang chờ incoming actor.", () => requestCashHandover(branch.id, incomingActorId.trim(), actualAmount!, reason.trim() || null, { idempotencyKey: idempotencyKey("cash-handover") })) }}>Yêu cầu handover</Button>
            {session?.pendingHandover && <Button variant="secondary" disabled={loading} onClick={() => void run("Custody handover đã được chấp nhận.", () => acceptCashHandover(branch.id, session.pendingHandover!.id, { idempotencyKey: idempotencyKey("cash-handover-accept") }))}>Accept handover</Button>}
          </div>
        </CardContent>
      </Card>
      <Card>
        <CardHeader><CardTitle>Top-up / linked correction</CardTitle><CardDescription>Owner authorize trước; custodian khác actor mới execute.</CardDescription></CardHeader>
        <CardContent className="space-y-4">
          <Alert><ShieldAlert /><AlertTitle>Hai người, hai bước</AlertTitle><AlertDescription>Evidence reference chỉ dùng để tạo SHA-256 digest phía client; backend lưu digest và actor evidence.</AlertDescription></Alert>
          <div className="grid gap-3 sm:grid-cols-2">
            <Field label="Movement" id="movement-type"><Select value={movementType} onValueChange={(value) => setMovementType(value as typeof movementType)}><SelectTrigger id="movement-type"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="top_up">top_up</SelectItem><SelectItem value="correction">correction</SelectItem></SelectContent></Select></Field>
            <Field label="Direction" id="movement-direction"><Select value={direction} onValueChange={(value) => setDirection(value as typeof direction)}><SelectTrigger id="movement-direction"><SelectValue /></SelectTrigger><SelectContent><SelectItem value="1">+ inflow</SelectItem><SelectItem value="-1">− outflow</SelectItem></SelectContent></Select></Field>
          </div>
          <Field label="Source classification" id={cashFieldIds.sourceClassification} error={fieldErrors.sourceClassification}><Input id={cashFieldIds.sourceClassification} value={sourceClassification} onChange={(event) => { setSourceClassification(event.target.value); clearFieldError("sourceClassification") }} aria-invalid={Boolean(fieldErrors.sourceClassification)} aria-describedby={fieldErrors.sourceClassification ? `${cashFieldIds.sourceClassification}-error` : undefined} /></Field>
          {movementType === "correction" && <Field label="Linked discrepancy UUID" id={cashFieldIds.discrepancyId} error={fieldErrors.discrepancyId}><Input id={cashFieldIds.discrepancyId} value={discrepancyId} onChange={(event) => { setDiscrepancyId(event.target.value); clearFieldError("discrepancyId") }} aria-invalid={Boolean(fieldErrors.discrepancyId)} aria-describedby={fieldErrors.discrepancyId ? `${cashFieldIds.discrepancyId}-error` : undefined} /></Field>}
          <Field label="Evidence reference" id={cashFieldIds.evidence} error={fieldErrors.evidence}><Input id={cashFieldIds.evidence} value={evidenceReference} onChange={(event) => { setEvidenceReference(event.target.value); clearFieldError("evidence") }} autoComplete="off" aria-invalid={Boolean(fieldErrors.evidence)} aria-describedby={fieldErrors.evidence ? `${cashFieldIds.evidence}-error` : undefined} /></Field>
          <div className="flex flex-wrap gap-2">
            <Button disabled={loading} onClick={() => { const fields: CashField[] = ["actual", "reason", "sourceClassification", "evidence"]; if (movementType === "correction") fields.push("discrepancyId"); if (!validate(fields, true)) return; void (async () => {
              setLoading(true); setError(null)
              try {
                const result = await authorizeCashMovement(branch.id, { movementType, direction: Number(direction) as -1 | 1, amount: actualAmount!, sourceClassification, reason: reason.trim(), evidenceDigest: await sha256Hex(evidenceReference.trim()), ...(discrepancyId ? { discrepancyId } : {}) }, { idempotencyKey: idempotencyKey("cash-movement-authorize") })
                setMovementAuthorization(result); setNotice(`Movement ${result.id} đã được Owner authorize.`)
              } catch (caught: unknown) { setError(caught) } finally { setLoading(false) }
            })() }}>Owner authorize</Button>
            {movementAuthorization?.status === "approved" && <Button variant="secondary" disabled={loading} onClick={() => { if (!validate(["evidence"])) return; void (async () => {
              setLoading(true); setError(null)
              try {
                const result = await executeCashMovement(branch.id, movementAuthorization.id, await sha256Hex(evidenceReference.trim()), { idempotencyKey: idempotencyKey("cash-movement-execute") })
                setMovementAuthorization(result); setNotice(`Movement ${result.id} đã execute.`); await reload()
              } catch (caught: unknown) { setError(caught) } finally { setLoading(false) }
            })() }}>Custodian execute</Button>}
          </div>
        </CardContent>
      </Card>
    </div>
  </div>
}

function Field({ label, id, error, children }: { label: string; id: string; error?: string; children: React.ReactNode }) { return <div className="space-y-1.5"><Label htmlFor={id}>{label}</Label>{children}<FieldErrorMessage id={`${id}-error`} error={error} /></div> }
function Metric({ label, value, mono = false }: { label: string; value: string; mono?: boolean }) { return <div className="rounded-lg border p-3"><p className="text-xs text-muted-foreground">{label}</p><p className={mono ? "mt-1 break-all font-mono text-xs" : "mt-1 font-semibold"}>{value}</p></div> }

export { CashSessionPage }
