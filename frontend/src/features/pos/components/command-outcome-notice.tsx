import { AlertTriangle, CheckCircle2, LoaderCircle, X } from "lucide-react"
import { useSyncExternalStore } from "react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { commandOutcomeStore } from "@/features/pos/lib/command-outcome-store"
import { reconcileCommand } from "@/features/pos/command-reconciliation-api"
import { useBranchScope } from "@/features/pos/branch-scope-context"

import type { CommandOutcome } from "@/features/pos/lib/command-outcome-store"

const STATUS_TEXT: Record<CommandOutcome["status"], string> = {
  pending: "Đang chờ phản hồi chính thức",
  committed: "Máy chủ đã ghi nhận thành công",
  failed: "Máy chủ đã từ chối thao tác",
  unknown: "Chưa xác định kết quả; không gửi lại lệnh",
  reconciling: "Đang đối chiếu với máy chủ",
  reconciled: "Đã đối chiếu với máy chủ",
}

function CommandOutcomeNotice() {
  const { branch } = useBranchScope()
  const outcomes = useSyncExternalStore(
    commandOutcomeStore.subscribe,
    commandOutcomeStore.snapshot,
    commandOutcomeStore.snapshot,
  )
  const visibleOutcomes = outcomes.filter((outcome) => outcome.acknowledgedAt === null)
  if (visibleOutcomes.length === 0) return null

  return (
    <section className="mb-4 space-y-2" aria-label="Kết quả thao tác đang theo dõi">
      {visibleOutcomes.slice(-5).map((outcome) => {
        const unresolved = ["pending", "unknown", "reconciling"].includes(outcome.status) ||
          (outcome.status === "reconciled" && outcome.reconciledOutcome === "unknown")
        const Icon = outcome.status === "committed" || outcome.reconciledOutcome === "committed"
          ? CheckCircle2
          : unresolved ? LoaderCircle : AlertTriangle
        return (
          <Alert key={outcome.idempotencyKey} role="status">
            <Icon className={unresolved ? "animate-pulse" : undefined} />
            <AlertTitle>{outcome.commandLabel}</AlertTitle>
            <AlertDescription>
              {STATUS_TEXT[outcome.status]}. Chi nhánh: {outcome.branchName}. Tham chiếu: {outcome.resourceReference}.
              {` Mã lệnh: ${outcome.idempotencyKey}.`}
              {outcome.resultReference ? ` Bằng chứng máy chủ: ${outcome.resultReference}.` : null}
              {outcome.status === "reconciled" && outcome.reconciledOutcome === "unknown"
                ? " Kết quả vẫn chưa xác định; hãy quay lại Chi nhánh gốc để tiếp tục đối chiếu."
                : null}
            </AlertDescription>
            {(outcome.status === "unknown" ||
              (outcome.status === "reconciled" && outcome.reconciledOutcome === "unknown")) &&
              outcome.reconciliation && branch?.id === outcome.branchId && (
                <Button
                  type="button"
                  size="sm"
                  variant="outline"
                  className="mt-2"
                  onClick={() => { void reconcileOutcome(outcome) }}
                >
                  Đối chiếu lại
                </Button>
              )}
            {!unresolved && (
              <Button
                type="button"
                size="sm"
                variant="ghost"
                className="mt-2"
                onClick={() => { void commandOutcomeStore.acknowledge(outcome.idempotencyKey) }}
              >
                <X /> Đã xem
              </Button>
            )}
          </Alert>
        )
      })}
    </section>
  )
}

async function reconcileOutcome(outcome: CommandOutcome) {
  if (!outcome.reconciliation) return
  await commandOutcomeStore.reconciling(outcome.idempotencyKey)
  try {
    const result = await reconcileCommand(
      outcome.branchId, outcome.idempotencyKey, outcome.reconciliation
    )
    await commandOutcomeStore.reconciled(
      outcome.idempotencyKey, result.outcome, result.resultReference
    )
  } catch {
    await commandOutcomeStore.unknown(outcome.idempotencyKey)
  }
}

export { CommandOutcomeNotice }
