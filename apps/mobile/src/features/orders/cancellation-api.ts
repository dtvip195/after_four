import type { Money } from "@after-four/contracts"

import { apiRequest } from "@/infrastructure/api/api-client"
import { envelope, oneOf, optionalString, resource, string } from "@/infrastructure/api/contract-decoder"
import { decodeMoney } from "@/features/orders/money"
import type { CommandDispatchContext } from "@/features/command-recovery/application/command-intent"

const statuses = ["awaiting_approval", "executed", "closed"] as const
const paymentStates = ["unpaid", "paid", "unknown"] as const
const preparationStates = ["none", "queued", "in_progress", "completed"] as const

type CancellationCase = {
  id: string
  orderId: string
  status: typeof statuses[number]
  orderStatusSnapshot: string
  paymentStateSnapshot: typeof paymentStates[number]
  preparationStateSnapshot: typeof preparationStates[number]
  refundRequired: Money
  reason: string
  requestedAt: string
  approvedAt: string | null
  executedAt: string | null
  closedAt: string | null
}

function decodeCancellationResource(value: unknown): CancellationCase {
  const item = resource(value, "order_cancellation_case")
  const attributes = item.attributes
  return {
    id: item.id,
    orderId: string(attributes.order_id),
    status: oneOf(attributes.status, statuses),
    orderStatusSnapshot: string(attributes.order_status_snapshot),
    paymentStateSnapshot: oneOf(attributes.payment_state_snapshot, paymentStates),
    preparationStateSnapshot: oneOf(attributes.preparation_state_snapshot, preparationStates),
    refundRequired: decodeMoney(attributes.refund_required),
    reason: string(attributes.reason),
    requestedAt: string(attributes.requested_at),
    approvedAt: optionalString(attributes.approved_at),
    executedAt: optionalString(attributes.executed_at),
    closedAt: optionalString(attributes.closed_at),
  }
}

async function readCancellation(branchId: string, orderId: string) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/orders/${orderId}/cancellation`))
  return root.data === null ? null : decodeCancellationResource(root.data)
}

async function requestCancellation(branchId: string, orderId: string, reason: string, command: CommandDispatchContext) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/orders/${orderId}/cancellations`, {
    method: "POST",
    headers: { "Idempotency-Key": command.idempotencyKey },
    body: { data: { reason } },
    commandLifecycle: command.transportLifecycle,
  }))
  return decodeCancellationResource(root.data)
}

export { decodeCancellationResource, readCancellation, requestCancellation }
export type { CancellationCase }
