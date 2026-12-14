import { ApiError, ApiRepresentationError, ApiTransportError } from "@/infrastructure/api/errors"
import {
  CommandCoordinator,
  CommandJournalUnavailableError,
  CommandOutcomeUnknownError,
  CommandPayloadConflictError,
  fingerprintCommandPayload,
} from "@/infrastructure/commands/command-coordinator"
import { InMemoryCommandIntentStore } from "@/infrastructure/commands/in-memory-command-intent-store"

const mockDigestStringAsync = jest.fn(async (_algorithm: unknown, _value: unknown) => "a".repeat(64))

jest.mock("expo-crypto", () => ({
  CryptoDigestAlgorithm: { SHA256: "SHA-256" },
  digestStringAsync: (algorithm: unknown, value: unknown) => mockDigestStringAsync(algorithm, value),
  randomUUID: () => "00000000-0000-4000-8000-000000000000",
}))

const scope = {
  actorId: "actor-1",
  organizationId: "organization-1",
  branchId: "branch-1",
}

const fingerprint = async (payload: unknown) => JSON.stringify(payload)

function command<T>(dispatch: (key: string) => Promise<T>, payload: unknown = { amount: 10 }) {
  return {
    scope,
    operation: "payment.cash.confirm",
    target: "order-1",
    payload,
    dispatch,
  }
}

describe("CommandCoordinator", () => {
  it("hashes canonical payload data without persisting the sensitive request body", async () => {
    const first = await fingerprintCommandPayload({ phone: "0900000000", nested: { b: 2, a: 1 } })
    const second = await fingerprintCommandPayload({ nested: { a: 1, b: 2 }, phone: "0900000000" })

    expect(first).toBe(second)
    expect(first).toMatch(/^[0-9a-f]{64}$/)
    expect(first).not.toContain("0900000000")
    expect(mockDigestStringAsync.mock.calls[0]?.[1]).toBe(mockDigestStringAsync.mock.calls[1]?.[1])
  })

  it("persists an actor/organization/Branch-scoped identity before dispatch", async () => {
    const store = new InMemoryCommandIntentStore()
    const coordinator = new CommandCoordinator(store, { createKey: () => "key-1", fingerprint })

    await coordinator.execute(command(async (key) => {
      expect(key).toBe("key-1")
      expect(await store.unresolved(scope)).toHaveLength(1)
      return "ok"
    }))

    expect(await store.unresolved(scope)).toHaveLength(0)
  })

  it("restores the same command identity in a new coordinator after an unknown outcome", async () => {
    const store = new InMemoryCommandIntentStore()
    let sequence = 0
    const createCoordinator = () => new CommandCoordinator(store, {
      createKey: () => `key-${++sequence}`,
      fingerprint,
    })
    const firstDispatch = jest.fn(async () => { throw new ApiTransportError(true) })

    await expect(createCoordinator().execute(command(firstDispatch))).rejects.toBeInstanceOf(CommandOutcomeUnknownError)
    const pending = await store.unresolved(scope)
    expect(pending).toMatchObject([{ idempotencyKey: "key-1", state: "unknown" }])

    const secondDispatch = jest.fn(async (key: string) => key)
    await expect(createCoordinator().execute(command(secondDispatch))).resolves.toBe("key-1")
    expect(secondDispatch).toHaveBeenCalledWith("key-1")
    expect(await store.unresolved(scope)).toHaveLength(0)
  })

  it.each([
    new ApiTransportError(true),
    new ApiRepresentationError(),
    new ApiError(502, {}),
    new ApiError(503, {}),
    new ApiError(504, {}),
    Object.assign(new Error("aborted"), { name: "AbortError" }),
  ])("preserves identity for an uncertain post-dispatch outcome: %s", async (failure) => {
    const store = new InMemoryCommandIntentStore()
    const coordinator = new CommandCoordinator(store, { createKey: () => "stable-key", fingerprint })

    await expect(coordinator.execute(command(async () => { throw failure })))
      .rejects.toBeInstanceOf(CommandOutcomeUnknownError)

    expect(await store.unresolved(scope)).toMatchObject([
      { idempotencyKey: "stable-key", payloadFingerprint: JSON.stringify({ amount: 10 }), state: "unknown" },
    ])
  })

  it("cleans up identity after an explicit no-commit rejection", async () => {
    const store = new InMemoryCommandIntentStore()
    const coordinator = new CommandCoordinator(store, { createKey: () => "rejected-key", fingerprint })

    await expect(coordinator.execute(command(async () => {
      throw new ApiError(422, { error: { code: "invalid_request", message: "invalid" } })
    }))).rejects.toBeInstanceOf(ApiError)

    expect(await store.unresolved(scope)).toHaveLength(0)
  })

  it("does not silently reuse or replace an unresolved key when payload changes", async () => {
    const store = new InMemoryCommandIntentStore()
    let sequence = 0
    const coordinator = new CommandCoordinator(store, { createKey: () => `key-${++sequence}`, fingerprint })
    await expect(coordinator.execute(command(async () => { throw new ApiTransportError(true) })))
      .rejects.toBeInstanceOf(CommandOutcomeUnknownError)

    const changedDispatch = jest.fn(async () => "never")
    await expect(coordinator.execute(command(changedDispatch, { amount: 11 })))
      .rejects.toBeInstanceOf(CommandPayloadConflictError)
    expect(changedDispatch).not.toHaveBeenCalled()
    expect(await store.unresolved(scope)).toMatchObject([{ idempotencyKey: "key-1" }])
  })

  it.each([
    { ...scope, actorId: "actor-2" },
    { ...scope, organizationId: "organization-2" },
    { ...scope, branchId: "branch-2" },
  ])("never reuses an unresolved identity across scope %j", async (otherScope) => {
    const store = new InMemoryCommandIntentStore()
    let sequence = 0
    const coordinator = new CommandCoordinator(store, { createKey: () => `key-${++sequence}`, fingerprint })
    await expect(coordinator.execute(command(async () => { throw new ApiTransportError(true) })))
      .rejects.toBeInstanceOf(CommandOutcomeUnknownError)

    await expect(coordinator.execute({
      ...command(async (key) => key),
      scope: otherScope,
    })).resolves.toBe("key-2")
  })

  it("fails closed without dispatch when journal persistence is unavailable or corrupt", async () => {
    const store = new InMemoryCommandIntentStore()
    store.failNextAcquire(new Error("corrupt database"))
    const dispatch = jest.fn(async () => "never")
    const coordinator = new CommandCoordinator(store, { createKey: () => "key-1", fingerprint })

    await expect(coordinator.execute(command(dispatch))).rejects.toBeInstanceOf(CommandJournalUnavailableError)
    expect(dispatch).not.toHaveBeenCalled()
  })

  it("coalesces duplicate taps while the same logical command is in flight", async () => {
    const store = new InMemoryCommandIntentStore()
    const coordinator = new CommandCoordinator(store, { createKey: () => "key-1", fingerprint })
    let release: ((value: string) => void) | undefined
    const dispatch = jest.fn(() => new Promise<string>((resolve) => { release = resolve }))

    const first = coordinator.execute(command(dispatch))
    const second = coordinator.execute(command(dispatch))
    await new Promise<void>((resolve) => setImmediate(() => resolve()))
    release?.("ok")

    await expect(Promise.all([first, second])).resolves.toEqual(["ok", "ok"])
    expect(dispatch).toHaveBeenCalledTimes(1)
  })

  it("keeps multiple pending operations independently", async () => {
    const store = new InMemoryCommandIntentStore()
    let sequence = 0
    const coordinator = new CommandCoordinator(store, { createKey: () => `key-${++sequence}`, fingerprint })
    const fail = async () => { throw new ApiTransportError(true) }

    await expect(coordinator.execute(command(fail))).rejects.toBeInstanceOf(CommandOutcomeUnknownError)
    await expect(coordinator.execute({ ...command(fail), operation: "order.confirm", target: "order-2" }))
      .rejects.toBeInstanceOf(CommandOutcomeUnknownError)

    expect(await store.unresolved(scope)).toHaveLength(2)
  })
})
