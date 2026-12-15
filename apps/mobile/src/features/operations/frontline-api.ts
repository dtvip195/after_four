import { messages, type BranchAvailability, type PreparationHandoff, type PrintJob, type PrintJobStatus } from "@after-four/contracts"

import { ApiRepresentationError } from "@/infrastructure/api/errors"
import { apiRequest } from "@/infrastructure/api/api-client"
import { array, boolean, envelope, integer, oneOf, optionalString, record, resource, string } from "@/infrastructure/api/contract-decoder"
import type { CommandDispatchContext } from "@/features/command-recovery/application/command-intent"

type CommandOptions = CommandDispatchContext & { version?: number }
const handoffStatuses = ["preparing", "awaiting_ready", "ready", "handed_over"] as const
const printSourceKinds = ["customer_receipt", "preparation_ticket"] as const
const printStatuses = ["requested", "submitted_to_browser", "operator_confirmed", "failed", "unknown", "fallback_used"] as const

function headers(options: CommandOptions) {
  const value: Record<string, string> = { "Idempotency-Key": options.idempotencyKey }
  if (options.version !== undefined) value["If-Match"] = `"v${options.version}"`
  return value
}

function decodeAvailability(value: unknown): BranchAvailability {
  const item = resource(value, "branch_availability")
  if (item.version === null) throw new ApiRepresentationError()
  return {
    variantId: item.id,
    version: item.version,
    branchId: string(item.attributes.branch_id),
    productName: string(item.attributes.product_name),
    variantName: string(item.attributes.variant_name),
    available: boolean(item.attributes.available),
    reason: optionalString(item.attributes.reason),
    expectedRestoredAt: optionalString(item.attributes.expected_restored_at),
    changedAt: optionalString(item.attributes.changed_at),
  }
}

async function readAvailability(branchId: string) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/catalog/availability`))
  return array(root.data).map(decodeAvailability)
}

async function changeAvailability(branchId: string, current: BranchAvailability, input: {
  available: boolean
  reason: string | null
  expectedRestoredAt: string | null
}, options: CommandOptions) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/catalog/variants/${current.variantId}/availability-changes`, {
    method: "POST",
    headers: headers({ ...options, version: current.version }),
    body: { data: { available: input.available, reason: input.reason, expected_restored_at: input.expectedRestoredAt } },
    commandLifecycle: options.transportLifecycle,
  }))
  return decodeAvailability(root.data)
}

function decodeHandoff(value: unknown): PreparationHandoff {
  const item = resource(value, "preparation_handoff")
  return {
    id: item.id,
    version: item.version,
    branchId: string(item.attributes.branch_id),
    ticketId: string(item.attributes.ticket_id),
    orderId: string(item.attributes.order_id),
    orderNumber: string(item.attributes.order_number),
    serviceChannel: string(item.attributes.service_channel),
    tableReference: optionalString(item.attributes.table_reference),
    status: oneOf(item.attributes.status, handoffStatuses),
    unclaimed: boolean(item.attributes.unclaimed),
    readyAt: optionalString(item.attributes.ready_at),
    handedOverAt: optionalString(item.attributes.handed_over_at),
    linkageBasis: optionalString(item.attributes.linkage_basis),
    confirmationMethod: optionalString(item.attributes.confirmation_method),
    issueCount: integer(item.attributes.issue_count),
    latestIssueReason: optionalString(item.attributes.latest_issue_reason),
    itemCount: integer(item.attributes.item_count),
    completedItemCount: integer(item.attributes.completed_item_count),
    items: array(item.attributes.items).map((entry) => {
      const value = record(entry)
      return {
        productName: string(value.product_name),
        variantName: string(value.variant_name),
        modifiers: value.modifiers,
        quantity: integer(value.quantity),
        note: optionalString(value.note),
        status: string(value.status),
      }
    }),
  }
}

async function readHandoffs(branchId: string) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/preparation-handoffs`))
  return array(root.data).map(decodeHandoff)
}

async function markReady(branchId: string, ticketId: string, command: CommandDispatchContext) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/preparation-tickets/${ticketId}/readiness-confirmations`, {
    method: "POST", headers: headers(command), commandLifecycle: command.transportLifecycle,
  }))
  return decodeHandoff(root.data)
}

async function completeHandoff(branchId: string, handoff: PreparationHandoff, command: CommandDispatchContext) {
  if (handoff.version === null) throw new Error(messages.operations.errors.handoff_not_ready)
  const linkageBasis = handoff.tableReference ? "table_reference" : "order_reference"
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/preparation-handoffs/${handoff.id}/completions`, {
    method: "POST",
    headers: headers({ ...command, version: handoff.version }),
    body: { data: {
      linkage_basis: linkageBasis,
      confirmation_method: linkageBasis === "table_reference" ? "table_presence" : "verbal_order_match",
    } },
    commandLifecycle: command.transportLifecycle,
  }))
  return decodeHandoff(root.data)
}

function decodePrintJob(value: unknown): PrintJob {
  const item = resource(value, "print_job")
  if (item.version === null) throw new ApiRepresentationError()
  return {
    id: item.id,
    version: item.version,
    branchId: string(item.attributes.branch_id),
    originalPrintJobId: optionalString(item.attributes.original_print_job_id),
    sourceKind: oneOf(item.attributes.source_kind, printSourceKinds),
    sourceId: string(item.attributes.source_id),
    sourceNumber: string(item.attributes.source_number),
    intendedDestination: string(item.attributes.intended_destination),
    document: record(item.attributes.document),
    documentFingerprint: string(item.attributes.document_fingerprint),
    reprintReason: optionalString(item.attributes.reprint_reason),
    status: oneOf(item.attributes.status, printStatuses),
    latestReason: optionalString(item.attributes.latest_reason),
    requestedAt: string(item.attributes.requested_at),
    submittedAt: optionalString(item.attributes.submitted_at),
    completedAt: optionalString(item.attributes.completed_at),
  }
}

async function readPrintJobs(branchId: string) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/print-jobs`))
  return array(root.data).map(decodePrintJob)
}

async function createPrintJob(branchId: string, input: {
  sourceKind: PrintJob["sourceKind"]
  sourceId: string
  originalPrintJobId?: string
  reprintReason?: string
}, command: CommandDispatchContext) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/print-jobs`, {
    method: "POST",
    headers: headers(command),
    body: { data: {
      source_kind: input.sourceKind,
      source_id: input.sourceId,
      original_print_job_id: input.originalPrintJobId,
      reprint_reason: input.reprintReason,
    } },
    commandLifecycle: command.transportLifecycle,
  }))
  return decodePrintJob(root.data)
}

const eventPaths: Record<Exclude<PrintJobStatus, "requested">, string> = {
  submitted_to_browser: "submissions",
  operator_confirmed: "confirmations",
  failed: "failures",
  unknown: "unknown-outcomes",
  fallback_used: "fallbacks",
}

async function recordPrintEvent(branchId: string, job: PrintJob, status: Exclude<PrintJobStatus, "requested">, reason: string | null, command: CommandDispatchContext) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/print-jobs/${job.id}/${eventPaths[status]}`, {
    method: "POST",
    headers: headers({ ...command, version: job.version }),
    body: reason ? { data: { reason } } : undefined,
    commandLifecycle: command.transportLifecycle,
  }))
  return decodePrintJob(root.data)
}

export {
  changeAvailability,
  completeHandoff,
  createPrintJob,
  decodeAvailability,
  decodeHandoff,
  decodePrintJob,
  markReady,
  readAvailability,
  readHandoffs,
  readPrintJobs,
  recordPrintEvent,
}
