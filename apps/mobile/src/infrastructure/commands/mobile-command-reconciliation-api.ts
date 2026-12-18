import type {
  CommandReconciliationGateway,
  ReconciliationCommand,
  ReconciliationResult,
} from "@/features/command-recovery/application/command-recovery"
import type { CommandScope } from "@/features/command-recovery/application/command-intent"
import type { CommandTarget } from "@/features/command-recovery/application/command-operation"
import { apiRequest } from "@/infrastructure/api/api-client"
import { array, envelope, integer, oneOf, optionalString, record, resource, string } from "@/infrastructure/api/contract-decoder"
import { ApiRepresentationError } from "@/infrastructure/api/errors"

class MobileCommandReconciliationApi implements CommandReconciliationGateway {
  async reconcile(scope: CommandScope, commands: ReconciliationCommand[]) {
    const payload = await apiRequest(`/api/v1/branches/${encodeURIComponent(scope.branchId)}/mobile-command-reconciliations`, {
      method: "POST",
      body: {
        data: {
          commands: commands.map((command) => ({
            intent_id: command.intentId,
            operation: command.operation,
            target: encodeTarget(command.target),
            idempotency_key: command.idempotencyKey,
          })),
        },
      },
    })
    return decodeReconciliations(payload)
  }
}

function decodeReconciliations(value: unknown): ReconciliationResult[] {
  return array(envelope(value).data).map((item) => {
    const decoded = resource(item, "mobile_command_reconciliation")
    const outcome = oneOf(decoded.attributes.outcome, ["committed", "failed", "unknown"] as const)
    const resourceValue = decoded.attributes.resource
    let resultResource: ReconciliationResult["resource"] = null
    if (outcome === "committed" || outcome === "failed") {
      const reference = record(resourceValue)
      resultResource = {
        type: string(reference.type),
        id: string(reference.id),
        version: reference.version === null ? null : integer(reference.version),
      }
      if (!resultResource.type || !resultResource.id ||
          (resultResource.version !== null && resultResource.version < 0)) {
        throw new ApiRepresentationError()
      }
    } else if (resourceValue !== undefined && resourceValue !== null) {
      throw new ApiRepresentationError()
    }
    const committedAt = decoded.attributes.committed_at === undefined
      ? null
      : optionalString(decoded.attributes.committed_at)
    if ((outcome === "committed" || outcome === "failed") &&
        (resultResource === null || committedAt === null || !Number.isFinite(Date.parse(committedAt)))) {
      throw new ApiRepresentationError()
    }
    if (outcome === "unknown" && (resultResource !== null || committedAt !== null)) {
      throw new ApiRepresentationError()
    }
    return { intentId: decoded.id, outcome, resource: resultResource, committedAt }
  })
}

function encodeTarget(target: CommandTarget) {
  switch (target.kind) {
    case "legacy": throw new ApiRepresentationError()
    case "branch": return { kind: target.kind, branch_id: target.branchId }
    case "customer_registration": return { kind: target.kind, branch_id: target.branchId }
    case "order": return { kind: target.kind, order_id: target.orderId }
    case "order_item": return { kind: target.kind, order_id: target.orderId, item_id: target.itemId }
    case "cash_session": return { kind: target.kind, cash_session_id: target.cashSessionId }
    case "variant": return { kind: target.kind, variant_id: target.variantId }
    case "preparation_item": return { kind: target.kind, ticket_id: target.ticketId, item_id: target.itemId }
    case "preparation_ticket": return { kind: target.kind, ticket_id: target.ticketId }
    case "preparation_handoff": return { kind: target.kind, handoff_id: target.handoffId }
    case "print_job": return { kind: target.kind, print_job_id: target.printJobId }
    case "print_source": return {
      kind: target.kind,
      source_kind: target.sourceKind,
      source_id: target.sourceId,
      ...(target.originalPrintJobId ? { original_print_job_id: target.originalPrintJobId } : {}),
    }
  }
}

export { MobileCommandReconciliationApi, decodeReconciliations, encodeTarget }
