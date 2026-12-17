import type { CommandIntent } from "@/features/command-recovery/application/command-intent"
import {
  intentPresentation,
  recoveryCardWidth,
  recoveryReferenceLabel,
  resultDescription,
  routeFor,
  targetDescription,
} from "@/features/command-recovery/command-recovery-screen"

const intent: CommandIntent = {
  actorId: "actor-1",
  brandId: "org-1",
  branchId: "branch-1",
  intentId: "intent-technical-value",
  operation: "order.confirm",
  target: { kind: "order", orderId: "order-technical-value" },
  payloadFingerprint: "a".repeat(64),
  idempotencyKey: "secret-command-key-value",
  state: "unknown",
  dispatchPhase: "request_started",
  dispatchAttemptCount: 1,
  createdAt: "2026-12-14T00:00:00.000Z",
  updatedAt: "2026-12-14T00:00:00.000Z",
  firstDispatchAt: "2026-12-14T00:00:00.000Z",
  lastDispatchAt: "2026-12-14T00:00:00.000Z",
  lastReconciledAt: null,
  resolvedAt: null,
  resolutionKind: null,
  resolutionCode: null,
  resultReference: null,
}

describe("command recovery presentation", () => {
  it("gives conservative Vietnamese guidance without interpolating technical identities", () => {
    const presentation = intentPresentation(intent)
    expect(presentation).toMatchObject({ label: "Chưa xác định", tone: "warning" })
    const renderedCopy = JSON.stringify(presentation)
    expect(renderedCopy).not.toContain(intent.intentId)
    expect(renderedCopy).not.toContain(intent.idempotencyKey)
    expect(renderedCopy).not.toContain((intent.target as { orderId: string }).orderId)
    expect(targetDescription(intent)).toBe("Đơn hàng đã chọn")
  })

  it("deep-links internally to the exact related resource without rendering its identifier", () => {
    expect(routeFor(intent)).toBe("/orders/order-technical-value")
    expect(routeFor({ ...intent, operation: "print_job.unknown", target: { kind: "print_job", printJobId: "job-1" } }))
      .toBe("/print-jobs")
  })

  it("distinguishes committed, rejected, not-dispatched and manual-review states", () => {
    expect(intentPresentation({ ...intent, state: "resolved", resolutionKind: "committed" }).label).toBe("Đã xác nhận")
    expect(intentPresentation({ ...intent, state: "resolved", resolutionKind: "rejected" }).label).toBe("Đã từ chối")
    expect(intentPresentation({
      ...intent,
      state: "resolved",
      resolutionKind: "rejected",
      resolutionCode: "authoritative_command_failed",
    }).label).toBe("Đã xác nhận thất bại")
    expect(intentPresentation({ ...intent, state: "resolved", resolutionKind: "not_dispatched" }).label).toBe("Chưa gửi")
    expect(intentPresentation({ ...intent, state: "resolved", resolutionKind: "manual_review" }).label)
      .toBe("Cần kiểm tra thủ công")
  })

  it("uses one phone column, two tablet columns and safe result labels", () => {
    expect(recoveryCardWidth(390)).toBe("100%")
    expect(recoveryCardWidth(1024)).toBe("49%")
    expect(resultDescription({
      ...intent,
      state: "resolved",
      resolutionKind: "committed",
      resultReference: { type: "order", id: "raw-order-id", version: 4 },
    })).toBe("Đơn hàng, phiên bản 4")
    expect([recoveryReferenceLabel(0), recoveryReferenceLabel(1)])
      .toEqual(["Mục đối chiếu #1", "Mục đối chiếu #2"])
  })
})
