import { RotateCcw, ShieldCheck, X } from "lucide-react"

import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { ConfirmCommandButton } from "@/features/pos/components/confirm-command-button"
import { OperationalStatusBadge } from "@/features/pos/components/operational-status-badge"
import { PaymentField } from "@/features/pos/components/payment-field"

import type { ReconciliationCase } from "@/features/pos/types/operations"

type PaymentReconciliationCardProps = {
  busy: boolean
  commandReady: boolean
  onApprove: () => void
  onReasonCode: (value: string) => void
  onReject: () => void
  onReopen: () => void
  reasonCode: string
  reconciliation: ReconciliationCase | null
}

function PaymentReconciliationCard(props: PaymentReconciliationCardProps) {
  const review = props.reconciliation
  return <Card data-testid="payment-reconciliation-card">
    <CardHeader><CardTitle>Đối soát</CardTitle><CardDescription>Quyết định kiểm tra chỉ khả dụng khi backend cấp quyền.</CardDescription></CardHeader>
    <CardContent className="space-y-3">
      {review ? <>
        <div className="flex items-center gap-2"><OperationalStatusBadge status={review.status} /><Badge variant="secondary">{review.classification}</Badge></div>
        <p className="text-sm">Hồ sơ <span className="font-mono text-xs">{review.id}</span></p>
        <PaymentField label="Mã lý do" id="reconciliation-reason"><Input id="reconciliation-reason" className="min-h-target" value={props.reasonCode} onChange={(event) => props.onReasonCode(event.target.value)} /></PaymentField>
        <div className="flex flex-wrap gap-2">
          <ConfirmCommandButton
            disabled={!props.commandReady || props.busy || review.status !== "open"}
            title="Phê duyệt đối soát?"
            description="Phê duyệt có thể xác lập thanh toán theo bằng chứng đã ghi nhận và cho phép luồng chuẩn bị tiếp tục. Hãy đối chiếu số tiền và nguồn bằng chứng trước."
            confirmLabel="Phê duyệt đối soát"
            onConfirm={props.onApprove}
          ><ShieldCheck />Phê duyệt</ConfirmCommandButton>
          <ConfirmCommandButton
            variant="destructive"
            disabled={!props.commandReady || props.busy || review.status !== "open" || !props.reasonCode}
            title="Từ chối đối soát?"
            description={`Case sẽ bị từ chối với reason code “${props.reasonCode}”.`}
            confirmLabel="Xác nhận từ chối"
            onConfirm={props.onReject}
          ><X />Từ chối</ConfirmCommandButton>
          <Button variant="outline" className="min-h-target" disabled={!props.commandReady || props.busy || review.status === "open" || !props.reasonCode} onClick={props.onReopen}><RotateCcw />Mở lại</Button>
        </div>
      </> : <p className="text-sm text-muted-foreground">Ghi nhận bằng chứng trong phiên này để thao tác hồ sơ. API hiện không có endpoint đọc chi tiết hồ sơ sau khi tải lại.</p>}
    </CardContent>
  </Card>
}

export { PaymentReconciliationCard }
