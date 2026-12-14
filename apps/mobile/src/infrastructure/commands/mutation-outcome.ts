import { ApiError, ApiRepresentationError, ApiTransportError } from "@/infrastructure/api/errors"

type MutationFailureClassification = "not_dispatched" | "rejected" | "unknown"

function classifyMutationFailure(error: unknown): MutationFailureClassification {
  if (error instanceof ApiRepresentationError) return "unknown"
  if (error instanceof ApiTransportError) return error.outcomeUnknown ? "unknown" : "not_dispatched"
  if (error instanceof Error && error.name === "AbortError") return "unknown"
  if (error instanceof ApiError) {
    if (error.status >= 500 || error.status === 408 || error.status === 425) return "unknown"
    if (error.status >= 400 && error.status < 500 && error.code !== "unknown_error") return "rejected"
    return "unknown"
  }
  return "not_dispatched"
}

export { classifyMutationFailure }
export type { MutationFailureClassification }
