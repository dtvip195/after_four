/// <reference types="node" />

import { mkdtempSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { DatabaseSync, type SQLInputValue } from "node:sqlite"

import {
  CommandCoordinator,
  CommandOutcomeUnknownError,
  CommandPendingRecoveryError,
} from "@/features/command-recovery/application/command-coordinator"
import { CommandRecoveryService } from "@/features/command-recovery/application/command-recovery"
import { commandOperations } from "@/features/command-recovery/application/command-operation"
import { ApiTransportError } from "@/infrastructure/api/errors"
import {
  SQLiteCommandIntentStore,
  type SQLiteDatabaseLike,
} from "@/infrastructure/commands/sqlite-command-intent-store"

class NodeFileSQLiteDatabase implements SQLiteDatabaseLike {
  private readonly database: DatabaseSync

  constructor(path: string) { this.database = new DatabaseSync(path) }

  async execAsync(source: string) { this.database.exec(source) }

  async getFirstAsync<T>(source: string, ...params: unknown[]) {
    return (this.database.prepare(source).get(...sqlParams(params)) as T | undefined) ?? null
  }

  async getAllAsync<T>(source: string, ...params: unknown[]) {
    return this.database.prepare(source).all(...sqlParams(params)) as T[]
  }

  async runAsync(source: string, ...params: unknown[]) {
    const result = this.database.prepare(source).run(...sqlParams(params))
    return { changes: Number(result.changes), lastInsertRowId: Number(result.lastInsertRowid) }
  }

  async withExclusiveTransactionAsync(task: (transaction: SQLiteDatabaseLike) => Promise<void>) {
    this.database.exec("BEGIN IMMEDIATE")
    try {
      await task(this)
      this.database.exec("COMMIT")
    } catch (error: unknown) {
      this.database.exec("ROLLBACK")
      throw error
    }
  }

  async closeAsync() { this.database.close() }
}

function sqlParams(values: unknown[]): SQLInputValue[] {
  return values.map((value) => {
    if (value === null || typeof value === "string" || typeof value === "number" ||
        typeof value === "bigint" || value instanceof Uint8Array) return value
    throw new TypeError("Unsupported SQLite test binding")
  })
}

const scope = {
  actorId: "actor-1",
  brandId: "organization-1",
  branchId: "11111111-1111-4111-8111-111111111111",
}

describe("SQLiteCommandIntentStore real file lifecycle", () => {
  let directory = ""
  let databasePath = ""

  beforeEach(() => {
    directory = mkdtempSync(join(tmpdir(), "after-four-command-journal-"))
    databasePath = join(directory, "commands.sqlite")
  })

  afterEach(() => { rmSync(directory, { recursive: true, force: true }) })

  const open = async () => new NodeFileSQLiteDatabase(databasePath)

  it("preserves unknown and resolved evidence across two real close/reopen cycles", async () => {
    const first = new SQLiteCommandIntentStore(open)
    const firstCoordinator = new CommandCoordinator(first, {
      createIntentId: () => "intent-1",
      createIdempotencyKey: () => "mobile-key-0000000001",
      fingerprint: async () => "a".repeat(64),
      now: () => "2026-12-14T00:00:01.000Z",
    })
    await expect(firstCoordinator.executeNew({
      scope,
      operation: "order.create",
      target: { kind: "branch", branchId: scope.branchId },
      payload: { channel: "takeaway" },
      dispatch: async ({ transportLifecycle }) => {
        await transportLifecycle.requestStarted()
        throw new ApiTransportError(true)
      },
    })).rejects.toBeInstanceOf(CommandOutcomeUnknownError)
    await first.close()

    const second = new SQLiteCommandIntentStore(open)
    expect(await second.unresolved(scope)).toMatchObject([{
      intentId: "intent-1",
      idempotencyKey: "mobile-key-0000000001",
      payloadFingerprint: "a".repeat(64),
      state: "unknown",
    }])
    const restartedCoordinator = new CommandCoordinator(second, {
      createIntentId: () => "must-not-be-created",
      createIdempotencyKey: () => "mobile-key-must-not-be-created",
      fingerprint: async () => "a".repeat(64),
    })
    const duplicateDispatch = jest.fn(async () => ({ id: "duplicate" }))
    await expect(restartedCoordinator.executeNew({
      scope,
      operation: "order.create",
      target: { kind: "branch", branchId: scope.branchId },
      payload: { channel: "takeaway" },
      dispatch: duplicateDispatch,
    })).rejects.toBeInstanceOf(CommandPendingRecoveryError)
    expect(duplicateDispatch).not.toHaveBeenCalled()

    const reconciliation = jest.fn(async () => [{
      intentId: "intent-1",
      outcome: "committed" as const,
      resource: { type: "order", id: "order-1", version: 0 },
      committedAt: "2026-12-14T00:00:04.000Z",
    }])
    const recovery = new CommandRecoveryService(second, { reconcile: reconciliation }, () => "2026-12-14T00:00:05.000Z")
    expect(await recovery.recover(scope)).toEqual({ inspected: 1, committed: 1, unresolved: 0, notDispatched: 0 })
    expect(reconciliation).toHaveBeenCalledWith(scope, [expect.objectContaining({
      intentId: "intent-1",
      idempotencyKey: "mobile-key-0000000001",
      operation: "order.create",
    })])
    await second.close()

    const third = new SQLiteCommandIntentStore(open)
    expect(await third.find("intent-1")).toMatchObject({
      state: "resolved",
      resolutionKind: "committed",
      resultReference: { type: "order", id: "order-1", version: 0 },
    })
    expect(await third.unresolved(scope)).toEqual([])

    const thirdCoordinator = new CommandCoordinator(third, {
      createIntentId: () => "intent-2",
      createIdempotencyKey: () => "mobile-key-0000000002",
      fingerprint: async () => "a".repeat(64),
    })
    await thirdCoordinator.executeNew({
      scope,
      operation: "order.create",
      target: { kind: "branch", branchId: scope.branchId },
      payload: { channel: "takeaway" },
      dispatch: async ({ transportLifecycle }) => {
        await transportLifecycle.requestStarted()
        await transportLifecycle.responseReceived()
        await transportLifecycle.responseParsed()
        return { id: "order-2", version: 0 }
      },
    })
    expect((await third.find("intent-2"))?.idempotencyKey).toBe("mobile-key-0000000002")
    expect((await third.find("intent-2"))?.intentId).not.toBe("intent-1")
    await third.close()
  })

  it("migrates v1 logical slots conservatively without reusing their identity", async () => {
    const legacy = new NodeFileSQLiteDatabase(databasePath)
    await legacy.execAsync(`
      CREATE TABLE command_intents (
        actor_id TEXT NOT NULL, organization_id TEXT NOT NULL, branch_id TEXT NOT NULL,
        operation_name TEXT NOT NULL, target_reference TEXT NOT NULL,
        payload_fingerprint TEXT NOT NULL, idempotency_key TEXT NOT NULL PRIMARY KEY,
        state TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
      );
    `)
    for (const [index, operation] of commandOperations.entries()) {
      await legacy.runAsync(
        `INSERT INTO command_intents VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
        scope.actorId, scope.brandId, scope.branchId, operation, `legacy-reference-${index}`,
        "b".repeat(64), `mobile-legacy-key-${String(index).padStart(3, "0")}`,
        "prepared", "2026-12-14T00:00:00.000Z", "2026-12-14T00:00:00.000Z",
      )
    }
    await legacy.execAsync("PRAGMA user_version = 1;")
    await legacy.closeAsync()

    let legacyIntentSequence = 0
    const store = new SQLiteCommandIntentStore(open, () => `legacy-intent-${legacyIntentSequence += 1}`)
    const migrated = await store.unresolved(scope)
    expect(migrated).toHaveLength(commandOperations.length)
    expect(migrated.map((intent) => intent.operation)).toEqual(commandOperations)
    expect(migrated).toEqual(expect.arrayContaining([
      expect.objectContaining({
        operation: "print_job.reprint.create",
        target: { kind: "legacy", reference: expect.any(String) },
        state: "unknown",
        dispatchPhase: "request_started",
      }),
      expect.objectContaining({
        operation: "preparation.item.start",
        target: { kind: "legacy", reference: expect.any(String) },
      }),
    ]))
    await store.create({
      ...scope,
      intentId: "new-intent",
      operation: "order.create",
      target: { kind: "branch", branchId: scope.branchId },
      payloadFingerprint: "b".repeat(64),
      idempotencyKey: "mobile-new-key-0000001",
    })
    expect(await store.unresolved(scope)).toHaveLength(commandOperations.length + 1)
    await store.close()
  })

  it("rolls back a failed legacy migration and leaves the v1 schema intact", async () => {
    const legacy = new NodeFileSQLiteDatabase(databasePath)
    await legacy.execAsync(`
      CREATE TABLE command_intents (
        actor_id TEXT NOT NULL, organization_id TEXT NOT NULL, branch_id TEXT NOT NULL,
        operation_name TEXT NOT NULL, target_reference TEXT NOT NULL,
        payload_fingerprint TEXT NOT NULL, idempotency_key TEXT NOT NULL PRIMARY KEY,
        state TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
      );
      INSERT INTO command_intents VALUES (
        'actor-1', 'organization-1', 'branch-1', 'unsupported.operation', 'reference',
        '${"c".repeat(64)}', 'mobile-invalid-legacy-key', 'unknown',
        '2026-12-14T00:00:00.000Z', '2026-12-14T00:00:00.000Z'
      );
      PRAGMA user_version = 1;
    `)
    await legacy.closeAsync()

    const store = new SQLiteCommandIntentStore(open)
    await expect(store.unresolved(scope)).rejects.toThrow("unsupported operation")
    const inspected = new NodeFileSQLiteDatabase(databasePath)
    await expect(inspected.getFirstAsync<{ user_version: number }>("PRAGMA user_version"))
      .resolves.toEqual({ user_version: 1 })
    await expect(inspected.getFirstAsync<{ operation_name: string }>(
      "SELECT operation_name FROM command_intents",
    )).resolves.toEqual({ operation_name: "unsupported.operation" })
    await inspected.closeAsync()
  })

  it("retains version 2 command evidence while renaming its tenant scope to Brand", async () => {
    const legacy = new NodeFileSQLiteDatabase(databasePath)
    await legacy.execAsync(`
      CREATE TABLE command_intents (
        intent_id TEXT NOT NULL PRIMARY KEY,
        actor_id TEXT NOT NULL,
        organization_id TEXT NOT NULL,
        branch_id TEXT NOT NULL,
        operation_name TEXT NOT NULL,
        target_json TEXT NOT NULL,
        payload_fingerprint TEXT NOT NULL,
        idempotency_key TEXT NOT NULL UNIQUE,
        state TEXT NOT NULL,
        dispatch_phase TEXT NOT NULL,
        dispatch_attempt_count INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        first_dispatch_at TEXT,
        last_dispatch_at TEXT,
        last_reconciled_at TEXT,
        resolved_at TEXT,
        resolution_kind TEXT,
        resolution_code TEXT,
        result_type TEXT,
        result_id TEXT,
        result_version INTEGER
      );
      CREATE INDEX index_command_intents_active_scope
        ON command_intents (actor_id, organization_id, branch_id, state, created_at);
      INSERT INTO command_intents VALUES (
        'v2-intent', '${scope.actorId}', '${scope.brandId}', '${scope.branchId}',
        'order.create', '{"kind":"branch","branchId":"${scope.branchId}"}',
        '${"f".repeat(64)}', 'mobile-v2-key-0000001', 'unknown', 'request_started', 1,
        '2026-12-14T00:00:00.000Z', '2026-12-14T00:00:00.000Z',
        NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL
      );
      PRAGMA user_version = 2;
    `)
    await legacy.closeAsync()

    const store = new SQLiteCommandIntentStore(open)
    await expect(store.unresolved(scope)).resolves.toEqual([
      expect.objectContaining({ intentId: "v2-intent", brandId: scope.brandId }),
    ])
    await store.close()
  })

  it("rejects corrupt files, unavailable storage and invalid constrained rows", async () => {
    writeFileSync(databasePath, "not a sqlite database")
    await expect(new SQLiteCommandIntentStore(open).unresolved(scope)).rejects.toThrow()

    rmSync(databasePath, { force: true })
    await expect(new SQLiteCommandIntentStore(async () => { throw new Error("storage unavailable") }).unresolved(scope))
      .rejects.toThrow("storage unavailable")

    const store = new SQLiteCommandIntentStore(open)
    await store.unresolved(scope)
    const direct = new NodeFileSQLiteDatabase(databasePath)
    await expect(direct.runAsync(
      `INSERT INTO command_intents (
        intent_id, actor_id, brand_id, branch_id, operation_name, target_json,
        payload_fingerprint, idempotency_key, state, dispatch_phase, dispatch_attempt_count,
        created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      "invalid-intent", scope.actorId, scope.brandId, scope.branchId, "invented.operation", "{}",
      "d".repeat(64), "mobile-invalid-row-key", "invented-state", "not_started", 0,
      "2026-12-14T00:00:00.000Z", "2026-12-14T00:00:00.000Z",
    )).rejects.toThrow()
    await direct.closeAsync()
    await store.close()
  })

  it("makes WAL writes visible across independent connections without logical-slot collisions", async () => {
    const first = new SQLiteCommandIntentStore(open)
    const second = new SQLiteCommandIntentStore(open)
    await first.unresolved(scope)
    await second.unresolved(scope)
    await Promise.all([
      first.create({
        ...scope, intentId: "concurrent-1", operation: "order.create",
        target: { kind: "branch", branchId: scope.branchId }, payloadFingerprint: "e".repeat(64),
        idempotencyKey: "mobile-concurrent-key-0001",
      }),
      second.create({
        ...scope, intentId: "concurrent-2", operation: "order.create",
        target: { kind: "branch", branchId: scope.branchId }, payloadFingerprint: "e".repeat(64),
        idempotencyKey: "mobile-concurrent-key-0002",
      }),
    ])
    expect((await first.unresolved(scope)).map((intent) => intent.intentId).sort())
      .toEqual(["concurrent-1", "concurrent-2"])
    await first.close()
    await second.close()
  })
})
