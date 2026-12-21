import { createNotificationClient } from "@/features/notifications/notification-api"
import { NotificationCenter } from "@/features/notifications/notification-center"
import { OwnerPlatformShell } from "@/features/owner-admin/components/owner-platform-shell"
import { ownerRequest } from "@/features/owner-admin/owner-api"
import { hasOwnerCsrfToken } from "@/lib/api-client"

const ownerNotificationClient = createNotificationClient("/api/v1/owner/notifications", ownerRequest, hasOwnerCsrfToken)

function OwnerNotificationsPage() {
  return (
    <OwnerPlatformShell pageTitle="Thông báo" pageDescription="Sự kiện bảo mật, tài khoản và quản trị của chủ sở hữu.">
      <NotificationCenter client={ownerNotificationClient} />
    </OwnerPlatformShell>
  )
}

export { OwnerNotificationsPage }
