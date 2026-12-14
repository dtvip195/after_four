import { openDatabaseAsync, type SQLiteDatabase } from "expo-sqlite"

import {
  type AcquireCommandIntentResult,
  type CommandIntent,
  type CommandIntentStore,
  type CommandScope,
  type NewCommandIntent,
} from "@/infrastructure/commands/command-intent"

const databaseName = "after-four-command-journal.db"
const schemaVersion = 1

type CommandIntentRow = {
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

class SQLiteCommandIntentStore implements CommandIntentStore {
  private databasePromise: Promise<SQLiteDatabase> | null = null

  constructor(private readonly openDatabase: () => Promise<SQLiteDatabase> = () => openDatabaseAsync(databaseName)) {}

  async acquire(candidate: NewCommandIntent, createIdempotencyKey: () => string): Promise<AcquireCommandIntentResult> {
    const database = await this.database()
    let result: AcquireCommandIntentResult | null = null
    await database.withExclusiveTransactionAsync(async (transaction) => {
      const existing = await transaction.getFirstAsync<CommandIntentRow>(
        `${selectColumns} WHERE actor_id = ? AND organization_id = ? AND branch_id = ? AND operation_name = ? AND target_reference = ?`,
        candidate.actorId,
        candidate.organizationId,
        candidate.branchId,
        candidate.operation,
        candidate.target,
      )
      if (existing) {
        const intent = decodeRow(existing)
        result = intent.payloadFingerprint === candidate.payloadFingerprint
          ? { kind: "acquired", intent, created: false }
          : { kind: "payload_conflict", intent }
        return
      }

      const now = new Date().toISOString()
      const idempotencyKey = createIdempotencyKey()
      await transaction.runAsync(
        `INSERT INTO command_intents (
          actor_id, organization_id, branch_id, operation_name, target_reference,
          payload_fingerprint, idempotency_key, state, created_at, updated_at
        ) VALUES (?, ?, ?, ?, ?, ?, ?, 'prepared', ?, ?)`,
        candidate.actorId,
        candidate.organizationId,
        candidate.branchId,
        candidate.operation,
        candidate.target,
        candidate.payloadFingerprint,
        idempotencyKey,
        now,
        now,
      )
      result = {
        kind: "acquired",
        created: true,
        intent: { ...candidate, idempotencyKey, state: "prepared", createdAt: now, updatedAt: now },
      }
    })
    if (!result) throw new Error("Command journal transaction did not produce an intent")
    return result
  }

  async markUnknown(idempotencyKey: string) {
    const database = await this.database()
    await database.runAsync(
      "UPDATE command_intents SET state = 'unknown', updated_at = ? WHERE idempotency_key = ?",
      new Date().toISOString(),
      idempotencyKey,
    )
  }

  async resolve(idempotencyKey: string) {
    const database = await this.database()
    await database.runAsync("DELETE FROM command_intents WHERE idempotency_key = ?", idempotencyKey)
  }

  async unresolved(scope: CommandScope) {
    const database = await this.database()
    const rows = await database.getAllAsync<CommandIntentRow>(
      `${selectColumns} WHERE actor_id = ? AND organization_id = ? AND branch_id = ? ORDER BY created_at ASC`,
      scope.actorId,
      scope.organizationId,
      scope.branchId,
    )
    return rows.map(decodeRow)
  }

  private database() {
    this.databasePromise ??= initializeDatabase(this.openDatabase)
    return this.databasePromise
  }
}

const selectColumns = `SELECT
  actor_id, organization_id, branch_id, operation_name, target_reference,
  payload_fingerprint, idempotency_key, state, created_at, updated_at
FROM command_intents`

async function initializeDatabase(openDatabase: () => Promise<SQLiteDatabase>) {
  const database = await openDatabase()
  const versionRow = await database.getFirstAsync<{ user_version: number }>("PRAGMA user_version")
  const version = versionRow?.user_version ?? 0
  if (version > schemaVersion) throw new Error("Command journal schema is newer than this application")
  if (version === 0) {
    await database.execAsync(`
      PRAGMA journal_mode = WAL;
      CREATE TABLE IF NOT EXISTS command_intents (
        actor_id TEXT NOT NULL,
        organization_id TEXT NOT NULL,
        branch_id TEXT NOT NULL,
        operation_name TEXT NOT NULL CHECK (length(operation_name) BETWEEN 1 AND 160),
        target_reference TEXT NOT NULL CHECK (length(target_reference) BETWEEN 1 AND 300),
        payload_fingerprint TEXT NOT NULL CHECK (length(payload_fingerprint) = 64),
        idempotency_key TEXT NOT NULL PRIMARY KEY CHECK (length(idempotency_key) BETWEEN 16 AND 200),
        state TEXT NOT NULL CHECK (state IN ('prepared', 'unknown')),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        UNIQUE (actor_id, organization_id, branch_id, operation_name, target_reference)
      );
      CREATE INDEX IF NOT EXISTS index_command_intents_scope
        ON command_intents (actor_id, organization_id, branch_id, created_at);
      PRAGMA user_version = ${schemaVersion};
    `)
  }
  const integrity = await database.getFirstAsync<{ quick_check: string }>("PRAGMA quick_check")
  if (integrity?.quick_check !== "ok") throw new Error("Command journal integrity check failed")
  return database
}

function decodeRow(row: CommandIntentRow): CommandIntent {
  if (
    !row.actor_id || !row.organization_id || !row.branch_id || !row.operation_name || !row.target_reference ||
    !row.idempotency_key || !/^[0-9a-f]{64}$/.test(row.payload_fingerprint) ||
    (row.state !== "prepared" && row.state !== "unknown") ||
    !Number.isFinite(Date.parse(row.created_at)) || !Number.isFinite(Date.parse(row.updated_at))
  ) {
    throw new Error("Command journal row is invalid")
  }
  return {
    actorId: row.actor_id,
    organizationId: row.organization_id,
    branchId: row.branch_id,
    operation: row.operation_name,
    target: row.target_reference,
    payloadFingerprint: row.payload_fingerprint,
    idempotencyKey: row.idempotency_key,
    state: row.state,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  }
}

export { SQLiteCommandIntentStore, databaseName, schemaVersion }
