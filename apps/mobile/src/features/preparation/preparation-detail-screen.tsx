import { useCallback, useEffect, useState } from "react"
import { View } from "react-native"

import { messages, type PreparationTicket } from "@after-four/contracts"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { ErrorState, LoadingState } from "@/components/ui/async-state"
import { Screen } from "@/components/ui/screen"
import { StatusBadge, StatusBanner } from "@/components/ui/status"
import { operationalStatusLabel } from "@/lib/operational-status"
import { useBranch } from "@/features/branch/branch-context"
import { completeItem, completeTicket, readTicket, startItem } from "@/features/preparation/preparation-api"
import { isCommandOutcomeUnknown } from "@/features/command-recovery/application/command-coordinator"
import type { CommandDispatchContext } from "@/features/command-recovery/application/command-intent"
import type { CommandOperation, CommandTargetByOperation } from "@/features/command-recovery/application/command-operation"
import { useCommandExecutor } from "@/hooks/use-command-executor"
import { spacing } from "@/theme/tokens"

function PreparationDetailScreen({ ticketId }: { ticketId: string }) {
  const { branch, hasCapability } = useBranch()
  const [ticket, setTicket] = useState<PreparationTicket | null>(null)
  const [loading, setLoading] = useState(true)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [unknown, setUnknown] = useState(false)
  const executeCommand = useCommandExecutor()

  const load = useCallback(async () => {
    if (!branch) return
    setLoading(true)
    setError(null)
    try { setTicket(await readTicket(branch.id, ticketId)) }
    catch (caught: unknown) { setError(caught instanceof Error ? caught.message : messages.preparation.errors.ticket_detail_load_failed) }
    finally { setLoading(false) }
  }, [branch, ticketId])

  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  const execute = async <O extends CommandOperation>(operation: O, target: CommandTargetByOperation[O], dispatch: (context: CommandDispatchContext) => Promise<PreparationTicket>) => {
    if (!ticket) return
    setBusy(true)
    setError(null)
    setUnknown(false)
    try {
      const next = await executeCommand({
        operation,
        target,
        interaction: `${operation}:${JSON.stringify(target)}`,
        payload: { ticketId: ticket.id, version: ticket.version, target },
        dispatch,
      })
      setTicket(next)
    } catch (caught: unknown) {
      setUnknown(isCommandOutcomeUnknown(caught))
      setError(caught instanceof Error ? caught.message : messages.preparation.errors.ticket_update_failed)
    } finally { setBusy(false) }
  }

  if (loading && !ticket) return <Screen><LoadingState /></Screen>
  if (!ticket || !branch) return <Screen><ErrorState message={error ?? messages.preparation.errors.ticket_not_found} onRetry={() => void load()} /></Screen>

  return (
    <Screen onRefresh={() => void load()} refreshing={loading} subtitle={`Version ${ticket.version}`} title={`Pha chế · ${ticket.orderNumber}`}>
      {error ? <StatusBanner tone={unknown ? "warning" : "error"}>{error}</StatusBanner> : null}
      <Card>
        <View style={{ flexDirection: "row", justifyContent: "space-between", gap: spacing.sm }}>
          <AppText variant="section" weight="semibold">Phiếu</AppText>
          <StatusBadge>{operationalStatusLabel(ticket.status)}</StatusBadge>
        </View>
        {ticket.items.map((item) => (
          <View key={item.id} style={{ gap: spacing.xs }}>
            <View style={{ flexDirection: "row", justifyContent: "space-between", gap: spacing.sm }}>
              <View style={{ flex: 1 }}>
                <AppText weight="semibold">{item.quantity} × {item.productName} · {item.variantName}</AppText>
                {item.note ? <AppText tone="muted">{item.note}</AppText> : null}
              </View>
              <StatusBadge>{operationalStatusLabel(item.status)}</StatusBadge>
            </View>
            {item.status === "queued" && hasCapability("pos.preparation.work.execute") ? (
              <Button disabled={busy} variant="outline" onPress={() => void execute("preparation.item.start", { kind: "preparation_item", ticketId: ticket.id, itemId: item.id }, (context) => startItem(branch.id, ticket, item.id, context))}>
                Bắt đầu món
              </Button>
            ) : null}
            {item.status === "in_progress" && hasCapability("pos.preparation.work.execute") ? (
              <Button disabled={busy} onPress={() => void execute("preparation.item.complete", { kind: "preparation_item", ticketId: ticket.id, itemId: item.id }, (context) => completeItem(branch.id, ticket, item.id, context))}>
                Hoàn tất món
              </Button>
            ) : null}
          </View>
        ))}
        {ticket.status !== "completed" && hasCapability("pos.preparation.work.execute") ? (
          <Button disabled={busy || ticket.items.some((item) => item.status !== "completed")} onPress={() => void execute("preparation.ticket.complete", { kind: "preparation_ticket", ticketId: ticket.id }, (context) => completeTicket(branch.id, ticket, context))}>
            Hoàn tất phiếu
          </Button>
        ) : null}
      </Card>
    </Screen>
  )
}

export { PreparationDetailScreen }
