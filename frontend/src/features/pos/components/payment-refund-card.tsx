import { Check } from "lucide-react"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { ConfirmCommandButton } from "@/features/pos/components/confirm-command-button"
import { OperationalStatusBadge } from "@/features/pos/components/operational-status-badge"
import { PaymentField } from "@/features/pos/components/payment-field"
import { validAmount, validExecutionEvidence } from "@/features/pos/lib/payment-input"

import type { RefundRecovery } from "@/features/pos/types/operations"

type PaymentRefundCardProps = {
  busy: boolean
  commandReady: boolean
  evidenceDigest: string
  externalReference: string
  failureReason: string
  recoveryUnavailable: boolean
  onApprove: () => void
  onExecute: () => void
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
  const refundAmountError = props.refundAmount.length > 0 && !validAmount(props.refundAmount) ? "Nhập số nguyên minor units lớn hơn 0." : null
  const refund = props.refunds.find((item) => item.id === props.selectedRefundId) ?? null
  return <Card data-testid="payment-refund-card">
    <CardHeader><CardTitle>Hoàn tiền</CardTitle><CardDescription>Yêu cầu → phê duyệt → thực thi; mọi bước đều do backend phân quyền và ghi audit.</CardDescription></CardHeader>
    <CardContent className="grid gap-3 lg:grid-cols-2">
      <div className="space-y-3">
        <PaymentField label="Số tiền hoàn minor units" id="refund-amount" error={refundAmountError}><Input id="refund-amount" className="min-h-target" inputMode="numeric" value={props.refundAmount} onChange={(event) => props.onRefundAmount(event.target.value)} aria-invalid={Boolean(refundAmountError)} aria-describedby={refundAmountError ? "refund-amount-error" : undefined} /></PaymentField>
        <Button className="min-h-target" disabled={!props.commandReady || props.busy || !validAmount(props.refundAmount)} onClick={props.onRequest}>Yêu cầu hoàn tiền</Button>
      </div>
      <div className="space-y-3">
        {props.recoveryUnavailable ? <p className="text-sm text-muted-foreground">Backend không cấp quyền đọc hồ sơ hoàn tiền cho phiên này.</p> : props.refunds.length === 0 ? <p className="text-sm text-muted-foreground">Chưa có yêu cầu hoàn tiền.</p> : <div className="grid gap-2" role="list" aria-label="Yêu cầu hoàn tiền đã lưu">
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
        <PaymentField label="Mã lỗi thực thi" id="refund-failure"><Input id="refund-failure" className="min-h-target" value={props.failureReason} onChange={(event) => props.onFailureReason(event.target.value)} /></PaymentField>
        <div className="flex flex-wrap gap-2">
          <ConfirmCommandButton
            variant="outline"
            disabled={!props.commandReady || props.busy || !refund?.availableActions.includes("approve")}
            title="Phê duyệt yêu cầu hoàn tiền?"
            description={`Refund ${refund?.id ?? ""} sẽ được chuyển sang bước có thể thực thi. Backend vẫn kiểm tra quyền và MFA.`}
            confirmLabel="Phê duyệt hoàn tiền"
            onConfirm={props.onApprove}
          ><Check />Phê duyệt</ConfirmCommandButton>
          <ConfirmCommandButton
            disabled={!props.commandReady || props.busy || !refund?.availableActions.includes("execute") || !validExecutionEvidence(refund, props.evidenceDigest, props.externalReference)}
            title="Thực thi hoàn tiền?"
            description={`Thực thi Refund ${refund?.id ?? ""}. Đây là lệnh tài chính riêng biệt và không hủy hoặc mở lại Order.`}
            confirmLabel="Thực thi hoàn tiền"
            onConfirm={props.onExecute}
          >Thực thi</ConfirmCommandButton>
          <ConfirmCommandButton
            variant="destructive"
            disabled={!props.commandReady || props.busy || !refund?.availableActions.includes("execute") || !props.failureReason}
            title="Ghi nhận thực thi thất bại?"
            description={`Refund ${refund?.id ?? ""} sẽ ghi failure code “${props.failureReason}”.`}
            confirmLabel="Ghi nhận thất bại"
            onConfirm={props.onFail}
          >Ghi nhận thất bại</ConfirmCommandButton>
        </div>
        {refund && <div className="space-y-1 text-sm"><div className="flex flex-wrap items-center gap-2">Chi tiết Refund <span className="font-mono text-xs">{refund.id}</span><span>{paymentMethodLabel(refund.method)}</span></div>{refund.latestFailureCode && <p className="text-destructive">Lỗi gần nhất: {refund.latestFailureCode}</p>}<p className="text-xs text-muted-foreground">{refund.executionAttempts.length} lần thực thi đã ghi nhận.</p></div>}
      </div>
    </CardContent>
  </Card>
}

function paymentMethodLabel(method: string) {
  return method === "cash_manual" ? "Tiền mặt" : method === "bank_transfer_manual" ? "Chuyển khoản ngân hàng" : method.replaceAll("_", " ")
}

export { PaymentRefundCard }
