import { ApiRepresentationError, apiRequest } from "@/lib/api-client"
import { array, boolean, envelope, integer, oneOf, optionalString, record, resource, string } from "@/lib/contract-decoder"

import type { BranchAvailability, PreparationHandoff, PrintJob, PrintJobStatus } from "@/features/pos/types/operations"

type CommandOptions = { idempotencyKey: string; version?: number }

const handoffStatuses = ["preparing", "awaiting_ready", "ready", "handed_over"] as const
const printSourceKinds = ["customer_receipt", "preparation_ticket"] as const
const printJobStatuses = ["requested", "submitted_to_browser", "operator_confirmed", "failed", "unknown", "fallback_used"] as const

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

async function readBranchAvailability(branchId: string, signal?: AbortSignal) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/catalog/availability`, { signal }))
  return array(root.data).map(decodeAvailability)
}

async function changeBranchAvailability(
  branchId: string,
  current: BranchAvailability,
  input: { available: boolean; reason: string | null; expectedRestoredAt: string | null },
  options: CommandOptions
) {
  const value = await apiRequest(`/api/v1/branches/${branchId}/catalog/variants/${current.variantId}/availability-changes`, {
    method: "POST",
    csrf: true,
    headers: headers({ ...options, version: current.version }),
    body: { data: { available: input.available, reason: input.reason, expected_restored_at: input.expectedRestoredAt } },
  })
  return decodeAvailability(envelope(value).data)
}

function decodeHandoff(value: unknown): PreparationHandoff {
  const item = resource(value, "preparation_handoff")
  const items = array(item.attributes.items).map((entry) => {
    const value = record(entry)
    return {
      productName: string(value.product_name),
      variantName: string(value.variant_name),
      modifiers: value.modifiers,
      quantity: integer(value.quantity),
      note: optionalString(value.note),
      status: string(value.status),
    }
  })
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
    items,
  }
}

async function readHandoffs(branchId: string, signal?: AbortSignal) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/preparation-handoffs`, { signal }))
  return array(root.data).map(decodeHandoff)
}

async function markHandoffReady(branchId: string, ticketId: string, options: CommandOptions) {
  const value = await apiRequest(`/api/v1/branches/${branchId}/preparation-tickets/${ticketId}/readiness-confirmations`, {
    method: "POST", csrf: true, headers: headers(options),
  })
  return decodeHandoff(envelope(value).data)
}

async function completeHandoff(
  branchId: string,
  handoff: PreparationHandoff,
  linkageBasis: "order_reference" | "table_reference",
  options: CommandOptions
) {
  if (handoff.version === null) throw new Error("Handoff is not ready")
  const confirmationMethod = linkageBasis === "table_reference" ? "table_presence" : "verbal_order_match"
  const value = await apiRequest(`/api/v1/branches/${branchId}/preparation-handoffs/${handoff.id}/completions`, {
    method: "POST",
    csrf: true,
    headers: headers({ ...options, version: handoff.version }),
    body: { data: { linkage_basis: linkageBasis, confirmation_method: confirmationMethod } },
  })
  return decodeHandoff(envelope(value).data)
}

async function reportHandoffIssue(branchId: string, handoffId: string, reason: string, options: CommandOptions) {
  const value = await apiRequest(`/api/v1/branches/${branchId}/preparation-handoffs/${handoffId}/issues`, {
    method: "POST", csrf: true, headers: headers(options), body: { data: { reason } },
  })
  return decodeHandoff(envelope(value).data)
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
    status: oneOf(item.attributes.status, printJobStatuses),
    latestReason: optionalString(item.attributes.latest_reason),
    requestedAt: string(item.attributes.requested_at),
    submittedAt: optionalString(item.attributes.submitted_at),
    completedAt: optionalString(item.attributes.completed_at),
  }
}

async function readPrintJobs(branchId: string, signal?: AbortSignal) {
  const root = envelope(await apiRequest(`/api/v1/branches/${branchId}/print-jobs`, { signal }))
  return array(root.data).map(decodePrintJob)
}

async function createPrintJob(
  branchId: string,
  input: { sourceKind: PrintJob["sourceKind"]; sourceId: string; originalPrintJobId?: string; reprintReason?: string },
  options: CommandOptions
) {
  const value = await apiRequest(`/api/v1/branches/${branchId}/print-jobs`, {
    method: "POST",
    csrf: true,
    headers: headers(options),
    body: { data: {
      source_kind: input.sourceKind,
      source_id: input.sourceId,
      original_print_job_id: input.originalPrintJobId,
      reprint_reason: input.reprintReason,
    } },
  })
  return decodePrintJob(envelope(value).data)
}

const eventPaths: Record<Exclude<PrintJobStatus, "requested">, string> = {
  submitted_to_browser: "submissions",
  operator_confirmed: "confirmations",
  failed: "failures",
  unknown: "unknown-outcomes",
  fallback_used: "fallbacks",
}

async function recordPrintEvent(
  branchId: string,
  job: PrintJob,
  status: Exclude<PrintJobStatus, "requested">,
  reason: string | null,
  options: CommandOptions
) {
  const value = await apiRequest(`/api/v1/branches/${branchId}/print-jobs/${job.id}/${eventPaths[status]}`, {
    method: "POST",
    csrf: true,
    headers: headers({ ...options, version: job.version }),
    body: reason ? { data: { reason } } : undefined,
  })
  return decodePrintJob(envelope(value).data)
}

export {
  changeBranchAvailability,
  completeHandoff,
  createPrintJob,
  markHandoffReady,
  readBranchAvailability,
  readHandoffs,
  readPrintJobs,
  recordPrintEvent,
  reportHandoffIssue,
}
