import { apiRequest } from "@/lib/api-client"
import { array, boolean, envelope, oneOf, optionalString, record, resource, string } from "@/lib/contract-decoder"
import { decodeMoney } from "@/features/pos/lib/decode-money"
import { sensitiveCommandHeaders } from "@/features/pos/lib/action-step-up"

import type { OrderCancellationCase, OrderCancellationState, PreparationRemake } from "@/features/pos/types/operational-recovery"

type CommandOptions = { idempotencyKey: string }

const cancellationStatuses = ["awaiting_approval", "executed", "closed"] as const
const paymentStates = ["unpaid", "paid", "unknown"] as const
const preparationStates = ["none", "queued", "in_progress", "completed"] as const
const remakeStatuses = ["requested", "approved", "queued", "completed", "cancelled"] as const
const cancellationBlockers = [
  "refund_required",
  "financial_outcome_unknown",
  "preparation_recovery_required",
  "order_not_cancellable",
] as const

function headers(options: CommandOptions) { return { "Idempotency-Key": options.idempotencyKey } }

function decodeCancellation(value: unknown): OrderCancellationCase {
  const item = resource(value, "order_cancellation_case")
  const attributes = item.attributes
  return {
    id: item.id,
    orderId: string(attributes.order_id),
    status: oneOf(attributes.status, cancellationStatuses),
    orderStatusSnapshot: string(attributes.order_status_snapshot),
    paymentStateSnapshot: oneOf(attributes.payment_state_snapshot, paymentStates),
    preparationStateSnapshot: oneOf(attributes.preparation_state_snapshot, preparationStates),
    refundRequired: decodeMoney(attributes.refund_required),
    reason: string(attributes.reason),
    requestedByActorId: string(attributes.requested_by_actor_id),
    approvedByActorId: optionalString(attributes.approved_by_actor_id),
    executedByActorId: optionalString(attributes.executed_by_actor_id),
    closedByActorId: optionalString(attributes.closed_by_actor_id),
    requestedAt: string(attributes.requested_at),
    approvedAt: optionalString(attributes.approved_at),
    executedAt: optionalString(attributes.executed_at),
    closedAt: optionalString(attributes.closed_at),
  }
}

function decodeRemake(value: unknown): PreparationRemake {
  const item = resource(value, "preparation_remake")
  const attributes = item.attributes
  return {
    id: item.id,
    originalPreparationItemId: string(attributes.original_preparation_item_id),
    status: oneOf(attributes.status, remakeStatuses),
    reason: string(attributes.reason),
    requestedAt: string(attributes.requested_at),
    approvedAt: optionalString(attributes.approved_at),
    queuedAt: optionalString(attributes.queued_at),
    completedAt: optionalString(attributes.completed_at),
  }
}

async function readCancellation(branchId: string, orderId: string) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/orders/${orderId}/cancellation`))
  const state = record(root.data)
  const eligibility = record(state.eligibility)
  return {
    cancellationCase: state.cancellation_case === null
      ? null
      : decodeCancellation(state.cancellation_case),
    eligibility: {
      cancellable: boolean(eligibility.cancellable),
      blocker: eligibility.blocker === null
        ? null
        : oneOf(eligibility.blocker, cancellationBlockers),
    },
  } satisfies OrderCancellationState
}

async function requestCancellation(branchId: string, orderId: string, reason: string, options: CommandOptions) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/orders/${orderId}/cancellations`, {
    method: "POST", csrf: true, headers: headers(options), body: { data: { reason } },
  }))
  return decodeCancellation(root.data)
}

async function cancellationTransition(branchId: string, orderId: string, caseId: string, transition: "approvals" | "closures", options: CommandOptions) {
  const actionCode = transition === "approvals"
    ? "pos.orders.cancel.approve"
    : "pos.orders.exceptions.close"
  const commandHeaders = await sensitiveCommandHeaders(branchId, actionCode, {
    resource_type: "order_cancellation_case",
    resource_reference: caseId,
    approval_decision: transition === "approvals" ? "approve" : "close",
    attributes: { order_id: orderId },
  }, options.idempotencyKey)
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/orders/${orderId}/cancellations/${caseId}/${transition}`, {
    method: "POST", csrf: true, headers: commandHeaders,
  }))
  return decodeCancellation(root.data)
}

async function readRemakes(branchId: string, orderId: string, caseId: string) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/orders/${orderId}/cancellations/${caseId}/remakes`))
  return array(root.data).map(decodeRemake)
}

async function requestRemake(branchId: string, orderId: string, caseId: string, itemId: string, reason: string, options: CommandOptions) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/orders/${orderId}/cancellations/${caseId}/remakes`, {
    method: "POST", csrf: true, headers: headers(options),
    body: { data: { original_preparation_item_id: itemId, reason } },
  }))
  return decodeRemake(root.data)
}

async function remakeTransition(branchId: string, orderId: string, caseId: string, remakeId: string, transition: "approvals" | "queues" | "completions", options: CommandOptions) {
  const commandHeaders = transition === "approvals"
    ? await sensitiveCommandHeaders(branchId, "pos.preparation.remakes.approve", {
      resource_type: "preparation_remake",
      resource_reference: remakeId,
      approval_decision: "approve",
      attributes: { order_id: orderId, case_id: caseId },
    }, options.idempotencyKey)
    : headers(options)
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/orders/${orderId}/cancellations/${caseId}/remakes/${remakeId}/${transition}`, {
    method: "POST", csrf: true, headers: commandHeaders,
  }))
  return decodeRemake(root.data)
}

export { cancellationTransition, readCancellation, readRemakes, remakeTransition, requestCancellation, requestRemake }
