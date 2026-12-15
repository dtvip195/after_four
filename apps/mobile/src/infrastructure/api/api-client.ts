import * as Crypto from "expo-crypto"
import { fetch } from "expo/fetch"
import { messages } from "@after-four/contracts"

import { ApiError, ApiRepresentationError, ApiTransportError } from "@/infrastructure/api/errors"
import type { CommandTransportLifecycle } from "@/features/command-recovery/application/command-intent"
import { environment } from "@/infrastructure/config/environment"

type ApiRequestOptions = {
  method?: "GET" | "POST" | "PUT" | "PATCH" | "DELETE"
  body?: unknown
  headers?: Record<string, string>
  signal?: AbortSignal
  authentication?: "required" | "none"
  token?: string
  commandLifecycle?: CommandTransportLifecycle
}

type ApiResponse = {
  payload: unknown
  status: number
  headers: Headers
}

let sessionTokenProvider: () => string | null = () => null
let unauthorizedHandler: () => void = () => undefined

function configureApiAuthentication(options: {
  tokenProvider: () => string | null
  onUnauthorized: () => void
}) {
  sessionTokenProvider = options.tokenProvider
  unauthorizedHandler = options.onUnauthorized
}

function isMutation(method: ApiRequestOptions["method"]) {
  return method !== undefined && method !== "GET"
}

async function apiRequestWithResponse(path: string, options: ApiRequestOptions = {}): Promise<ApiResponse> {
  const method = options.method ?? "GET"
  const headers = new Headers(options.headers)
  headers.set("Accept", "application/json")
  headers.set("X-Request-ID", Crypto.randomUUID())
  if (options.body !== undefined) headers.set("Content-Type", "application/json")

  if ((options.authentication ?? "required") === "required") {
    const token = options.token ?? sessionTokenProvider()
    if (!token) {
      throw new ApiError(401, {
        error: { code: "authentication_required", message: messages.authentication.errors.authentication_required },
      }, null, "not_started")
    }
    headers.set("Authorization", `Bearer ${token}`)
  }

  let requestUrl: string
  let requestBody: string | undefined
  try {
    requestUrl = new URL(path, `${environment.apiBaseUrl}/`).toString()
    requestBody = options.body === undefined ? undefined : JSON.stringify(options.body)
  } catch {
    throw new ApiTransportError(false)
  }

  let response: Response
  try {
    await options.commandLifecycle?.requestStarted()
    response = await fetch(requestUrl, {
      method,
      body: requestBody,
      headers,
      signal: options.signal,
    })
  } catch (error: unknown) {
    if (error instanceof Error && error.name === "AbortError") throw error
    throw new ApiTransportError(isMutation(method))
  }

  await options.commandLifecycle?.responseReceived()

  if (response.status === 401 && (options.authentication ?? "required") === "required") {
    unauthorizedHandler()
  }
  if (response.status === 204) {
    if (!response.ok) throw new ApiError(response.status, {})
    await options.commandLifecycle?.responseParsed()
    return { payload: undefined, status: response.status, headers: response.headers }
  }

  const contentType = response.headers.get("Content-Type")?.toLowerCase() ?? ""
  if (!contentType.includes("application/json")) {
    if (!response.ok) throw new ApiError(response.status, {}, response.headers.get("Retry-After"))
    throw new ApiRepresentationError()
  }

  let payload: unknown
  try {
    payload = await response.json()
  } catch {
    if (!response.ok) throw new ApiError(response.status, {}, response.headers.get("Retry-After"))
    throw new ApiRepresentationError()
  }
  if (!response.ok) {
    throw new ApiError(response.status, payload, response.headers.get("Retry-After"))
  }
  await options.commandLifecycle?.responseParsed()
  return { payload, status: response.status, headers: response.headers }
}

async function apiRequest(path: string, options: ApiRequestOptions = {}) {
  return (await apiRequestWithResponse(path, options)).payload
}

export { apiRequest, apiRequestWithResponse, configureApiAuthentication }
export type { ApiRequestOptions, ApiResponse }
