import {
  array,
  envelope,
  integer,
  optionalString,
  pageMeta,
  record,
  resource,
  string,
} from "@/features/pos/lib/contract-decoder"
import { ApiRepresentationError, apiRequest } from "@/lib/api-client"

import type {
  Money,
  OrderOperation,
  OrderSummary,
  Page,
  PaymentActivity,
  PaymentStatus,
  PreparationDispatch,
  PreparationItem,
  PreparationTicket,
  PreparationTicketSummary,
  ReconciliationCase,
  Refund,
  Settlement,
} from "@/features/pos/types/operations"

type CommandOptions = { idempotencyKey: string; version?: number }

function money(value: unknown): Money {
  const item = record(value)
  return { amount: string(item.amount), currency: string(item.currency) }
}

function orderItem(value: unknown) {
  const item = record(value)
  const category = record(item.category)
  const product = record(item.product)
  const variant = record(item.variant)
  return {
    id: string(item.id),
    category: { id: string(category.id), name: string(category.name) },
    product: { id: string(product.id), name: string(product.name) },
    variant: { id: string(variant.id), name: string(variant.name) },
    modifiers: item.modifiers,
    quantity: integer(item.quantity),
    unitPrice: money(item.unit_price),
    lineTotal: money(item.line_total),
    note: optionalString(item.note),
    confirmedAt: optionalString(item.confirmed_at),
  }
}

function decodeOrderOperation(value: unknown): OrderOperation {
  const root = envelope(value)
  const item = resource(root.data, "order")
  const attributes = item.attributes
  if (item.version === null) throw new ApiRepresentationError()
  return {
    id: item.id,
    version: item.version,
    branchId: string(attributes.branch_id),
    orderNumber: string(attributes.order_number),
    channel: string(attributes.channel),
    status: string(attributes.status),
    total: money(attributes.total),
    items: array(attributes.items).map(orderItem),
    confirmedAt: optionalString(attributes.confirmed_at),
    paymentExpiresAt: optionalString(attributes.payment_expires_at),
    createdAt: string(attributes.created_at),
    updatedAt: string(attributes.updated_at),
  }
}

function decodeOrderSummaryResource(value: unknown): OrderSummary {
  const item = resource(value, "order")
  const attributes = item.attributes
  return {
    id: item.id,
    branchId: string(attributes.branch_id),
    orderNumber: string(attributes.order_number),
    channel: string(attributes.channel),
    status: string(attributes.status),
    total: money(attributes.total),
    createdAt: string(attributes.created_at),
    updatedAt: string(attributes.updated_at),
  }
}

function commandHeaders(options: CommandOptions) {
  const headers: Record<string, string> = { "Idempotency-Key": options.idempotencyKey }
  if (options.version !== undefined) headers["If-Match"] = `"v${options.version}"`
  return headers
}

async function orderCommand(path: string, method: "POST" | "PATCH", body: unknown, options: CommandOptions) {
  const value = await apiRequest<unknown>(path, {
    method,
    body,
    csrf: true,
    headers: commandHeaders(options),
  })
  return decodeOrderOperation(value)
}

async function createDraft(branchId: string, channel: string, options: CommandOptions) {
  return orderCommand(`/api/v1/branches/${branchId}/orders`, "POST", {
    data: { channel, currency_code: "VND" },
  }, options)
}

async function addOrderItem(
  branchId: string,
  order: OrderOperation,
  input: { variantId: string; selections: Record<string, string[]>; quantity: number; note: string | null },
  options: CommandOptions
) {
  return orderCommand(`/api/v1/branches/${branchId}/orders/${order.id}/items`, "POST", {
    data: {
      variant_id: input.variantId,
      selections: input.selections,
      quantity: input.quantity,
      note: input.note,
    },
  }, { ...options, version: order.version })
}

async function changeItemQuantity(branchId: string, order: OrderOperation, itemId: string, quantity: number, options: CommandOptions) {
  return orderCommand(`/api/v1/branches/${branchId}/orders/${order.id}/items/${itemId}`, "PATCH", {
    data: { quantity },
  }, { ...options, version: order.version })
}

async function removeOrderItem(branchId: string, order: OrderOperation, itemId: string, options: CommandOptions) {
  return orderCommand(`/api/v1/branches/${branchId}/orders/${order.id}/items/${itemId}/removals`, "POST", undefined, {
    ...options,
    version: order.version,
  })
}

async function repriceOrder(branchId: string, order: OrderOperation, options: CommandOptions) {
  return orderCommand(`/api/v1/branches/${branchId}/orders/${order.id}/pricing`, "POST", undefined, {
    ...options,
    version: order.version,
  })
}

async function confirmOrder(branchId: string, order: OrderOperation, options: CommandOptions) {
  return orderCommand(`/api/v1/branches/${branchId}/orders/${order.id}/confirmations`, "POST", undefined, {
    ...options,
    version: order.version,
  })
}

async function readOrders(branchId: string, input: { after?: string | null; status?: string; signal?: AbortSignal } = {}): Promise<Page<OrderSummary>> {
  const query = new URLSearchParams({ "page[limit]": "30" })
  if (input.after) query.set("page[after]", input.after)
  if (input.status) query.set("filter[status]", input.status)
  const root = envelope(await apiRequest<unknown>(`/api/v1/branches/${branchId}/orders?${query}`, { signal: input.signal }))
  return { items: array(root.data).map(decodeOrderSummaryResource), ...pageMeta(root.meta) }
}

async function readOrder(branchId: string, orderId: string) {
  const root = envelope(await apiRequest<unknown>(`/api/v1/branches/${branchId}/orders/${orderId}`))
  return decodeOrderSummaryResource(root.data)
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
      target: money(amounts.target),
      successful: money(amounts.successful),
      refunded: money(amounts.refunded),
    },
    fullySettledAt: optionalString(attributes.fully_settled_at),
    updatedAt: string(attributes.updated_at),
  }
}

async function readPaymentStatus(branchId: string, orderId: string) {
  return decodePaymentStatus(await apiRequest<unknown>(`/api/v1/branches/${branchId}/orders/${orderId}/payment`))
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
    amount: money(attributes.amount),
    attemptStatus: string(attributes.attempt_status),
    fullySettledAt: optionalString(attributes.fully_settled_at),
    preparationStatus: optionalString(attributes.preparation_status),
    reviewStatus: optionalString(attributes.review_status),
  }
}

async function confirmCash(branchId: string, orderId: string, options: CommandOptions) {
  return decodeSettlement(await apiRequest<unknown>(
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
      amount: money(evidence.amount),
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
  return decodeReconciliation(await apiRequest<unknown>(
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
  return decodeReconciliation(await apiRequest<unknown>(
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
    amount: money(attributes.amount),
    requestedAt: string(attributes.requested_at),
    approvedAt: optionalString(attributes.approved_at),
    succeededAt: optionalString(attributes.succeeded_at),
    latestFailureCode: optionalString(attributes.latest_failure_code),
  }
}

async function refundCommand(path: string, body: unknown, options: CommandOptions) {
  return decodeRefund(await apiRequest<unknown>(path, {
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
    amount: attributes.amount === undefined ? null : money(attributes.amount),
  }
}

async function readPaymentActivity(branchId: string, orderId: string, after: string | null = null): Promise<Page<PaymentActivity>> {
  const query = new URLSearchParams({ "page[limit]": "50" })
  if (after) query.set("page[after]", after)
  const root = envelope(await apiRequest<unknown>(`/api/v1/branches/${branchId}/orders/${orderId}/payment-activity?${query}`))
  return { items: array(root.data).map(decodePaymentActivityResource), ...pageMeta(root.meta) }
}

function lifecycle(attributes: Record<string, unknown>) {
  return {
    branchId: string(attributes.branch_id),
    orderId: string(attributes.order_id),
    orderNumber: string(attributes.order_number),
    status: string(attributes.status),
    version: integer(attributes.version),
    acceptedAt: optionalString(attributes.accepted_at),
    startedAt: optionalString(attributes.started_at),
    completedAt: optionalString(attributes.completed_at),
    createdAt: string(attributes.created_at),
    updatedAt: string(attributes.updated_at),
  }
}

function decodeTicketSummaryResource(value: unknown): PreparationTicketSummary {
  const item = resource(value, "preparation_ticket")
  return {
    id: item.id,
    ...lifecycle(item.attributes),
    itemCount: integer(item.attributes.item_count),
    completedItemCount: integer(item.attributes.completed_item_count),
  }
}

function decodePreparationItem(value: unknown): PreparationItem {
  const item = record(value)
  return {
    id: string(item.id),
    productName: string(item.product_name),
    variantName: string(item.variant_name),
    modifiers: item.modifiers,
    quantity: integer(item.quantity),
    note: optionalString(item.note),
    status: string(item.status),
    startedAt: optionalString(item.started_at),
    completedAt: optionalString(item.completed_at),
  }
}

function decodeTicket(value: unknown): PreparationTicket {
  const item = resource(envelope(value).data, "preparation_ticket")
  return { id: item.id, ...lifecycle(item.attributes), items: array(item.attributes.items).map(decodePreparationItem) }
}

async function readPreparationTickets(branchId: string, input: { status?: string; signal?: AbortSignal } = {}): Promise<Page<PreparationTicketSummary>> {
  const query = new URLSearchParams({ "page[limit]": "50" })
  if (input.status) query.set("filter[status]", input.status)
  const root = envelope(await apiRequest<unknown>(`/api/v1/branches/${branchId}/preparation-tickets?${query}`, { signal: input.signal }))
  return { items: array(root.data).map(decodeTicketSummaryResource), ...pageMeta(root.meta) }
}

async function readPreparationTicket(branchId: string, ticketId: string) {
  return decodeTicket(await apiRequest<unknown>(`/api/v1/branches/${branchId}/preparation-tickets/${ticketId}`))
}

async function preparationCommand(path: string, ticket: PreparationTicket, options: CommandOptions) {
  return decodeTicket(await apiRequest<unknown>(path, {
    method: "POST",
    csrf: true,
    headers: commandHeaders({ ...options, version: ticket.version }),
  }))
}

function startPreparationItem(branchId: string, ticket: PreparationTicket, itemId: string, options: CommandOptions) {
  return preparationCommand(`/api/v1/branches/${branchId}/preparation-tickets/${ticket.id}/items/${itemId}/starts`, ticket, options)
}

function completePreparationItem(branchId: string, ticket: PreparationTicket, itemId: string, options: CommandOptions) {
  return preparationCommand(`/api/v1/branches/${branchId}/preparation-tickets/${ticket.id}/items/${itemId}/completions`, ticket, options)
}

function completePreparationTicket(branchId: string, ticket: PreparationTicket, options: CommandOptions) {
  return preparationCommand(`/api/v1/branches/${branchId}/preparation-tickets/${ticket.id}/completions`, ticket, options)
}

function decodePreparationDispatch(value: unknown): PreparationDispatch {
  const item = resource(envelope(value).data, "preparation_dispatch")
  const attributes = item.attributes
  return {
    id: item.id,
    orderId: string(attributes.order_id),
    branchId: string(attributes.branch_id),
    status: string(attributes.status),
    requestedAt: string(attributes.requested_at),
    dispatchedAt: optionalString(attributes.dispatched_at),
    updatedAt: string(attributes.updated_at),
  }
}

async function readPreparationDispatch(branchId: string, orderId: string) {
  return decodePreparationDispatch(await apiRequest<unknown>(`/api/v1/branches/${branchId}/orders/${orderId}/preparation`))
}

export {
  addOrderItem,
  approveRefund,
  changeItemQuantity,
  completePreparationItem,
  completePreparationTicket,
  confirmCash,
  confirmOrder,
  createDraft,
  decideReconciliation,
  executeRefund,
  failRefund,
  readOrder,
  readOrders,
  readPaymentActivity,
  readPaymentStatus,
  readPreparationDispatch,
  readPreparationTicket,
  readPreparationTickets,
  recordPaymentEvidence,
  removeOrderItem,
  repriceOrder,
  requestRefund,
  startPreparationItem,
}
export type { EvidenceInput }
