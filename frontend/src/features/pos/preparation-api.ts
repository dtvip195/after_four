import { apiRequest } from "@/lib/api-client"
import { array, envelope, integer, optionalString, pageMeta, record, resource, string } from "@/lib/contract-decoder"

import type {
  Page,
  PreparationDispatch,
  PreparationItem,
  PreparationTicket,
  PreparationTicketSummary,
} from "@/features/pos/types/operations"

type CommandOptions = { idempotencyKey: string }

function lifecycle(attributes: Record<string, unknown>) {
  return {
    branchId: string(attributes.branch_id),
    orderId: string(attributes.order_id),
    orderNumber: string(attributes.order_number),
    serviceChannel: string(attributes.service_channel),
    tableReference: optionalString(attributes.table_reference),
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

async function readPreparationTickets(
  branchId: string,
  input: { after?: string | null; status?: string; updatedSince?: string | null; signal?: AbortSignal } = {}
): Promise<Page<PreparationTicketSummary>> {
  const query = new URLSearchParams({ "page[limit]": "50" })
  if (input.after) query.set("page[after]", input.after)
  if (input.status) query.set("filter[status]", input.status)
  if (input.updatedSince) query.set("filter[updated_since]", input.updatedSince)
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/preparation-tickets?${query}`, { signal: input.signal }))
  return { items: array(root.data).map(decodeTicketSummaryResource), ...pageMeta(root.meta) }
}

async function readPreparationTicket(branchId: string, ticketId: string) {
  return decodeTicket(await apiRequest(`/api/v1/branches/${branchId}/preparation-tickets/${ticketId}`))
}

async function preparationCommand(path: string, ticket: PreparationTicket, options: CommandOptions) {
  return decodeTicket(await apiRequest(path, {
    method: "POST",
    csrf: true,
    headers: {
      "Idempotency-Key": options.idempotencyKey,
      "If-Match": `"v${ticket.version}"`,
    },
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
  return decodePreparationDispatch(await apiRequest(`/api/v1/branches/${branchId}/orders/${orderId}/preparation`))
}

export {
  completePreparationItem,
  completePreparationTicket,
  readPreparationDispatch,
  readPreparationTicket,
  readPreparationTickets,
  startPreparationItem,
}
