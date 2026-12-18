import { apiRequest, ApiRepresentationError } from "@/lib/api-client"
import { array, envelope, oneOf, optionalString, record, resource, string } from "@/lib/contract-decoder"

import type { CommandReconciliationDescriptor } from "@/features/pos/lib/command-outcome-store"

type CommandReconciliationOutcome = Readonly<{
  outcome: "committed" | "failed" | "unknown"
  resultReference: string | null
}>

async function reconcileCommand(
  branchId: string,
  idempotencyKey: string,
  descriptor: CommandReconciliationDescriptor,
): Promise<CommandReconciliationOutcome> {
  const payload = await apiRequest(
    `/api/v1/branches/${encodeURIComponent(branchId)}/mobile-command-reconciliations`,
    {
      method: "POST",
      csrf: true,
      body: {
        data: {
          commands: [{
            intent_id: idempotencyKey,
            operation: descriptor.operation,
            target: descriptor.target,
            idempotency_key: idempotencyKey,
          }],
        },
      },
    },
  )
  const items = array(envelope(payload).data)
  if (items.length !== 1) throw new ApiRepresentationError()
  const item = resource(items[0], "mobile_command_reconciliation")
  if (item.id !== idempotencyKey) throw new ApiRepresentationError()
  const outcome = oneOf(item.attributes.outcome, ["committed", "failed", "unknown"] as const)
  const committedAt = item.attributes.committed_at === undefined
    ? null
    : optionalString(item.attributes.committed_at)
  const resourceValue = item.attributes.resource
  if (outcome === "unknown") {
    if (resourceValue !== undefined || committedAt !== null) throw new ApiRepresentationError()
    return { outcome, resultReference: null }
  }
  const reference = record(resourceValue)
  const resultReference = string(reference.id)
  if (!string(reference.type) || !resultReference || committedAt === null ||
      !Number.isFinite(Date.parse(committedAt))) {
    throw new ApiRepresentationError()
  }
  return { outcome, resultReference }
}

export { reconcileCommand }
export type { CommandReconciliationOutcome }
