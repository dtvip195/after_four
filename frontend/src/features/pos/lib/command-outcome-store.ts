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
  acknowledgedAt: string | null
  updatedAt: string
}>

const STORAGE_KEY = "after-four.pos-command-outcomes.v1"
const OUTCOME_STATUSES = new Set<CommandOutcomeStatus>([
  "pending", "committed", "failed", "unknown", "reconciling", "reconciled",
])
const RECONCILED_OUTCOMES = new Set<ReconciledOutcome>(["committed", "failed", "unknown"])

class CommandRetryBlockedError extends Error {
  constructor() {
    super("Kết quả thao tác trước chưa được đối chiếu; không thể gửi lại lệnh.")
    this.name = "CommandRetryBlockedError"
  }
}

class CommandOutcomeStorageError extends Error {
  constructor() {
    super("Không thể lưu bằng chứng thao tác an toàn; lệnh chưa được gửi.")
    this.name = "CommandOutcomeStorageError"
  }
}

class CommandOutcomeStore {
  private records = new Map<string, CommandOutcome>()
  private listeners = new Set<() => void>()
  private snapshotValue: readonly CommandOutcome[] = []
  private storageFailure: CommandOutcomeStorageError | null = null
  private readonly storage: Storage | null

  constructor(storage: Storage | null = browserStorage()) {
    this.storage = storage
    this.restore()
  }

  pending(command: PendingCommand) {
    this.assertRetryAllowed(command.slot, command.fingerprint, command.branchId)
    this.write(command.idempotencyKey, {
      ...command,
      status: "pending",
      resultReference: null,
      reconciledOutcome: null,
      acknowledgedAt: null,
      updatedAt: new Date().toISOString(),
    })
  }

  committed(idempotencyKey: string, resultReference: string | null = null) {
    this.transition(idempotencyKey, {
      status: "committed", resultReference, reconciledOutcome: null,
    })
  }

  failed(idempotencyKey: string) {
    this.transition(idempotencyKey, {
      status: "failed", resultReference: null, reconciledOutcome: null,
    })
  }

  unknown(idempotencyKey: string) {
    this.transition(idempotencyKey, {
      status: "unknown", resultReference: null, reconciledOutcome: null,
    })
  }

  reconciling(idempotencyKey: string) {
    this.transition(idempotencyKey, {
      status: "reconciling", resultReference: null, reconciledOutcome: null,
    })
  }

  reconciled(
    idempotencyKey: string,
    outcome: ReconciledOutcome,
    resultReference: string | null,
  ) {
    this.transition(idempotencyKey, {
      status: "reconciled", resultReference, reconciledOutcome: outcome,
    })
  }

  assertRetryAllowed(slot: string, _fingerprint: string, branchId: string) {
    this.assertStorageHealthy()
    const retryBlocked = this.snapshot().some((record) => (
      record.slot === slot && record.branchId === branchId && isUnresolved(record)
    ))
    if (retryBlocked) throw new CommandRetryBlockedError()
  }

  acknowledge(idempotencyKey: string) {
    const record = this.records.get(idempotencyKey)
    if (!record || isUnresolved(record)) return
    this.write(idempotencyKey, {
      ...record,
      acknowledgedAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
    })
  }

  snapshot = () => this.snapshotValue

  subscribe = (listener: () => void) => {
    this.listeners.add(listener)
    return () => { this.listeners.delete(listener) }
  }

  private restore() {
    if (!this.storage) return

    try {
      const serialized = this.storage.getItem(STORAGE_KEY)
      if (!serialized) return

      const restored = decodeStoredOutcomes(JSON.parse(serialized) as unknown)
      const normalized = restored.map((record) => (
        record.status === "pending" || record.status === "reconciling"
          ? Object.freeze({
              ...record,
              status: "unknown" as const,
              resultReference: null,
              reconciledOutcome: null,
              acknowledgedAt: null,
              updatedAt: new Date().toISOString(),
            })
          : record
      ))
      this.records = new Map(normalized.map((record) => [record.idempotencyKey, record]))
      this.refreshSnapshot()
      if (normalized.some((record, index) => record !== restored[index])) this.persist(this.records)
    } catch {
      this.records.clear()
      this.refreshSnapshot()
      this.storageFailure = new CommandOutcomeStorageError()
    }
  }

  private transition(
    idempotencyKey: string,
    change: Pick<CommandOutcome, "status" | "resultReference" | "reconciledOutcome">,
  ) {
    const current = this.records.get(idempotencyKey)
    if (!current) throw new Error("Không tìm thấy bằng chứng thao tác cần cập nhật.")
    this.write(idempotencyKey, {
      ...current,
      ...change,
      acknowledgedAt: null,
      updatedAt: new Date().toISOString(),
    })
  }

  private write(idempotencyKey: string, outcome: CommandOutcome) {
    this.assertStorageHealthy()
    const records = new Map(this.records)
    records.set(idempotencyKey, Object.freeze(outcome))
    this.persist(records)
    this.records = records
    this.refreshSnapshot()
    this.emit()
  }

  private persist(records: ReadonlyMap<string, CommandOutcome>) {
    if (!this.storage) return

    try {
      this.storage.setItem(STORAGE_KEY, JSON.stringify({
        version: 1,
        records: Array.from(records.values()),
      }))
    } catch {
      this.storageFailure = new CommandOutcomeStorageError()
      throw this.storageFailure
    }
  }

  private assertStorageHealthy() {
    if (this.storageFailure) throw this.storageFailure
  }

  private refreshSnapshot() {
    this.snapshotValue = Object.freeze(Array.from(this.records.values()))
  }

  private emit() {
    this.listeners.forEach((listener) => listener())
  }
}

function browserStorage(): Storage | null {
  if (typeof window === "undefined") return null
  try {
    return window.localStorage
  } catch {
    return new UnavailableStorage()
  }
}

class UnavailableStorage implements Storage {
  get length(): number { throw new CommandOutcomeStorageError() }
  clear(): void { throw new CommandOutcomeStorageError() }
  getItem(): string | null { throw new CommandOutcomeStorageError() }
  key(): string | null { throw new CommandOutcomeStorageError() }
  removeItem(): void { throw new CommandOutcomeStorageError() }
  setItem(): void { throw new CommandOutcomeStorageError() }
}

function decodeStoredOutcomes(value: unknown): readonly CommandOutcome[] {
  if (!isRecord(value) || value.version !== 1 || !Array.isArray(value.records)) {
    throw new CommandOutcomeStorageError()
  }

  const seenKeys = new Set<string>()
  return Object.freeze(value.records.map((candidate) => {
    const record = decodeStoredOutcome(candidate)
    if (seenKeys.has(record.idempotencyKey)) throw new CommandOutcomeStorageError()
    seenKeys.add(record.idempotencyKey)
    return Object.freeze(record)
  }))
}

function decodeStoredOutcome(value: unknown): CommandOutcome {
  if (!isRecord(value)) throw new CommandOutcomeStorageError()
  const status = requiredEnum(value.status, OUTCOME_STATUSES)
  const reconciledOutcome = nullableEnum(value.reconciledOutcome, RECONCILED_OUTCOMES)
  if ((status === "reconciled") !== (reconciledOutcome !== null)) {
    throw new CommandOutcomeStorageError()
  }

  return {
    idempotencyKey: requiredString(value.idempotencyKey),
    slot: requiredString(value.slot),
    fingerprint: requiredString(value.fingerprint, true),
    branchId: requiredString(value.branchId),
    branchName: requiredString(value.branchName),
    commandLabel: requiredString(value.commandLabel),
    resourceReference: requiredString(value.resourceReference),
    reconciliation: decodeReconciliation(value.reconciliation),
    status,
    resultReference: nullableString(value.resultReference),
    reconciledOutcome,
    acknowledgedAt: nullableString(value.acknowledgedAt),
    updatedAt: requiredTimestamp(value.updatedAt),
  }
}

function decodeReconciliation(value: unknown): CommandReconciliationDescriptor | null {
  if (value === undefined || value === null) return null
  if (!isRecord(value) || !isRecord(value.target)) throw new CommandOutcomeStorageError()
  const target = Object.fromEntries(Object.entries(value.target).map(([key, entry]) => {
    if (typeof entry !== "string") throw new CommandOutcomeStorageError()
    return [key, entry]
  }))
  return Object.freeze({ operation: requiredString(value.operation), target: Object.freeze(target) })
}

function requiredEnum<T extends string>(value: unknown, allowed: ReadonlySet<T>): T {
  if (typeof value !== "string" || !allowed.has(value as T)) throw new CommandOutcomeStorageError()
  return value as T
}

function nullableEnum<T extends string>(value: unknown, allowed: ReadonlySet<T>): T | null {
  if (value === null) return null
  return requiredEnum(value, allowed)
}

function requiredString(value: unknown, allowEmpty = false): string {
  if (typeof value !== "string" || (!allowEmpty && value.length === 0)) {
    throw new CommandOutcomeStorageError()
  }
  return value
}

function nullableString(value: unknown): string | null {
  if (value === null) return null
  return requiredString(value)
}

function requiredTimestamp(value: unknown): string {
  const timestamp = requiredString(value)
  if (Number.isNaN(Date.parse(timestamp))) throw new CommandOutcomeStorageError()
  return timestamp
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value)
}

function isUnresolved(outcome: CommandOutcome) {
  return ["pending", "unknown", "reconciling"].includes(outcome.status) ||
    (outcome.status === "reconciled" && outcome.reconciledOutcome === "unknown")
}

const commandOutcomeStore = new CommandOutcomeStore()

export {
  CommandOutcomeStorageError,
  CommandOutcomeStore,
  CommandRetryBlockedError,
  commandOutcomeStore,
}
export type {
  CommandOutcome,
  CommandOutcomeStatus,
  CommandReconciliationDescriptor,
  PendingCommand,
  ReconciledOutcome,
}
