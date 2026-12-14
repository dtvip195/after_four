import type { OrderOperation, OrderSummary, Page } from "@after-four/contracts"

import { ApiRepresentationError } from "@/infrastructure/api/errors"
import { apiRequest } from "@/infrastructure/api/api-client"
import { array, envelope, integer, optionalString, pageMeta, record, resource, string } from "@/infrastructure/api/contract-decoder"
import { decodeMoney } from "@/features/orders/money"
import type { CommandDispatchContext } from "@/features/command-recovery/application/command-intent"

type CommandOptions = CommandDispatchContext & { version?: number }

function commandHeaders(options: CommandOptions) {
  const headers: Record<string, string> = { "Idempotency-Key": options.idempotencyKey }
  if (options.version !== undefined) headers["If-Match"] = `"v${options.version}"`
  return headers
}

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

function decodeOrder(value: unknown): OrderOperation {
  const item = resource(envelope(value).data, "order")
  if (item.version === null) throw new ApiRepresentationError()
  const attributes = item.attributes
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

function decodeSummary(value: unknown): OrderSummary {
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

async function command(path: string, method: "POST" | "PATCH", body: unknown, options: CommandOptions) {
  return decodeOrder(await apiRequest(path, {
    method, body, headers: commandHeaders(options), commandLifecycle: options.transportLifecycle,
  }))
}

function createDraft(branchId: string, channel: string, tableReference: string | null, options: CommandOptions) {
  return command(`/api/v1/branches/${branchId}/orders`, "POST", {
    data: { channel, currency_code: "VND", table_reference: tableReference },
  }, options)
}

function addItem(branchId: string, order: OrderOperation, input: {
  variantId: string
  selections: Record<string, string[]>
  quantity: number
  note: string | null
}, options: CommandOptions) {
  return command(`/api/v1/branches/${branchId}/orders/${order.id}/items`, "POST", {
    data: {
      variant_id: input.variantId,
      selections: input.selections,
      quantity: input.quantity,
      note: input.note,
    },
  }, { ...options, version: order.version })
}

function changeQuantity(branchId: string, order: OrderOperation, itemId: string, quantity: number, options: CommandOptions) {
  return command(`/api/v1/branches/${branchId}/orders/${order.id}/items/${itemId}`, "PATCH", {
    data: { quantity },
  }, { ...options, version: order.version })
}

function removeItem(branchId: string, order: OrderOperation, itemId: string, options: CommandOptions) {
  return command(`/api/v1/branches/${branchId}/orders/${order.id}/items/${itemId}/removals`, "POST", undefined, {
    ...options,
    version: order.version,
  })
}

function repriceOrder(branchId: string, order: OrderOperation, options: CommandOptions) {
  return command(`/api/v1/branches/${branchId}/orders/${order.id}/pricing`, "POST", undefined, {
    ...options,
    version: order.version,
  })
}

function confirmOrder(branchId: string, order: OrderOperation, options: CommandOptions) {
  return command(`/api/v1/branches/${branchId}/orders/${order.id}/confirmations`, "POST", undefined, {
    ...options,
    version: order.version,
  })
}

async function readOrder(branchId: string, orderId: string, signal?: AbortSignal) {
  return decodeOrder(await apiRequest(`/api/v1/branches/${branchId}/orders/${orderId}`, { signal }))
}

async function readOrders(branchId: string, input: { after?: string | null; status?: string; signal?: AbortSignal } = {}): Promise<Page<OrderSummary>> {
  const query = new URLSearchParams({ "page[limit]": "30" })
  if (input.after) query.set("page[after]", input.after)
  if (input.status) query.set("filter[status]", input.status)
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/orders?${query}`, { signal: input.signal }))
  return { items: array(root.data).map(decodeSummary), ...pageMeta(root.meta) }
}

export { addItem, changeQuantity, confirmOrder, createDraft, decodeOrder, readOrder, readOrders, removeItem, repriceOrder }
