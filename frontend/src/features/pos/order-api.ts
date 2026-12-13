import { ApiRepresentationError, apiRequest } from "@/lib/api-client"
import { array, envelope, integer, optionalString, pageMeta, record, resource, string } from "@/lib/contract-decoder"
import { decodeMoney } from "@/features/pos/lib/decode-money"

import type { OrderOperation, OrderSummary, Page } from "@/features/pos/types/operations"

type CommandOptions = { idempotencyKey: string; version?: number }

function decodeOrderItem(value: unknown) {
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
    unitPrice: decodeMoney(item.unit_price),
    lineTotal: decodeMoney(item.line_total),
    note: optionalString(item.note),
    confirmedAt: optionalString(item.confirmed_at),
  }
}

function decodeOrderOperation(value: unknown): OrderOperation {
  const item = resource(envelope(value).data, "order")
  const attributes = item.attributes
  if (item.version === null) throw new ApiRepresentationError()
  return {
    id: item.id,
    version: item.version,
    branchId: string(attributes.branch_id),
    orderNumber: string(attributes.order_number),
    channel: string(attributes.channel),
    tableReference: optionalString(attributes.table_reference),
    status: string(attributes.status),
    total: decodeMoney(attributes.total),
    grossTotal: decodeMoney(attributes.gross_total),
    loyaltyRedemption: decodeMoney(attributes.loyalty_redemption),
    customerId: optionalString(attributes.customer_id),
    items: array(attributes.items).map(decodeOrderItem),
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
    tableReference: optionalString(attributes.table_reference),
    status: string(attributes.status),
    total: decodeMoney(attributes.total),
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
  return decodeOrderOperation(await apiRequest(path, {
    method,
    body,
    csrf: true,
    headers: commandHeaders(options),
  }))
}

function createDraft(branchId: string, channel: string, tableReference: string | null, options: CommandOptions) {
  return orderCommand(`/api/v1/branches/${branchId}/orders`, "POST", {
    data: { channel, currency_code: "VND", table_reference: tableReference },
  }, options)
}

function changeTableReference(
  branchId: string,
  order: OrderOperation,
  tableReference: string | null,
  reason: string | null,
  options: CommandOptions
) {
  return orderCommand(
    `/api/v1/branches/${branchId}/orders/${order.id}/table-reference-changes`,
    "POST",
    { data: { table_reference: tableReference, reason } },
    { ...options, version: order.version }
  )
}

function addOrderItem(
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

function changeItemQuantity(branchId: string, order: OrderOperation, itemId: string, quantity: number, options: CommandOptions) {
  return orderCommand(`/api/v1/branches/${branchId}/orders/${order.id}/items/${itemId}`, "PATCH", {
    data: { quantity },
  }, { ...options, version: order.version })
}

function removeOrderItem(branchId: string, order: OrderOperation, itemId: string, options: CommandOptions) {
  return orderCommand(`/api/v1/branches/${branchId}/orders/${order.id}/items/${itemId}/removals`, "POST", undefined, {
    ...options,
    version: order.version,
  })
}

function repriceOrder(branchId: string, order: OrderOperation, options: CommandOptions) {
  return orderCommand(`/api/v1/branches/${branchId}/orders/${order.id}/pricing`, "POST", undefined, {
    ...options,
    version: order.version,
  })
}

function confirmOrder(branchId: string, order: OrderOperation, options: CommandOptions) {
  return orderCommand(`/api/v1/branches/${branchId}/orders/${order.id}/confirmations`, "POST", undefined, {
    ...options,
    version: order.version,
  })
}

async function readOrders(branchId: string, input: { after?: string | null; status?: string; signal?: AbortSignal } = {}): Promise<Page<OrderSummary>> {
  const query = new URLSearchParams({ "page[limit]": "30" })
  if (input.after) query.set("page[after]", input.after)
  if (input.status) query.set("filter[status]", input.status)
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/orders?${query}`, { signal: input.signal }))
  return { items: array(root.data).map(decodeOrderSummaryResource), ...pageMeta(root.meta) }
}

async function readOrder(branchId: string, orderId: string, signal?: AbortSignal) {
  return decodeOrderOperation(await apiRequest(
    `/api/v1/branches/${branchId}/orders/${orderId}`,
    { signal }
  ))
}

export {
  addOrderItem,
  changeItemQuantity,
  changeTableReference,
  confirmOrder,
  createDraft,
  decodeOrderOperation,
  readOrder,
  readOrders,
  removeOrderItem,
  repriceOrder,
}
