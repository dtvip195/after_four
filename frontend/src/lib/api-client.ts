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

const csrfStorageKey = "after-four.csrf-token"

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

  constructor(status: number, payload: unknown, retryAfter: string | null = null) {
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
  }
}

class ApiTransportError extends Error {
  readonly code = "network_outcome_unknown"
  readonly retryable = true

  constructor() {
    super("Không thể xác định kết quả do kết nối bị gián đoạn. Hãy kiểm tra trạng thái trước khi thử lại.")
    this.name = "ApiTransportError"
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

type ApiRequestOptions = {
  method?: "GET" | "POST" | "PUT" | "PATCH" | "DELETE"
  body?: unknown
  headers?: Record<string, string>
  csrf?: boolean
  signal?: AbortSignal
}

type ApiResponse = {
  payload: unknown
  status: number
  headers: Headers
}

async function apiRequestWithResponse(
  path: string,
  options: ApiRequestOptions = {}
): Promise<ApiResponse> {
  const headers = new Headers(options.headers)
  headers.set("Accept", "application/json")
  if (options.body !== undefined) {
    headers.set("Content-Type", "application/json")
  }
  if (options.csrf) {
    const csrfToken = sessionStorage.getItem(csrfStorageKey)
    if (!csrfToken) {
      throw new ApiError(422, {
        error: {
          code: "csrf_unavailable",
          message: "Phiên này chưa có bằng chứng CSRF. Hãy đăng nhập lại trước khi gửi lệnh.",
        },
      })
    }
    headers.set("X-CSRF-Token", csrfToken)
  }

  let response: Response
  try {
    response = await fetch(path, {
      method: options.method ?? "GET",
      body: options.body === undefined ? undefined : JSON.stringify(options.body),
      credentials: "include",
      headers,
      signal: options.signal,
    })
  } catch (error: unknown) {
    if (error instanceof DOMException && error.name === "AbortError") throw error
    throw new ApiTransportError()
  }

  if (response.status === 401) {
    window.dispatchEvent(new Event("after-four:session-expired"))
  }
  if (response.status === 204) {
    if (!response.ok) throw new ApiError(response.status, {})
    return { payload: undefined, status: response.status, headers: response.headers }
  }

  const contentType = response.headers.get("Content-Type")?.toLowerCase() ?? ""
  if (!contentType.includes("application/json")) {
    if (!response.ok) {
      throw new ApiError(response.status, {}, response.headers.get("Retry-After"))
    }
    throw new ApiRepresentationError()
  }

  let payload: unknown
  try {
    payload = await response.json()
  } catch {
    if (!response.ok) {
      throw new ApiError(response.status, {}, response.headers.get("Retry-After"))
    }
    throw new ApiRepresentationError()
  }
  if (!response.ok) {
    throw new ApiError(response.status, payload, response.headers.get("Retry-After"))
  }
  return { payload, status: response.status, headers: response.headers }
}

async function apiRequest(path: string, options: ApiRequestOptions = {}): Promise<unknown> {
  return (await apiRequestWithResponse(path, options)).payload
}

function storeCsrfToken(value: string) {
  sessionStorage.setItem(csrfStorageKey, value)
}

function clearCsrfToken() {
  sessionStorage.removeItem(csrfStorageKey)
}

function hasCsrfToken() {
  return Boolean(sessionStorage.getItem(csrfStorageKey))
}

export {
  ApiError,
  ApiRepresentationError,
  ApiTransportError,
  apiRequest,
  apiRequestWithResponse,
  clearCsrfToken,
  hasCsrfToken,
  storeCsrfToken,
}
export type { ApiFieldError, ApiRequestOptions, ApiResponse }
