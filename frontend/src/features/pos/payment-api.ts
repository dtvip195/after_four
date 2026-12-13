import { ApiRepresentationError, apiRequest } from "@/lib/api-client"
import { array, boolean, envelope, optionalString, pageMeta, record, resource, string } from "@/lib/contract-decoder"
import { decodeMoney } from "@/features/pos/lib/decode-money"
import { sensitiveCommandHeaders } from "@/features/pos/lib/action-step-up"

import type {
  BankTransferInstructions,
  Page,
  PaymentActivity,
  PaymentRecovery,
  PaymentStatus,
  ReconciliationCase,
  Refund,
  Settlement,
} from "@/features/pos/types/operations"

type CommandOptions = { idempotencyKey: string }

const reconciliationStatuses = ["open", "approved", "rejected"] as const
const reconciliationClassifications = [
  "claim_only", "unmatched", "underpayment", "exact", "overpayment", "duplicate", "conflict",
] as const
const reconciliationSourceTypes = ["customer_claim", "bank_observation"] as const
const reconciliationDecisionOutcomes = ["approved", "rejected", "reopened"] as const
const reconciliationActions = ["approve", "reject", "reopen"] as const
const refundMethods = ["cash_manual", "bank_transfer_manual", "provider"] as const
const refundStatuses = ["requested", "approved", "execution_pending", "failed", "succeeded"] as const
const refundExecutionOutcomes = ["pending", "failed", "succeeded"] as const
const refundActions = ["approve", "execute"] as const
const bankTransferInstructionStates = [
  "ready", "configuration_required", "payment_already_settled", "order_not_eligible",
] as const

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

function decodeBankTransferInstructions(value: unknown): BankTransferInstructions {
  const item = resource(envelope(value).data, "bank_transfer_instructions")
  const attributes = item.attributes
  const beneficiaryValue = attributes.beneficiary
  const beneficiary = beneficiaryValue === null ? null : record(beneficiaryValue)
  const state = recoveryValue(attributes.state, bankTransferInstructionStates)
  if (state === "ready" && beneficiary === null) throw new ApiRepresentationError()
  if (state !== "ready" && beneficiary !== null) throw new ApiRepresentationError()
  const qrPayload = optionalString(attributes.qr)

  return {
    orderId: string(attributes.order_id),
    orderNumber: string(attributes.order_number),
    state,
    amount: decodeMoney(attributes.amount),
    transferReference: string(attributes.transfer_reference),
    qrPayload,
    beneficiary: beneficiary && {
      bankName: string(beneficiary.bank_name),
      accountHolder: string(beneficiary.account_holder),
      accountNumber: string(beneficiary.account_number),
    },
  }
}

async function readBankTransferInstructions(branchId: string, orderId: string) {
  return decodeBankTransferInstructions(await apiRequest(
    `/api/v1/branches/${branchId}/orders/${orderId}/bank-transfer-instructions`
  ))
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
  const data = {
    amount: input.amount,
    currency_code: input.currencyCode,
    external_reference: input.externalReference,
    evidence_digest: input.evidenceDigest,
    observed_at: input.observedAt,
  }
  const headers = source === "bank-observations"
    ? await sensitiveCommandHeaders(branchId, "pos.payments.bank.observe", {
      resource_type: "order_payment",
      resource_reference: orderId,
      approval_decision: "observe",
      attributes: data,
    }, options.idempotencyKey)
    : commandHeaders(options)
  return decodeReconciliation(await apiRequest(
    `/api/v1/branches/${branchId}/orders/${orderId}/payment-evidence/${source}`,
    {
      method: "POST",
      csrf: true,
      headers,
      body: { data },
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
  const approvalDecision = decision === "approvals"
    ? "approve"
    : decision === "rejections" ? "rejected" : "reopened"
  const attributes: Record<string, string | null> = { order_id: orderId }
  if (decision !== "approvals") attributes.reason_code = reasonCode
  const headers = await sensitiveCommandHeaders(branchId, "pos.payments.reconciliation.approve", {
    resource_type: "payment_reconciliation_case",
    resource_reference: caseId,
    approval_decision: approvalDecision,
    attributes,
  }, options.idempotencyKey)
  return decodeReconciliation(await apiRequest(
    `/api/v1/branches/${branchId}/orders/${orderId}/payment-reconciliation-cases/${caseId}/${decision}`,
    {
      method: "POST",
      csrf: true,
      headers,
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

async function refundCommand(
  path: string,
  body: unknown,
  headers: Record<string, string>,
) {
  return decodeRefund(await apiRequest(path, {
    method: "POST",
    body,
    csrf: true,
    headers,
  }))
}

function requestRefund(branchId: string, orderId: string, amount: string, options: CommandOptions) {
  return refundCommand(
    `/api/v1/branches/${branchId}/orders/${orderId}/refunds`,
    { data: { amount } },
    commandHeaders(options),
  )
}

async function approveRefund(branchId: string, orderId: string, refundId: string, options: CommandOptions) {
  const headers = await sensitiveCommandHeaders(branchId, "pos.payments.refund.approve", {
    resource_type: "payment_refund",
    resource_reference: refundId,
    approval_decision: "approve",
    attributes: { order_id: orderId },
  }, options.idempotencyKey)
  return refundCommand(
    `/api/v1/branches/${branchId}/orders/${orderId}/refunds/${refundId}/approvals`,
    undefined,
    headers,
  )
}

async function executeRefund(branchId: string, orderId: string, refundId: string, input: { evidenceDigest?: string; externalReference?: string }, options: CommandOptions) {
  const data = {
    ...(input.evidenceDigest ? { evidence_digest: input.evidenceDigest } : {}),
    ...(input.externalReference ? { external_reference: input.externalReference } : {}),
  }
  const headers = await sensitiveCommandHeaders(branchId, "pos.payments.refund.execute", {
    resource_type: "payment_refund",
    resource_reference: refundId,
    approval_decision: "execute",
    attributes: { order_id: orderId, ...data },
  }, options.idempotencyKey)
  return refundCommand(
    `/api/v1/branches/${branchId}/orders/${orderId}/refunds/${refundId}/executions`,
    { data },
    headers,
  )
}

async function beginRefundExecution(branchId: string, orderId: string, refundId: string, options: CommandOptions) {
  const headers = await sensitiveCommandHeaders(branchId, "pos.payments.refund.execute", {
    resource_type: "payment_refund",
    resource_reference: refundId,
    approval_decision: "execute",
    attributes: { order_id: orderId },
  }, options.idempotencyKey)
  return refundCommand(
    `/api/v1/branches/${branchId}/orders/${orderId}/refunds/${refundId}/executions`,
    { data: {} },
    headers,
  )
}

async function failRefund(branchId: string, orderId: string, refundId: string, reasonCode: string, options: CommandOptions) {
  const headers = await sensitiveCommandHeaders(branchId, "pos.payments.refund.execute", {
    resource_type: "payment_refund",
    resource_reference: refundId,
    approval_decision: "record_failure",
    attributes: { order_id: orderId, failure_reason: reasonCode },
  }, options.idempotencyKey)
  return refundCommand(
    `/api/v1/branches/${branchId}/orders/${orderId}/refunds/${refundId}/execution-failures`,
    { data: { reason_code: reasonCode } },
    headers,
  )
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

function decodePaymentRecovery(value: unknown): PaymentRecovery {
  const item = resource(envelope(value).data, "payment_recovery")
  const attributes = item.attributes
  const complete = boolean(attributes.complete)
  if (!complete) throw new ApiRepresentationError()
  return {
    orderId: string(attributes.order_id),
    recoveredAt: string(attributes.recovered_at),
    complete,
    reconciliationCases: array(attributes.reconciliation_cases).map((value) => {
      const recoveryCase = record(value)
      const evidence = record(recoveryCase.evidence)
      return {
        id: string(recoveryCase.id),
        status: recoveryValue(recoveryCase.status, reconciliationStatuses),
        classification: recoveryValue(recoveryCase.classification, reconciliationClassifications),
        evidence: {
          id: string(evidence.id),
          recordedAt: string(evidence.recorded_at),
          sourceType: recoveryValue(evidence.source_type, reconciliationSourceTypes),
          classification: recoveryValue(evidence.classification, reconciliationClassifications),
          amount: decodeMoney(evidence.amount),
          actorId: string(evidence.actor_id),
        },
        decisions: array(recoveryCase.decisions).map((decisionValue) => {
          const decision = record(decisionValue)
          return {
            id: string(decision.id),
            decidedAt: string(decision.decided_at),
            outcome: recoveryValue(decision.outcome, reconciliationDecisionOutcomes),
            actorId: string(decision.actor_id),
          }
        }),
        availableActions: array(recoveryCase.available_actions).map((action) =>
          recoveryValue(action, reconciliationActions)
        ),
        interventionRequired: boolean(recoveryCase.intervention_required),
      }
    }),
    refunds: array(attributes.refunds).map((value) => {
      const refund = record(value)
      return {
        id: string(refund.id),
        requestedAt: string(refund.requested_at),
        requestedByActorId: string(refund.requested_by_actor_id),
        amount: decodeMoney(refund.amount),
        method: recoveryValue(refund.method, refundMethods),
        status: recoveryValue(refund.status, refundStatuses),
        approvedAt: optionalString(refund.approved_at),
        approvedByActorId: optionalString(refund.approved_by_actor_id),
        executionAttempts: array(refund.execution_attempts).map((attemptValue) => {
          const attempt = record(attemptValue)
          return {
            id: string(attempt.id),
            executedAt: string(attempt.executed_at),
            outcome: recoveryValue(attempt.outcome, refundExecutionOutcomes),
            method: recoveryValue(attempt.method, refundMethods),
            failureCode: optionalString(attempt.failure_code),
            actorId: string(attempt.actor_id),
          }
        }),
        latestFailureCode: optionalString(refund.latest_failure_code),
        availableActions: array(refund.available_actions).map((action) =>
          recoveryValue(action, refundActions)
        ),
        interventionRequired: boolean(refund.intervention_required),
      }
    }),
  }
}

function recoveryValue<const Values extends readonly string[]>(
  value: unknown,
  allowed: Values,
): Values[number] {
  const candidate = string(value)
  if (!allowed.some((allowedValue) => allowedValue === candidate)) {
    throw new ApiRepresentationError()
  }
  return candidate as Values[number]
}

async function readPaymentRecovery(branchId: string, orderId: string) {
  return decodePaymentRecovery(await apiRequest(
    `/api/v1/branches/${branchId}/orders/${orderId}/payment-recovery`
  ))
}

export {
  approveRefund,
  beginRefundExecution,
  confirmCash,
  decideReconciliation,
  decodePaymentRecovery,
  executeRefund,
  failRefund,
  readBankTransferInstructions,
  readPaymentActivity,
  readPaymentRecovery,
  readPaymentStatus,
  recordPaymentEvidence,
  requestRefund,
}
export type { EvidenceInput }
