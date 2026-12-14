import type { BankTransferInstructions, PaymentStatus, Settlement } from "@after-four/contracts"

import { ApiRepresentationError } from "@/infrastructure/api/errors"
import { apiRequest } from "@/infrastructure/api/api-client"
import { envelope, oneOf, optionalString, record, resource, string } from "@/infrastructure/api/contract-decoder"
import { decodeMoney } from "@/features/orders/money"
import type { CommandDispatchContext } from "@/features/command-recovery/application/command-intent"

const instructionStates = [
  "ready",
  "configuration_required",
  "payment_already_settled",
  "order_not_eligible",
] as const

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

function decodeBankInstructions(value: unknown): BankTransferInstructions {
  const item = resource(envelope(value).data, "bank_transfer_instructions")
  const attributes = item.attributes
  const state = oneOf(attributes.state, instructionStates)
  const rawBeneficiary = attributes.beneficiary
  const beneficiary = rawBeneficiary === null ? null : record(rawBeneficiary)
  if ((state === "ready") !== (beneficiary !== null)) throw new ApiRepresentationError()
  return {
    orderId: string(attributes.order_id),
    orderNumber: string(attributes.order_number),
    state,
    amount: decodeMoney(attributes.amount),
    transferReference: string(attributes.transfer_reference),
    qrPayload: optionalString(attributes.qr),
    beneficiary: beneficiary ? {
      bankName: string(beneficiary.bank_name),
      accountHolder: string(beneficiary.account_holder),
      accountNumber: string(beneficiary.account_number),
    } : null,
  }
}

async function readBankInstructions(branchId: string, orderId: string) {
  return decodeBankInstructions(await apiRequest(`/api/v1/branches/${branchId}/orders/${orderId}/bank-transfer-instructions`))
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

async function confirmCash(branchId: string, orderId: string, command: CommandDispatchContext) {
  return decodeSettlement(await apiRequest(
    `/api/v1/branches/${branchId}/orders/${orderId}/payment-attempts/cash-confirmations`,
    {
      method: "POST",
      headers: { "Idempotency-Key": command.idempotencyKey },
      commandLifecycle: command.transportLifecycle,
    },
  ))
}

export { confirmCash, decodeBankInstructions, decodePaymentStatus, readBankInstructions, readPaymentStatus }
