import { expect, test } from "@playwright/test"

import {
  ApiError,
  ApiRepresentationError,
  ApiTransportError,
  apiRequest,
  storeCsrfToken,
} from "../../src/lib/api-client"
import { oneOf } from "../../src/lib/contract-decoder"

class MemoryStorage implements Storage {
  private readonly values = new Map<string, string>()
  get length() { return this.values.size }
  clear() { this.values.clear() }
  getItem(key: string) { return this.values.get(key) ?? null }
  key(index: number) { return [...this.values.keys()][index] ?? null }
  removeItem(key: string) { this.values.delete(key) }
  setItem(key: string, value: string) { this.values.set(key, value) }
}

const originalFetch = globalThis.fetch

test.beforeEach(() => {
  Object.defineProperty(globalThis, "sessionStorage", { configurable: true, value: new MemoryStorage() })
  Object.defineProperty(globalThis, "window", { configurable: true, value: new EventTarget() })
})

test.afterAll(() => {
  globalThis.fetch = originalFetch
  Reflect.deleteProperty(globalThis, "sessionStorage")
  Reflect.deleteProperty(globalThis, "window")
})

test("decodes canonical API errors without guessing field aliases", () => {
  const retryAt = new Date(Date.now() + 2_500).toUTCString()
  const error = new ApiError(422, {
    error: {
      code: "invalid_input",
      message: "Invalid",
      retryable: true,
      request_id: "request-1",
      field_errors: [
        { path: "/data/amount", code: "invalid", message: "must be positive" },
        { field: "legacy_alias", message: "ignored alias" },
      ],
    },
  }, retryAt)

  expect(error.code).toBe("invalid_input")
  expect(error.message).toBe("Thông tin không hợp lệ. Vui lòng kiểm tra lại.")
  expect(error.requestId).toBe("request-1")
  expect(error.fieldErrors).toEqual([
    { path: "/data/amount", code: "invalid", message: "Thông tin này không hợp lệ." },
    { path: null, code: null, message: "Thông tin này không hợp lệ." },
  ])
  expect(error.retryAfterSeconds).toBeGreaterThanOrEqual(1)
  expect(error.retryAfterSeconds).toBeLessThanOrEqual(3)
})

test("blocks state-changing requests when CSRF evidence is absent", async () => {
  let fetched = false
  globalThis.fetch = async () => {
    fetched = true
    return new Response()
  }

  await expect(apiRequest("/command", { method: "POST", csrf: true })).rejects.toMatchObject({
    name: "ApiError",
    code: "csrf_unavailable",
  })
  expect(fetched).toBe(false)
})

test("sends CSRF evidence and rejects malformed successful representations", async () => {
  storeCsrfToken("csrf-proof")
  globalThis.fetch = async (_input, init) => {
    expect(new Headers(init?.headers).get("X-CSRF-Token")).toBe("csrf-proof")
    return new Response("not-json", { status: 200, headers: { "Content-Type": "application/json" } })
  }

  await expect(apiRequest("/command", { method: "POST", csrf: true })).rejects.toBeInstanceOf(ApiRepresentationError)
})

test("classifies connection failures as unknown outcomes", async () => {
  globalThis.fetch = async () => { throw new Error("connection reset") }
  await expect(apiRequest("/read")).rejects.toBeInstanceOf(ApiTransportError)
})

test("decodes only explicitly allowed representation values", () => {
  const statuses = ["open", "closed"] as const

  expect(oneOf("open", statuses)).toBe("open")
  expect(() => oneOf("invented", statuses)).toThrow(ApiRepresentationError)
  expect(() => oneOf(1, statuses)).toThrow(ApiRepresentationError)
})
