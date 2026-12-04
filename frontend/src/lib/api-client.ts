type ApiErrorPayload = {
  error?: {
    code?: string
    message?: string
    retryable?: boolean
    details?: unknown
  }
}

const csrfStorageKey = "after-four.csrf-token"

class ApiError extends Error {
  readonly status: number
  readonly code: string
  readonly retryable: boolean
  readonly details: unknown

  constructor(status: number, payload: ApiErrorPayload) {
    const error = payload.error
    super(error?.message ?? "Không thể hoàn tất yêu cầu.")
    this.name = "ApiError"
    this.status = status
    this.code = error?.code ?? "unknown_error"
    this.retryable = error?.retryable ?? false
    this.details = error?.details
  }
}

type ApiRequestOptions = {
  method?: "GET" | "POST" | "PUT" | "PATCH" | "DELETE"
  body?: unknown
  headers?: Record<string, string>
  csrf?: boolean
}

async function apiRequest<T>(path: string, options: ApiRequestOptions = {}): Promise<T> {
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
          message: "Phiên này không có bằng chứng CSRF. Vui lòng đăng nhập lại.",
        },
      })
    }
    headers.set("X-CSRF-Token", csrfToken)
  }

  const response = await fetch(path, {
    method: options.method ?? "GET",
    body: options.body === undefined ? undefined : JSON.stringify(options.body),
    credentials: "include",
    headers,
  })
  if (response.status === 204) {
    return undefined as T
  }

  const payload = (await response.json().catch(() => ({}))) as T & ApiErrorPayload
  if (!response.ok) {
    if (response.status === 401) {
      window.dispatchEvent(new Event("after-four:session-expired"))
    }
    throw new ApiError(response.status, payload)
  }
  return payload
}

function storeCsrfToken(value: string) {
  sessionStorage.setItem(csrfStorageKey, value)
}

function clearCsrfToken() {
  sessionStorage.removeItem(csrfStorageKey)
}

export { ApiError, apiRequest, clearCsrfToken, storeCsrfToken }
