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
  requestedByActorId: string
  approvedByActorId: string | null
  executedByActorId: string | null
  closedByActorId: string | null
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

type CancellationEligibilityBlocker =
  | "refund_required"
  | "financial_outcome_unknown"
  | "preparation_recovery_required"
  | "order_not_cancellable"

type OrderCancellationState = {
  cancellationCase: OrderCancellationCase | null
  eligibility: {
    cancellable: boolean
    blocker: CancellationEligibilityBlocker | null
  }
}

export type {
  CancellationEligibilityBlocker,
  OrderCancellationCase,
  OrderCancellationState,
  PreparationRemake,
}
