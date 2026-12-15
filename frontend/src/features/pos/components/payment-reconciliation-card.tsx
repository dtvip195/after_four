import { RotateCcw, ShieldCheck, X } from "lucide-react"
import { messages } from "@after-four/contracts"

import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { ConfirmCommandButton } from "@/features/pos/components/confirm-command-button"
import { OperationalStatusBadge } from "@/features/pos/components/operational-status-badge"
import { PaymentField } from "@/features/pos/components/payment-field"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import { useFormValidation } from "@/hooks/use-form-validation"

import type { ReconciliationCaseRecovery } from "@/features/pos/types/operations"
import type { FieldErrors } from "@/components/ui/form-validation"

type ReconciliationField = "reason"
const fieldIds: Record<ReconciliationField, string> = { reason: "reconciliation-reason" }

type PaymentReconciliationCardProps = {
  busy: boolean
  commandReady: boolean
  onSelectCase: (value: string) => void
  onApprove: () => void
  onReasonCode: (value: string) => void
  onReject: () => void
  onReopen: () => void
  reasonCode: string
  reconciliationCases: ReconciliationCaseRecovery[]
  recoveryUnavailable: boolean
  selectedCaseId: string
}

function PaymentReconciliationCard(props: PaymentReconciliationCardProps) {
  const { applyFieldErrors, clearFieldError, fieldErrors } = useFormValidation<ReconciliationField>()
  const review = props.reconciliationCases.find((item) => item.id === props.selectedCaseId) ?? null
  const rejectReasonValid = [
    "evidence_unverified", "amount_discrepancy", "duplicate_or_conflicting_evidence",
    "operator_review_completed",
  ].includes(props.reasonCode)
  const reopenReasonValid = ["new_evidence_expected", "review_correction"].includes(props.reasonCode)
  function attempt(action: "reject" | "reopen") {
    const errors: FieldErrors<ReconciliationField> = {}
    if (!props.reasonCode.trim()) errors.reason = messages.payments.errors.reconciliation_reason_required
    else if (action === "reject" ? !rejectReasonValid : !reopenReasonValid) errors.reason = messages.payments.errors.reconciliation_reason_invalid
    if (!applyFieldErrors(errors)) return
    if (action === "reject") props.onReject()
    else props.onReopen()
  }
  return <Card data-testid="payment-reconciliation-card">
    <CardHeader><CardTitle>Hồ sơ đối soát</CardTitle><CardDescription>Danh sách authoritative được tái dựng từ evidence và decision ledger của backend.</CardDescription></CardHeader>
    <CardContent className="space-y-3">
      {props.recoveryUnavailable ? <p className="text-sm text-muted-foreground">Backend không cấp quyền đọc hồ sơ đối soát cho phiên này.</p> : props.reconciliationCases.length === 0 ? <p className="text-sm text-muted-foreground">Chưa có hồ sơ đối soát cho đơn này.</p> : <>
        {Object.keys(fieldErrors).length > 0 && <FormValidationSummary errors={fieldErrors} fieldIds={fieldIds} />}
        <div className="grid gap-2" role="list" aria-label="Hồ sơ đối soát đã lưu">
          {props.reconciliationCases.map((item) => <div key={item.id} role="listitem"><Button
            type="button"
            variant={item.id === props.selectedCaseId ? "secondary" : "outline"}
            className="min-h-target h-auto w-full justify-between gap-3 py-2 text-left"
            onClick={() => props.onSelectCase(item.id)}
            aria-pressed={item.id === props.selectedCaseId}
          >
            <span><span className="block font-mono text-xs">{item.id}</span><span className="text-xs text-muted-foreground">{formatVnd(item.evidence.amount.amount)} · {item.evidence.sourceType.replaceAll("_", " ")}</span></span>
            <span className="flex items-center gap-2"><OperationalStatusBadge status={item.status} />{item.interventionRequired && <Badge variant="destructive">Cần xử lý</Badge>}</span>
          </Button></div>)}
        </div>
        {review && <div className="space-y-3 rounded-lg border p-3">
          <div className="flex flex-wrap items-center gap-2"><OperationalStatusBadge status={review.status} /><Badge variant="secondary">{review.classification}</Badge></div>
          <p className="text-sm">Evidence ghi nhận {formatDateTime(review.evidence.recordedAt)}. Backend cho phép: {review.availableActions.length > 0 ? review.availableActions.join(", ") : "không còn hành động"}.</p>
        <PaymentField label="Mã lý do" id={fieldIds.reason} error={fieldErrors.reason}><Input id={fieldIds.reason} className="min-h-target" value={props.reasonCode} onChange={(event) => { props.onReasonCode(event.target.value); clearFieldError("reason") }} aria-invalid={Boolean(fieldErrors.reason)} aria-describedby={fieldErrors.reason ? `${fieldIds.reason}-error` : "reconciliation-reason-help"} /></PaymentField>
        <p id="reconciliation-reason-help" className="text-xs text-muted-foreground">Từ chối: evidence_unverified, amount_discrepancy, duplicate_or_conflicting_evidence hoặc operator_review_completed. Mở lại: new_evidence_expected hoặc review_correction.</p>
        <div className="flex flex-wrap gap-2">
          <ConfirmCommandButton
            disabled={!props.commandReady || props.busy || !review.availableActions.includes("approve")}
            title="Phê duyệt đối soát?"
            description="Phê duyệt có thể xác lập thanh toán theo bằng chứng đã ghi nhận và cho phép luồng chuẩn bị tiếp tục. Hãy đối chiếu số tiền và nguồn bằng chứng trước."
            confirmLabel="Phê duyệt đối soát"
            onConfirm={props.onApprove}
          ><ShieldCheck />Phê duyệt</ConfirmCommandButton>
          <ConfirmCommandButton
            variant="destructive"
            disabled={!props.commandReady || props.busy || !review.availableActions.includes("reject")}
            title="Từ chối đối soát?"
            description={`Case sẽ bị từ chối với reason code “${props.reasonCode}”.`}
            confirmLabel="Xác nhận từ chối"
            onConfirm={() => attempt("reject")}
          ><X />Từ chối</ConfirmCommandButton>
          <Button variant="outline" className="min-h-target" disabled={!props.commandReady || props.busy || !review.availableActions.includes("reopen")} onClick={() => attempt("reopen")}><RotateCcw />Mở lại</Button>
        </div>
        </div>}
      </>}
    </CardContent>
  </Card>
}

function formatDateTime(value: string) {
  return new Intl.DateTimeFormat("vi-VN", { dateStyle: "short", timeStyle: "short" }).format(new Date(value))
}

export { PaymentReconciliationCard }
