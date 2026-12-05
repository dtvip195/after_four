import { expect, test } from "@playwright/test"

import { CommandIntentRegistry } from "../../src/features/pos/lib/command-intent"
import { array, envelope, integer, pageMeta, resource, string } from "../../src/features/pos/lib/contract-decoder"
import { ApiRepresentationError, ApiTransportError } from "../../src/lib/api-client"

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
