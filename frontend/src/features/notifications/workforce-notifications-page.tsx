import { createNotificationClient } from "@/features/notifications/notification-api"
import { NotificationCenter } from "@/features/notifications/notification-center"
import { apiRequest, hasCsrfToken } from "@/lib/api-client"

const workforceNotificationClient = createNotificationClient("/api/v1/workforce/notifications", apiRequest, hasCsrfToken)

function WorkforceNotificationsPage() {
  return <div className="mx-auto max-w-5xl space-y-5"><div><p className="text-meta font-bold tracking-label text-brand-clay">TÀI KHOẢN</p><h1 className="mt-2 text-page font-semibold tracking-heading sm:text-display">Thông báo</h1><p className="mt-2 max-w-2xl text-sm leading-6 text-muted-foreground">Sự kiện bảo mật, tài khoản và quản trị chỉ dành cho tài khoản đang đăng nhập.</p></div><NotificationCenter client={workforceNotificationClient} /></div>
}

export { WorkforceNotificationsPage }
