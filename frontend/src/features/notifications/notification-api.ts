import { apiRequest } from "@/lib/api-client"
import { ownerRequest } from "@/features/owner-admin/owner-api"
import { asRecord, platformRequest } from "@/features/platform-admin/platform-api"

type NotificationBoundary = "platform" | "owner" | "workforce"

type NotificationItem = {
  id: string
  eventType: string
  category: string
  severity: "info" | "important" | "critical"
  title: string
  body: string
  actionPath: string | null
  occurredAt: string
  readAt: string | null
  emailStatus: string | null
}

type NotificationPage = {
  notifications: NotificationItem[]
  unreadCount: number
  page: number
  perPage: number
  totalCount: number
  totalPages: number
}

function requiredString(value: unknown, field: string) {
  if (typeof value !== "string" || value.length === 0) throw new Error(`Invalid notification ${field}.`)
  return value
}

function optionalString(value: unknown) {
  return typeof value === "string" && value.length > 0 ? value : null
}

function decodeItem(value: unknown): NotificationItem {
  const item = asRecord(value)
  const severity = requiredString(item.severity, "severity")
  if (!(["info", "important", "critical"] as string[]).includes(severity)) throw new Error("Invalid notification severity.")
  return {
    id: requiredString(item.id, "id"),
    eventType: requiredString(item.event_type, "event type"),
    category: requiredString(item.category, "category"),
    severity: severity as NotificationItem["severity"],
    title: requiredString(item.title, "title"),
    body: requiredString(item.body, "body"),
    actionPath: optionalString(item.action_path),
    occurredAt: requiredString(item.occurred_at, "time"),
    readAt: optionalString(item.read_at),
    emailStatus: optionalString(item.email_status),
  }
}

function decodePage(payload: unknown): NotificationPage {
  const envelope = asRecord(payload)
  const data = asRecord(envelope.data)
  const meta = asRecord(envelope.meta)
  if (!Array.isArray(data.notifications)) throw new Error("Invalid notification list.")
  const numeric = (value: unknown, field: string) => {
    if (typeof value !== "number" || !Number.isInteger(value) || value < 0) throw new Error(`Invalid notification ${field}.`)
    return value
  }
  return {
    notifications: data.notifications.map(decodeItem),
    unreadCount: numeric(data.unread_count, "unread count"),
    page: numeric(meta.page, "page"),
    perPage: numeric(meta.per_page, "page size"),
    totalCount: numeric(meta.total_count, "total count"),
    totalPages: numeric(meta.total_pages, "total pages"),
  }
}

function endpoint(boundary: NotificationBoundary) {
  return boundary === "platform" ? "/api/v1/platform/notifications"
    : boundary === "owner" ? "/api/v1/owner/notifications"
      : "/api/v1/workforce/notifications"
}

async function request(boundary: NotificationBoundary, path: string, options: { method?: "GET" | "PATCH"; csrf?: boolean } = {}) {
  if (boundary === "platform") return platformRequest(path, options)
  if (boundary === "owner") return ownerRequest(path, options)
  return apiRequest(path, options)
}

async function readNotifications(boundary: NotificationBoundary, page: number, perPage = 20) {
  return decodePage(await request(boundary, `${endpoint(boundary)}?page=${page}&per_page=${perPage}`))
}

async function markNotificationRead(boundary: NotificationBoundary, notificationId: string) {
  await request(boundary, `${endpoint(boundary)}/${encodeURIComponent(notificationId)}/read`, { method: "PATCH", csrf: true })
}

async function markAllNotificationsRead(boundary: NotificationBoundary) {
  await request(boundary, `${endpoint(boundary)}/read-all`, { method: "PATCH", csrf: true })
}

export { markAllNotificationsRead, markNotificationRead, readNotifications }
export type { NotificationBoundary, NotificationItem, NotificationPage }
