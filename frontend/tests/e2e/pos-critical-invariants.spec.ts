import { expect, test } from "@playwright/test"

import { CommandIntentRegistry } from "../../src/features/pos/lib/command-intent"
import {
  CommandOutcomeStorageError,
  CommandOutcomeStore,
  CommandRetryBlockedError,
} from "../../src/features/pos/lib/command-outcome-store"
import { OperationEpoch } from "../../src/features/pos/lib/operation-epoch"
import { array, envelope, integer, pageMeta, resource, string } from "../../src/lib/contract-decoder"
import { ApiRepresentationError, ApiTransportError } from "../../src/lib/api-client"
import { decodeOrderOperation } from "../../src/features/pos/order-api"
import { decodePaymentRecovery } from "../../src/features/pos/payment-api"
import { decodeDailyClosingSnapshot } from "../../src/features/pos/daily-closing-api"

test("retains one idempotency key for an unknown outcome and rotates only for a new intent", () => {
  const registry = new CommandIntentRegistry()
  const first = registry.key("confirm", "order-1:v2")

  registry.failed("confirm", new ApiTransportError())
  expect(registry.pending("confirm")).toBe(first)
  expect(registry.key("confirm", "order-1:v2")).toBe(first)

  const changedIntent = registry.key("confirm", "order-1:v3")
  expect(changedIntent).not.toBe(first)
})

test("releases an idempotency key after a definitive response or rejection", () => {
  const registry = new CommandIntentRegistry()
  const successKey = registry.key("cash", "order-1")
  registry.resolved("cash")
  expect(registry.key("cash", "order-1")).not.toBe(successKey)

  const rejectedKey = registry.key("refund", "order-1:1000")
  registry.failed("refund", new Error("definitive validation rejection"))
  expect(registry.key("refund", "order-1:1000")).not.toBe(rejectedKey)
})

test("retains committed and unknown command evidence independently of the selected Branch", async () => {
  const store = new CommandOutcomeStore()
  await store.pending({
    idempotencyKey: "web-command-00000001",
    slot: "cash",
    fingerprint: "order-1",
    branchId: "branch-1",
    branchName: "Chi nhánh Một",
    commandLabel: "Xác nhận thanh toán tiền mặt",
    resourceReference: "order-1",
  })
  await store.committed("web-command-00000001", "payment-attempt-1")

  await store.pending({
    idempotencyKey: "web-command-00000002",
    slot: "refund",
    fingerprint: "refund-1",
    branchId: "branch-2",
    branchName: "Chi nhánh Hai",
    commandLabel: "Thực hiện hoàn tiền",
    resourceReference: "refund-1",
  })
  await store.unknown("web-command-00000002")

  expect(store.snapshot()).toMatchObject([
    { branchId: "branch-1", status: "committed", resultReference: "payment-attempt-1" },
    { branchId: "branch-2", status: "unknown", resultReference: null },
  ])
  expect(() => store.assertRetryAllowed("refund", "refund-1", "branch-2"))
    .toThrow(CommandRetryBlockedError)
  expect(() => store.assertRetryAllowed("refund", "changed-refund-payload", "branch-2"))
    .toThrow(CommandRetryBlockedError)

  await store.reconciling("web-command-00000002")
  await store.reconciled("web-command-00000002", "failed", null)
  expect(() => store.assertRetryAllowed("refund", "refund-1", "branch-2")).not.toThrow()
})

test("restores unresolved command evidence after a reload and preserves its idempotency key", async () => {
  const storage = new MemoryStorage()
  const beforeReload = new CommandOutcomeStore(storage)
  await beforeReload.pending({
    idempotencyKey: "web-command-00000003",
    slot: "create",
    fingerprint: "branch-1:takeaway:",
    branchId: "branch-1",
    branchName: "Chi nhánh Một",
    commandLabel: "Tạo đơn hàng",
    resourceReference: "Đơn hàng mới",
    reconciliation: { operation: "orders.create", target: {} },
  })

  const writesBeforeReload = storage.writeCount
  const afterReload = new CommandOutcomeStore(storage)
  expect(storage.writeCount).toBe(writesBeforeReload)
  expect(afterReload.snapshot()).toMatchObject([{
    idempotencyKey: "web-command-00000003",
    status: "unknown",
    reconciliation: { operation: "orders.create", target: {} },
  }])
  expect(() => afterReload.assertRetryAllowed("create", "changed-intent", "branch-1"))
    .toThrow(CommandRetryBlockedError)

  await afterReload.reconciling("web-command-00000003")
  await afterReload.reconciled("web-command-00000003", "committed", "order-1")
  const afterSecondReload = new CommandOutcomeStore(storage)
  expect(afterSecondReload.snapshot()).toMatchObject([{
    idempotencyKey: "web-command-00000003",
    status: "reconciled",
    reconciledOutcome: "committed",
    resultReference: "order-1",
  }])
})

test("allows a new intent after a definitive outcome and acknowledges without deleting history", async () => {
  const storage = new MemoryStorage()
  const store = new CommandOutcomeStore(storage)
  await store.pending({
    idempotencyKey: "web-command-00000004",
    slot: "create",
    fingerprint: "branch-1:takeaway:",
    branchId: "branch-1",
    branchName: "Chi nhánh Một",
    commandLabel: "Tạo đơn hàng",
    resourceReference: "Đơn hàng mới",
  })
  await store.committed("web-command-00000004", "order-1")

  expect(() => store.assertRetryAllowed("create", "branch-1:takeaway:", "branch-1"))
    .not.toThrow()
  expect(() => store.assertRetryAllowed("create", "branch-1:dine_in:B12", "branch-1"))
    .not.toThrow()

  await store.acknowledge("web-command-00000004")
  expect(store.snapshot()).toMatchObject([{
    idempotencyKey: "web-command-00000004",
    status: "committed",
    acknowledgedAt: expect.any(String),
  }])

  const afterReload = new CommandOutcomeStore(storage)
  expect(afterReload.snapshot()).toMatchObject([{
    idempotencyKey: "web-command-00000004",
    acknowledgedAt: expect.any(String),
  }])
})

test("fails closed before a command when durable evidence cannot be written", async () => {
  const storage = new MemoryStorage()
  storage.failWrites = true
  const store = new CommandOutcomeStore(storage)

  await expect(store.pending({
    idempotencyKey: "web-command-00000005",
    slot: "cash",
    fingerprint: "order-1",
    branchId: "branch-1",
    branchName: "Chi nhánh Một",
    commandLabel: "Xác nhận thanh toán tiền mặt",
    resourceReference: "AF-001",
  })).rejects.toThrow(CommandOutcomeStorageError)
  expect(store.snapshot()).toEqual([])
})

test("bounds definitive browser history without pruning an unresolved outcome", () => {
  const storage = new MemoryStorage()
  const updatedAt = "2026-12-18T00:00:00.000Z"
  const definitiveRecords = Array.from({ length: 505 }, (_, index) => ({
    idempotencyKey: `web-command-definitive-${String(index).padStart(3, "0")}`,
    slot: `completed:${index}`,
    fingerprint: `completed:${index}`,
    branchId: "branch-1",
    branchName: "Chi nhánh Một",
    commandLabel: "Thao tác đã hoàn tất",
    resourceReference: `record-${index}`,
    reconciliation: null,
    status: "committed",
    resultReference: `result-${index}`,
    reconciledOutcome: null,
    acknowledgedAt: null,
    updatedAt,
  }))
  storage.setItem("after-four.pos-command-outcomes.v1", JSON.stringify({
    version: 1,
    records: [{
      idempotencyKey: "web-command-unresolved",
      slot: "create",
      fingerprint: "branch-1:takeaway:",
      branchId: "branch-1",
      branchName: "Chi nhánh Một",
      commandLabel: "Tạo đơn hàng",
      resourceReference: "Đơn hàng mới",
      reconciliation: null,
      status: "unknown",
      resultReference: null,
      reconciledOutcome: null,
      acknowledgedAt: null,
      updatedAt,
    }, ...definitiveRecords],
  }))

  const restored = new CommandOutcomeStore(storage).snapshot()
  expect(restored).toHaveLength(501)
  expect(restored.some((outcome) => outcome.idempotencyKey === "web-command-unresolved")).toBe(true)
  expect(restored.some((outcome) => outcome.idempotencyKey === "web-command-definitive-000")).toBe(false)
  expect(restored.some((outcome) => outcome.idempotencyKey === "web-command-definitive-504")).toBe(true)
})

test("retains the most recently resolved outcome when definitive history is bounded", async () => {
  const storage = new MemoryStorage()
  const oldTimestamp = "2026-12-17T00:00:00.000Z"
  const definitiveRecords = Array.from({ length: 500 }, (_, index) => ({
    idempotencyKey: `web-command-completed-${String(index).padStart(3, "0")}`,
    slot: `completed:${index}`,
    fingerprint: `completed:${index}`,
    branchId: "branch-1",
    branchName: "Chi nhánh Một",
    commandLabel: "Thao tác đã hoàn tất",
    resourceReference: `record-${index}`,
    reconciliation: null,
    status: "committed",
    resultReference: `result-${index}`,
    reconciledOutcome: null,
    acknowledgedAt: null,
    updatedAt: "2026-12-18T00:00:00.000Z",
  }))
  storage.setItem("after-four.pos-command-outcomes.v1", JSON.stringify({
    version: 1,
    records: [{
      idempotencyKey: "web-command-old-unresolved",
      slot: "create",
      fingerprint: "branch-1:takeaway:",
      branchId: "branch-1",
      branchName: "Chi nhánh Một",
      commandLabel: "Tạo đơn hàng",
      resourceReference: "Đơn hàng mới",
      reconciliation: null,
      status: "unknown",
      resultReference: null,
      reconciledOutcome: null,
      acknowledgedAt: null,
      updatedAt: oldTimestamp,
    }, ...definitiveRecords],
  }))

  const store = new CommandOutcomeStore(storage)
  await store.reconciled("web-command-old-unresolved", "committed", "order-late")

  expect(store.snapshot()).toHaveLength(500)
  expect(store.snapshot()).toContainEqual(expect.objectContaining({
    idempotencyKey: "web-command-old-unresolved",
    status: "reconciled",
    resultReference: "order-late",
  }))
})

test("uses one operation epoch for reload and Branch selection responses", () => {
  const epoch = new OperationEpoch()
  const firstReload = epoch.begin()
  const selection = epoch.begin()
  expect(epoch.isCurrent(firstReload)).toBe(false)
  expect(epoch.isCurrent(selection)).toBe(true)

  const newerReload = epoch.begin()
  expect(epoch.isCurrent(selection)).toBe(false)
  expect(epoch.isCurrent(newerReload)).toBe(true)
})

test("strict contract primitives reject malformed representations", () => {
  expect(() => envelope({ data: null, meta: { page: { has_more: false, next_cursor: null } } })).not.toThrow()
  expect(() => resource({ type: "order", id: "id", attributes: [] })).toThrow(ApiRepresentationError)
  expect(() => array({})).toThrow(ApiRepresentationError)
  expect(() => integer(1.5)).toThrow(ApiRepresentationError)
  expect(() => string(12)).toThrow(ApiRepresentationError)
  expect(() => pageMeta({ page: { has_more: "false", next_cursor: null } })).toThrow(ApiRepresentationError)
})

test("authoritative Order detail requires version and item data", () => {
  const detail = orderDetailRepresentation()
  expect(decodeOrderOperation(detail)).toMatchObject({
    id: "order-1", version: 4, customerId: null,
    grossTotal: { amount: "40000", currency: "VND" },
    loyaltyRedemption: { amount: "0", currency: "VND" },
    items: [{ quantity: 2 }],
  })

  const summaryOnly = structuredClone(detail)
  const data = readRecord(summaryOnly.data)
  delete data.version
  expect(() => decodeOrderOperation(summaryOnly)).toThrow(ApiRepresentationError)
})

test("payment recovery decodes persisted Case and Refund actions fail closed", () => {
  const snapshot = paymentRecoveryRepresentation()
  expect(decodePaymentRecovery(snapshot)).toMatchObject({
    reconciliationCases: [{ id: "case-1", availableActions: ["reopen"] }],
    refunds: [{ id: "refund-1", status: "failed", availableActions: ["execute"] }],
  })

  const malformed = structuredClone(snapshot)
  const attributes = readRecord(readRecord(malformed.data).attributes)
  readRecord((attributes.refunds as unknown[])[0]).available_actions = "execute"
  expect(() => decodePaymentRecovery(malformed)).toThrow(ApiRepresentationError)

  const incomplete = structuredClone(snapshot)
  readRecord(readRecord(incomplete.data).attributes).complete = false
  expect(() => decodePaymentRecovery(incomplete)).toThrow(ApiRepresentationError)

  const unknownCaseStatus = structuredClone(snapshot)
  const caseAttributes = readRecord(readRecord(unknownCaseStatus.data).attributes)
  readRecord((caseAttributes.reconciliation_cases as unknown[])[0]).status = "unknown"
  expect(() => decodePaymentRecovery(unknownCaseStatus)).toThrow(ApiRepresentationError)

  const unknownRefundAction = structuredClone(snapshot)
  const refundAttributes = readRecord(readRecord(unknownRefundAction.data).attributes)
  readRecord((refundAttributes.refunds as unknown[])[0]).available_actions = ["delete"]
  expect(() => decodePaymentRecovery(unknownRefundAction)).toThrow(ApiRepresentationError)

  const unknownExecutionOutcome = structuredClone(snapshot)
  const executionAttributes = readRecord(readRecord(unknownExecutionOutcome.data).attributes)
  const refund = readRecord((executionAttributes.refunds as unknown[])[0])
  refund.execution_attempts = [{
    id: "attempt-1", executed_at: "2026-12-12T00:02:00Z", outcome: "unknown",
    method: "cash_manual", failure_code: null, actor_id: "actor-1",
  }]
  expect(() => decodePaymentRecovery(unknownExecutionOutcome)).toThrow(ApiRepresentationError)
})

test("Daily Closing decoder retains exact source evidence and rejects an unknown revision kind", () => {
  const value = dailyClosingRepresentation()
  expect(decodeDailyClosingSnapshot(value)).toMatchObject({
    latest: {
      id: "close-1",
      reportKind: "final",
      sourceReferences: { successfulPaymentAttemptIds: ["attempt-1"] },
      totals: { grossSettledSales: { amount: "50000", currency: "VND" } },
    },
  })

  const malformed = structuredClone(value)
  readRecord(readRecord(readRecord(malformed.data).attributes).latest).report_kind = "reopened"
  expect(() => decodeDailyClosingSnapshot(malformed)).toThrow(ApiRepresentationError)
})

function orderDetailRepresentation() {
  return { data: { type: "order", id: "order-1", version: 4, attributes: {
    branch_id: "branch-1", order_number: "AF-001", channel: "takeaway", table_reference: null,
    status: "draft",
    total: { amount: "40000", currency: "VND" },
    gross_total: { amount: "40000", currency: "VND" },
    loyalty_redemption: { amount: "0", currency: "VND" }, customer_id: null,
    confirmed_at: null,
    payment_expires_at: null, created_at: "2026-12-12T00:00:00Z",
    updated_at: "2026-12-12T00:01:00Z", items: [{
      id: "item-1", category: { id: "category-1", name: "Coffee" },
      product: { id: "product-1", name: "Latte" }, variant: { id: "variant-1", name: "Hot" },
      modifiers: [], quantity: 2, unit_price: { amount: "20000", currency: "VND" },
      line_total: { amount: "40000", currency: "VND" }, note: null, confirmed_at: null,
    }],
  } } }
}

function paymentRecoveryRepresentation() {
  return { data: { type: "payment_recovery", id: "order-1", attributes: {
    order_id: "order-1", recovered_at: "2026-12-12T00:00:00Z", complete: true,
    reconciliation_cases: [{
      id: "case-1", status: "rejected", classification: "claim_only",
      evidence: { id: "evidence-1", recorded_at: "2026-12-12T00:00:00Z",
        source_type: "customer_claim", classification: "claim_only",
        amount: { amount: "120000", currency: "VND" }, actor_id: "actor-1" },
      decisions: [], available_actions: ["reopen"], intervention_required: true,
    }],
    refunds: [{
      id: "refund-1", requested_at: "2026-12-12T00:00:00Z",
      requested_by_actor_id: "actor-1", amount: { amount: "1000", currency: "VND" },
      method: "cash_manual", status: "failed", approved_at: "2026-12-12T00:01:00Z",
      approved_by_actor_id: "actor-1", execution_attempts: [],
      latest_failure_code: "manual_payout_interrupted", available_actions: ["execute"],
      intervention_required: true,
    }],
  } } }
}

function dailyClosingRepresentation() {
  const report = {
    id: "close-1", operating_day: "2026-12-11", revision: 1, report_kind: "final",
    timezone_name: "Asia/Ho_Chi_Minh", cutoff_minutes: 0,
    window_start: "2026-12-10T17:00:00Z", window_end: "2026-12-11T17:00:00Z",
    source_cutoff: "2026-12-12T00:00:00Z",
    source_references: {
      successful_payment_attempt_ids: ["attempt-1"], successful_refund_ids: [],
      cash_session_ids: ["session-1"], cash_movement_ids: ["movement-1"],
      cancellation_case_ids: [], remake_ids: [],
    },
    source_counts: {
      successful_payment_attempts: 1, successful_refunds: 0, cash_sessions: 1,
      cash_movements: 1, cancellation_cases: 0, remakes: 0,
    },
    totals: {
      gross_settled_sales: money("50000"), successful_refunds: money("0"),
      net_settled_sales: money("50000"), cash_receipts: money("50000"),
      verified_bank_receipts: money("0"), cash_refund_payouts: money("0"),
      bank_refund_payouts: money("0"), cash_movement_receipts: money("50000"),
      cash_movement_refunds: money("0"), cash_top_ups: money("0"),
      drawer_closing_expected: money("2050000"), drawer_closing_actual: money("2050000"),
      drawer_variance: money("0"), unpaid_cancellations: 0,
      paid_cancellations: 0, remakes: 0, completed_remakes: 0,
    },
    blockers: [], source_revision_digest: "a".repeat(64), source_fingerprint: "b".repeat(64),
    prepared_by_actor_id: "actor-1", finalized_by_actor_id: "actor-1",
    supersedes_report_id: null, created_at: "2026-12-12T00:00:00Z",
  }
  return { data: { type: "daily_closing", id: "close-1", attributes: {
    latest: report, history: [report], replayed: false,
  } } }
}

function readRecord(value: unknown): Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) throw new Error("Expected record")
  return value as Record<string, unknown>
}

function money(amount: string) {
  return { amount, currency: "VND" }
}

class MemoryStorage implements Storage {
  private values = new Map<string, string>()
  failWrites = false
  writeCount = 0

  get length() { return this.values.size }
  clear() { this.values.clear() }
  getItem(key: string) { return this.values.get(key) ?? null }
  key(index: number) { return Array.from(this.values.keys())[index] ?? null }
  removeItem(key: string) { this.values.delete(key) }
  setItem(key: string, value: string) {
    if (this.failWrites) throw new Error("storage unavailable")
    this.writeCount += 1
    this.values.set(key, value)
  }
}
