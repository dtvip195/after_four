import { RotateCcw, ShieldCheck, X } from "lucide-react"
import { messages } from "@after-four/contracts"

import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FormValidationSummary } from "@/components/ui/form-validation"
import { ConfirmCommandButton } from "@/features/pos/components/confirm-command-button"
import { OperationalStatusBadge } from "@/features/pos/components/operational-status-badge"
import { PaymentField } from "@/features/pos/components/payment-field"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import { useFormValidation } from "@/hooks/use-form-validation"

import type { ReconciliationCaseRecovery } from "@/features/pos/types/operations"
import type { FieldErrors } from "@/components/ui/form-validation"

type ReconciliationField = "reason"
const fieldIds: Record<ReconciliationField, string> = { reason: "reconciliation-reason" }
const sourceTypeLabels: Readonly<Record<string, string>> = {
  customer_claim: "Khách hàng khai báo", bank_observation: "Ghi nhận từ ngân hàng",
}
const classificationLabels: Readonly<Record<string, string>> = {
  claim_only: "Chỉ có khai báo", unmatched: "Chưa khớp", underpayment: "Thanh toán thiếu",
  exact: "Khớp chính xác", overpayment: "Thanh toán thừa", duplicate: "Trùng lặp", conflict: "Xung đột",
}
const actionLabels: Readonly<Record<string, string>> = {
  approve: "Phê duyệt", reject: "Từ chối", reopen: "Mở lại",
}
const reasonLabels: Readonly<Record<string, string>> = {
  evidence_unverified: "Bằng chứng chưa được xác minh", amount_discrepancy: "Số tiền chênh lệch",
  duplicate_or_conflicting_evidence: "Bằng chứng trùng lặp hoặc xung đột",
  operator_review_completed: "Nhân viên đã hoàn tất rà soát", new_evidence_expected: "Đang chờ bằng chứng mới",
  review_correction: "Sửa kết quả rà soát",
}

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
    <CardHeader><CardTitle>Hồ sơ đối soát</CardTitle><CardDescription>Danh sách chính thức được tái dựng từ bằng chứng và sổ quyết định của máy chủ.</CardDescription></CardHeader>
    <CardContent className="space-y-3">
      {props.recoveryUnavailable ? <p className="text-sm text-muted-foreground">Máy chủ không cấp quyền đọc hồ sơ đối soát cho phiên này.</p> : props.reconciliationCases.length === 0 ? <p className="text-sm text-muted-foreground">Chưa có hồ sơ đối soát cho đơn này.</p> : <>
        {Object.keys(fieldErrors).length > 0 && <FormValidationSummary errors={fieldErrors} fieldIds={fieldIds} />}
        <div className="grid gap-2" role="list" aria-label="Hồ sơ đối soát đã lưu">
          {props.reconciliationCases.map((item) => <div key={item.id} role="listitem"><Button
            type="button"
            variant={item.id === props.selectedCaseId ? "secondary" : "outline"}
            className="min-h-target h-auto w-full justify-between gap-3 py-2 text-left"
            onClick={() => props.onSelectCase(item.id)}
            aria-pressed={item.id === props.selectedCaseId}
          >
            <span><span className="block text-xs font-medium">Hồ sơ đối soát trong phạm vi đơn</span><span className="text-xs text-muted-foreground">{formatVnd(item.evidence.amount.amount)} · {sourceTypeLabels[item.evidence.sourceType] ?? "Nguồn bằng chứng không xác định"}</span></span>
            <span className="flex items-center gap-2"><OperationalStatusBadge status={item.status} />{item.interventionRequired && <Badge variant="destructive">Cần xử lý</Badge>}</span>
          </Button></div>)}
        </div>
        {review && <div className="space-y-3 rounded-lg border p-3">
          <div className="flex flex-wrap items-center gap-2"><OperationalStatusBadge status={review.status} /><Badge variant="secondary">{classificationLabels[review.classification] ?? "Phân loại không xác định"}</Badge></div>
          <p className="text-sm">Bằng chứng được ghi nhận lúc {formatDateTime(review.evidence.recordedAt)}. Máy chủ cho phép: {review.availableActions.length > 0 ? review.availableActions.map((action) => actionLabels[action] ?? "Hành động không xác định").join(", ") : "không còn hành động"}.</p>
        <PaymentField label="Lý do" id={fieldIds.reason} error={fieldErrors.reason}><select id={fieldIds.reason} className="min-h-target w-full rounded-md border bg-background px-3 text-sm" value={props.reasonCode} onChange={(event) => { props.onReasonCode(event.target.value); clearFieldError("reason") }} aria-invalid={Boolean(fieldErrors.reason)} aria-describedby={fieldErrors.reason ? `${fieldIds.reason}-error` : "reconciliation-reason-help"}><option value="">Chọn lý do…</option>{Object.entries(reasonLabels).map(([value, label]) => <option key={value} value={value}>{label}</option>)}</select></PaymentField>
        <p id="reconciliation-reason-help" className="text-xs text-muted-foreground">Chọn lý do phù hợp trước khi từ chối hoặc mở lại hồ sơ.</p>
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
            description={`Hồ sơ sẽ bị từ chối với lý do “${reasonLabels[props.reasonCode] ?? "chưa chọn"}”.`}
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
