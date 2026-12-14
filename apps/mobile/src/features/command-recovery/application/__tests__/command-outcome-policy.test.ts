import { ApiError, ApiRepresentationError, ApiTransportError } from "@/infrastructure/api/errors"
import { classifyMutationFailure } from "@/features/command-recovery/application/command-outcome-policy"

const classify = (error: unknown, dispatchPhase: "not_started" | "request_started" = "request_started") => (
  classifyMutationFailure({ operation: "order.confirm", dispatchPhase, error })
)

describe("classifyMutationFailure", () => {
  it.each([500, 502, 503, 504, 408, 425])("keeps HTTP %i unknown", (status) => {
    expect(classify(new ApiError(status, {}))).toBe("unknown")
  })

  it("keeps malformed responses, aborts and untyped errors unknown", () => {
    expect(classify(new ApiRepresentationError())).toBe("unknown")
    expect(classify(Object.assign(new Error(), { name: "AbortError" }))).toBe("unknown")
    expect(classify(new Error("unexpected"))).toBe("unknown")
  })

  it("accepts only typed proof that dispatch did not start", () => {
    expect(classify(new ApiTransportError(false), "not_started")).toBe("not_dispatched")
    expect(classify(new ApiError(401, {}, null, "not_started"), "not_started")).toBe("not_dispatched")
    expect(classify(new Error("local"), "not_started")).toBe("unknown")
  })

  it("uses the exact operation allowlist for definitive rejection", () => {
    const unavailable = { error: { code: "product_unavailable", message: "unavailable" } }
    expect(classifyMutationFailure({
      operation: "order.confirm", dispatchPhase: "response_received", error: new ApiError(409, unavailable),
    })).toBe("rejected")
    expect(classifyMutationFailure({
      operation: "payment.cash.confirm", dispatchPhase: "response_received", error: new ApiError(409, unavailable),
    })).toBe("unknown")
    expect(classify(new ApiError(409, { error: { code: "idempotency_conflict", message: "conflict" } })))
      .toBe("unknown")
  })

  it.each([
    ["cash.session.open", "cash_session_already_active"],
    ["cash.session.open", "cash_amount_invalid"],
    ["cash.session.count", "cash_count_invalid"],
    ["cash.session.count", "cash_variance_reason_required"],
    ["customer.register", "customer_phone_unavailable"],
  ] as const)("matches the Rails %s rejection contract", (operation, code) => {
    const error = new ApiError(422, { error: { code, message: "rejected" } })
    expect(classifyMutationFailure({ operation, dispatchPhase: "response_received", error })).toBe("rejected")
    expect(classifyMutationFailure({ operation: "order.confirm", dispatchPhase: "response_received", error }))
      .toBe("unknown")
  })
})
