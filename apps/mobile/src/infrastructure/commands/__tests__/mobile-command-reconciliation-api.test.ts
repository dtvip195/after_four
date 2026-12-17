import { decodeReconciliations, encodeTarget } from "@/infrastructure/commands/mobile-command-reconciliation-api"
import { ApiRepresentationError } from "@/infrastructure/api/errors"

describe("mobile command reconciliation contract", () => {
  it("decodes committed, failed, and unknown outcomes without exposing idempotency data", () => {
    expect(decodeReconciliations({ data: [
      {
        type: "mobile_command_reconciliation",
        id: "intent-1",
        attributes: {
          outcome: "committed",
          resource: { type: "order", id: "order-1", version: 2 },
          committed_at: "2026-12-14T00:00:00.000000Z",
        },
      },
      {
        type: "mobile_command_reconciliation",
        id: "intent-failed",
        attributes: {
          outcome: "failed",
          resource: { type: "payment_refund", id: "refund-1", version: 3 },
          committed_at: "2026-12-14T00:00:01.000000Z",
        },
      },
      { type: "mobile_command_reconciliation", id: "intent-2", attributes: { outcome: "unknown" } },
    ] })).toEqual([
      {
        intentId: "intent-1", outcome: "committed",
        resource: { type: "order", id: "order-1", version: 2 },
        committedAt: "2026-12-14T00:00:00.000000Z",
      },
      {
        intentId: "intent-failed", outcome: "failed",
        resource: { type: "payment_refund", id: "refund-1", version: 3 },
        committedAt: "2026-12-14T00:00:01.000000Z",
      },
      { intentId: "intent-2", outcome: "unknown", resource: null, committedAt: null },
    ])
  })

  it("rejects malformed committed and fabricated unknown representations", () => {
    expect(() => decodeReconciliations({ data: [{
      type: "mobile_command_reconciliation", id: "intent-1",
      attributes: { outcome: "committed", committed_at: "2026-12-14T00:00:00Z" },
    }] })).toThrow(ApiRepresentationError)
    expect(() => decodeReconciliations({ data: [{
      type: "mobile_command_reconciliation", id: "intent-1",
      attributes: { outcome: "unknown", resource: { type: "order", id: "order-1", version: 1 } },
    }] })).toThrow(ApiRepresentationError)
    expect(() => decodeReconciliations({ data: [{
      type: "mobile_command_reconciliation", id: "intent-1",
      attributes: { outcome: "unknown", committed_at: "2026-12-14T00:00:00Z" },
    }] })).toThrow(ApiRepresentationError)
    expect(() => decodeReconciliations({ data: [{
      type: "mobile_command_reconciliation", id: "intent-1",
      attributes: { outcome: "failed", committed_at: "2026-12-14T00:00:00Z" },
    }] })).toThrow(ApiRepresentationError)
  })

  it("serializes typed targets to the Rails wire contract", () => {
    expect(encodeTarget({ kind: "preparation_item", ticketId: "ticket-1", itemId: "item-1" }))
      .toEqual({ kind: "preparation_item", ticket_id: "ticket-1", item_id: "item-1" })
    expect(encodeTarget({ kind: "order_item", orderId: "order-1", itemId: "item-1" }))
      .toEqual({ kind: "order_item", order_id: "order-1", item_id: "item-1" })
    expect(encodeTarget({
      kind: "print_source", sourceKind: "customer_receipt", sourceId: "order-1", originalPrintJobId: "job-1",
    })).toEqual({
      kind: "print_source", source_kind: "customer_receipt", source_id: "order-1", original_print_job_id: "job-1",
    })
  })
})
