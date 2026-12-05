import { Check } from "lucide-react"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { ConfirmCommandButton } from "@/features/pos/components/confirm-command-button"
import { OperationalStatusBadge } from "@/features/pos/components/operational-status-badge"
import { PaymentField } from "@/features/pos/components/payment-field"
import { validAmount, validExecutionEvidence } from "@/features/pos/lib/payment-input"

import type { Refund } from "@/features/pos/types/operations"

type PaymentRefundCardProps = {
  busy: boolean
  commandReady: boolean
  evidenceDigest: string
  externalReference: string
  failureReason: string
  onApprove: () => void
  onExecute: () => void
  onFail: () => void
  onFailureReason: (value: string) => void
  onRefundAmount: (value: string) => void
  onRefundId: (value: string) => void
  onRequest: () => void
  refund: Refund | null
  refundAmount: string
  refundId: string
}

function PaymentRefundCard(props: PaymentRefundCardProps) {
  const refundAmountError = props.refundAmount.length > 0 && !validAmount(props.refundAmount) ? "Nhập số nguyên minor units lớn hơn 0." : null
  return <Card data-testid="payment-refund-card">
    <CardHeader><CardTitle>Hoàn tiền</CardTitle><CardDescription>Yêu cầu → phê duyệt → thực thi; mọi bước đều do backend phân quyền và ghi audit.</CardDescription></CardHeader>
    <CardContent className="grid gap-3 lg:grid-cols-2">
      <div className="space-y-3">
        <PaymentField label="Số tiền hoàn minor units" id="refund-amount" error={refundAmountError}><Input id="refund-amount" className="min-h-target" inputMode="numeric" value={props.refundAmount} onChange={(event) => props.onRefundAmount(event.target.value)} aria-invalid={Boolean(refundAmountError)} aria-describedby={refundAmountError ? "refund-amount-error" : undefined} /></PaymentField>
        <Button className="min-h-target" disabled={!props.commandReady || props.busy || !validAmount(props.refundAmount)} onClick={props.onRequest}>Yêu cầu hoàn tiền</Button>
      </div>
      <div className="space-y-3">
        <PaymentField label="Mã hoàn tiền (Refund ID)" id="refund-id"><Input id="refund-id" className="min-h-target" value={props.refundId} onChange={(event) => props.onRefundId(event.target.value)} placeholder="Từ hoạt động hoặc yêu cầu hiện tại" /></PaymentField>
        <PaymentField label="Mã lỗi thực thi" id="refund-failure"><Input id="refund-failure" className="min-h-target" value={props.failureReason} onChange={(event) => props.onFailureReason(event.target.value)} /></PaymentField>
        <div className="flex flex-wrap gap-2">
          <ConfirmCommandButton
            variant="outline"
            disabled={!props.commandReady || props.busy || !props.refundId}
            title="Phê duyệt yêu cầu hoàn tiền?"
            description={`Refund ${props.refundId} sẽ được chuyển sang bước có thể thực thi. Backend vẫn kiểm tra quyền và MFA.`}
            confirmLabel="Phê duyệt hoàn tiền"
            onConfirm={props.onApprove}
          ><Check />Phê duyệt</ConfirmCommandButton>
          <ConfirmCommandButton
            disabled={!props.commandReady || props.busy || !props.refundId || !validExecutionEvidence(props.refund, props.evidenceDigest, props.externalReference)}
            title="Thực thi hoàn tiền?"
            description={`Thực thi Refund ${props.refundId}. Đây là lệnh tài chính riêng biệt và không hủy hoặc mở lại Order.`}
            confirmLabel="Thực thi hoàn tiền"
            onConfirm={props.onExecute}
          >Thực thi</ConfirmCommandButton>
          <ConfirmCommandButton
            variant="destructive"
            disabled={!props.commandReady || props.busy || !props.refundId || !props.failureReason}
            title="Ghi nhận thực thi thất bại?"
            description={`Refund ${props.refundId} sẽ ghi failure code “${props.failureReason}”.`}
            confirmLabel="Ghi nhận thất bại"
            onConfirm={props.onFail}
          >Ghi nhận thất bại</ConfirmCommandButton>
        </div>
        {props.refund && <div className="flex flex-wrap items-center gap-2 text-sm">Hoàn tiền <span className="font-mono text-xs">{props.refund.id}</span><OperationalStatusBadge status={props.refund.status} /><span>{paymentMethodLabel(props.refund.method)}</span></div>}
      </div>
    </CardContent>
  </Card>
}

function paymentMethodLabel(method: string) {
  return method === "cash_manual" ? "Tiền mặt" : method === "bank_transfer_manual" ? "Chuyển khoản ngân hàng" : method.replaceAll("_", " ")
}

export { PaymentRefundCard }
