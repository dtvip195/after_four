import type { Page, PreparationItem, PreparationTicket, PreparationTicketSummary } from "@after-four/contracts"

import { apiRequest } from "@/infrastructure/api/api-client"
import { array, envelope, integer, optionalString, pageMeta, record, resource, string } from "@/infrastructure/api/contract-decoder"
import type { CommandDispatchContext } from "@/features/command-recovery/application/command-intent"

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

function decodeTicketSummary(value: unknown): PreparationTicketSummary {
  const item = resource(value, "preparation_ticket")
  return {
    id: item.id,
    ...lifecycle(item.attributes),
    itemCount: integer(item.attributes.item_count),
    completedItemCount: integer(item.attributes.completed_item_count),
  }
}

function decodeItem(value: unknown): PreparationItem {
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
  return { id: item.id, ...lifecycle(item.attributes), items: array(item.attributes.items).map(decodeItem) }
}

async function readTickets(branchId: string, input: { after?: string | null; status?: string } = {}): Promise<Page<PreparationTicketSummary>> {
  const query = new URLSearchParams({ "page[limit]": "50" })
  if (input.after) query.set("page[after]", input.after)
  if (input.status) query.set("filter[status]", input.status)
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/preparation-tickets?${query}`))
  return { items: array(root.data).map(decodeTicketSummary), ...pageMeta(root.meta) }
}

async function readTicket(branchId: string, ticketId: string) {
  return decodeTicket(await apiRequest(`/api/v1/branches/${branchId}/preparation-tickets/${ticketId}`))
}

async function transition(path: string, ticket: PreparationTicket, command: CommandDispatchContext) {
  return decodeTicket(await apiRequest(path, {
    method: "POST",
    headers: { "Idempotency-Key": command.idempotencyKey, "If-Match": `"v${ticket.version}"` },
    commandLifecycle: command.transportLifecycle,
  }))
}

function startItem(branchId: string, ticket: PreparationTicket, itemId: string, command: CommandDispatchContext) {
  return transition(`/api/v1/branches/${branchId}/preparation-tickets/${ticket.id}/items/${itemId}/starts`, ticket, command)
}

function completeItem(branchId: string, ticket: PreparationTicket, itemId: string, command: CommandDispatchContext) {
  return transition(`/api/v1/branches/${branchId}/preparation-tickets/${ticket.id}/items/${itemId}/completions`, ticket, command)
}

function completeTicket(branchId: string, ticket: PreparationTicket, command: CommandDispatchContext) {
  return transition(`/api/v1/branches/${branchId}/preparation-tickets/${ticket.id}/completions`, ticket, command)
}

export { completeItem, completeTicket, decodeTicket, readTicket, readTickets, startItem }
