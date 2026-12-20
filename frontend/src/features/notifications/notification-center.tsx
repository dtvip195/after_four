import { Bell, Check, CheckCheck, ChevronLeft, ChevronRight, Mail } from "lucide-react"
import { useCallback, useEffect, useState } from "react"
import { messages } from "@after-four/contracts"
import { Link } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import type { NotificationClient, NotificationPage } from "@/features/notifications/notification-api"

function NotificationCenter({ client, dark = false, onUnreadChange }: { client: NotificationClient; dark?: boolean; onUnreadChange?: (count: number) => void }) {
  const [page, setPage] = useState(1)
  const [data, setData] = useState<NotificationPage | null>(null)
  const [loading, setLoading] = useState(true)
  const [busyId, setBusyId] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)

  const load = useCallback(async () => {
    setLoading(true); setError(null)
    try { const next = await client.read(page); setData(next); onUnreadChange?.(next.unreadCount) }
    catch (value: unknown) { setError(value instanceof Error ? value.message : messages.notifications.errors.notifications_load_failed) }
    finally { setLoading(false) }
  }, [client, page, onUnreadChange])

  // The selected notification page is synchronized with its authenticated server inbox.
  // oxlint-disable-next-line react/set-state-in-effect
  useEffect(() => { void load() }, [load])

  async function markRead(id: string) {
    setBusyId(id); setError(null)
    try { await client.markRead(id); await load() }
    catch (value: unknown) { setError(value instanceof Error ? value.message : messages.notifications.errors.notification_update_failed) }
    finally { setBusyId(null) }
  }

  async function markAllRead() {
    setBusyId("all"); setError(null)
    try { await client.markAllRead(); await load() }
    catch (value: unknown) { setError(value instanceof Error ? value.message : messages.notifications.errors.notifications_update_all_failed) }
    finally { setBusyId(null) }
  }

  const shell = dark ? "border-white/8 bg-[#151e22] text-slate-100 ring-0" : ""
  return <Card className={shell}>
    <CardHeader className="gap-4 sm:flex-row sm:items-start sm:justify-between"><div><CardTitle><h2 className="flex items-center gap-2"><Bell className="size-5" />Trung tâm thông báo{data && data.unreadCount > 0 && <Badge>{data.unreadCount} chưa đọc</Badge>}</h2></CardTitle><CardDescription className={dark ? "text-slate-400" : undefined}>Sự kiện bảo mật, tài khoản và quản trị của đúng danh tính đang đăng nhập.</CardDescription></div><Button size="sm" variant="outline" disabled={!data?.unreadCount || busyId !== null} onClick={() => void markAllRead()}><CheckCheck />Đánh dấu tất cả đã đọc</Button></CardHeader>
    <CardContent className="space-y-3">
      {error && <Alert variant="destructive"><AlertTitle>{messages.notifications.errors.load_failed_title}</AlertTitle><AlertDescription>{error}</AlertDescription></Alert>}
      {loading && <p role="status" className={dark ? "py-8 text-center text-sm text-slate-400" : "py-8 text-center text-sm text-muted-foreground"}>Đang tải thông báo…</p>}
      {!loading && data?.notifications.length === 0 && <div className={dark ? "rounded-lg border border-white/8 py-10 text-center text-slate-400" : "rounded-lg border py-10 text-center text-muted-foreground"}><Bell className="mx-auto mb-3 size-6" /><p className="text-sm">Tài khoản này chưa có thông báo.</p></div>}
      {!loading && data?.notifications.map((notification) => <article key={notification.id} className={`rounded-lg border p-4 ${dark ? "border-white/8" : ""} ${notification.readAt ? "opacity-75" : dark ? "border-emerald-300/20 bg-emerald-300/5" : "border-primary/20 bg-primary/5"}`}>
        <div className="flex flex-col gap-3 sm:flex-row sm:items-start"><div className="min-w-0 flex-1"><div className="mb-2 flex flex-wrap items-center gap-2"><Badge variant={notification.severity === "critical" ? "destructive" : "secondary"}>{severityLabel(notification.severity)}</Badge><span className={dark ? "text-xs text-slate-500" : "text-xs text-muted-foreground"}>{new Intl.DateTimeFormat("vi-VN", { dateStyle: "medium", timeStyle: "short" }).format(new Date(notification.occurredAt))}</span>{notification.emailStatus && <span className={dark ? "inline-flex items-center gap-1 text-xs text-slate-500" : "inline-flex items-center gap-1 text-xs text-muted-foreground"}><Mail className="size-3" />{emailStatusLabel(notification.emailStatus)}</span>}</div><h3 className="font-semibold">{notification.title}</h3><p className={dark ? "mt-1 text-sm leading-6 text-slate-300" : "mt-1 text-sm leading-6 text-muted-foreground"}>{notification.body}</p>{notification.actionPath && <Link to={notification.actionPath} className={dark ? "mt-3 inline-block text-sm font-medium text-emerald-300 underline underline-offset-4" : "mt-3 inline-block text-sm font-medium text-primary underline underline-offset-4"}>Xem sự kiện</Link>}</div>{!notification.readAt && <Button size="sm" variant="ghost" disabled={busyId !== null} onClick={() => void markRead(notification.id)}><Check />Đánh dấu đã đọc</Button>}</div>
      </article>)}
      {data && data.totalPages > 1 && <div className="flex items-center justify-between border-t pt-4"><p className={dark ? "text-xs text-slate-500" : "text-xs text-muted-foreground"}>Trang {data.page}/{data.totalPages} · tổng {data.totalCount}</p><div className="flex gap-2"><Button size="sm" variant="outline" aria-label="Trang thông báo trước" disabled={page <= 1 || loading} onClick={() => setPage((current) => current - 1)}><ChevronLeft /></Button><Button size="sm" variant="outline" aria-label="Trang thông báo tiếp theo" disabled={page >= data.totalPages || loading} onClick={() => setPage((current) => current + 1)}><ChevronRight /></Button></div></div>}
    </CardContent>
  </Card>
}

function severityLabel(value: string) {
  const labels: Readonly<Record<string, string>> = { critical: "Nghiêm trọng", warning: "Cảnh báo", information: "Thông tin" }
  return labels[value] ?? "Mức độ không xác định"
}

function emailStatusLabel(value: string) {
  const labels: Readonly<Record<string, string>> = { pending: "Email đang chờ gửi", sent: "Đã gửi email", delivered: "Email đã chuyển đến", failed: "Gửi email thất bại" }
  return labels[value] ?? "Trạng thái email không xác định"
}

export { NotificationCenter }
