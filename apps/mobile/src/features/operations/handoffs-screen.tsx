import { useCallback, useEffect, useState } from "react"
import { View } from "react-native"

import { messages, type PreparationHandoff } from "@after-four/contracts"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { EmptyState, ErrorState, LoadingState } from "@/components/ui/async-state"
import { Screen } from "@/components/ui/screen"
import { StatusBadge, StatusBanner } from "@/components/ui/status"
import { operationalStatusLabel } from "@/lib/operational-status"
import { useBranch } from "@/features/branch/branch-context"
import { completeHandoff, markReady, readHandoffs } from "@/features/operations/frontline-api"
import { isCommandOutcomeUnknown } from "@/features/command-recovery/application/command-coordinator"
import type { CommandDispatchContext } from "@/features/command-recovery/application/command-intent"
import type { CommandOperation, CommandTargetByOperation } from "@/features/command-recovery/application/command-operation"
import { useCommandExecutor } from "@/hooks/use-command-executor"
import { spacing } from "@/theme/tokens"

function HandoffsScreen() {
  const { branch, hasCapability } = useBranch()
  const [handoffs, setHandoffs] = useState<PreparationHandoff[]>([])
  const [loading, setLoading] = useState(true)
  const [busy, setBusy] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [unknown, setUnknown] = useState(false)
  const executeCommand = useCommandExecutor()

  const load = useCallback(async () => {
    if (!branch) return
    setLoading(true)
    setError(null)
    try { setHandoffs(await readHandoffs(branch.id)) }
    catch (caught: unknown) { setError(caught instanceof Error ? caught.message : messages.operations.errors.handoffs_load_failed) }
    finally { setLoading(false) }
  }, [branch])

  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  const execute = async <O extends CommandOperation>(busySlot: string, operation: O, target: CommandTargetByOperation[O], payload: unknown, dispatch: (context: CommandDispatchContext) => Promise<PreparationHandoff>) => {
    setBusy(busySlot)
    setError(null)
    setUnknown(false)
    try {
      const next = await executeCommand({ interaction: busySlot, operation, target, payload, dispatch })
      setHandoffs((current) => current.map((item) => item.id === next.id ? next : item))
    } catch (caught: unknown) {
      setUnknown(isCommandOutcomeUnknown(caught))
      setError(caught instanceof Error ? caught.message : messages.operations.errors.handoff_update_failed)
    } finally { setBusy(null) }
  }

  return (
    <Screen onRefresh={() => void load()} refreshing={loading} subtitle="Đối chiếu số đơn/bàn trước khi giao." title="Bàn giao">
      {loading && handoffs.length === 0 ? <LoadingState /> : null}
      {error ? <StatusBanner tone={unknown ? "warning" : "error"}>{error}</StatusBanner> : null}
      {!loading && !error && handoffs.length === 0 ? <EmptyState title="Không có bàn giao" /> : null}
      <View style={{ gap: spacing.sm }}>
        {handoffs.map((handoff) => (
          <Card key={handoff.id}>
            <View style={{ flexDirection: "row", justifyContent: "space-between", gap: spacing.sm }}>
              <View style={{ flex: 1 }}>
                <AppText variant="section" weight="semibold">{handoff.orderNumber}</AppText>
                <AppText tone="muted">{handoff.completedItemCount}/{handoff.itemCount} món{handoff.tableReference ? ` · ${handoff.tableReference}` : ""}</AppText>
              </View>
              <StatusBadge>{operationalStatusLabel(handoff.status)}</StatusBadge>
            </View>
            {handoff.items.map((item, index) => (
              <AppText key={`${item.productName}:${index}`}>{item.quantity} × {item.productName} · {item.variantName}</AppText>
            ))}
            {handoff.status === "awaiting_ready" && hasCapability("pos.preparation.handoff.execute") ? (
              <Button disabled={busy !== null} onPress={() => void execute(
                `ready:${handoff.id}`,
                "preparation.handoff.ready",
                { kind: "preparation_ticket", ticketId: handoff.ticketId },
                { ticketId: handoff.ticketId, status: handoff.status },
                (command) => markReady(branch!.id, handoff.ticketId, command),
              )}>Xác nhận sẵn sàng</Button>
            ) : null}
            {handoff.status === "ready" && hasCapability("pos.preparation.handoff.execute") ? (
              <Button disabled={busy !== null} onPress={() => void execute(
                `handoff:${handoff.id}`,
                "preparation.handoff.complete",
                { kind: "preparation_handoff", handoffId: handoff.id },
                { handoffId: handoff.id, version: handoff.version },
                (command) => completeHandoff(branch!.id, handoff, command),
              )}>Xác nhận đã bàn giao</Button>
            ) : null}
          </Card>
        ))}
      </View>
      {error && handoffs.length === 0 ? <ErrorState message={error} onRetry={() => void load()} /> : null}
    </Screen>
  )
}

export { HandoffsScreen }
