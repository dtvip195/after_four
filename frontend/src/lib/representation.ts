import { apiErrorMessage, messages } from "@after-four/contracts"

class PlatformApiError extends Error {
  readonly status: number
  readonly code: string

  constructor(status: number, code: string, message: string) {
    super(apiErrorMessage(code, message))
    this.name = "PlatformApiError"
    this.status = status
    this.code = code
  }
}

function asRecord(value: unknown): Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    throw new PlatformApiError(502, "invalid_response", messages.common.errors.invalid_response)
  }
  return value as Record<string, unknown>
}

export { PlatformApiError, asRecord }
