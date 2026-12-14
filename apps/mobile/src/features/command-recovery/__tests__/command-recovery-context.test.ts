import type { CommandIntent } from "@/features/command-recovery/application/command-intent"
import { combineCommandHistory } from "@/features/command-recovery/command-recovery-context"

function row(intentId: string, state: CommandIntent["state"]): CommandIntent {
  return {
    actorId: "actor-1", organizationId: "org-1", branchId: "branch-1",
    intentId, operation: "order.create", target: { kind: "branch", branchId: "branch-1" },
    payloadFingerprint: "a".repeat(64), idempotencyKey: `mobile-key-${intentId}`,
    state, dispatchPhase: "request_started", dispatchAttemptCount: 1,
    createdAt: "2026-12-14T00:00:00.000Z", updatedAt: "2026-12-14T00:00:00.000Z",
    firstDispatchAt: null, lastDispatchAt: null, lastReconciledAt: null,
    resolvedAt: state === "resolved" ? "2026-12-14T00:00:01.000Z" : null,
    resolutionKind: state === "resolved" ? "committed" : null,
    resolutionCode: null, resultReference: null,
  }
}

describe("combineCommandHistory", () => {
  it("never lets bounded resolved history hide an old unresolved command", () => {
    const unresolved = [row("old-unknown", "unknown")]
    const recent = Array.from({ length: 50 }, (_, index) => row(`resolved-${index}`, "resolved"))

    const history = combineCommandHistory(unresolved, recent)

    expect(history).toHaveLength(51)
    expect(history[0]).toMatchObject({ intentId: "old-unknown", state: "unknown" })
  })
})
