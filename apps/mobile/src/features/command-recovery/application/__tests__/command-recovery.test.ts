import { CommandRecoveryService } from "@/features/command-recovery/application/command-recovery"
import type { CommandReconciliationGateway } from "@/features/command-recovery/application/command-recovery"
import type { CommandJournal, CommandScope, NewCommandIntent } from "@/features/command-recovery/application/command-intent"
import { InMemoryCommandIntentStore } from "@/infrastructure/commands/in-memory-command-intent-store"

const scope: CommandScope = {
  actorId: "actor-1",
  brandId: "org-1",
  branchId: "11111111-1111-4111-8111-111111111111",
}

async function intent(store: CommandJournal, overrides: Partial<NewCommandIntent> = {}) {
  return store.create({
    ...scope,
    intentId: "intent-1",
    operation: "order.create",
    target: { kind: "branch", branchId: scope.branchId },
    payloadFingerprint: "a".repeat(64),
    idempotencyKey: "mobile-command-key-0001",
    ...overrides,
  })
}

describe("CommandRecoveryService", () => {
  it("resolves proven pre-dispatch intents locally without calling Rails", async () => {
    const store = new InMemoryCommandIntentStore()
    await intent(store)
    const gateway: CommandReconciliationGateway = { reconcile: jest.fn() }

    await expect(new CommandRecoveryService(store, gateway).recover(scope)).resolves.toEqual({
      inspected: 1, committed: 0, unresolved: 0, notDispatched: 1,
    })
    expect(gateway.reconcile).not.toHaveBeenCalled()
    await expect(store.find("intent-1")).resolves.toMatchObject({
      state: "resolved", resolutionKind: "not_dispatched", resolutionCode: "recovered_before_dispatch",
    })
  })

  it("uses authoritative results and leaves missing receipts unknown", async () => {
    const store = new InMemoryCommandIntentStore()
    await intent(store)
    await store.markDispatchStarted("intent-1", "2026-12-14T00:00:00.000Z")
    await store.markDispatchPhase("intent-1", "request_started", "2026-12-14T00:00:01.000Z")
    await store.markUnknown("intent-1", "2026-12-14T00:00:02.000Z")
    const gateway: CommandReconciliationGateway = {
      reconcile: jest.fn(async () => [{ intentId: "intent-1", outcome: "unknown" as const, resource: null, committedAt: null }]),
    }

    await expect(new CommandRecoveryService(store, gateway).recover(scope)).resolves.toMatchObject({ unresolved: 1 })
    await expect(store.find("intent-1")).resolves.toMatchObject({ state: "unknown", resolutionKind: null })
  })

  it("preserves an authoritative failed outcome as a terminal result with evidence", async () => {
    const store = new InMemoryCommandIntentStore()
    await intent(store)
    await store.markDispatchStarted("intent-1", "2026-12-14T00:00:00.000Z")
    await store.markDispatchPhase("intent-1", "request_started", "2026-12-14T00:00:01.000Z")
    await store.markUnknown("intent-1", "2026-12-14T00:00:02.000Z")
    const gateway: CommandReconciliationGateway = {
      reconcile: jest.fn(async () => [{
        intentId: "intent-1",
        outcome: "failed" as const,
        resource: { type: "payment_refund", id: "refund-1", version: 3 },
        committedAt: "2026-12-14T00:00:03.000Z",
      }]),
    }

    await expect(new CommandRecoveryService(store, gateway).recover(scope)).resolves.toEqual({
      inspected: 1, committed: 0, unresolved: 0, notDispatched: 0,
    })
    await expect(store.find("intent-1")).resolves.toMatchObject({
      state: "resolved",
      resolutionKind: "rejected",
      resolutionCode: "authoritative_command_failed",
      resultReference: { type: "payment_refund", id: "refund-1", version: 3 },
    })
  })

  it("restores reconciling rows to unknown when reconciliation transport fails", async () => {
    const store = new InMemoryCommandIntentStore()
    await intent(store)
    await store.markDispatchStarted("intent-1", "2026-12-14T00:00:00.000Z")
    await store.markDispatchPhase("intent-1", "request_started", "2026-12-14T00:00:01.000Z")
    const failure = new Error("offline")
    const gateway: CommandReconciliationGateway = { reconcile: jest.fn(async () => { throw failure }) }

    await expect(new CommandRecoveryService(store, gateway).recover(scope)).rejects.toBe(failure)
    await expect(store.find("intent-1")).resolves.toMatchObject({ state: "unknown" })
  })

  it("fails closed for incomplete or duplicated server results", async () => {
    const store = new InMemoryCommandIntentStore()
    await intent(store)
    await store.markDispatchStarted("intent-1", "2026-12-14T00:00:00.000Z")
    await store.markDispatchPhase("intent-1", "request_started", "2026-12-14T00:00:01.000Z")
    const gateway: CommandReconciliationGateway = { reconcile: jest.fn(async () => []) }

    await expect(new CommandRecoveryService(store, gateway).recover(scope))
      .rejects.toThrow("Phản hồi đối soát không đầy đủ")
    await expect(store.find("intent-1")).resolves.toMatchObject({ state: "unknown" })
  })

  it("keeps incomplete legacy targets visible without sending fabricated reconciliation data", async () => {
    const store = new InMemoryCommandIntentStore()
    await intent(store, { target: { kind: "legacy", reference: "v1-reference" } })
    await store.markDispatchStarted("intent-1", "2026-12-14T00:00:00.000Z")
    await store.markDispatchPhase("intent-1", "request_started", "2026-12-14T00:00:01.000Z")
    await store.markUnknown("intent-1", "2026-12-14T00:00:02.000Z")
    const gateway: CommandReconciliationGateway = { reconcile: jest.fn() }

    await expect(new CommandRecoveryService(store, gateway).recover(scope)).resolves.toMatchObject({ unresolved: 1 })
    expect(gateway.reconcile).not.toHaveBeenCalled()
    await expect(store.find("intent-1")).resolves.toMatchObject({ state: "unknown", target: { kind: "legacy" } })
  })

  it("keeps an invalid local target visible without starving valid reconciliation commands", async () => {
    const store = new InMemoryCommandIntentStore()
    await intent(store, {
      intentId: "invalid-print",
      operation: "print_job.create",
      target: { kind: "print_source", sourceKind: "customer_receipt", sourceId: "not-a-uuid" },
      idempotencyKey: "mobile-command-invalid-print",
    })
    await store.markDispatchStarted("invalid-print", "2026-12-14T00:00:00.000Z")
    await store.markDispatchPhase("invalid-print", "request_started", "2026-12-14T00:00:01.000Z")
    await store.markUnknown("invalid-print", "2026-12-14T00:00:02.000Z")
    await store.markReconciling("invalid-print", "2026-12-14T00:00:03.000Z")
    await intent(store, { intentId: "valid-order", idempotencyKey: "mobile-command-valid-order" })
    await store.markDispatchStarted("valid-order", "2026-12-14T00:00:00.000Z")
    await store.markDispatchPhase("valid-order", "request_started", "2026-12-14T00:00:01.000Z")
    const gateway: CommandReconciliationGateway = {
      reconcile: jest.fn(async (_scope, commands) => commands.map((command) => ({
        intentId: command.intentId,
        outcome: "committed" as const,
        resource: { type: "order", id: "22222222-2222-4222-8222-222222222222", version: 1 },
        committedAt: "2026-12-14T00:00:03.000Z",
      }))),
    }

    await expect(new CommandRecoveryService(store, gateway).recover(scope)).resolves.toEqual({
      inspected: 2, committed: 1, unresolved: 1, notDispatched: 0,
    })
    expect(gateway.reconcile).toHaveBeenCalledWith(scope, [expect.objectContaining({ intentId: "valid-order" })])
    await expect(store.find("invalid-print")).resolves.toMatchObject({ state: "unknown" })
    await expect(store.find("valid-order")).resolves.toMatchObject({ state: "resolved" })
  })

  it("does not leave later batches reconciling when the first batch fails", async () => {
    const store = new InMemoryCommandIntentStore()
    for (let index = 0; index < 51; index += 1) {
      const intentId = `intent-${index}`
      await intent(store, { intentId, idempotencyKey: `mobile-command-key-${String(index).padStart(4, "0")}` })
      await store.markDispatchStarted(intentId, "2026-12-14T00:00:00.000Z")
      await store.markDispatchPhase(intentId, "request_started", "2026-12-14T00:00:01.000Z")
    }
    const gateway: CommandReconciliationGateway = {
      reconcile: jest.fn(async () => { throw new Error("offline") }),
    }

    await expect(new CommandRecoveryService(store, gateway).recover(scope)).rejects.toThrow("offline")
    expect(gateway.reconcile).toHaveBeenCalledTimes(1)
    await expect(store.find("intent-50")).resolves.toMatchObject({ state: "dispatching" })
    expect((await store.unresolved(scope)).some((item) => item.state === "reconciling")).toBe(false)
  })
})
