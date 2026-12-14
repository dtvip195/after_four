import { ApiError, ApiRepresentationError, ApiTransportError } from "@/infrastructure/api/errors"
import {
  CommandCoordinator,
  CommandJournalUnavailableError,
  CommandOutcomeUnknownError,
  CommandPendingRecoveryError,
  CommandPayloadConflictError,
} from "@/features/command-recovery/application/command-coordinator"
import type { CommandDispatchContext } from "@/features/command-recovery/application/command-intent"
import { InMemoryCommandIntentStore } from "@/infrastructure/commands/in-memory-command-intent-store"

const scope = { actorId: "actor-1", organizationId: "organization-1", branchId: "branch-1" }
const fingerprint = async (descriptor: unknown) => JSON.stringify(descriptor)

function sequence(prefix: string) {
  let value = 0
  return () => `${prefix}-${++value}`
}

function coordinator(store = new InMemoryCommandIntentStore()) {
  return {
    store,
    coordinator: new CommandCoordinator(store, {
      createIntentId: sequence("intent"),
      createIdempotencyKey: sequence("mobile-key-000000"),
      fingerprint,
      now: sequence("2026-12-14T00:00:0"),
    }),
  }
}

function command<T>(dispatch: (context: CommandDispatchContext) => Promise<T>, payload: unknown = { amount: "10" }) {
  return {
    scope,
    operation: "payment.cash.confirm" as const,
    target: { kind: "order" as const, orderId: "order-1" },
    payload,
    dispatch,
  }
}

async function dispatched(context: CommandDispatchContext) {
  await context.transportLifecycle.requestStarted()
  await context.transportLifecycle.responseReceived()
  await context.transportLifecycle.responseParsed()
}

describe("CommandCoordinator", () => {
  it("creates a distinct durable identity for sequential identical user intentions", async () => {
    const { coordinator: subject, store } = coordinator()
    const keys: string[] = []
    const dispatch = async (context: CommandDispatchContext) => {
      keys.push(context.idempotencyKey)
      await dispatched(context)
      return { id: `payment-${keys.length}`, version: keys.length }
    }

    await subject.executeNew(command(dispatch))
    await subject.executeNew(command(dispatch))

    expect(keys).toEqual(["mobile-key-000000-1", "mobile-key-000000-2"])
    expect((await store.find("intent-1"))?.resolutionKind).toBe("committed")
    expect((await store.find("intent-2"))?.resolutionKind).toBe("committed")
  })

  it("persists dispatch start before invoking transport and retains an unknown outcome", async () => {
    const { coordinator: subject, store } = coordinator()
    const dispatch = jest.fn(async (context: CommandDispatchContext) => {
      expect((await store.find("intent-1"))?.state).toBe("dispatching")
      await context.transportLifecycle.requestStarted()
      throw new ApiTransportError(true)
    })

    await expect(subject.executeNew(command(dispatch))).rejects.toMatchObject({
      name: "CommandOutcomeUnknownError", intentId: "intent-1",
    })
    expect(await store.unresolved(scope)).toMatchObject([{
      intentId: "intent-1",
      idempotencyKey: "mobile-key-000000-1",
      state: "unknown",
      dispatchPhase: "request_started",
    }])
  })

  it("retries only an explicit intent with the same key and immutable fingerprint", async () => {
    const { coordinator: subject, store } = coordinator()
    await expect(subject.executeNew(command(async (context) => {
      await context.transportLifecycle.requestStarted()
      throw new ApiTransportError(true)
    }))).rejects.toBeInstanceOf(CommandOutcomeUnknownError)

    const retry = jest.fn(async (context: CommandDispatchContext) => {
      await dispatched(context)
      return context.idempotencyKey
    })
    await expect(subject.retry("intent-1", command(retry, { amount: "11" })))
      .rejects.toBeInstanceOf(CommandPayloadConflictError)
    await expect(subject.retry("intent-1", command(retry))).resolves.toBe("mobile-key-000000-1")
    expect((await store.find("intent-1"))?.state).toBe("resolved")
  })

  it("blocks a new intention for an unresolved target unless the operator explicitly acknowledged it", async () => {
    const { coordinator: subject, store } = coordinator()
    const fail = async (context: CommandDispatchContext) => {
      await context.transportLifecycle.requestStarted()
      throw new ApiTransportError(true)
    }
    await expect(subject.executeNew(command(fail))).rejects.toBeInstanceOf(CommandOutcomeUnknownError)
    await expect(subject.executeNew(command(fail))).rejects.toBeInstanceOf(CommandPendingRecoveryError)
    await subject.acknowledgeNewIntent("intent-1")
    await expect(subject.executeNew(command(fail)))
      .rejects.toMatchObject({ intentId: "intent-2" })
    expect(await store.unresolved(scope)).toHaveLength(2)
    await expect(subject.executeNew(command(fail))).rejects.toBeInstanceOf(CommandPendingRecoveryError)
  })

  it("requires acknowledgement before a typed command can supersede same-operation legacy uncertainty", async () => {
    const { coordinator: subject, store } = coordinator()
    await store.create({
      ...scope,
      intentId: "legacy-intent",
      operation: "payment.cash.confirm",
      target: { kind: "legacy", reference: "old-order-reference" },
      payloadFingerprint: "a".repeat(64),
      idempotencyKey: "mobile-legacy-key-0001",
    })
    await store.markDispatchStarted("legacy-intent", "2026-12-14T00:00:00.000Z")
    await store.markDispatchPhase("legacy-intent", "request_started", "2026-12-14T00:00:01.000Z")

    const dispatch = jest.fn(async () => "ok")
    await expect(subject.executeNew(command(dispatch))).rejects.toBeInstanceOf(CommandPendingRecoveryError)
    expect(dispatch).not.toHaveBeenCalled()
    await subject.acknowledgeNewIntent("legacy-intent")
    await expect(subject.executeNew(command(async (context) => {
      await dispatched(context)
      return "ok"
    }))).resolves.toBe("ok")
  })

  it("coalesces duplicate taps only while the same command is in flight", async () => {
    const { coordinator: subject } = coordinator()
    let release: (() => void) | undefined
    const dispatch = jest.fn(async (context: CommandDispatchContext) => {
      await context.transportLifecycle.requestStarted()
      await new Promise<void>((resolve) => { release = resolve })
      await context.transportLifecycle.responseReceived()
      await context.transportLifecycle.responseParsed()
      return "ok"
    })
    const first = subject.executeNew(command(dispatch))
    const second = subject.executeNew(command(dispatch))
    await new Promise<void>((resolve) => setImmediate(resolve))
    release?.()
    await expect(Promise.all([first, second])).resolves.toEqual(["ok", "ok"])
    expect(dispatch).toHaveBeenCalledTimes(1)
  })

  it.each([
    new ApiRepresentationError(),
    new ApiError(502, {}),
    new ApiError(409, { error: { code: "idempotency_conflict", message: "conflict" } }),
    new Error("untyped failure"),
  ])("keeps non-authoritative post-dispatch failures unknown: %s", async (failure) => {
    const { coordinator: subject, store } = coordinator()
    await expect(subject.executeNew(command(async (context) => {
      await context.transportLifecycle.requestStarted()
      throw failure
    }))).rejects.toBeInstanceOf(CommandOutcomeUnknownError)
    expect((await store.find("intent-1"))?.state).toBe("unknown")
  })

  it("resolves only an endpoint-allowlisted rejection", async () => {
    const { coordinator: subject, store } = coordinator()
    await expect(subject.executeNew(command(async (context) => {
      await context.transportLifecycle.requestStarted()
      await context.transportLifecycle.responseReceived()
      throw new ApiError(422, { error: { code: "order_not_payable", message: "invalid" } })
    }))).rejects.toBeInstanceOf(ApiError)
    expect(await store.find("intent-1")).toMatchObject({ state: "resolved", resolutionKind: "rejected" })
  })

  it("fails closed without dispatch when durable preparation is unavailable", async () => {
    const store = new InMemoryCommandIntentStore()
    store.failNextCreate(new Error("corrupt database"))
    const { coordinator: subject } = coordinator(store)
    const dispatch = jest.fn(async () => "never")
    await expect(subject.executeNew(command(dispatch))).rejects.toBeInstanceOf(CommandJournalUnavailableError)
    expect(dispatch).not.toHaveBeenCalled()
  })
})
