import { openDatabaseAsync } from "expo-sqlite"

import {
  type CommandDispatchPhase,
  type CommandIntent,
  type CommandIntentState,
  type CommandJournal,
  type CommandResolution,
  type CommandResolutionKind,
  type CommandScope,
  type NewCommandIntent,
} from "@/features/command-recovery/application/command-intent"
import { commandOperations, isCommandOperation, parseCommandTarget } from "@/features/command-recovery/application/command-operation"

const databaseName = "after-four-command-journal.db"
const schemaVersion = 3

type RunResult = { changes: number; lastInsertRowId: number }
type SQLiteDatabaseLike = {
  execAsync(source: string): Promise<void>
  getFirstAsync<T>(source: string, ...params: unknown[]): Promise<T | null>
  getAllAsync<T>(source: string, ...params: unknown[]): Promise<T[]>
  runAsync(source: string, ...params: unknown[]): Promise<RunResult>
  withExclusiveTransactionAsync(task: (transaction: SQLiteDatabaseLike) => Promise<void>): Promise<void>
  closeAsync(): Promise<void>
}

type CommandIntentRow = {
  intent_id: string
  actor_id: string
  brand_id: string
  branch_id: string
  operation_name: string
  target_json: string
  payload_fingerprint: string
  idempotency_key: string
  state: string
  dispatch_phase: string
  dispatch_attempt_count: number
  created_at: string
  updated_at: string
  first_dispatch_at: string | null
  last_dispatch_at: string | null
  last_reconciled_at: string | null
  resolved_at: string | null
  resolution_kind: string | null
  resolution_code: string | null
  result_type: string | null
  result_id: string | null
  result_version: number | null
}

type LegacyCommandIntentRow = {
  actor_id: string
  organization_id: string
  branch_id: string
  operation_name: string
  target_reference: string
  payload_fingerprint: string
  idempotency_key: string
  state: string
  created_at: string
  updated_at: string
}

class SQLiteCommandIntentStore implements CommandJournal {
  private databasePromise: Promise<SQLiteDatabaseLike> | null = null

  constructor(
    private readonly openDatabase: () => Promise<SQLiteDatabaseLike> = () => openDatabaseAsync(databaseName) as unknown as Promise<SQLiteDatabaseLike>,
    private readonly createLegacyIntentId: () => string = defaultIntentId,
  ) {}

  async create(candidate: NewCommandIntent): Promise<CommandIntent> {
    const database = await this.database()
    const now = new Date().toISOString()
    await database.runAsync(
      `INSERT INTO command_intents (
        intent_id, actor_id, brand_id, branch_id, operation_name, target_json,
        payload_fingerprint, idempotency_key, state, dispatch_phase, dispatch_attempt_count,
        created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'prepared', 'not_started', 0, ?, ?)`,
      candidate.intentId,
      candidate.actorId,
      candidate.brandId,
      candidate.branchId,
      candidate.operation,
      JSON.stringify(candidate.target),
      candidate.payloadFingerprint,
      candidate.idempotencyKey,
      now,
      now,
    )
    const intent = await this.find(candidate.intentId)
    if (!intent) throw new Error("Command journal insert did not persist")
    return intent
  }

  async find(intentId: string) {
    const database = await this.database()
    const row = await database.getFirstAsync<CommandIntentRow>(`${selectColumns} WHERE intent_id = ?`, intentId)
    return row ? decodeRow(row) : null
  }

  async markDispatchStarted(intentId: string, occurredAt: string) {
    const database = await this.database()
    const result = await database.runAsync(
      `UPDATE command_intents SET
        state = 'dispatching', dispatch_attempt_count = dispatch_attempt_count + 1,
        first_dispatch_at = COALESCE(first_dispatch_at, ?), last_dispatch_at = ?, updated_at = ?
       WHERE intent_id = ? AND state IN ('prepared', 'unknown')`,
      occurredAt, occurredAt, occurredAt, intentId,
    )
    if (result.changes !== 1) throw new Error("Command intent is not dispatchable")
  }

  async markDispatchPhase(intentId: string, phase: CommandDispatchPhase, occurredAt: string) {
    const database = await this.database()
    const result = await database.runAsync(
      "UPDATE command_intents SET dispatch_phase = ?, updated_at = ? WHERE intent_id = ? AND state = 'dispatching'",
      phase, occurredAt, intentId,
    )
    if (result.changes !== 1) throw new Error("Command intent dispatch phase cannot be updated")
  }

  async markUnknown(intentId: string, occurredAt: string) {
    const database = await this.database()
    const result = await database.runAsync(
      "UPDATE command_intents SET state = 'unknown', updated_at = ? WHERE intent_id = ? AND state IN ('dispatching', 'reconciling')",
      occurredAt, intentId,
    )
    if (result.changes !== 1) throw new Error("Command intent cannot be marked unknown")
  }

  async markReconciling(intentId: string, occurredAt: string) {
    const database = await this.database()
    const result = await database.runAsync(
      `UPDATE command_intents SET state = 'reconciling', last_reconciled_at = ?, updated_at = ?
       WHERE intent_id = ? AND state IN ('dispatching', 'unknown', 'reconciling')`,
      occurredAt, occurredAt, intentId,
    )
    if (result.changes !== 1) throw new Error("Command intent cannot be reconciled")
  }

  async resolve(intentId: string, resolution: CommandResolution, occurredAt: string) {
    const database = await this.database()
    const result = await database.runAsync(
      `UPDATE command_intents SET
        state = 'resolved', dispatch_phase = CASE WHEN ? = 'committed' THEN 'contract_validated' ELSE dispatch_phase END,
        resolution_kind = ?, resolution_code = ?, result_type = ?, result_id = ?, result_version = ?,
        resolved_at = ?, updated_at = ?
       WHERE intent_id = ? AND state <> 'resolved'`,
      resolution.kind,
      resolution.kind,
      resolution.code ?? null,
      resolution.resultReference?.type ?? null,
      resolution.resultReference?.id ?? null,
      resolution.resultReference?.version ?? null,
      occurredAt,
      occurredAt,
      intentId,
    )
    if (result.changes !== 1) throw new Error("Command intent cannot be resolved")
  }

  async unresolved(scope: CommandScope) {
    const database = await this.database()
    const rows = await database.getAllAsync<CommandIntentRow>(
      `${selectColumns} WHERE actor_id = ? AND brand_id = ? AND branch_id = ? AND state <> 'resolved' ORDER BY created_at ASC`,
      scope.actorId,
      scope.brandId,
      scope.branchId,
    )
    return rows.map(decodeRow)
  }

  async recent(scope: CommandScope, limit = 50) {
    const database = await this.database()
    const safeLimit = Number.isInteger(limit) ? Math.min(Math.max(limit, 1), 100) : 50
    const rows = await database.getAllAsync<CommandIntentRow>(
      `${selectColumns} WHERE actor_id = ? AND brand_id = ? AND branch_id = ? ORDER BY created_at DESC LIMIT ?`,
      scope.actorId,
      scope.brandId,
      scope.branchId,
      safeLimit,
    )
    return rows.map(decodeRow)
  }

  async close() {
    const databasePromise = this.databasePromise
    this.databasePromise = null
    if (databasePromise) await (await databasePromise).closeAsync()
  }

  private database() {
    this.databasePromise ??= initializeDatabase(this.openDatabase, this.createLegacyIntentId)
    return this.databasePromise
  }
}

const selectColumns = `SELECT
  intent_id, actor_id, brand_id, branch_id, operation_name, target_json,
  payload_fingerprint, idempotency_key, state, dispatch_phase, dispatch_attempt_count,
  created_at, updated_at, first_dispatch_at, last_dispatch_at, last_reconciled_at,
  resolved_at, resolution_kind, resolution_code, result_type, result_id, result_version
FROM command_intents`

async function initializeDatabase(
  openDatabase: () => Promise<SQLiteDatabaseLike>,
  createLegacyIntentId: () => string,
) {
  const database = await openDatabase()
  try {
    const versionRow = await database.getFirstAsync<{ user_version: number }>("PRAGMA user_version")
    const version = versionRow?.user_version ?? 0
    if (version > schemaVersion) throw new Error("Command journal schema is newer than this application")
    if (version === 0) {
      await database.execAsync(`PRAGMA journal_mode = WAL; ${createTableSql} PRAGMA user_version = ${schemaVersion};`)
    } else if (version === 1) {
      await migrateVersionOne(database, createLegacyIntentId)
    } else if (version === 2) {
      await migrateVersionTwo(database)
    }
    const integrity = await database.getFirstAsync<{ quick_check: string }>("PRAGMA quick_check")
    if (integrity?.quick_check !== "ok") throw new Error("Command journal integrity check failed")
    return database
  } catch (error: unknown) {
    await database.closeAsync().catch(() => undefined)
    throw error
  }
}

async function migrateVersionOne(database: SQLiteDatabaseLike, createLegacyIntentId: () => string) {
  await database.withExclusiveTransactionAsync(async (transaction) => {
    const rows = await transaction.getAllAsync<LegacyCommandIntentRow>(`SELECT
      actor_id, organization_id, branch_id, operation_name, target_reference,
      payload_fingerprint, idempotency_key, state, created_at, updated_at
      FROM command_intents`)
    await transaction.execAsync(`ALTER TABLE command_intents RENAME TO command_intents_v1; ${createTableSql}`)
    for (const row of rows) {
      if (!isCommandOperation(row.operation_name)) throw new Error("Legacy command journal contains an unsupported operation")
      const target = legacyTarget(row.operation_name, row.target_reference)
      await transaction.runAsync(
        `INSERT INTO command_intents (
          intent_id, actor_id, brand_id, branch_id, operation_name, target_json,
          payload_fingerprint, idempotency_key, state, dispatch_phase, dispatch_attempt_count,
          created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'unknown', 'request_started', 1, ?, ?)`,
        createLegacyIntentId(), row.actor_id, row.organization_id, row.branch_id, row.operation_name,
        JSON.stringify(target), row.payload_fingerprint, row.idempotency_key, row.created_at, row.updated_at,
      )
    }
    await transaction.execAsync(`DROP TABLE command_intents_v1; PRAGMA user_version = ${schemaVersion};`)
  })
}

async function migrateVersionTwo(database: SQLiteDatabaseLike) {
  await database.withExclusiveTransactionAsync(async (transaction) => {
    // Version 2 stored the previous tenant scope. Retain those rows for audit and
    // recovery evidence while moving all new commands to explicit Brand scope.
    await transaction.execAsync(
      `ALTER TABLE command_intents RENAME COLUMN organization_id TO brand_id;
       DROP INDEX IF EXISTS index_command_intents_active_scope;
       CREATE INDEX index_command_intents_active_scope
         ON command_intents (actor_id, brand_id, branch_id, state, created_at);
       PRAGMA user_version = ${schemaVersion};`,
    )
  })
}

const operationSql = commandOperations.map((operation) => `'${operation}'`).join(", ")
const createTableSql = `
  CREATE TABLE command_intents (
    intent_id TEXT NOT NULL PRIMARY KEY,
    actor_id TEXT NOT NULL,
    brand_id TEXT NOT NULL,
    branch_id TEXT NOT NULL,
    operation_name TEXT NOT NULL CHECK (operation_name IN (${operationSql})),
    target_json TEXT NOT NULL CHECK (length(target_json) BETWEEN 2 AND 1000),
    payload_fingerprint TEXT NOT NULL CHECK (length(payload_fingerprint) = 64),
    idempotency_key TEXT NOT NULL UNIQUE CHECK (length(idempotency_key) BETWEEN 16 AND 200),
    state TEXT NOT NULL CHECK (state IN ('prepared', 'dispatching', 'unknown', 'reconciling', 'resolved')),
    dispatch_phase TEXT NOT NULL CHECK (dispatch_phase IN ('not_started', 'request_started', 'response_received', 'response_parsed', 'contract_validated')),
    dispatch_attempt_count INTEGER NOT NULL DEFAULT 0 CHECK (dispatch_attempt_count >= 0),
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    first_dispatch_at TEXT,
    last_dispatch_at TEXT,
    last_reconciled_at TEXT,
    resolved_at TEXT,
    resolution_kind TEXT CHECK (resolution_kind IS NULL OR resolution_kind IN ('committed', 'rejected', 'not_dispatched', 'manual_review')),
    resolution_code TEXT,
    result_type TEXT,
    result_id TEXT,
    result_version INTEGER CHECK (result_version IS NULL OR result_version >= 0),
    CHECK ((state = 'resolved') = (resolved_at IS NOT NULL AND resolution_kind IS NOT NULL)),
    CHECK ((result_type IS NULL) = (result_id IS NULL))
  );
  CREATE INDEX index_command_intents_active_scope
    ON command_intents (actor_id, brand_id, branch_id, state, created_at);
`

function decodeRow(row: CommandIntentRow): CommandIntent {
  if (!isCommandOperation(row.operation_name)) throw new Error("Command journal operation is invalid")
  const target = parseCommandTarget(row.operation_name, parseTargetJson(row.target_json))
  if (
    !row.intent_id || !row.actor_id || !row.brand_id || !row.branch_id ||
    !row.idempotency_key || !/^[0-9a-f]{64}$/.test(row.payload_fingerprint) ||
    !isIntentState(row.state) || !isDispatchPhase(row.dispatch_phase) ||
    !Number.isInteger(row.dispatch_attempt_count) || row.dispatch_attempt_count < 0 ||
    !validTime(row.created_at) || !validTime(row.updated_at) ||
    !nullableTime(row.first_dispatch_at) || !nullableTime(row.last_dispatch_at) ||
    !nullableTime(row.last_reconciled_at) || !nullableTime(row.resolved_at) ||
    !isResolutionKind(row.resolution_kind)
  ) throw new Error("Command journal row is invalid")

  return {
    intentId: row.intent_id,
    actorId: row.actor_id,
    brandId: row.brand_id,
    branchId: row.branch_id,
    operation: row.operation_name,
    target,
    payloadFingerprint: row.payload_fingerprint,
    idempotencyKey: row.idempotency_key,
    state: row.state,
    dispatchPhase: row.dispatch_phase,
    dispatchAttemptCount: row.dispatch_attempt_count,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
    firstDispatchAt: row.first_dispatch_at,
    lastDispatchAt: row.last_dispatch_at,
    lastReconciledAt: row.last_reconciled_at,
    resolvedAt: row.resolved_at,
    resolutionKind: row.resolution_kind,
    resolutionCode: row.resolution_code,
    resultReference: row.result_type && row.result_id
      ? { type: row.result_type, id: row.result_id, version: row.result_version }
      : null,
  }
}

function parseTargetJson(value: string): unknown {
  try { return JSON.parse(value) } catch { throw new Error("Command journal target is invalid") }
}

function legacyTarget(_operation: CommandIntent["operation"], reference: string): CommandIntent["target"] {
  return { kind: "legacy", reference }
}

function isIntentState(value: string): value is CommandIntentState {
  return ["prepared", "dispatching", "unknown", "reconciling", "resolved"].includes(value)
}
function isDispatchPhase(value: string): value is CommandDispatchPhase {
  return ["not_started", "request_started", "response_received", "response_parsed", "contract_validated"].includes(value)
}
function isResolutionKind(value: string | null): value is CommandResolutionKind | null {
  return value === null || ["committed", "rejected", "not_dispatched", "manual_review"].includes(value)
}
function validTime(value: string) { return Number.isFinite(Date.parse(value)) }
function nullableTime(value: string | null) { return value === null || validTime(value) }
function defaultIntentId() { return `legacy-${Date.now()}-${Math.random().toString(16).slice(2)}` }

export { SQLiteCommandIntentStore, databaseName, schemaVersion }
export type { SQLiteDatabaseLike }
