import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { formatVnd } from "@/features/pos/lib/format-vnd"

import type { PaymentActivity } from "@/features/pos/types/operations"

function PaymentActivityCard({ activity, reviewUnavailable }: { activity: PaymentActivity[]; reviewUnavailable: boolean }) {
  return <Card>
    <CardHeader><CardTitle>Hoạt động tài chính đã che dữ liệu</CardTitle><CardDescription>Không hiển thị evidence digest hoặc external reference.</CardDescription></CardHeader>
    <CardContent>
      {reviewUnavailable ? <p className="text-sm text-muted-foreground">Backend không cấp quyền đọc review activity cho phiên này.</p> : activity.length === 0 ? <p className="text-sm text-muted-foreground">Chưa có hoạt động có thể đọc.</p> : <ol className="divide-y">
        {activity.map((item) => <li key={`${item.type}:${item.id}`} className="grid gap-1 py-3 sm:grid-cols-[1fr_auto]">
          <div><p className="font-medium">{item.type}</p><p className="text-xs text-muted-foreground">{item.status ?? "—"} · {item.method ?? "—"} · related {item.relatedId ?? "—"}</p></div>
          <div className="text-left text-xs text-muted-foreground sm:text-right">{item.amount ? formatVnd(item.amount.amount) : ""}<br />{formatDateTime(item.occurredAt)}</div>
        </li>)}
      </ol>}
    </CardContent>
  </Card>
}

function formatDateTime(value: string) {
  return new Intl.DateTimeFormat("vi-VN", { dateStyle: "short", timeStyle: "short" }).format(new Date(value))
}

export { PaymentActivityCard }
