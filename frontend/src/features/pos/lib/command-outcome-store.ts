type CommandOutcomeStatus =
  | "pending"
  | "committed"
  | "failed"
  | "unknown"
  | "reconciling"
  | "reconciled"

type ReconciledOutcome = "committed" | "failed" | "unknown"

type CommandReconciliationDescriptor = Readonly<{
  operation: string
  target: Readonly<Record<string, string>>
}>

type PendingCommand = Readonly<{
  allowNextIntent?: boolean
  idempotencyKey: string
  slot: string
  fingerprint: string
  branchId: string
  branchName: string
  commandLabel: string
  resourceReference: string
  reconciliation?: CommandReconciliationDescriptor | null
}>

type CommandOutcome = PendingCommand & Readonly<{
  status: CommandOutcomeStatus
  resultReference: string | null
  reconciledOutcome: ReconciledOutcome | null
  updatedAt: string
}>

function isUnresolvedOutcome(outcome: CommandOutcome) {
  return ["pending", "unknown", "reconciling"].includes(outcome.status) ||
    (outcome.status === "reconciled" && outcome.reconciledOutcome === "unknown")
}

class CommandRetryBlockedError extends Error {
  constructor() {
    super("Kết quả thao tác trước chưa được đối chiếu; không thể gửi lại lệnh.")
    this.name = "CommandRetryBlockedError"
  }
}

class CommandOutcomeStore {
  private records = new Map<string, CommandOutcome>()
  private listeners = new Set<() => void>()
  private snapshotValue: readonly CommandOutcome[] = []

  pending(command: PendingCommand) {
    this.assertRetryAllowed(command.slot, command.fingerprint, command.branchId, command.allowNextIntent)
    this.write(command.idempotencyKey, {
      ...command,
      status: "pending",
      resultReference: null,
      reconciledOutcome: null,
      updatedAt: new Date().toISOString(),
    })
  }

  committed(idempotencyKey: string, resultReference: string | null = null) {
    this.transition(idempotencyKey, {
      status: "committed",
      resultReference,
      reconciledOutcome: null,
    })
  }

  failed(idempotencyKey: string) {
    this.transition(idempotencyKey, {
      status: "failed",
      resultReference: null,
      reconciledOutcome: null,
    })
  }

  unknown(idempotencyKey: string) {
    this.transition(idempotencyKey, {
      status: "unknown",
      resultReference: null,
      reconciledOutcome: null,
    })
  }

  reconciling(idempotencyKey: string) {
    this.transition(idempotencyKey, {
      status: "reconciling",
      resultReference: null,
      reconciledOutcome: null,
    })
  }

  reconciled(
    idempotencyKey: string,
    outcome: ReconciledOutcome,
    resultReference: string | null,
  ) {
    this.transition(idempotencyKey, {
      status: "reconciled",
      resultReference,
      reconciledOutcome: outcome,
    })
  }

  assertRetryAllowed(slot: string, fingerprint: string, branchId: string, allowNextIntent = false) {
    const retryBlocked = this.snapshot().some((record) => (
      record.slot === slot && record.branchId === branchId && (
        isUnresolvedOutcome(record) ||
        ((!allowNextIntent || record.fingerprint === fingerprint) &&
          (record.status === "committed" ||
            (record.status === "reconciled" && record.reconciledOutcome === "committed")))
      )
    ))
    if (retryBlocked) throw new CommandRetryBlockedError()
  }

  acknowledge(idempotencyKey: string) {
    const record = this.records.get(idempotencyKey)
    if (!record || isUnresolvedOutcome(record)) return
    this.records.delete(idempotencyKey)
    this.refreshSnapshot()
    this.emit()
  }

  snapshot = () => this.snapshotValue

  subscribe = (listener: () => void) => {
    this.listeners.add(listener)
    return () => { this.listeners.delete(listener) }
  }

  private transition(
    idempotencyKey: string,
    change: Pick<CommandOutcome, "status" | "resultReference" | "reconciledOutcome">,
  ) {
    const current = this.records.get(idempotencyKey)
    if (!current) throw new Error("Không tìm thấy bằng chứng thao tác cần cập nhật.")
    this.write(idempotencyKey, { ...current, ...change, updatedAt: new Date().toISOString() })
  }

  private write(idempotencyKey: string, outcome: CommandOutcome) {
    this.records.set(idempotencyKey, Object.freeze(outcome))
    this.refreshSnapshot()
    this.emit()
  }

  private refreshSnapshot() {
    this.snapshotValue = Object.freeze(Array.from(this.records.values()))
  }

  private emit() {
    this.listeners.forEach((listener) => listener())
  }
}

const commandOutcomeStore = new CommandOutcomeStore()

export { CommandOutcomeStore, CommandRetryBlockedError, commandOutcomeStore, isUnresolvedOutcome }
export type {
  CommandOutcome,
  CommandOutcomeStatus,
  CommandReconciliationDescriptor,
  PendingCommand,
  ReconciledOutcome,
}
