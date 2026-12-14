import { commandOperationDefinitions, validateCommandTarget } from "@/features/command-recovery/application/command-operation"
import type {
  CommandDispatchPhase,
  CommandExecution,
  CommandIntent,
  CommandJournal,
  CommandResultReference,
} from "@/features/command-recovery/application/command-intent"
import { classifyMutationFailure } from "@/features/command-recovery/application/command-outcome-policy"

type CommandFingerprint = (descriptor: {
  operation: CommandExecution<unknown>["operation"]
  target: CommandExecution<unknown>["target"]
  payload: unknown
}) => Promise<string>

type CommandCoordinatorOptions = {
  createIntentId: () => string
  createIdempotencyKey: () => string
  fingerprint: CommandFingerprint
  now?: () => string
}

class CommandPayloadConflictError extends Error {
  constructor() {
    super("Dữ liệu thao tác không còn khớp với danh tính lệnh đã lưu. Một ý định mới cần danh tính mới.")
    this.name = "CommandPayloadConflictError"
  }
}

class CommandJournalUnavailableError extends Error {
  constructor(options?: { cause?: unknown }) {
    super("Không thể lưu danh tính thao tác an toàn trên thiết bị. Yêu cầu chưa được gửi.", options)
    this.name = "CommandJournalUnavailableError"
  }
}

class CommandOutcomeUnknownError extends Error {
  readonly outcomeUnknown = true

  constructor(readonly intentId: string, options?: { cause?: unknown }) {
    super("Kết quả thao tác chưa xác định. Lệnh đã được giữ để đối chiếu an toàn.", options)
    this.name = "CommandOutcomeUnknownError"
  }
}

class CommandIntentUnavailableError extends Error {
  constructor() {
    super("Không tìm thấy danh tính lệnh cần thử lại trong phạm vi hiện tại.")
    this.name = "CommandIntentUnavailableError"
  }
}

class CommandPendingRecoveryError extends Error {
  constructor() {
    super("Đã có thao tác cùng đối tượng chưa xác định. Hãy đối chiếu và xác nhận rõ đây là ý định mới trước khi tiếp tục.")
    this.name = "CommandPendingRecoveryError"
  }
}

type InFlightCommand = {
  payloadFingerprint: string
  promise: Promise<unknown>
}

class CommandCoordinator {
  private readonly inFlight = new Map<string, InFlightCommand>()
  private readonly acknowledgedIntentIds = new Set<string>()
  private readonly now: () => string

  constructor(private readonly journal: CommandJournal, private readonly options: CommandCoordinatorOptions) {
    this.now = options.now ?? (() => new Date().toISOString())
  }

  async acknowledgeNewIntent(intentId: string) {
    const intent = await this.journal.find(intentId)
    if (!intent || intent.state === "resolved") throw new CommandIntentUnavailableError()
    this.acknowledgedIntentIds.add(intentId)
  }

  hasNewIntentAcknowledgement(intentId: string) {
    return this.acknowledgedIntentIds.has(intentId)
  }

  async executeNew<T>(execution: CommandExecution<T>): Promise<T> {
    validateCommandTarget(execution.operation, execution.target)
    const payloadFingerprint = await this.options.fingerprint(execution)
    const inFlightKey = JSON.stringify([execution.scope, execution.operation, execution.target])
    const current = this.inFlight.get(inFlightKey)
    if (current) {
      if (current.payloadFingerprint !== payloadFingerprint) throw new CommandPayloadConflictError()
      return current.promise as Promise<T>
    }
    const promise = (async () => {
      const matching = (await this.journal.unresolved(execution.scope)).filter((intent) => (
        intent.operation === execution.operation &&
        (intent.target.kind === "legacy" || JSON.stringify(intent.target) === JSON.stringify(execution.target))
      ))
      if (matching.length > 0) {
        if (!matching.every((intent) => this.acknowledgedIntentIds.has(intent.intentId))) {
          throw new CommandPendingRecoveryError()
        }
        matching.forEach((intent) => this.acknowledgedIntentIds.delete(intent.intentId))
      }
      return this.createAndExecute(execution, payloadFingerprint)
    })()
    this.inFlight.set(inFlightKey, { payloadFingerprint, promise })
    try {
      return await promise
    } finally {
      if (this.inFlight.get(inFlightKey)?.promise === promise) this.inFlight.delete(inFlightKey)
    }
  }

  async retry<T>(intentId: string, execution: CommandExecution<T>): Promise<T> {
    validateCommandTarget(execution.operation, execution.target)
    const payloadFingerprint = await this.options.fingerprint(execution)
    const intent = await this.journal.find(intentId)
    if (!intent || intent.state === "resolved" || !sameScope(intent, execution) ||
        intent.operation !== execution.operation || JSON.stringify(intent.target) !== JSON.stringify(execution.target)) {
      throw new CommandIntentUnavailableError()
    }
    if (intent.payloadFingerprint !== payloadFingerprint) throw new CommandPayloadConflictError()
    return this.executePersisted(intent, execution)
  }

  private async createAndExecute<T>(execution: CommandExecution<T>, payloadFingerprint: string) {
    let intent: CommandIntent
    try {
      intent = await this.journal.create({
        ...execution.scope,
        intentId: this.options.createIntentId(),
        operation: execution.operation,
        target: execution.target,
        payloadFingerprint,
        idempotencyKey: this.options.createIdempotencyKey(),
      })
    } catch (error: unknown) {
      throw new CommandJournalUnavailableError({ cause: error })
    }
    return this.executePersisted(intent, execution)
  }

  private async executePersisted<T>(intent: CommandIntent, execution: CommandExecution<T>) {
    let dispatchPhase: CommandDispatchPhase = "not_started"
    const updatePhase = async (phase: CommandDispatchPhase) => {
      await this.journal.markDispatchPhase(intent.intentId, phase, this.now())
      dispatchPhase = phase
    }

    try {
      await this.journal.markDispatchStarted(intent.intentId, this.now())
    } catch (error: unknown) {
      throw new CommandJournalUnavailableError({ cause: error })
    }

    try {
      const result = await execution.dispatch({
        idempotencyKey: intent.idempotencyKey,
        transportLifecycle: {
          requestStarted: () => updatePhase("request_started"),
          responseReceived: () => updatePhase("response_received"),
          responseParsed: () => updatePhase("response_parsed"),
        },
      })
      dispatchPhase = "contract_validated"
      const resultReference = execution.resultReference?.(result) ?? inferResultReference(result)
      try {
        await this.journal.resolve(intent.intentId, { kind: "committed", resultReference }, this.now())
      } catch {
        // Rails success is authoritative. A retained dispatching row is reconciled on restart.
      }
      return result
    } catch (error: unknown) {
      const classification = classifyMutationFailure({ operation: execution.operation, dispatchPhase, error })
      if (classification === "unknown") {
        try { await this.journal.markUnknown(intent.intentId, this.now()) } catch { /* prepared identity remains durable */ }
        throw new CommandOutcomeUnknownError(intent.intentId, { cause: error })
      }
      try {
        await this.journal.resolve(intent.intentId, {
          kind: classification === "rejected" ? "rejected" : "not_dispatched",
          code: errorCode(error),
        }, this.now())
      } catch {
        // Reconciliation will retain a conservative unresolved state if this write is unavailable.
      }
      throw error
    }
  }
}

function sameScope(intent: CommandIntent, execution: Pick<CommandIntent, "actorId" | "organizationId" | "branchId"> | { scope: CommandExecution<never>["scope"] }) {
  const scope = "scope" in execution ? execution.scope : execution
  return intent.actorId === scope.actorId &&
    intent.organizationId === scope.organizationId &&
    intent.branchId === scope.branchId
}

function inferResultReference(value: unknown): CommandResultReference | null {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null
  const record = value as Record<string, unknown>
  if (typeof record.id !== "string" || record.id.length === 0) return null
  return {
    type: typeof record.type === "string" ? record.type : "resource",
    id: record.id,
    version: typeof record.version === "number" && Number.isInteger(record.version) ? record.version : null,
  }
}

function errorCode(error: unknown) {
  if (!error || typeof error !== "object") return null
  const code = (error as { code?: unknown }).code
  return typeof code === "string" ? code : null
}

function isCommandOutcomeUnknown(error: unknown): error is CommandOutcomeUnknownError {
  return error instanceof CommandOutcomeUnknownError
}

export {
  CommandCoordinator,
  CommandIntentUnavailableError,
  CommandJournalUnavailableError,
  CommandOutcomeUnknownError,
  CommandPendingRecoveryError,
  CommandPayloadConflictError,
  commandOperationDefinitions,
  isCommandOutcomeUnknown,
}
export type { CommandCoordinatorOptions, CommandFingerprint }
