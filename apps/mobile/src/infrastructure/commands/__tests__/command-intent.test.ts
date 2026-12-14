import { ApiError, ApiTransportError } from "@/infrastructure/api/errors"
import { CommandIntentRegistry } from "@/infrastructure/commands/command-intent"

describe("CommandIntentRegistry", () => {
  it("reuses the key for the same command after an unknown network outcome", () => {
    let sequence = 0
    const registry = new CommandIntentRegistry(() => `key-${++sequence}`)
    const first = registry.key("cash", "order-1")
    registry.failed("cash", new ApiTransportError(true))
    expect(registry.key("cash", "order-1")).toBe(first)
  })

  it("creates a new key after a definitive server rejection", () => {
    let sequence = 0
    const registry = new CommandIntentRegistry(() => `key-${++sequence}`)
    const first = registry.key("cash", "order-1")
    registry.failed("cash", new ApiError(409, { error: { message: "Conflict" } }))
    expect(registry.key("cash", "order-1")).not.toBe(first)
  })

  it("creates a new key when the command fingerprint changes", () => {
    let sequence = 0
    const registry = new CommandIntentRegistry(() => `key-${++sequence}`)
    expect(registry.key("quantity", "item:1")).not.toBe(registry.key("quantity", "item:2"))
  })
})
