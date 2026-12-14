type ApiFieldError = {
  path: string | null
  code: string | null
  message: string
}

type ApiErrorPayload = {
  code: string
  message: string
  retryable: boolean
  details: unknown
  requestId: string | null
  fieldErrors: ApiFieldError[]
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value)
}

function optionalString(value: unknown) {
  return typeof value === "string" && value.length > 0 ? value : null
}

function decodeFieldErrors(value: unknown): ApiFieldError[] {
  if (!Array.isArray(value)) return []
  return value.flatMap((entry) => {
    if (!isRecord(entry) || typeof entry.message !== "string") return []
    return [{
      path: optionalString(entry.path),
      code: optionalString(entry.code),
      message: entry.message,
    }]
  })
}

function decodeErrorPayload(value: unknown): ApiErrorPayload {
  const error = isRecord(value) && isRecord(value.error) ? value.error : {}
  return {
    code: optionalString(error.code) ?? "unknown_error",
    message: optionalString(error.message) ?? "Không thể hoàn tất yêu cầu.",
    retryable: error.retryable === true,
    details: error.details,
    requestId: optionalString(error.request_id),
    fieldErrors: decodeFieldErrors(error.field_errors),
  }
}

function parseRetryAfter(value: string | null) {
  if (!value) return null
  const seconds = Number(value)
  if (Number.isInteger(seconds) && seconds >= 0) return seconds
  const retryAt = Date.parse(value)
  if (!Number.isFinite(retryAt)) return null
  return Math.max(0, Math.ceil((retryAt - Date.now()) / 1_000))
}

class ApiError extends Error {
  readonly status: number
  readonly code: string
  readonly retryable: boolean
  readonly details: unknown
  readonly requestId: string | null
  readonly fieldErrors: ApiFieldError[]
  readonly retryAfterSeconds: number | null
  readonly dispatchPhase: "not_started" | "response_received"

  constructor(
    status: number,
    payload: unknown,
    retryAfter: string | null = null,
    dispatchPhase: "not_started" | "response_received" = "response_received",
  ) {
    const decoded = decodeErrorPayload(payload)
    super(decoded.message)
    this.name = "ApiError"
    this.status = status
    this.code = decoded.code
    this.retryable = decoded.retryable
    this.details = decoded.details
    this.requestId = decoded.requestId
    this.fieldErrors = decoded.fieldErrors
    this.retryAfterSeconds = parseRetryAfter(retryAfter)
    this.dispatchPhase = dispatchPhase
  }
}

class ApiTransportError extends Error {
  readonly code: "network_outcome_unknown" | "network_unavailable"
  readonly retryable = true
  readonly outcomeUnknown: boolean

  constructor(outcomeUnknown: boolean) {
    super(outcomeUnknown
      ? "Kết nối bị gián đoạn sau khi gửi lệnh. Chưa thể xác định kết quả; không tạo lệnh mới."
      : "Không thể kết nối máy chủ. Kiểm tra mạng rồi thử lại.")
    this.name = "ApiTransportError"
    this.code = outcomeUnknown ? "network_outcome_unknown" : "network_unavailable"
    this.outcomeUnknown = outcomeUnknown
  }
}

class ApiRepresentationError extends Error {
  readonly code = "invalid_response"
  readonly retryable = true

  constructor() {
    super("Máy chủ trả về dữ liệu không hợp lệ. Trạng thái trước đó được giữ nguyên.")
    this.name = "ApiRepresentationError"
  }
}

class SecureStorageUnavailableError extends Error {
  constructor() {
    super("Không thể truy cập vùng lưu trữ bảo mật trên thiết bị.")
    this.name = "SecureStorageUnavailableError"
  }
}

export { ApiError, ApiRepresentationError, ApiTransportError, SecureStorageUnavailableError }
export type { ApiFieldError }
