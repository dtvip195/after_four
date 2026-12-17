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
    this.assertRetryAllowed(command.slot, command.fingerprint, command.branchId)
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

  assertRetryAllowed(slot: string, _fingerprint: string, branchId: string) {
    const retryBlocked = this.snapshot().some((record) => (
      record.slot === slot && record.branchId === branchId && (
        ["pending", "committed", "unknown", "reconciling"].includes(record.status) ||
        (record.status === "reconciled" && record.reconciledOutcome !== "failed")
      )
    ))
    if (retryBlocked) throw new CommandRetryBlockedError()
  }

  acknowledge(idempotencyKey: string) {
    const record = this.records.get(idempotencyKey)
    if (!record || ["pending", "unknown", "reconciling"].includes(record.status)) return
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

export { CommandOutcomeStore, CommandRetryBlockedError, commandOutcomeStore }
export type {
  CommandOutcome,
  CommandOutcomeStatus,
  CommandReconciliationDescriptor,
  PendingCommand,
  ReconciledOutcome,
}
