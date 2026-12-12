import { expect, test } from "@playwright/test"

import { CommandIntentRegistry } from "../../src/features/pos/lib/command-intent"
import { array, envelope, integer, pageMeta, resource, string } from "../../src/lib/contract-decoder"
import { ApiRepresentationError, ApiTransportError } from "../../src/lib/api-client"
import { decodeOrderOperation } from "../../src/features/pos/order-api"
import { decodePaymentRecovery } from "../../src/features/pos/payment-api"

test("retains one idempotency key for an unknown outcome and rotates only for a new intent", () => {
  const registry = new CommandIntentRegistry()
  const first = registry.key("confirm", "order-1:v2")

  registry.failed("confirm", new ApiTransportError())
  expect(registry.pending("confirm")).toBe(first)
  expect(registry.key("confirm", "order-1:v2")).toBe(first)

  const changedIntent = registry.key("confirm", "order-1:v3")
  expect(changedIntent).not.toBe(first)
})

test("releases an idempotency key after a definitive response or rejection", () => {
  const registry = new CommandIntentRegistry()
  const successKey = registry.key("cash", "order-1")
  registry.resolved("cash")
  expect(registry.key("cash", "order-1")).not.toBe(successKey)

  const rejectedKey = registry.key("refund", "order-1:1000")
  registry.failed("refund", new Error("definitive validation rejection"))
  expect(registry.key("refund", "order-1:1000")).not.toBe(rejectedKey)
})

test("strict contract primitives reject malformed representations", () => {
  expect(() => envelope({ data: null, meta: { page: { has_more: false, next_cursor: null } } })).not.toThrow()
  expect(() => resource({ type: "order", id: "id", attributes: [] })).toThrow(ApiRepresentationError)
  expect(() => array({})).toThrow(ApiRepresentationError)
  expect(() => integer(1.5)).toThrow(ApiRepresentationError)
  expect(() => string(12)).toThrow(ApiRepresentationError)
  expect(() => pageMeta({ page: { has_more: "false", next_cursor: null } })).toThrow(ApiRepresentationError)
})

test("authoritative Order detail requires version and item data", () => {
  const detail = orderDetailRepresentation()
  expect(decodeOrderOperation(detail)).toMatchObject({ id: "order-1", version: 4, items: [{ quantity: 2 }] })

  const summaryOnly = structuredClone(detail)
  const data = readRecord(summaryOnly.data)
  delete data.version
  expect(() => decodeOrderOperation(summaryOnly)).toThrow(ApiRepresentationError)
})

test("payment recovery decodes persisted Case and Refund actions fail closed", () => {
  const snapshot = paymentRecoveryRepresentation()
  expect(decodePaymentRecovery(snapshot)).toMatchObject({
    reconciliationCases: [{ id: "case-1", availableActions: ["reopen"] }],
    refunds: [{ id: "refund-1", status: "failed", availableActions: ["execute"] }],
  })

  const malformed = structuredClone(snapshot)
  const attributes = readRecord(readRecord(malformed.data).attributes)
  readRecord((attributes.refunds as unknown[])[0]).available_actions = "execute"
  expect(() => decodePaymentRecovery(malformed)).toThrow(ApiRepresentationError)

  const incomplete = structuredClone(snapshot)
  readRecord(readRecord(incomplete.data).attributes).complete = false
  expect(() => decodePaymentRecovery(incomplete)).toThrow(ApiRepresentationError)

  const unknownCaseStatus = structuredClone(snapshot)
  const caseAttributes = readRecord(readRecord(unknownCaseStatus.data).attributes)
  readRecord((caseAttributes.reconciliation_cases as unknown[])[0]).status = "unknown"
  expect(() => decodePaymentRecovery(unknownCaseStatus)).toThrow(ApiRepresentationError)

  const unknownRefundAction = structuredClone(snapshot)
  const refundAttributes = readRecord(readRecord(unknownRefundAction.data).attributes)
  readRecord((refundAttributes.refunds as unknown[])[0]).available_actions = ["delete"]
  expect(() => decodePaymentRecovery(unknownRefundAction)).toThrow(ApiRepresentationError)

  const unknownExecutionOutcome = structuredClone(snapshot)
  const executionAttributes = readRecord(readRecord(unknownExecutionOutcome.data).attributes)
  const refund = readRecord((executionAttributes.refunds as unknown[])[0])
  refund.execution_attempts = [{
    id: "attempt-1", executed_at: "2026-12-12T00:02:00Z", outcome: "unknown",
    method: "cash_manual", failure_code: null, actor_id: "actor-1",
  }]
  expect(() => decodePaymentRecovery(unknownExecutionOutcome)).toThrow(ApiRepresentationError)
})

function orderDetailRepresentation() {
  return { data: { type: "order", id: "order-1", version: 4, attributes: {
    branch_id: "branch-1", order_number: "AF-001", channel: "takeaway", status: "draft",
    total: { amount: "40000", currency: "VND" }, confirmed_at: null,
    payment_expires_at: null, created_at: "2026-12-12T00:00:00Z",
    updated_at: "2026-12-12T00:01:00Z", items: [{
      id: "item-1", category: { id: "category-1", name: "Coffee" },
      product: { id: "product-1", name: "Latte" }, variant: { id: "variant-1", name: "Hot" },
      modifiers: [], quantity: 2, unit_price: { amount: "20000", currency: "VND" },
      line_total: { amount: "40000", currency: "VND" }, note: null, confirmed_at: null,
    }],
  } } }
}

function paymentRecoveryRepresentation() {
  return { data: { type: "payment_recovery", id: "order-1", attributes: {
    order_id: "order-1", recovered_at: "2026-12-12T00:00:00Z", complete: true,
    reconciliation_cases: [{
      id: "case-1", status: "rejected", classification: "claim_only",
      evidence: { id: "evidence-1", recorded_at: "2026-12-12T00:00:00Z",
        source_type: "customer_claim", classification: "claim_only",
        amount: { amount: "120000", currency: "VND" }, actor_id: "actor-1" },
      decisions: [], available_actions: ["reopen"], intervention_required: true,
    }],
    refunds: [{
      id: "refund-1", requested_at: "2026-12-12T00:00:00Z",
      requested_by_actor_id: "actor-1", amount: { amount: "1000", currency: "VND" },
      method: "cash_manual", status: "failed", approved_at: "2026-12-12T00:01:00Z",
      approved_by_actor_id: "actor-1", execution_attempts: [],
      latest_failure_code: "manual_payout_interrupted", available_actions: ["execute"],
      intervention_required: true,
    }],
  } } }
}

function readRecord(value: unknown): Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) throw new Error("Expected record")
  return value as Record<string, unknown>
}
