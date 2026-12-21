import { messages } from "@after-four/contracts"

import { asRecord } from "@/lib/representation"

type NotificationRequest = (path: string, options?: { method?: "GET" | "PATCH"; csrf?: boolean; notifySessionExpired?: boolean }) => Promise<unknown>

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

type NotificationClient = {
  read: (page: number, perPage?: number) => Promise<NotificationPage>
  markRead: (notificationId: string) => Promise<void>
  markAllRead: () => Promise<void>
}

function requiredString(value: unknown, _field: string) {
  if (typeof value !== "string" || value.length === 0) throw new Error(messages.common.errors.invalid_response)
  return value
}

function optionalString(value: unknown) {
  return typeof value === "string" && value.length > 0 ? value : null
}

function decodeItem(value: unknown): NotificationItem {
  const item = asRecord(value)
  const severity = requiredString(item.severity, "severity")
  if (!(["info", "important", "critical"] as string[]).includes(severity)) throw new Error(messages.notifications.errors.notification_severity_invalid)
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
  if (!Array.isArray(data.notifications)) throw new Error(messages.notifications.errors.notification_list_invalid)
  const numeric = (value: unknown, _field: string) => {
    if (typeof value !== "number" || !Number.isInteger(value) || value < 0) throw new Error(messages.common.errors.invalid_response)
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

function createNotificationClient(
  endpoint: string,
  request: NotificationRequest,
  shouldNotifySessionExpired: () => boolean = () => true,
  notifySessionExpiredOnRead = true,
): NotificationClient {
  const requestWithSessionPolicy = (
    path: string,
    options: { method?: "GET" | "PATCH"; csrf?: boolean } = {},
    notifySessionExpired = shouldNotifySessionExpired(),
  ) => request(path, { ...options, notifySessionExpired })
  return {
    async read(page, perPage = 20) {
      return decodePage(await requestWithSessionPolicy(
        `${endpoint}?page=${page}&per_page=${perPage}`,
        {},
        notifySessionExpiredOnRead && shouldNotifySessionExpired(),
      ))
    },
    async markRead(notificationId) {
      await requestWithSessionPolicy(`${endpoint}/${encodeURIComponent(notificationId)}/read`, {
        method: "PATCH", csrf: true,
      })
    },
    async markAllRead() {
      await requestWithSessionPolicy(`${endpoint}/read-all`, { method: "PATCH", csrf: true })
    },
  }
}

export { createNotificationClient }
export type { NotificationClient, NotificationItem, NotificationPage, NotificationRequest }
