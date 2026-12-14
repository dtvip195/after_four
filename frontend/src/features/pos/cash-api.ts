import { ApiRepresentationError, apiRequest } from "@/lib/api-client"
import { boolean, envelope, integer, oneOf, optionalString, record, resource, string } from "@/lib/contract-decoder"
import { decodeMoney } from "@/features/pos/lib/decode-money"
import { sensitiveCommandHeaders } from "@/features/pos/lib/action-step-up"

import type { CashMovementAuthorization, CashSession } from "@/features/pos/types/cash-management"

type CommandOptions = { idempotencyKey: string }

const cashSessionStatuses = ["open", "counting", "discrepancy_review", "handover_pending", "closed"] as const
const cashMovementTypes = ["top_up", "correction"] as const
const cashMovementStatuses = ["approved", "executed"] as const

function command(path: string, body: unknown, options: CommandOptions) {
  return apiRequest(path, {
    method: "POST",
    body,
    csrf: true,
    headers: { "Idempotency-Key": options.idempotencyKey },
  })
}

function decodeCashSession(value: unknown): CashSession {
  const item = resource(envelope(value).data, "cash_session")
  const attributes = item.attributes
  const handoverValue = attributes.pending_handover
  const handover = handoverValue === null ? null : record(handoverValue)
  return {
    id: item.id,
    branchId: string(attributes.branch_id),
    operatingDay: string(attributes.operating_day),
    sequence: integer(attributes.sequence),
    status: oneOf(attributes.status, cashSessionStatuses),
    custodianActorId: string(attributes.custodian_actor_id),
    openingExpected: decodeMoney(attributes.opening_expected),
    openingCounted: decodeMoney(attributes.opening_counted),
    expectedCash: decodeMoney(attributes.expected_cash),
    closingCounted: attributes.closing_counted === null ? null : decodeMoney(attributes.closing_counted),
    variance: attributes.variance === null ? null : decodeMoney(attributes.variance),
    countReason: optionalString(attributes.count_reason),
    discrepancyDisposition: optionalString(attributes.discrepancy_disposition),
    forcedClose: boolean(attributes.forced_close),
    forcedCloseReason: optionalString(attributes.forced_close_reason),
    movementCount: integer(attributes.movement_count),
    pendingHandover: handover && {
      id: string(handover.id),
      incomingActorId: string(handover.incoming_actor_id),
      actual: decodeMoney(handover.actual),
      variance: decodeMoney(handover.variance),
      requestedAt: string(handover.requested_at),
    },
    openedAt: string(attributes.opened_at),
    countedAt: optionalString(attributes.counted_at),
    closedAt: optionalString(attributes.closed_at),
  }
}

function decodeMovementAuthorization(value: unknown): CashMovementAuthorization {
  const item = resource(envelope(value).data, "cash_movement_authorization")
  const attributes = item.attributes
  const direction = integer(attributes.direction)
  if (direction !== -1 && direction !== 1) throw new ApiRepresentationError()
  return {
    id: item.id,
    cashSessionId: string(attributes.cash_session_id),
    movementType: oneOf(attributes.movement_type, cashMovementTypes),
    direction,
    amount: decodeMoney(attributes.amount),
    sourceClassification: string(attributes.source_classification),
    reason: string(attributes.reason),
    status: oneOf(attributes.status, cashMovementStatuses),
    approvedByActorId: string(attributes.approved_by_actor_id),
    executedByActorId: optionalString(attributes.executed_by_actor_id),
    approvedAt: string(attributes.approved_at),
    executedAt: optionalString(attributes.executed_at),
  }
}

async function readCashSession(branchId: string, signal?: AbortSignal) {
  const value = await apiRequest(`/api/v1/branches/${branchId}/cash-session`, { signal })
  const root = envelope(value)
  return root.data === null ? null : decodeCashSession(value)
}

async function openCashSession(branchId: string, openingAmount: string, reason: string | null, options: CommandOptions) {
  return decodeCashSession(await command(`/api/v1/branches/${branchId}/cash-sessions`, {
    data: { opening_amount: openingAmount, ...(reason ? { reason } : {}) },
  }, options))
}

async function countCashSession(branchId: string, actualAmount: string, reason: string | null, options: CommandOptions) {
  return decodeCashSession(await command(`/api/v1/branches/${branchId}/cash-session/counts`, {
    data: { actual_amount: actualAmount, ...(reason ? { reason } : {}) },
  }, options))
}

async function closeCashSession(branchId: string, options: CommandOptions) {
  return decodeCashSession(await command(`/api/v1/branches/${branchId}/cash-session/closes`, undefined, options))
}

async function forceCloseCashSession(branchId: string, actualAmount: string, reason: string, options: CommandOptions) {
  const data = { actual_amount: actualAmount, reason }
  const headers = await sensitiveCommandHeaders(branchId, "pos.cash.sessions.force_close", {
    resource_type: "cash_drawer",
    resource_reference: branchId,
    approval_decision: "force_close",
    attributes: data,
  }, options.idempotencyKey)
  return decodeCashSession(await apiRequest(`/api/v1/branches/${branchId}/cash-session/forced-closes`, {
    method: "POST", body: { data }, csrf: true, headers,
  }))
}

async function disposeCashDiscrepancy(branchId: string, classification: string, reason: string, options: CommandOptions) {
  const headers = await sensitiveCommandHeaders(branchId, "pos.cash.discrepancies.dispose", {
    resource_type: "cash_drawer",
    resource_reference: branchId,
    approval_decision: classification,
    attributes: { reason },
  }, options.idempotencyKey)
  return decodeCashSession(await apiRequest(`/api/v1/branches/${branchId}/cash-session/discrepancy-dispositions`, {
    method: "POST", body: { data: { classification, reason } }, csrf: true, headers,
  }))
}

async function requestCashHandover(branchId: string, incomingActorId: string, actualAmount: string, reason: string | null, options: CommandOptions) {
  return decodeCashSession(await command(`/api/v1/branches/${branchId}/cash-session/handovers`, {
    data: { incoming_actor_id: incomingActorId, actual_amount: actualAmount, ...(reason ? { reason } : {}) },
  }, options))
}

async function acceptCashHandover(branchId: string, handoverId: string, options: CommandOptions) {
  return decodeCashSession(await command(`/api/v1/branches/${branchId}/cash-handovers/${handoverId}/acceptances`, undefined, options))
}

async function authorizeCashMovement(branchId: string, input: {
  movementType: "top_up" | "correction"
  direction: -1 | 1
  amount: string
  sourceClassification: string
  reason: string
  evidenceDigest: string
  discrepancyId?: string
}, options: CommandOptions) {
  const data = {
    movement_type: input.movementType,
    direction: input.direction,
    amount: input.amount,
    source_classification: input.sourceClassification,
    reason: input.reason,
    evidence_digest: input.evidenceDigest,
    ...(input.discrepancyId ? { discrepancy_id: input.discrepancyId } : {}),
  }
  const headers = await sensitiveCommandHeaders(branchId, "pos.cash.movements.authorize", {
    resource_type: "cash_drawer",
    resource_reference: branchId,
    approval_decision: "authorize",
    attributes: data,
  }, options.idempotencyKey)
  return decodeMovementAuthorization(await apiRequest(
    `/api/v1/branches/${branchId}/cash-session/movement-authorizations`,
    { method: "POST", body: { data }, csrf: true, headers },
  ))
}

async function executeCashMovement(branchId: string, authorizationId: string, evidenceDigest: string, options: CommandOptions) {
  return decodeMovementAuthorization(await command(
    `/api/v1/branches/${branchId}/cash-movement-authorizations/${authorizationId}/executions`,
    { data: { evidence_digest: evidenceDigest } },
    options,
  ))
}

export {
  acceptCashHandover,
  authorizeCashMovement,
  closeCashSession,
  countCashSession,
  disposeCashDiscrepancy,
  executeCashMovement,
  forceCloseCashSession,
  openCashSession,
  readCashSession,
  requestCashHandover,
}
