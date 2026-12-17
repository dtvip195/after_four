import type {
  CommandIntent,
  CommandJournal,
  CommandResultReference,
  CommandScope,
} from "@/features/command-recovery/application/command-intent"
import { isReconciliationTargetSafe } from "@/features/command-recovery/application/command-operation"

type ReconciliationCommand = Pick<CommandIntent, "intentId" | "operation" | "target" | "idempotencyKey">

type ReconciliationResult = {
  intentId: string
  outcome: "committed" | "failed" | "unknown"
  resource: CommandResultReference | null
  committedAt: string | null
}

interface CommandReconciliationGateway {
  reconcile(scope: CommandScope, commands: ReconciliationCommand[]): Promise<ReconciliationResult[]>
}

type CommandRecoveryResult = {
  inspected: number
  committed: number
  unresolved: number
  notDispatched: number
}

class CommandRecoveryService {
  private readonly activeRecoveries = new Map<string, Promise<CommandRecoveryResult>>()

  constructor(
    private readonly journal: CommandJournal,
    private readonly gateway: CommandReconciliationGateway,
    private readonly now: () => string = () => new Date().toISOString(),
  ) {}

  recover(scope: CommandScope) {
    const scopeKey = JSON.stringify(scope)
    const active = this.activeRecoveries.get(scopeKey)
    if (active) return active
    const recovery = this.run(scope)
    this.activeRecoveries.set(scopeKey, recovery)
    return recovery.finally(() => {
      if (this.activeRecoveries.get(scopeKey) === recovery) this.activeRecoveries.delete(scopeKey)
    })
  }

  private async run(scope: CommandScope): Promise<CommandRecoveryResult> {
    const unresolved = await this.journal.unresolved(scope)
    let notDispatched = 0
    let stillUnknown = 0
    const reconcilable: CommandIntent[] = []

    for (const intent of unresolved) {
      if (intent.dispatchPhase === "not_started") {
        await this.journal.resolve(intent.intentId, {
          kind: "not_dispatched",
          code: "recovered_before_dispatch",
        }, this.now())
        notDispatched += 1
      } else if (!isReconciliationTargetSafe(intent.target) ||
          ((intent.target.kind === "branch" || intent.target.kind === "customer_registration") &&
            intent.target.branchId !== scope.branchId)) {
        if (intent.state === "dispatching" || intent.state === "reconciling") {
          await this.journal.markUnknown(intent.intentId, this.now())
        }
        stillUnknown += 1
      } else {
        reconcilable.push(intent)
      }
    }

    let committed = 0
    for (let offset = 0; offset < reconcilable.length; offset += 50) {
      const batch = reconcilable.slice(offset, offset + 50)
      try {
        await Promise.all(batch.map((intent) => this.journal.markReconciling(intent.intentId, this.now())))
        const results = await this.gateway.reconcile(scope, batch)
        const byIntent = validateResults(batch, results)
        for (const intent of batch) {
          const result = byIntent.get(intent.intentId)!
          if (result.outcome === "committed") {
            await this.journal.resolve(intent.intentId, {
              kind: "committed",
              resultReference: result.resource,
            }, this.now())
            committed += 1
          } else if (result.outcome === "failed") {
            await this.journal.resolve(intent.intentId, {
              kind: "rejected",
              code: "authoritative_command_failed",
              resultReference: result.resource,
            }, this.now())
          } else {
            await this.journal.markUnknown(intent.intentId, this.now())
            stillUnknown += 1
          }
        }
      } catch (error: unknown) {
        await Promise.allSettled(batch.map((intent) => this.journal.markUnknown(intent.intentId, this.now())))
        throw error
      }
    }

    return {
      inspected: unresolved.length,
      committed,
      unresolved: stillUnknown,
      notDispatched,
    }
  }
}

function validateResults(commands: ReconciliationCommand[], results: ReconciliationResult[]) {
  if (results.length !== commands.length) throw new Error("Reconciliation response is incomplete")
  const expected = new Set(commands.map((command) => command.intentId))
  const byIntent = new Map<string, ReconciliationResult>()
  for (const result of results) {
    if (!expected.has(result.intentId) || byIntent.has(result.intentId)) {
      throw new Error("Reconciliation response does not match requested intents")
    }
    if (["committed", "failed"].includes(result.outcome) && !result.resource) {
      throw new Error("Authoritative reconciliation is missing its resource reference")
    }
    if (result.outcome === "unknown" && result.resource) {
      throw new Error("Kết quả đối soát chưa xác định chứa tham chiếu tài nguyên không an toàn")
    }
    byIntent.set(result.intentId, result)
  }
  return byIntent
}

export { CommandRecoveryService }
export type {
  CommandReconciliationGateway,
  CommandRecoveryResult,
  ReconciliationCommand,
  ReconciliationResult,
}
