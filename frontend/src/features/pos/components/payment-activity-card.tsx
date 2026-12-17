import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import { OperationalStatusBadge } from "@/features/pos/components/operational-status-badge"

import type { PaymentActivity } from "@/features/pos/types/operations"

function PaymentActivityCard({ activity, loading, nextCursor, onLoadMore, reviewUnavailable }: {
  activity: PaymentActivity[]
  loading: boolean
  nextCursor: string | null
  onLoadMore: () => void
  reviewUnavailable: boolean
}) {
  return <Card>
    <CardHeader><CardTitle>Hoạt động tài chính đã che dữ liệu</CardTitle><CardDescription>Không hiển thị bản tóm lược bằng chứng hoặc tham chiếu bên ngoài.</CardDescription></CardHeader>
    <CardContent>
      {reviewUnavailable ? <p className="text-sm text-muted-foreground">Máy chủ không cấp quyền đọc hoạt động đánh giá cho phiên này.</p> : activity.length === 0 ? <p className="text-sm text-muted-foreground">Chưa có hoạt động có thể đọc.</p> : <ol className="divide-y">
        {activity.map((item) => <li key={`${item.type}:${item.id}`} className="grid gap-1 py-3 sm:grid-cols-[1fr_auto]">
          <div><p className="font-medium">{activityTypeLabel(item.type)}</p><div className="mt-1 flex flex-wrap items-center gap-1.5 text-xs text-muted-foreground">{item.status ? <OperationalStatusBadge status={item.status} /> : <span>Không có trạng thái</span>}<span>{item.method ? paymentMethodLabel(item.method) : "Không có phương thức"}</span><span>· liên quan {item.relatedId ?? "—"}</span></div></div>
          <div className="text-left text-xs text-muted-foreground sm:text-right">{item.amount ? formatVnd(item.amount.amount) : ""}<br />{formatDateTime(item.occurredAt)}</div>
        </li>)}
      </ol>}
      {nextCursor && !reviewUnavailable && <Button variant="outline" className="mt-3 min-h-target w-full" disabled={loading} aria-busy={loading} onClick={onLoadMore}>{loading ? "Đang tải…" : "Tải thêm hoạt động"}</Button>}
    </CardContent>
  </Card>
}

function activityTypeLabel(value: string) {
  const labels: Record<string, string> = {
    payment_attempt: "Lần thử thanh toán",
    payment_evidence: "Bằng chứng thanh toán",
    payment_reconciliation_evidence: "Bằng chứng đối soát",
    payment_reconciliation_case: "Đối soát thanh toán",
    payment_reconciliation_decision: "Quyết định đối soát",
    payment_refund: "Hoàn tiền",
    payment_refund_requested: "Yêu cầu hoàn tiền",
    payment_refund_approval: "Phê duyệt hoàn tiền",
    payment_refund_execution: "Thực thi hoàn tiền",
  }
  return labels[value] ?? value.replaceAll("_", " ")
}

function paymentMethodLabel(method: string) {
  return method === "cash_manual" ? "Tiền mặt" : method === "bank_transfer_manual" ? "Chuyển khoản ngân hàng" : method.replaceAll("_", " ")
}

function formatDateTime(value: string) {
  return new Intl.DateTimeFormat("vi-VN", { dateStyle: "short", timeStyle: "short" }).format(new Date(value))
}

export { PaymentActivityCard }
