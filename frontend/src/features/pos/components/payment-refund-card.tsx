import { Check } from "lucide-react"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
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
  return <Card>
    <CardHeader><CardTitle>Refund</CardTitle><CardDescription>Request → approval → execution; mọi bước đều do backend phân quyền và ghi audit.</CardDescription></CardHeader>
    <CardContent className="grid gap-3 lg:grid-cols-2">
      <div className="space-y-3">
        <PaymentField label="Số tiền hoàn minor units" id="refund-amount"><Input id="refund-amount" inputMode="numeric" value={props.refundAmount} onChange={(event) => props.onRefundAmount(event.target.value)} /></PaymentField>
        <Button className="min-h-target" disabled={!props.commandReady || props.busy || !validAmount(props.refundAmount)} onClick={props.onRequest}>Yêu cầu hoàn tiền</Button>
      </div>
      <div className="space-y-3">
        <PaymentField label="Refund ID" id="refund-id"><Input id="refund-id" value={props.refundId} onChange={(event) => props.onRefundId(event.target.value)} placeholder="Từ activity hoặc request hiện tại" /></PaymentField>
        <PaymentField label="Execution failure code" id="refund-failure"><Input id="refund-failure" value={props.failureReason} onChange={(event) => props.onFailureReason(event.target.value)} /></PaymentField>
        <div className="flex flex-wrap gap-2">
          <Button variant="outline" disabled={!props.commandReady || props.busy || !props.refundId} onClick={props.onApprove}><Check />Phê duyệt</Button>
          <Button disabled={!props.commandReady || props.busy || !props.refundId || !validExecutionEvidence(props.refund, props.evidenceDigest, props.externalReference)} onClick={props.onExecute}>Thực thi</Button>
          <Button variant="destructive" disabled={!props.commandReady || props.busy || !props.refundId || !props.failureReason} onClick={props.onFail}>Ghi nhận thất bại</Button>
        </div>
        {props.refund && <p className="text-sm">Refund <span className="font-mono text-xs">{props.refund.id}</span> · <strong>{props.refund.status}</strong> · {props.refund.method}</p>}
      </div>
    </CardContent>
  </Card>
}

export { PaymentRefundCard }
