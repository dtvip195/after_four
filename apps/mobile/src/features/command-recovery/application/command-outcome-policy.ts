import { commandOperationDefinitions, type CommandOperation } from "@/features/command-recovery/application/command-operation"
import type { CommandDispatchPhase } from "@/features/command-recovery/application/command-intent"
import { ApiError, ApiRepresentationError, ApiTransportError } from "@/infrastructure/api/errors"

type MutationFailureClassification = "not_dispatched" | "rejected" | "unknown"

function classifyMutationFailure(input: {
  operation: CommandOperation
  dispatchPhase: CommandDispatchPhase
  error: unknown
}): MutationFailureClassification {
  const { operation, dispatchPhase, error } = input
  if (dispatchPhase === "not_started" && error instanceof ApiTransportError && !error.outcomeUnknown) {
    return "not_dispatched"
  }
  if (dispatchPhase === "not_started" && error instanceof ApiError && error.dispatchPhase === "not_started") {
    return "not_dispatched"
  }
  if (error instanceof ApiRepresentationError) return "unknown"
  if (error instanceof ApiTransportError) return error.outcomeUnknown ? "unknown" : "not_dispatched"
  if (error instanceof Error && error.name === "AbortError") return "unknown"
  if (error instanceof ApiError) {
    if (error.dispatchPhase === "not_started") return "not_dispatched"
    if (error.status >= 500 || error.status === 408 || error.status === 425) return "unknown"
    if (commandOperationDefinitions[operation].definitiveNoCommitCodes.has(error.code)) return "rejected"
    return "unknown"
  }
  return "unknown"
}

export { classifyMutationFailure }
export type { MutationFailureClassification }
