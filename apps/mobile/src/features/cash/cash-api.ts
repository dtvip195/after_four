import type { Money } from "@after-four/contracts"

import { apiRequest } from "@/infrastructure/api/api-client"
import { boolean, envelope, integer, oneOf, optionalString, resource, string } from "@/infrastructure/api/contract-decoder"
import { decodeMoney } from "@/features/orders/money"
import type { CommandDispatchContext } from "@/features/command-recovery/application/command-intent"

const statuses = ["open", "counting", "discrepancy_review", "handover_pending", "closed"] as const

type CashSession = {
  id: string
  branchId: string
  operatingDay: string
  sequence: number
  status: typeof statuses[number]
  custodianActorId: string
  openingExpected: Money
  openingCounted: Money
  expectedCash: Money
  closingCounted: Money | null
  variance: Money | null
  countReason: string | null
  forcedClose: boolean
  openedAt: string
  countedAt: string | null
  closedAt: string | null
}

function decodeCashSession(value: unknown): CashSession {
  const item = resource(envelope(value).data, "cash_session")
  const attributes = item.attributes
  return {
    id: item.id,
    branchId: string(attributes.branch_id),
    operatingDay: string(attributes.operating_day),
    sequence: integer(attributes.sequence),
    status: oneOf(attributes.status, statuses),
    custodianActorId: string(attributes.custodian_actor_id),
    openingExpected: decodeMoney(attributes.opening_expected),
    openingCounted: decodeMoney(attributes.opening_counted),
    expectedCash: decodeMoney(attributes.expected_cash),
    closingCounted: attributes.closing_counted === null ? null : decodeMoney(attributes.closing_counted),
    variance: attributes.variance === null ? null : decodeMoney(attributes.variance),
    countReason: optionalString(attributes.count_reason),
    forcedClose: boolean(attributes.forced_close),
    openedAt: string(attributes.opened_at),
    countedAt: optionalString(attributes.counted_at),
    closedAt: optionalString(attributes.closed_at),
  }
}

async function readCashSession(branchId: string) {
  const value = await apiRequest(`/api/v1/branches/${branchId}/cash-session`)
  const root = envelope(value)
  return root.data === null ? null : decodeCashSession(value)
}

async function cashCommand(branchId: string, path: string, body: unknown, command: CommandDispatchContext) {
  return decodeCashSession(await apiRequest(`/api/v1/branches/${branchId}/${path}`, {
    method: "POST",
    headers: { "Idempotency-Key": command.idempotencyKey },
    body,
    commandLifecycle: command.transportLifecycle,
  }))
}

function openCashSession(branchId: string, amount: string, reason: string | null, command: CommandDispatchContext) {
  return cashCommand(branchId, "cash-sessions", { data: { opening_amount: amount, ...(reason ? { reason } : {}) } }, command)
}

function countCashSession(branchId: string, amount: string, reason: string | null, command: CommandDispatchContext) {
  return cashCommand(branchId, "cash-session/counts", { data: { actual_amount: amount, ...(reason ? { reason } : {}) } }, command)
}

export { countCashSession, decodeCashSession, openCashSession, readCashSession }
export type { CashSession }
