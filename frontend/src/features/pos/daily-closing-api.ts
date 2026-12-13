import { ApiRepresentationError, apiRequest } from "@/lib/api-client"
import { array, boolean, envelope, integer, optionalString, record, resource, string } from "@/lib/contract-decoder"
import { decodeMoney } from "@/features/pos/lib/decode-money"
import { sensitiveCommandHeaders } from "@/features/pos/lib/action-step-up"

import type {
  DailyClosingBlocker,
  DailyClosingReport,
  DailyClosingSnapshot,
  DailyClosingSourceCounts,
  DailyClosingSourceReferences,
  DailyClosingTotals,
} from "@/features/pos/types/daily-closing"

type CommandOptions = { idempotencyKey: string }

function strings(value: unknown) {
  return array(value).map(string)
}

function decodeReferences(value: unknown): DailyClosingSourceReferences {
  const item = record(value)
  return {
    successfulPaymentAttemptIds: strings(item.successful_payment_attempt_ids),
    successfulRefundIds: strings(item.successful_refund_ids),
    cashSessionIds: strings(item.cash_session_ids),
    cashMovementIds: strings(item.cash_movement_ids),
    cancellationCaseIds: strings(item.cancellation_case_ids),
    remakeIds: strings(item.remake_ids),
  }
}

function decodeCounts(value: unknown): DailyClosingSourceCounts {
  const item = record(value)
  return {
    successfulPaymentAttempts: integer(item.successful_payment_attempts),
    successfulRefunds: integer(item.successful_refunds),
    cashSessions: integer(item.cash_sessions),
    cashMovements: integer(item.cash_movements),
    cancellationCases: integer(item.cancellation_cases),
    remakes: integer(item.remakes),
  }
}

function decodeTotals(value: unknown): DailyClosingTotals {
  const item = record(value)
  return {
    grossSettledSales: decodeMoney(item.gross_settled_sales),
    successfulRefunds: decodeMoney(item.successful_refunds),
    netSettledSales: decodeMoney(item.net_settled_sales),
    cashReceipts: decodeMoney(item.cash_receipts),
    verifiedBankReceipts: decodeMoney(item.verified_bank_receipts),
    cashRefundPayouts: decodeMoney(item.cash_refund_payouts),
    bankRefundPayouts: decodeMoney(item.bank_refund_payouts),
    cashMovementReceipts: decodeMoney(item.cash_movement_receipts),
    cashMovementRefunds: decodeMoney(item.cash_movement_refunds),
    cashTopUps: decodeMoney(item.cash_top_ups),
    drawerClosingExpected: decodeMoney(item.drawer_closing_expected),
    drawerClosingActual: decodeMoney(item.drawer_closing_actual),
    drawerVariance: decodeMoney(item.drawer_variance),
    unpaidCancellations: integer(item.unpaid_cancellations),
    paidCancellations: integer(item.paid_cancellations),
    remakes: integer(item.remakes),
    completedRemakes: integer(item.completed_remakes),
  }
}

function decodeBlocker(value: unknown): DailyClosingBlocker {
  const item = record(value)
  return { code: string(item.code), count: integer(item.count) }
}

function decodeReport(value: unknown): DailyClosingReport {
  const item = record(value)
  const kind = string(item.report_kind)
  if (kind !== "provisional" && kind !== "final" && kind !== "correction") {
    throw new ApiRepresentationError()
  }
  return {
    id: string(item.id),
    operatingDay: string(item.operating_day),
    revision: integer(item.revision),
    reportKind: kind,
    timezoneName: string(item.timezone_name),
    cutoffMinutes: integer(item.cutoff_minutes),
    windowStart: string(item.window_start),
    windowEnd: string(item.window_end),
    sourceCutoff: string(item.source_cutoff),
    sourceReferences: decodeReferences(item.source_references),
    sourceCounts: decodeCounts(item.source_counts),
    totals: decodeTotals(item.totals),
    blockers: array(item.blockers).map(decodeBlocker),
    sourceRevisionDigest: string(item.source_revision_digest),
    sourceFingerprint: string(item.source_fingerprint),
    preparedByActorId: string(item.prepared_by_actor_id),
    finalizedByActorId: optionalString(item.finalized_by_actor_id),
    supersedesReportId: optionalString(item.supersedes_report_id),
    createdAt: string(item.created_at),
  }
}

function decodeSnapshot(value: unknown): DailyClosingSnapshot {
  const item = resource(envelope(value).data, "daily_closing")
  const latest = item.attributes.latest
  return {
    latest: latest === null ? null : decodeReport(latest),
    history: array(item.attributes.history).map(decodeReport),
    replayed: boolean(item.attributes.replayed),
  }
}

async function readDailyClosing(branchId: string, operatingDay: string, signal?: AbortSignal) {
  const query = new URLSearchParams({ operating_day: operatingDay })
  return decodeSnapshot(await apiRequest(`/api/v1/branches/${branchId}/daily-closing?${query}`, { signal }))
}

async function commandDailyClosing(
  branchId: string,
  operatingDay: string,
  operation: "provisional" | "finalization",
  options: CommandOptions,
) {
  const query = new URLSearchParams({ operating_day: operatingDay })
  const headers = operation === "finalization"
    ? await sensitiveCommandHeaders(branchId, "pos.reporting.daily_close.finalize", {
      resource_type: "daily_closing",
      resource_reference: operatingDay,
      approval_decision: "finalize",
      attributes: {},
    }, options.idempotencyKey)
    : { "Idempotency-Key": options.idempotencyKey }
  return decodeSnapshot(await apiRequest(`/api/v1/branches/${branchId}/daily-closing/${operation}?${query}`, {
    method: "POST",
    csrf: true,
    headers,
    body: { data: {} },
  }))
}

function prepareDailyClosing(branchId: string, operatingDay: string, options: CommandOptions) {
  return commandDailyClosing(branchId, operatingDay, "provisional", options)
}

function finalizeDailyClosing(branchId: string, operatingDay: string, options: CommandOptions) {
  return commandDailyClosing(branchId, operatingDay, "finalization", options)
}

export { decodeSnapshot as decodeDailyClosingSnapshot, finalizeDailyClosing, prepareDailyClosing, readDailyClosing }
