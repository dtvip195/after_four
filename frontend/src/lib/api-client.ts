import { apiErrorMessage, fieldErrorMessage, messages } from "@after-four/contracts"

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
const ownerCsrfStorageKey = "after-four.owner-csrf-token"
const csrfCookieName = "after_four_csrf"

function readCookie(name: string) {
  if (typeof document === "undefined") return null
  const prefix = `${encodeURIComponent(name)}=`
  const value = document.cookie.split(";").map((entry) => entry.trim()).find((entry) => entry.startsWith(prefix))
  return value ? decodeURIComponent(value.slice(prefix.length)) : null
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
      message: fieldErrorMessage(optionalString(entry.code), entry.message),
    }]
  })
}

function decodeErrorPayload(value: unknown): ApiErrorPayload {
  const error = isRecord(value) && isRecord(value.error) ? value.error : {}
  return {
    code: optionalString(error.code) ?? "unknown_error",
    message: apiErrorMessage(optionalString(error.code), optionalString(error.message)),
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
    super(messages.common.errors.network_outcome_unknown)
    this.name = "ApiTransportError"
  }
}

class ApiRepresentationError extends Error {
  readonly code = "invalid_response"
  readonly retryable = true

  constructor() {
    super(messages.common.errors.invalid_response_state_preserved)
    this.name = "ApiRepresentationError"
  }
}

type ApiRequestOptions = {
  method?: "GET" | "POST" | "PUT" | "PATCH" | "DELETE"
  body?: unknown
  headers?: Record<string, string>
  csrf?: boolean
  signal?: AbortSignal
  sessionScope?: "workforce" | "operational"
  notifySessionExpired?: boolean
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
    const cookieToken = readCookie(csrfCookieName)
    const workforceToken = sessionStorage.getItem(csrfStorageKey) ?? cookieToken
    const ownerToken = sessionStorage.getItem(ownerCsrfStorageKey) ?? cookieToken
    if (!workforceToken && !ownerToken) {
      throw new ApiError(422, {
        error: {
          code: "csrf_unavailable",
          message: messages.authentication.errors.csrf_unavailable,
        },
      })
    }
    if (workforceToken) headers.set("X-CSRF-Token", workforceToken)
    else headers.set("X-Owner-CSRF-Token", ownerToken!)
  }

  const method = options.method ?? "GET"
  const maxAttempts = method === "GET" ? 3 : 1
  let response: Response | undefined
  for (let attempt = 0; attempt < maxAttempts; attempt += 1) {
    try {
      response = await fetch(path, {
        method,
        body: options.body === undefined ? undefined : JSON.stringify(options.body),
        credentials: "include",
        headers,
        signal: options.signal,
      })
      break
    } catch (error: unknown) {
      if (typeof DOMException !== "undefined" && error instanceof DOMException && error.name === "AbortError") throw error
      if (attempt === maxAttempts - 1) throw new ApiTransportError()
      await new Promise<void>((resolve, reject) => {
        const timeout = globalThis.setTimeout(resolve, 250 * (2 ** attempt))
        options.signal?.addEventListener("abort", () => {
          globalThis.clearTimeout(timeout)
          const abortReason = typeof DOMException === "undefined"
            ? new Error("Aborted")
            : new DOMException("Aborted", "AbortError")
          reject(options.signal?.reason ?? abortReason)
        }, { once: true })
      })
    }
  }
  if (!response) throw new ApiTransportError()

  if (response.status === 401 && options.notifySessionExpired !== false) {
    const ownerOperationalSession = options.sessionScope !== "workforce" &&
      !sessionStorage.getItem(csrfStorageKey) &&
      Boolean(sessionStorage.getItem(ownerCsrfStorageKey))
    if (typeof window !== "undefined") {
      window.dispatchEvent(new Event(ownerOperationalSession
        ? "after-four:owner-session-expired"
        : "after-four:session-expired"))
    }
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
  sessionStorage.removeItem(ownerCsrfStorageKey)
}

function clearCsrfToken() {
  sessionStorage.removeItem(csrfStorageKey)
}

function hasCsrfToken() {
  return Boolean(sessionStorage.getItem(csrfStorageKey) ?? readCookie(csrfCookieName))
}

function storeOwnerCsrfToken(value: string) {
  sessionStorage.setItem(ownerCsrfStorageKey, value)
  sessionStorage.removeItem(csrfStorageKey)
}

function clearOwnerCsrfToken() {
  sessionStorage.removeItem(ownerCsrfStorageKey)
}

function hasOwnerCsrfToken() {
  return Boolean(sessionStorage.getItem(ownerCsrfStorageKey) ?? readCookie(csrfCookieName))
}

function ownerCsrfToken() {
  return sessionStorage.getItem(ownerCsrfStorageKey) ?? readCookie(csrfCookieName)
}

export {
  ApiError,
  ApiRepresentationError,
  ApiTransportError,
  apiRequest,
  apiRequestWithResponse,
  clearCsrfToken,
  clearOwnerCsrfToken,
  hasCsrfToken,
  hasOwnerCsrfToken,
  ownerCsrfToken,
  storeCsrfToken,
  storeOwnerCsrfToken,
}
export type { ApiFieldError, ApiRequestOptions, ApiResponse }
