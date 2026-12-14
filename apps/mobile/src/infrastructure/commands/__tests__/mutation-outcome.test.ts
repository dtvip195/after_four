import { ApiError, ApiRepresentationError, ApiTransportError } from "@/infrastructure/api/errors"
import { classifyMutationFailure } from "@/infrastructure/commands/mutation-outcome"

describe("classifyMutationFailure", () => {
  it.each([502, 503, 504, 500])("classifies HTTP %i as outcome unknown", (status) => {
    expect(classifyMutationFailure(new ApiError(status, {}))).toBe("unknown")
  })

  it("classifies malformed or undecodable successful responses as outcome unknown", () => {
    expect(classifyMutationFailure(new ApiRepresentationError())).toBe("unknown")
  })

  it("classifies post-dispatch transport and abort failures as outcome unknown", () => {
    expect(classifyMutationFailure(new ApiTransportError(true))).toBe("unknown")
    expect(classifyMutationFailure(Object.assign(new Error(), { name: "AbortError" }))).toBe("unknown")
  })

  it("classifies local and guaranteed no-commit failures separately", () => {
    expect(classifyMutationFailure(new Error("local validation"))).toBe("not_dispatched")
    expect(classifyMutationFailure(new ApiTransportError(false))).toBe("not_dispatched")
    const rejected = { error: { code: "invalid_request", message: "invalid" } }
    expect(classifyMutationFailure(new ApiError(409, rejected))).toBe("rejected")
    expect(classifyMutationFailure(new ApiError(422, rejected))).toBe("rejected")
    expect(classifyMutationFailure(new ApiError(422, {}))).toBe("unknown")
  })
})
