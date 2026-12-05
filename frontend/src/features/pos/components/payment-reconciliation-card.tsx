import { RotateCcw, ShieldCheck, X } from "lucide-react"

import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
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
  return <Card>
    <CardHeader><CardTitle>Reconciliation</CardTitle><CardDescription>Quyết định review chỉ khả dụng khi backend cấp quyền.</CardDescription></CardHeader>
    <CardContent className="space-y-3">
      {review ? <>
        <div className="flex items-center gap-2"><Badge>{review.status}</Badge><Badge variant="secondary">{review.classification}</Badge></div>
        <p className="text-sm">Case <span className="font-mono text-xs">{review.id}</span></p>
        <PaymentField label="Reason code" id="reconciliation-reason"><Input id="reconciliation-reason" value={props.reasonCode} onChange={(event) => props.onReasonCode(event.target.value)} /></PaymentField>
        <div className="flex flex-wrap gap-2">
          <Button disabled={!props.commandReady || props.busy || review.status !== "open"} onClick={props.onApprove}><ShieldCheck />Phê duyệt</Button>
          <Button variant="destructive" disabled={!props.commandReady || props.busy || review.status !== "open" || !props.reasonCode} onClick={props.onReject}><X />Từ chối</Button>
          <Button variant="outline" disabled={!props.commandReady || props.busy || review.status === "open" || !props.reasonCode} onClick={props.onReopen}><RotateCcw />Mở lại</Button>
        </div>
      </> : <p className="text-sm text-muted-foreground">Ghi nhận bằng chứng trong phiên này để thao tác Case. API hiện không có endpoint đọc chi tiết Case sau reload.</p>}
    </CardContent>
  </Card>
}

export { PaymentReconciliationCard }
