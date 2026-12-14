import {
  commandLogicalKey,
  type AcquireCommandIntentResult,
  type CommandIntent,
  type CommandIntentStore,
  type CommandScope,
  type NewCommandIntent,
} from "@/infrastructure/commands/command-intent"

class InMemoryCommandIntentStore implements CommandIntentStore {
  private readonly intents = new Map<string, CommandIntent>()
  private acquireFailure: unknown = null

  async acquire(candidate: NewCommandIntent, createIdempotencyKey: () => string): Promise<AcquireCommandIntentResult> {
    if (this.acquireFailure) {
      const failure = this.acquireFailure
      this.acquireFailure = null
      throw failure
    }
    const key = commandLogicalKey(candidate)
    const existing = this.intents.get(key)
    if (existing) {
      if (existing.payloadFingerprint !== candidate.payloadFingerprint) {
        return { kind: "payload_conflict", intent: existing }
      }
      return { kind: "acquired", intent: existing, created: false }
    }
    const now = new Date().toISOString()
    const intent: CommandIntent = {
      ...candidate,
      idempotencyKey: createIdempotencyKey(),
      state: "prepared",
      createdAt: now,
      updatedAt: now,
    }
    this.intents.set(key, intent)
    return { kind: "acquired", intent, created: true }
  }

  async markUnknown(idempotencyKey: string) {
    const entry = [...this.intents.entries()].find(([, intent]) => intent.idempotencyKey === idempotencyKey)
    if (!entry) return
    const [key, intent] = entry
    this.intents.set(key, { ...intent, state: "unknown", updatedAt: new Date().toISOString() })
  }

  async resolve(idempotencyKey: string) {
    const entry = [...this.intents.entries()].find(([, intent]) => intent.idempotencyKey === idempotencyKey)
    if (entry) this.intents.delete(entry[0])
  }

  async unresolved(scope: CommandScope) {
    return [...this.intents.values()].filter((intent) => (
      intent.actorId === scope.actorId &&
      intent.organizationId === scope.organizationId &&
      intent.branchId === scope.branchId
    ))
  }

  failNextAcquire(error: unknown) {
    this.acquireFailure = error
  }
}

export { InMemoryCommandIntentStore }
