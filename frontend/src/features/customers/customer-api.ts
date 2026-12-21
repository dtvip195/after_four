import { decodeOrderOperation } from "@/features/pos/order-api"
import { sensitiveCommandHeaders } from "@/features/pos/lib/action-step-up"
import { apiRequest } from "@/lib/api-client"
import { array, boolean, envelope, integer, optionalString, record, resource, string } from "@/lib/contract-decoder"

import type { OrderOperation } from "@/features/pos/types/operations"
import type {
  CustomerProfile,
  CustomerPrivacyCase,
  CustomerPurchase,
  CustomerPurchaseHistory,
  CustomerSummary,
  LoyaltyEntry,
  LoyaltySnapshot,
} from "@/features/customers/types/customer"

type CommandOptions = { idempotencyKey: string; version?: number }

function commandHeaders(options: CommandOptions) {
  const headers: Record<string, string> = { "Idempotency-Key": options.idempotencyKey }
  if (options.version !== undefined) headers["If-Match"] = `"v${options.version}"`
  return headers
}

function decodeCustomer(value: unknown): CustomerSummary {
  const item = record(value)
  return {
    id: string(item.id),
    displayName: string(item.display_name),
    phoneMasked: optionalString(item.phone_masked),
    phone: optionalString(item.phone),
    lifecycleStatus: string(item.lifecycle_status),
    contactVerificationState: string(item.contact_verification_state),
    preferredLanguage: string(item.preferred_language),
    version: integer(item.version),
  }
}

function decodeLoyaltyEntry(value: unknown): LoyaltyEntry {
  const item = record(value)
  return {
    id: string(item.id), branchId: string(item.branch_id),
    sequenceNumber: integer(item.sequence_number), movementType: string(item.movement_type),
    pointsDelta: integer(item.points_delta), balanceAfter: integer(item.balance_after),
    reason: string(item.reason), effectiveAt: string(item.effective_at),
  }
}

function decodeLoyalty(value: unknown): LoyaltySnapshot {
  const item = record(value)
  return {
    id: string(item.id), customerId: string(item.customer_id), status: string(item.status),
    pointsBalance: integer(item.points_balance), movementSequence: integer(item.movement_sequence),
    version: integer(item.version), entries: array(item.entries ?? []).map(decodeLoyaltyEntry),
  }
}

function decodeProfile(value: unknown): CustomerProfile {
  const item = record(value)
  const consent = record(item.consent)
  return {
    ...decodeCustomer(item), emailPresent: boolean(item.email_present),
    consent: Object.fromEntries(Object.entries(consent).map(([key, decision]) => [key, string(decision)])),
    retentionPolicyCode: string(item.retention_policy_code),
    retentionReviewDueAt: string(item.retention_review_due_at),
    loyalty: decodeLoyalty(item.loyalty),
    privacyCases: array(item.privacy_cases ?? []).map(decodePrivacyCase),
  }
}

function decodePrivacyCase(value: unknown): CustomerPrivacyCase {
  const item = record(value)
  return {
    id: string(item.id), requestType: string(item.request_type), status: string(item.status),
    verificationState: string(item.verification_state),
    initialResponseDueAt: string(item.initial_response_due_at), actionDueAt: string(item.action_due_at),
    completedAt: optionalString(item.completed_at), version: integer(item.version),
  }
}

function decodeCustomerResource(value: unknown) {
  const item = resource(envelope(value).data, "customer")
  return decodeCustomer({ id: item.id, ...item.attributes })
}

async function searchCustomers(branchId: string, query: string, signal?: AbortSignal) {
  const response = envelope(await apiRequest(
    `/api/v1/branches/${branchId}/customers?q=${encodeURIComponent(query)}`,
    { signal },
  ))
  return array(response.data).map(decodeCustomer)
}

async function readCustomer(branchId: string, customerId: string, signal?: AbortSignal) {
  return decodeProfile(envelope(await apiRequest(
    `/api/v1/branches/${branchId}/customers/${customerId}`,
    { signal },
  )).data)
}

async function readCustomerHistory(branchId: string, customerId: string, signal?: AbortSignal) {
  const response = envelope(await apiRequest(
    `/api/v1/branches/${branchId}/customers/${customerId}/purchase-history`,
    { signal },
  ))
  const items = array(response.data).map((value): CustomerPurchase => {
    const item = record(value)
    return {
      id: string(item.id), branchId: string(item.branch_id), orderNumber: string(item.order_number),
      status: string(item.status), grossTotalAmount: integer(item.gross_total_amount),
      loyaltyRedemptionAmount: integer(item.loyalty_redemption_amount),
      paidAmount: integer(item.paid_amount), refundedAmount: integer(item.refunded_amount),
      revenueAmount: integer(item.revenue_amount),
      currencyCode: string(item.currency_code), createdAt: string(item.created_at),
    }
  })
  return {
    items,
    totalRevenueAmount: integer(response.meta.total_revenue_amount ?? 0),
  } satisfies CustomerPurchaseHistory
}

async function registerCustomer(branchId: string, input: {
  displayName: string; phone: string; email?: string; preferredLanguage?: string
}, options: CommandOptions) {
  return decodeCustomerResource(await apiRequest(`/api/v1/branches/${branchId}/customers`, {
    method: "POST", csrf: true, headers: commandHeaders(options),
    body: { data: { display_name: input.displayName, phone: input.phone,
      ...(input.email ? { email: input.email } : {}),
      preferred_language: input.preferredLanguage ?? "vi" } },
  }))
}

async function recordCustomerConsent(branchId: string, customerId: string, input: {
  purposeCode: string; decision: "granted" | "withdrawn"; noticeVersion: string; collectionContext: string
}, options: CommandOptions) {
  return apiRequest(`/api/v1/branches/${branchId}/customers/${customerId}/consent-events`, {
    method: "POST", csrf: true, headers: commandHeaders(options),
    body: { data: { purpose_code: input.purposeCode, decision: input.decision,
      notice_version: input.noticeVersion, collection_context: input.collectionContext } },
  })
}

async function openCustomerPrivacyCase(
  branchId: string, customerId: string, requestType: string, options: CommandOptions,
) {
  const item = resource(envelope(await apiRequest(
    `/api/v1/branches/${branchId}/customers/${customerId}/privacy-cases`, {
      method: "POST", csrf: true, headers: commandHeaders(options),
      body: { data: { request_type: requestType } },
    },
  )).data, "customer_privacy_case")
  return decodePrivacyCase({ id: item.id, ...item.attributes })
}

async function correctCustomer(
  branchId: string,
  customerId: string,
  input: { displayName?: string; phone?: string; email?: string; preferredLanguage?: string },
  options: CommandOptions & { version: number },
) {
  const data = {
    ...(input.displayName !== undefined ? { display_name: input.displayName } : {}),
    ...(input.phone !== undefined ? { phone: input.phone } : {}),
    ...(input.email !== undefined ? { email: input.email } : {}),
    ...(input.preferredLanguage !== undefined ? { preferred_language: input.preferredLanguage } : {}),
  }
  const intent = {
    resource_type: "customer_profile", resource_reference: customerId,
    approval_decision: "correct", attributes: data,
  }
  const headers = await sensitiveCommandHeaders(
    branchId, "pos.customers.manage", intent, options.idempotencyKey,
  )
  return decodeCustomerResource(await apiRequest(`/api/v1/branches/${branchId}/customers/${customerId}`, {
    method: "PATCH", csrf: true,
    headers: { ...headers, "If-Match": `"v${options.version}"` }, body: { data },
  }))
}

async function addCustomerServiceNote(
  branchId: string, customerId: string, note: string, options: CommandOptions,
) {
  return apiRequest(`/api/v1/branches/${branchId}/customers/${customerId}/service-notes`, {
    method: "POST", csrf: true, headers: commandHeaders(options), body: { data: { note } },
  })
}

async function decideCustomerPrivacyCase(
  branchId: string,
  customerId: string,
  privacyCase: CustomerPrivacyCase,
  input: { decision: "approve" | "reject"; verificationState: "verified" | "failed"; reason: string },
  options: CommandOptions,
) {
  const data = {
    decision: input.decision, verification_state: input.verificationState, reason: input.reason,
  }
  const intent = {
    resource_type: "customer_privacy_case", resource_reference: privacyCase.id,
    approval_decision: input.decision, attributes: data,
  }
  const headers = await sensitiveCommandHeaders(
    branchId, "pos.customers.manage", intent, options.idempotencyKey,
  )
  const item = resource(envelope(await apiRequest(
    `/api/v1/branches/${branchId}/customers/${customerId}/privacy-cases/${privacyCase.id}/decisions`, {
      method: "POST", csrf: true,
      headers: { ...headers, "If-Match": `"v${privacyCase.version}"` }, body: { data },
    },
  )).data, "customer_privacy_case")
  return decodePrivacyCase({ id: item.id, ...item.attributes })
}

async function anonymizeCustomer(
  branchId: string,
  customer: CustomerProfile,
  privacyCaseId: string,
  reason: string,
  options: CommandOptions,
) {
  const data = { privacy_case_id: privacyCaseId, reason }
  const intent = {
    resource_type: "customer_profile", resource_reference: customer.id,
    approval_decision: "anonymize", attributes: data,
  }
  const headers = await sensitiveCommandHeaders(
    branchId, "pos.customers.manage", intent, options.idempotencyKey,
  )
  return decodeCustomerResource(await apiRequest(
    `/api/v1/branches/${branchId}/customers/${customer.id}/anonymization`, {
      method: "POST", csrf: true,
      headers: { ...headers, "If-Match": `"v${customer.version}"` }, body: { data },
    },
  ))
}

async function associateCustomerWithOrder(
  branchId: string, orderId: string, customerId: string, options: CommandOptions,
): Promise<OrderOperation> {
  const response = envelope(await apiRequest(
    `/api/v1/branches/${branchId}/orders/${orderId}/customer-association`, {
      method: "POST", csrf: true, headers: commandHeaders(options), body: { data: { customer_id: customerId } },
    },
  ))
  return decodeOrderOperation({ data: record(response.data).order })
}

async function redeemLoyaltyPoints(
  branchId: string, orderId: string, customerId: string, points: number, options: CommandOptions,
) {
  const item = resource(envelope(await apiRequest(
    `/api/v1/branches/${branchId}/orders/${orderId}/loyalty-redemptions`, {
      method: "POST", csrf: true, headers: commandHeaders(options),
      body: { data: { customer_id: customerId, points } },
    },
  )).data, "loyalty_redemption")
  return {
    id: item.id,
    points: integer(item.attributes.points),
    amountVnd: integer(item.attributes.amount_vnd),
    pointsBalance: integer(item.attributes.points_balance),
    order: decodeOrderOperation({ data: item.attributes.order }),
  }
}

export {
  addCustomerServiceNote,
  anonymizeCustomer,
  associateCustomerWithOrder,
  correctCustomer,
  decideCustomerPrivacyCase,
  openCustomerPrivacyCase,
  readCustomer,
  readCustomerHistory,
  recordCustomerConsent,
  redeemLoyaltyPoints,
  registerCustomer,
  searchCustomers,
}
