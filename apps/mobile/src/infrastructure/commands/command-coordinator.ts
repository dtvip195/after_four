import * as Crypto from "expo-crypto"

import {
  commandLogicalKey,
  type CommandIntentStore,
  type CommandScope,
} from "@/infrastructure/commands/command-intent"
import { classifyMutationFailure } from "@/infrastructure/commands/mutation-outcome"

type CommandExecution<T> = {
  scope: CommandScope
  operation: string
  target: string
  payload: unknown
  dispatch: (idempotencyKey: string) => Promise<T>
}

type CommandCoordinatorOptions = {
  createKey?: () => string
  fingerprint?: (payload: unknown) => Promise<string>
}

class CommandPayloadConflictError extends Error {
  constructor() {
    super("Thao tác trước vẫn chưa xác định và có dữ liệu khác. Hãy đối chiếu trạng thái máy chủ trước khi tạo thao tác mới.")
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

  constructor(options?: { cause?: unknown }) {
    super("Kết quả thao tác chưa xác định. Danh tính lệnh đã được giữ để đối chiếu hoặc thử lại an toàn.", options)
    this.name = "CommandOutcomeUnknownError"
  }
}

type InFlightCommand = {
  payloadFingerprint: string
  promise: Promise<unknown>
}

class CommandCoordinator {
  private readonly inFlight = new Map<string, InFlightCommand>()
  private readonly createKey: () => string
  private readonly fingerprint: (payload: unknown) => Promise<string>

  constructor(private readonly store: CommandIntentStore, options: CommandCoordinatorOptions = {}) {
    this.createKey = options.createKey ?? (() => `mobile-${Crypto.randomUUID()}`)
    this.fingerprint = options.fingerprint ?? fingerprintCommandPayload
  }

  async execute<T>(execution: CommandExecution<T>): Promise<T> {
    const payloadFingerprint = await this.fingerprint(execution.payload)
    const logicalKey = commandLogicalKey({ ...execution.scope, operation: execution.operation, target: execution.target })
    const current = this.inFlight.get(logicalKey)
    if (current) {
      if (current.payloadFingerprint !== payloadFingerprint) throw new CommandPayloadConflictError()
      return current.promise as Promise<T>
    }

    const promise = this.executePersisted(execution, payloadFingerprint)
    this.inFlight.set(logicalKey, { payloadFingerprint, promise })
    try {
      return await promise
    } finally {
      if (this.inFlight.get(logicalKey)?.promise === promise) this.inFlight.delete(logicalKey)
    }
  }

  private async executePersisted<T>(execution: CommandExecution<T>, payloadFingerprint: string) {
    let acquired
    try {
      acquired = await this.store.acquire({
        ...execution.scope,
        operation: execution.operation,
        target: execution.target,
        payloadFingerprint,
      }, this.createKey)
    } catch (error: unknown) {
      throw new CommandJournalUnavailableError({ cause: error })
    }
    if (acquired.kind === "payload_conflict") throw new CommandPayloadConflictError()

    try {
      const result = await execution.dispatch(acquired.intent.idempotencyKey)
      try {
        await this.store.resolve(acquired.intent.idempotencyKey)
      } catch {
        // A replay with the retained key remains safe. Do not turn a known server success into a failure.
      }
      return result
    } catch (error: unknown) {
      const classification = classifyMutationFailure(error)
      if (classification === "unknown") {
        try {
          await this.store.markUnknown(acquired.intent.idempotencyKey)
        } catch {
          // The identity was durably inserted before dispatch; preserve the original failure signal.
        }
        throw new CommandOutcomeUnknownError({ cause: error })
      }
      try {
        await this.store.resolve(acquired.intent.idempotencyKey)
      } catch {
        // A stale rejected intent can only cause a safe fail-closed conflict on a later changed payload.
      }
      throw error
    }
  }
}

function canonicalJson(value: unknown): string {
  if (value === null || typeof value === "string" || typeof value === "boolean") return JSON.stringify(value)
  if (typeof value === "number" && Number.isFinite(value)) return JSON.stringify(value)
  if (Array.isArray(value)) return `[${value.map((item) => canonicalJson(item)).join(",")}]`
  if (typeof value === "object") {
    const record = value as Record<string, unknown>
    return `{${Object.keys(record).sort().filter((key) => record[key] !== undefined).map((key) => (
      `${JSON.stringify(key)}:${canonicalJson(record[key])}`
    )).join(",")}}`
  }
  throw new TypeError("Command payload must be JSON-compatible")
}

async function fingerprintCommandPayload(payload: unknown) {
  return Crypto.digestStringAsync(Crypto.CryptoDigestAlgorithm.SHA256, canonicalJson(payload))
}

function isCommandOutcomeUnknown(error: unknown): error is CommandOutcomeUnknownError {
  return error instanceof CommandOutcomeUnknownError
}

export {
  CommandCoordinator,
  CommandJournalUnavailableError,
  CommandOutcomeUnknownError,
  CommandPayloadConflictError,
  fingerprintCommandPayload,
  isCommandOutcomeUnknown,
}
export type { CommandExecution }
