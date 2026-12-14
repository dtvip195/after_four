import type { SQLiteDatabase } from "expo-sqlite"

import { SQLiteCommandIntentStore } from "@/infrastructure/commands/sqlite-command-intent-store"

const candidate = {
  actorId: "actor-1",
  organizationId: "organization-1",
  branchId: "branch-1",
  operation: "order.create",
  target: "branch-1",
  payloadFingerprint: "a".repeat(64),
}

function fakeDatabase(options: { existing?: Record<string, unknown>; integrity?: string } = {}) {
  const transaction = {
    getFirstAsync: jest.fn(async () => options.existing ?? null),
    runAsync: jest.fn(async () => ({ changes: 1, lastInsertRowId: 1 })),
  }
  const database = {
    execAsync: jest.fn(async () => undefined),
    getFirstAsync: jest.fn(async (query: string) => {
      if (query === "PRAGMA user_version") return { user_version: 0 }
      if (query === "PRAGMA quick_check") return { quick_check: options.integrity ?? "ok" }
      return null
    }),
    getAllAsync: jest.fn(async () => []),
    runAsync: jest.fn(async () => ({ changes: 1, lastInsertRowId: 0 })),
    withExclusiveTransactionAsync: jest.fn(async (task: (value: unknown) => Promise<void>) => task(transaction)),
  }
  return { database: database as unknown as SQLiteDatabase, transaction, raw: database }
}

describe("SQLiteCommandIntentStore", () => {
  it("initializes a versioned journal and inserts the identity within an exclusive transaction", async () => {
    const fake = fakeDatabase()
    const store = new SQLiteCommandIntentStore(async () => fake.database)

    await expect(store.acquire(candidate, () => "mobile-00000000-0000-4000-8000-000000000000"))
      .resolves.toMatchObject({
        kind: "acquired",
        created: true,
        intent: { ...candidate, idempotencyKey: "mobile-00000000-0000-4000-8000-000000000000" },
      })

    expect(fake.raw.execAsync).toHaveBeenCalledWith(expect.stringContaining("PRAGMA user_version = 1"))
    expect(fake.raw.withExclusiveTransactionAsync).toHaveBeenCalledTimes(1)
    expect(fake.transaction.runAsync).toHaveBeenCalledWith(
      expect.stringContaining("INSERT INTO command_intents"),
      candidate.actorId,
      candidate.organizationId,
      candidate.branchId,
      candidate.operation,
      candidate.target,
      candidate.payloadFingerprint,
      "mobile-00000000-0000-4000-8000-000000000000",
      expect.any(String),
      expect.any(String),
    )
  })

  it("restores an existing key without generating a replacement", async () => {
    const existing = {
      actor_id: candidate.actorId,
      organization_id: candidate.organizationId,
      branch_id: candidate.branchId,
      operation_name: candidate.operation,
      target_reference: candidate.target,
      payload_fingerprint: candidate.payloadFingerprint,
      idempotency_key: "mobile-existing-identity",
      state: "unknown",
      created_at: "2026-12-14T00:00:00.000Z",
      updated_at: "2026-12-14T00:01:00.000Z",
    }
    const fake = fakeDatabase({ existing })
    const createKey = jest.fn(() => "must-not-be-created")
    const store = new SQLiteCommandIntentStore(async () => fake.database)

    await expect(store.acquire(candidate, createKey)).resolves.toMatchObject({
      kind: "acquired",
      created: false,
      intent: { idempotencyKey: "mobile-existing-identity", state: "unknown" },
    })
    expect(createKey).not.toHaveBeenCalled()
    expect(fake.transaction.runAsync).not.toHaveBeenCalled()
  })

  it("fails closed on journal integrity failure before beginning a command transaction", async () => {
    const fake = fakeDatabase({ integrity: "malformed" })
    const store = new SQLiteCommandIntentStore(async () => fake.database)

    await expect(store.acquire(candidate, () => "mobile-new-key-0000"))
      .rejects.toThrow("Command journal integrity check failed")
    expect(fake.raw.withExclusiveTransactionAsync).not.toHaveBeenCalled()
  })
})
