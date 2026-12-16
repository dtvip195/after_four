import type { Money } from "@/features/pos/types/operations"

type OrderCancellationCase = {
  id: string
  orderId: string
  status: "awaiting_approval" | "executed" | "closed"
  orderStatusSnapshot: string
  paymentStateSnapshot: "unpaid" | "paid" | "unknown"
  preparationStateSnapshot: "none" | "queued" | "in_progress" | "completed"
  refundRequired: Money
  reason: string
  requestedAt: string
  approvedAt: string | null
  executedAt: string | null
  closedAt: string | null
}

type PreparationRemake = {
  id: string
  originalPreparationItemId: string
  status: "requested" | "approved" | "queued" | "completed" | "cancelled"
  reason: string
  requestedAt: string
  approvedAt: string | null
  queuedAt: string | null
  completedAt: string | null
}

export type { OrderCancellationCase, PreparationRemake }
