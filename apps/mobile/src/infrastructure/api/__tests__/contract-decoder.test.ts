import { envelope, pageMeta, resource } from "@/infrastructure/api/contract-decoder"
import { ApiError, ApiRepresentationError } from "@/infrastructure/api/errors"

describe("contract decoder", () => {
  it("decodes canonical envelopes and cursor metadata", () => {
    const root = envelope({
      data: { type: "thing", id: "one", version: 4, attributes: { name: "A" } },
      meta: { page: { next_cursor: null, has_more: false } },
    })
    expect(resource(root.data, "thing")).toStrictEqual({
      type: "thing",
      id: "one",
      version: 4,
      attributes: { name: "A" },
    })
    expect(pageMeta(root.meta)).toStrictEqual({ nextCursor: null, hasMore: false })
  })

  it("fails closed on malformed representations", () => {
    expect(() => resource({ type: "thing", id: 42, attributes: {} })).toThrow(ApiRepresentationError)
    expect(() => pageMeta({ page: { next_cursor: null, has_more: "false" } })).toThrow(ApiRepresentationError)
  })
})

describe("ApiError", () => {
  it("preserves structured field errors and retry metadata", () => {
    const error = new ApiError(429, {
      error: {
        code: "rate_limited",
        message: "Chờ",
        retryable: true,
        request_id: "request-1",
        field_errors: [{ path: "username", code: "invalid", message: "Sai" }],
      },
    }, "30")
    expect(error.status).toBe(429)
    expect(error.retryAfterSeconds).toBe(30)
    expect(error.fieldErrors).toStrictEqual([{ path: "username", code: "invalid", message: "Sai" }])
  })
})
