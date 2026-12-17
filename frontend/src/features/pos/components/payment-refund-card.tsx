import { BadgeCheck, Check, Play } from "lucide-react"
import { messages } from "@after-four/contracts"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { ConfirmCommandButton } from "@/features/pos/components/confirm-command-button"
import { OperationalStatusBadge } from "@/features/pos/components/operational-status-badge"
import { PaymentField } from "@/features/pos/components/payment-field"
import { validAmount, validEvidenceReference, validRefundExecutionEvidence } from "@/features/pos/lib/payment-input"
import { useFormValidation } from "@/hooks/use-form-validation"

import type { RefundRecovery } from "@/features/pos/types/operations"
import type { FieldErrors } from "@/components/ui/form-validation"

type RefundField = "amount" | "failureReason" | "evidenceReference" | "externalReference"
const fieldIds: Record<RefundField, string> = { amount: "refund-amount", failureReason: "refund-failure", evidenceReference: "refund-evidence-reference", externalReference: "refund-external-reference" }

type PaymentRefundCardProps = {
  busy: boolean
  commandReady: boolean
  evidenceReference: string
  externalReference: string
  failureReason: string
  recoveryUnavailable: boolean
  onApprove: () => void
  onBeginExecution: () => void
  onConfirmExecution: () => void
  onEvidenceReference: (value: string) => void
  onExternalReference: (value: string) => void
  onFail: () => void
  onFailureReason: (value: string) => void
  onRefundAmount: (value: string) => void
  onSelectRefund: (value: string) => void
  onRequest: () => void
  refunds: RefundRecovery[]
  refundAmount: string
  selectedRefundId: string
}

function PaymentRefundCard(props: PaymentRefundCardProps) {
  const { applyFieldErrors, clearFieldError, fieldErrors } = useFormValidation<RefundField>()
  const refund = props.refunds.find((item) => item.id === props.selectedRefundId) ?? null
  const canBeginExecution = refund?.status === "approved" || refund?.status === "failed"
  const executionPending = refund?.status === "execution_pending"
  const canConfirmExecution = executionPending &&
    (refund.method === "cash_manual" || refund.method === "bank_transfer_manual")
  function requestRefund() {
    const errors: FieldErrors<RefundField> = {}
    if (!props.refundAmount.trim()) errors.amount = messages.payments.errors.refund_amount_required
    else if (!validAmount(props.refundAmount)) errors.amount = messages.payments.errors.refund_amount_invalid
    if (applyFieldErrors(errors)) props.onRequest()
  }
  function confirmExecution() {
    const errors: FieldErrors<RefundField> = {}
    if (!props.evidenceReference.trim()) errors.evidenceReference = messages.payments.errors.refund_evidence_reference_required
    else if (!validEvidenceReference(props.evidenceReference)) errors.evidenceReference = messages.payments.errors.refund_reference_invalid
    if (refund?.method === "bank_transfer_manual" && !props.externalReference.trim()) errors.externalReference = messages.payments.errors.refund_external_reference_required
    else if (refund?.method === "bank_transfer_manual" && !validEvidenceReference(props.externalReference)) errors.externalReference = messages.payments.errors.refund_reference_invalid
    if (applyFieldErrors(errors) && refund && validRefundExecutionEvidence(refund, props.evidenceReference, props.externalReference)) props.onConfirmExecution()
  }
  function failExecution() {
    const errors: FieldErrors<RefundField> = {}
    if (!props.failureReason.trim()) errors.failureReason = messages.payments.errors.refund_failure_reason_required
    if (applyFieldErrors(errors)) props.onFail()
  }
  return <Card data-testid="payment-refund-card">
    <CardHeader><CardTitle>Hoàn tiền</CardTitle><CardDescription>Yêu cầu → phê duyệt → thực thi; mọi bước đều do máy chủ phân quyền và ghi kiểm toán.</CardDescription></CardHeader>
    <CardContent className="grid gap-3 lg:grid-cols-2">
      {Object.keys(fieldErrors).length > 0 && <div className="lg:col-span-2"><FormValidationSummary errors={fieldErrors} fieldIds={fieldIds} /></div>}
      <div className="space-y-3">
        <PaymentField label="Số tiền hoàn theo đơn vị nhỏ nhất" id={fieldIds.amount} error={fieldErrors.amount}><Input id={fieldIds.amount} className="min-h-target" inputMode="numeric" value={props.refundAmount} onChange={(event) => { props.onRefundAmount(event.target.value); clearFieldError("amount") }} aria-invalid={Boolean(fieldErrors.amount)} aria-describedby={fieldErrors.amount ? `${fieldIds.amount}-error` : undefined} /></PaymentField>
        <Button className="min-h-target" disabled={!props.commandReady || props.busy} onClick={requestRefund}>Yêu cầu hoàn tiền</Button>
      </div>
      <div className="space-y-3">
        {props.recoveryUnavailable ? <p className="text-sm text-muted-foreground">Máy chủ không cấp quyền đọc hồ sơ hoàn tiền cho phiên này.</p> : props.refunds.length === 0 ? <p className="text-sm text-muted-foreground">Chưa có yêu cầu hoàn tiền.</p> : <div className="grid gap-2" role="list" aria-label="Yêu cầu hoàn tiền đã lưu">
          {props.refunds.map((item) => <div key={item.id} role="listitem"><Button
            type="button"
            variant={item.id === props.selectedRefundId ? "secondary" : "outline"}
            className="min-h-target h-auto w-full justify-between gap-3 py-2 text-left"
            onClick={() => props.onSelectRefund(item.id)}
            aria-pressed={item.id === props.selectedRefundId}
          >
            <span><span className="block font-mono text-xs">{item.id}</span><span className="text-xs">{paymentMethodLabel(item.method)}</span></span>
            <span className="flex items-center gap-2"><OperationalStatusBadge status={item.status} />{item.interventionRequired && <span className="text-xs text-destructive">Cần xử lý</span>}</span>
          </Button></div>)}
        </div>}
        <PaymentField label="Lý do thực thi thất bại" id={fieldIds.failureReason} error={fieldErrors.failureReason}><Input id={fieldIds.failureReason} className="min-h-target" value={props.failureReason} onChange={(event) => { props.onFailureReason(event.target.value); clearFieldError("failureReason") }} aria-invalid={Boolean(fieldErrors.failureReason)} aria-describedby={fieldErrors.failureReason ? `${fieldIds.failureReason}-error` : undefined} /></PaymentField>
        {canConfirmExecution && <PaymentField label="Tham chiếu bằng chứng đã hoàn" id={fieldIds.evidenceReference} error={fieldErrors.evidenceReference}><Input id={fieldIds.evidenceReference} className="min-h-target" value={props.evidenceReference} onChange={(event) => { props.onEvidenceReference(event.target.value); clearFieldError("evidenceReference") }} autoComplete="off" aria-invalid={Boolean(fieldErrors.evidenceReference)} aria-describedby={fieldErrors.evidenceReference ? `${fieldIds.evidenceReference}-error` : undefined} /></PaymentField>}
        {canConfirmExecution && refund.method === "bank_transfer_manual" && <PaymentField label="Mã giao dịch hoàn tiền bên ngoài" id={fieldIds.externalReference} error={fieldErrors.externalReference}><Input id={fieldIds.externalReference} className="min-h-target" value={props.externalReference} onChange={(event) => { props.onExternalReference(event.target.value); clearFieldError("externalReference") }} autoComplete="off" aria-invalid={Boolean(fieldErrors.externalReference)} aria-describedby={fieldErrors.externalReference ? `${fieldIds.externalReference}-error` : undefined} /></PaymentField>}
        <div className="flex flex-wrap gap-2">
          <ConfirmCommandButton
            variant="outline"
            disabled={!props.commandReady || props.busy || !refund?.availableActions.includes("approve")}
            title="Phê duyệt yêu cầu hoàn tiền?"
            description={`Yêu cầu hoàn tiền ${refund?.id ?? ""} sẽ được chuyển sang bước có thể thực thi. Máy chủ vẫn kiểm tra Hồ sơ quyền và tư cách thành viên chi nhánh.`}
            confirmLabel="Phê duyệt hoàn tiền"
            onConfirm={props.onApprove}
          ><Check />Phê duyệt</ConfirmCommandButton>
          {canBeginExecution && <ConfirmCommandButton
            disabled={!props.commandReady || props.busy || !refund?.availableActions.includes("execute")}
            title="Bắt đầu thực thi hoàn tiền?"
            description={`Yêu cầu hoàn tiền ${refund?.id ?? ""} sẽ chuyển sang trạng thái chờ thực thi. Bước này không xác nhận rằng tiền đã được hoàn.`}
            confirmLabel="Bắt đầu thực thi"
            onConfirm={props.onBeginExecution}
          ><Play />Bắt đầu thực thi</ConfirmCommandButton>}
          {canConfirmExecution && <ConfirmCommandButton
            disabled={!props.commandReady || props.busy || !refund?.availableActions.includes("execute")}
            title="Xác nhận đã hoàn tiền?"
            description={`Chỉ xác nhận yêu cầu hoàn tiền ${refund?.id ?? ""} sau khi tiền đã thực sự được hoàn và bằng chứng đã được kiểm tra. Lệnh này không hủy hoặc mở lại đơn hàng.`}
            confirmLabel="Xác nhận đã hoàn tiền"
            onConfirm={confirmExecution}
          ><BadgeCheck />Xác nhận đã hoàn tiền</ConfirmCommandButton>}
          <ConfirmCommandButton
            variant="destructive"
            disabled={!props.commandReady || props.busy || !executionPending || !refund?.availableActions.includes("execute")}
            title="Ghi nhận thực thi thất bại?"
            description={`Yêu cầu hoàn tiền ${refund?.id ?? ""} sẽ ghi lý do thất bại “${props.failureReason}”.`}
            confirmLabel="Ghi nhận thất bại"
            onConfirm={failExecution}
          >Ghi nhận thất bại</ConfirmCommandButton>
        </div>
        {canConfirmExecution && <p className="text-xs text-muted-foreground">Chỉ xác nhận sau khi tiền đã thực sự được hoàn. Trạng thái chờ thực thi không làm thay đổi số tiền đã hoàn.</p>}
        {executionPending && refund?.method === "provider" && <p className="text-xs text-muted-foreground">Nhà cung cấp dịch vụ hoàn tiền chưa được cấu hình. Không gửi lại khoản chi bên ngoài; giữ trạng thái chờ để xử lý qua quy trình được phê duyệt.</p>}
        {refund && <div className="space-y-1 text-sm"><div className="flex flex-wrap items-center gap-2">Chi tiết hoàn tiền <span className="font-mono text-xs">{refund.id}</span><span>{paymentMethodLabel(refund.method)}</span></div>{refund.latestFailureCode && <p className="text-destructive">Lần thực thi gần nhất đã thất bại.</p>}<p className="text-xs text-muted-foreground">{refund.executionAttempts.length} lần thực thi đã ghi nhận.</p></div>}
      </div>
    </CardContent>
  </Card>
}

function paymentMethodLabel(method: string) {
  return method === "cash_manual" ? "Tiền mặt" : method === "bank_transfer_manual" ? "Chuyển khoản ngân hàng" : method === "provider" ? "Nhà cung cấp dịch vụ" : "Phương thức không xác định"
}

export { PaymentRefundCard }
