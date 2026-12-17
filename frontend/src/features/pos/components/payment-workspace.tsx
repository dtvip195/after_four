import { Banknote, FileCheck2, RefreshCw } from "lucide-react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent } from "@/components/ui/card"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { PaymentActivityCard } from "@/features/pos/components/payment-activity-card"
import { BankTransferInstructionsCard } from "@/features/pos/components/bank-transfer-instructions-card"
import { PaymentEvidenceCard } from "@/features/pos/components/payment-evidence-card"
import { PaymentReconciliationCard } from "@/features/pos/components/payment-reconciliation-card"
import { PaymentRefundCard } from "@/features/pos/components/payment-refund-card"
import { ConfirmCommandButton } from "@/features/pos/components/confirm-command-button"
import { OperationalStatusBadge } from "@/features/pos/components/operational-status-badge"
import { usePaymentWorkspace } from "@/features/pos/hooks/use-payment-workspace"
import { formatVnd } from "@/features/pos/lib/format-vnd"

import type { ReactNode } from "react"
import type { OrderSummary } from "@/features/pos/types/operations"

function PaymentWorkspace({ branchId, order }: { branchId: string; order: OrderSummary }) {
  const model = usePaymentWorkspace(branchId, order)

  return <div className="space-y-4">
    <div className="flex flex-wrap items-center justify-between gap-2">
      <div><h2 className="text-lg font-semibold">Thanh toán & quyết toán</h2><p className="text-sm text-muted-foreground">Đơn {order.orderNumber}</p></div>
      <Button variant="outline" className="min-h-target" disabled={model.loading} onClick={() => void model.reload()}><RefreshCw className={model.loading ? "animate-spin" : ""} />Làm mới dữ liệu chính thức</Button>
    </div>
    <OperationFeedback error={model.readError} />
    <OperationFeedback error={model.commandError} unknownOutcome={model.unknownOutcome} />
    {model.unknownOutcome && <Alert><AlertTitle>Không gửi một ý định mới</AlertTitle><AlertDescription>Hệ thống đã thử đọc lại trạng thái chính thức. Chỉ thử lại đúng nút với cùng khóa chống trùng lặp nếu trạng thái vẫn chưa thay đổi; nếu Hồ sơ hoặc Hoàn tiền đã xuất hiện, hãy tiếp tục từ trạng thái đó.</AlertDescription></Alert>}

    {model.payment && <div className="grid gap-3 sm:grid-cols-3">
      <Metric label="Trạng thái" value={<OperationalStatusBadge status={model.payment.fundingStatus} />} />
      <Metric label="Đã thu" value={formatVnd(model.payment.amounts.successful.amount)} />
      <Metric label="Đã hoàn" value={formatVnd(model.payment.amounts.refunded.amount)} />
    </div>}

    {model.payment?.fundingStatus === "unpaid" && <ConfirmCommandButton
      className="min-h-target"
      disabled={!model.commandReady || model.busy}
      title="Xác nhận đã nhận đủ tiền mặt?"
      description={`Hành động này ghi nhận ${formatVnd(model.payment.amounts.target.amount)} đã được thu và có thể cho phép chuyển đơn sang pha chế.`}
      confirmLabel="Xác nhận đã thu tiền"
      onConfirm={() => void model.confirmCashPayment()}
    ><Banknote />Xác nhận đủ tiền mặt</ConfirmCommandButton>}

    <BankTransferInstructionsCard instructions={model.bankTransferInstructions} />

    {model.dispatch && <Alert role="status"><FileCheck2 aria-hidden="true" /><AlertTitle className="flex flex-wrap items-center gap-2">Bàn giao pha chế <OperationalStatusBadge status={model.dispatch.status} /></AlertTitle><AlertDescription>Mã bàn giao {model.dispatch.id} · tạo từ quyết toán thành công.</AlertDescription></Alert>}

    <div className="grid gap-4 xl:grid-cols-2">
      <PaymentEvidenceCard
        amount={model.amount}
        busy={model.busy}
        commandReady={model.commandReady}
        evidenceDigest={model.evidenceDigest}
        evidenceSource={model.evidenceSource}
        externalReference={model.externalReference}
        observedAt={model.observedAt}
        onAmount={model.setAmount}
        onDigest={model.setEvidenceDigest}
        onExternalReference={model.setExternalReference}
        onObservedAt={model.setObservedAt}
        onSource={model.setEvidenceSource}
        onSubmit={() => void model.submitEvidence()}
      />
      <PaymentReconciliationCard
        busy={model.busy}
        commandReady={model.commandReady}
        reconciliationCases={model.reconciliationCases}
        recoveryUnavailable={model.recoveryUnavailable}
        reasonCode={model.reasonCode}
        selectedCaseId={model.selectedCaseId}
        onApprove={() => void model.decideReview("approvals")}
        onReasonCode={model.setReasonCode}
        onReject={() => void model.decideReview("rejections")}
        onReopen={() => void model.decideReview("reopenings")}
        onSelectCase={model.setSelectedCaseId}
      />
    </div>

    <PaymentRefundCard
      busy={model.busy}
      commandReady={model.commandReady}
      evidenceReference={model.refundEvidenceReference}
      externalReference={model.refundExternalReference}
      failureReason={model.failureReason}
      recoveryUnavailable={model.recoveryUnavailable}
      refunds={model.refunds}
      refundAmount={model.refundAmount}
      selectedRefundId={model.selectedRefundId}
      onApprove={() => void model.approveRefund()}
      onBeginExecution={() => void model.beginRefundExecution()}
      onConfirmExecution={() => void model.executeRefund()}
      onEvidenceReference={model.setRefundEvidenceReference}
      onExternalReference={model.setRefundExternalReference}
      onFail={() => void model.failRefund()}
      onFailureReason={model.setFailureReason}
      onRefundAmount={model.setRefundAmount}
      onSelectRefund={model.setSelectedRefundId}
      onRequest={() => void model.requestRefund()}
    />

    <PaymentActivityCard
      activity={model.activity}
      loading={model.activityLoading}
      nextCursor={model.activityNextCursor}
      onLoadMore={() => void model.loadMoreActivity()}
      reviewUnavailable={model.reviewUnavailable}
    />
  </div>
}

function Metric({ label, value }: { label: string; value: ReactNode }) {
  return <Card size="sm"><CardContent><p className="text-xs text-muted-foreground">{label}</p><p className="mt-1 font-semibold">{value}</p></CardContent></Card>
}

export { PaymentWorkspace }
