import { apiRequest } from "@/lib/api-client"
import { array, envelope, optionalString, pageMeta, record, resource, string } from "@/lib/contract-decoder"
import { decodeMoney } from "@/features/pos/lib/decode-money"

import type {
  Page,
  PaymentActivity,
  PaymentStatus,
  ReconciliationCase,
  Refund,
  Settlement,
} from "@/features/pos/types/operations"

type CommandOptions = { idempotencyKey: string }

function commandHeaders(options: CommandOptions) {
  return { "Idempotency-Key": options.idempotencyKey }
}

function decodePaymentStatus(value: unknown): PaymentStatus {
  const item = resource(envelope(value).data, "payment_status")
  const attributes = item.attributes
  const amounts = record(attributes.amounts)
  return {
    id: item.id,
    orderId: string(attributes.order_id),
    fundingStatus: string(attributes.funding_status),
    attemptActivity: string(attributes.attempt_activity),
    amounts: {
      target: decodeMoney(amounts.target),
      successful: decodeMoney(amounts.successful),
      refunded: decodeMoney(amounts.refunded),
    },
    fullySettledAt: optionalString(attributes.fully_settled_at),
    updatedAt: string(attributes.updated_at),
  }
}

async function readPaymentStatus(branchId: string, orderId: string) {
  return decodePaymentStatus(await apiRequest(`/api/v1/branches/${branchId}/orders/${orderId}/payment`))
}

function decodeSettlement(value: unknown): Settlement {
  const item = resource(envelope(value).data, "payment_settlement")
  const attributes = item.attributes
  return {
    id: item.id,
    orderId: string(attributes.order_id),
    method: string(attributes.method),
    fundingStatus: string(attributes.funding_status),
    attemptActivity: string(attributes.attempt_activity),
    amount: decodeMoney(attributes.amount),
    attemptStatus: string(attributes.attempt_status),
    fullySettledAt: optionalString(attributes.fully_settled_at),
    preparationStatus: optionalString(attributes.preparation_status),
    reviewStatus: optionalString(attributes.review_status),
  }
}

async function confirmCash(branchId: string, orderId: string, options: CommandOptions) {
  return decodeSettlement(await apiRequest(
    `/api/v1/branches/${branchId}/orders/${orderId}/payment-attempts/cash-confirmations`,
    { method: "POST", csrf: true, headers: commandHeaders(options) }
  ))
}

function decodeReconciliation(value: unknown): ReconciliationCase {
  const item = resource(envelope(value).data, "payment_reconciliation_case")
  const attributes = item.attributes
  const evidence = record(attributes.evidence)
  return {
    id: item.id,
    orderId: string(attributes.order_id),
    paymentId: string(attributes.payment_id),
    status: string(attributes.status),
    classification: string(attributes.classification),
    evidence: {
      id: string(evidence.id),
      sourceType: string(evidence.source_type),
      amount: decodeMoney(evidence.amount),
      observedAt: string(evidence.observed_at),
    },
    openedAt: string(attributes.opened_at),
    resolvedAt: optionalString(attributes.resolved_at),
  }
}

type EvidenceInput = {
  amount: string
  currencyCode: string
  externalReference: string
  evidenceDigest: string
  observedAt: string
}

async function recordPaymentEvidence(
  source: "customer-claims" | "bank-observations",
  branchId: string,
  orderId: string,
  input: EvidenceInput,
  options: CommandOptions
) {
  return decodeReconciliation(await apiRequest(
    `/api/v1/branches/${branchId}/orders/${orderId}/payment-evidence/${source}`,
    {
      method: "POST",
      csrf: true,
      headers: commandHeaders(options),
      body: { data: {
        amount: input.amount,
        currency_code: input.currencyCode,
        external_reference: input.externalReference,
        evidence_digest: input.evidenceDigest,
        observed_at: input.observedAt,
      } },
    }
  ))
}

async function decideReconciliation(
  decision: "approvals" | "rejections" | "reopenings",
  branchId: string,
  orderId: string,
  caseId: string,
  reasonCode: string | null,
  options: CommandOptions
) {
  return decodeReconciliation(await apiRequest(
    `/api/v1/branches/${branchId}/orders/${orderId}/payment-reconciliation-cases/${caseId}/${decision}`,
    {
      method: "POST",
      csrf: true,
      headers: commandHeaders(options),
      body: decision === "approvals" ? undefined : { data: { reason_code: reasonCode } },
    }
  ))
}

function decodeRefund(value: unknown): Refund {
  const item = resource(envelope(value).data, "payment_refund")
  const attributes = item.attributes
  return {
    id: item.id,
    orderId: string(attributes.order_id),
    paymentId: string(attributes.payment_id),
    status: string(attributes.status),
    method: string(attributes.method),
    amount: decodeMoney(attributes.amount),
    requestedAt: string(attributes.requested_at),
    approvedAt: optionalString(attributes.approved_at),
    succeededAt: optionalString(attributes.succeeded_at),
    latestFailureCode: optionalString(attributes.latest_failure_code),
  }
}

async function refundCommand(path: string, body: unknown, options: CommandOptions) {
  return decodeRefund(await apiRequest(path, {
    method: "POST",
    body,
    csrf: true,
    headers: commandHeaders(options),
  }))
}

function requestRefund(branchId: string, orderId: string, amount: string, options: CommandOptions) {
  return refundCommand(`/api/v1/branches/${branchId}/orders/${orderId}/refunds`, { data: { amount } }, options)
}

function approveRefund(branchId: string, orderId: string, refundId: string, options: CommandOptions) {
  return refundCommand(`/api/v1/branches/${branchId}/orders/${orderId}/refunds/${refundId}/approvals`, undefined, options)
}

function executeRefund(branchId: string, orderId: string, refundId: string, input: { evidenceDigest?: string; externalReference?: string }, options: CommandOptions) {
  return refundCommand(`/api/v1/branches/${branchId}/orders/${orderId}/refunds/${refundId}/executions`, {
    data: { evidence_digest: input.evidenceDigest, external_reference: input.externalReference },
  }, options)
}

function failRefund(branchId: string, orderId: string, refundId: string, reasonCode: string, options: CommandOptions) {
  return refundCommand(`/api/v1/branches/${branchId}/orders/${orderId}/refunds/${refundId}/execution-failures`, {
    data: { reason_code: reasonCode },
  }, options)
}

function decodePaymentActivityResource(value: unknown): PaymentActivity {
  const item = resource(value)
  const attributes = item.attributes
  return {
    id: item.id,
    type: item.type,
    occurredAt: string(attributes.occurred_at),
    status: optionalString(attributes.status),
    method: optionalString(attributes.method),
    actorId: optionalString(attributes.actor_id),
    relatedId: optionalString(attributes.related_id),
    failureCode: optionalString(attributes.failure_code),
    amount: attributes.amount === undefined ? null : decodeMoney(attributes.amount),
  }
}

async function readPaymentActivity(branchId: string, orderId: string, after: string | null = null): Promise<Page<PaymentActivity>> {
  const query = new URLSearchParams({ "page[limit]": "50" })
  if (after) query.set("page[after]", after)
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/orders/${orderId}/payment-activity?${query}`))
  return { items: array(root.data).map(decodePaymentActivityResource), ...pageMeta(root.meta) }
}

export {
  approveRefund,
  confirmCash,
  decideReconciliation,
  executeRefund,
  failRefund,
  readPaymentActivity,
  readPaymentStatus,
  recordPaymentEvidence,
  requestRefund,
}
export type { EvidenceInput }
