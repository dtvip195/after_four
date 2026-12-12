import { RotateCcw, ShieldCheck, X } from "lucide-react"

import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { ConfirmCommandButton } from "@/features/pos/components/confirm-command-button"
import { OperationalStatusBadge } from "@/features/pos/components/operational-status-badge"
import { PaymentField } from "@/features/pos/components/payment-field"
import { formatVnd } from "@/features/pos/lib/format-vnd"

import type { ReconciliationCaseRecovery } from "@/features/pos/types/operations"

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
  const review = props.reconciliationCases.find((item) => item.id === props.selectedCaseId) ?? null
  const rejectReasonValid = [
    "evidence_unverified", "amount_discrepancy", "duplicate_or_conflicting_evidence",
    "operator_review_completed",
  ].includes(props.reasonCode)
  const reopenReasonValid = ["new_evidence_expected", "review_correction"].includes(props.reasonCode)
  return <Card data-testid="payment-reconciliation-card">
    <CardHeader><CardTitle>Hồ sơ đối soát</CardTitle><CardDescription>Danh sách authoritative được tái dựng từ evidence và decision ledger của backend.</CardDescription></CardHeader>
    <CardContent className="space-y-3">
      {props.recoveryUnavailable ? <p className="text-sm text-muted-foreground">Backend không cấp quyền đọc hồ sơ đối soát cho phiên này.</p> : props.reconciliationCases.length === 0 ? <p className="text-sm text-muted-foreground">Chưa có hồ sơ đối soát cho đơn này.</p> : <>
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
        <PaymentField label="Mã lý do" id="reconciliation-reason"><Input id="reconciliation-reason" className="min-h-target" value={props.reasonCode} onChange={(event) => props.onReasonCode(event.target.value)} aria-describedby="reconciliation-reason-help" /></PaymentField>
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
            disabled={!props.commandReady || props.busy || !review.availableActions.includes("reject") || !rejectReasonValid}
            title="Từ chối đối soát?"
            description={`Case sẽ bị từ chối với reason code “${props.reasonCode}”.`}
            confirmLabel="Xác nhận từ chối"
            onConfirm={props.onReject}
          ><X />Từ chối</ConfirmCommandButton>
          <Button variant="outline" className="min-h-target" disabled={!props.commandReady || props.busy || !review.availableActions.includes("reopen") || !reopenReasonValid} onClick={props.onReopen}><RotateCcw />Mở lại</Button>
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
