import type {
  CommandDispatchPhase,
  CommandIntent,
  CommandJournal,
  CommandResolution,
  CommandScope,
  NewCommandIntent,
} from "@/features/command-recovery/application/command-intent"

class InMemoryCommandIntentStore implements CommandJournal {
  private readonly intents = new Map<string, CommandIntent>()
  private createFailure: unknown = null

  async create(candidate: NewCommandIntent) {
    if (this.createFailure) {
      const failure = this.createFailure
      this.createFailure = null
      throw failure
    }
    if (this.intents.has(candidate.intentId)) throw new Error("duplicate intent")
    const now = new Date().toISOString()
    const intent: CommandIntent = {
      ...candidate,
      state: "prepared",
      dispatchPhase: "not_started",
      dispatchAttemptCount: 0,
      createdAt: now,
      updatedAt: now,
      firstDispatchAt: null,
      lastDispatchAt: null,
      lastReconciledAt: null,
      resolvedAt: null,
      resolutionKind: null,
      resolutionCode: null,
      resultReference: null,
    }
    this.intents.set(intent.intentId, intent)
    return intent
  }

  async find(intentId: string) { return this.intents.get(intentId) ?? null }

  async markDispatchStarted(intentId: string, occurredAt: string) {
    this.update(intentId, (intent) => ({
      ...intent,
      state: "dispatching",
      dispatchAttemptCount: intent.dispatchAttemptCount + 1,
      firstDispatchAt: intent.firstDispatchAt ?? occurredAt,
      lastDispatchAt: occurredAt,
      updatedAt: occurredAt,
    }))
  }

  async markDispatchPhase(intentId: string, phase: CommandDispatchPhase, occurredAt: string) {
    this.update(intentId, (intent) => ({ ...intent, dispatchPhase: phase, updatedAt: occurredAt }))
  }

  async markUnknown(intentId: string, occurredAt: string) {
    this.update(intentId, (intent) => ({ ...intent, state: "unknown", updatedAt: occurredAt }))
  }

  async markReconciling(intentId: string, occurredAt: string) {
    this.update(intentId, (intent) => ({
      ...intent, state: "reconciling", lastReconciledAt: occurredAt, updatedAt: occurredAt,
    }))
  }

  async resolve(intentId: string, resolution: CommandResolution, occurredAt: string) {
    this.update(intentId, (intent) => ({
      ...intent,
      state: "resolved",
      dispatchPhase: resolution.kind === "committed" ? "contract_validated" : intent.dispatchPhase,
      resolutionKind: resolution.kind,
      resolutionCode: resolution.code ?? null,
      resultReference: resolution.resultReference ?? null,
      resolvedAt: occurredAt,
      updatedAt: occurredAt,
    }))
  }

  async unresolved(scope: CommandScope) {
    return [...this.intents.values()].filter((intent) => (
      intent.state !== "resolved" &&
      intent.actorId === scope.actorId &&
      intent.organizationId === scope.organizationId &&
      intent.branchId === scope.branchId
    ))
  }

  async recent(scope: CommandScope, limit = 50) {
    return [...this.intents.values()]
      .filter((intent) => intent.actorId === scope.actorId &&
        intent.organizationId === scope.organizationId && intent.branchId === scope.branchId)
      .sort((left, right) => right.createdAt.localeCompare(left.createdAt))
      .slice(0, Math.min(Math.max(limit, 1), 100))
  }

  failNextCreate(error: unknown) { this.createFailure = error }

  private update(intentId: string, updater: (intent: CommandIntent) => CommandIntent) {
    const intent = this.intents.get(intentId)
    if (!intent) throw new Error("missing intent")
    this.intents.set(intentId, updater(intent))
  }
}

export { InMemoryCommandIntentStore }
