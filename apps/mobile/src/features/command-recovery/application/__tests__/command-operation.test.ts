import { parseCommandTarget, validateCommandTarget } from "@/features/command-recovery/application/command-operation"

describe("command operation target contracts", () => {
  it("accepts only the exact target shape registered for an operation", () => {
    expect(parseCommandTarget("order.confirm", { kind: "order", orderId: "order-1" }))
      .toEqual({ kind: "order", orderId: "order-1" })
    expect(() => parseCommandTarget("order.confirm", {
      kind: "order", orderId: "order-1", extra: "unsafe",
    })).toThrow("shape")
    expect(() => parseCommandTarget("order.confirm", { kind: "branch", branchId: "branch-1" }))
      .toThrow("does not match")
  })

  it("distinguishes original print requests from explicit reprint targets", () => {
    const sourceId = "11111111-1111-4111-8111-111111111111"
    const originalPrintJobId = "22222222-2222-4222-8222-222222222222"
    expect(() => validateCommandTarget("print_job.create", {
      kind: "print_source",
      sourceKind: "customer_receipt",
      sourceId,
      originalPrintJobId,
    })).toThrow("shape")
    expect(() => validateCommandTarget("print_job.reprint.create", {
      kind: "print_source",
      sourceKind: "customer_receipt",
      sourceId,
    })).toThrow("shape")
    expect(() => validateCommandTarget("print_job.create", {
      kind: "print_source", sourceKind: "customer_receipt", sourceId: "not-a-uuid",
    })).toThrow("canonical UUID")
  })
})
