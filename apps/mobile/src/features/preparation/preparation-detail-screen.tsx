import { useCallback, useEffect, useRef, useState } from "react"
import { View } from "react-native"

import type { PreparationTicket } from "@after-four/contracts"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { ErrorState, LoadingState } from "@/components/ui/async-state"
import { Screen } from "@/components/ui/screen"
import { StatusBadge, StatusBanner } from "@/components/ui/status"
import { useBranch } from "@/features/branch/branch-context"
import { completeItem, completeTicket, readTicket, startItem } from "@/features/preparation/preparation-api"
import { ApiTransportError } from "@/infrastructure/api/errors"
import { CommandIntentRegistry } from "@/infrastructure/commands/command-intent"
import { spacing } from "@/theme/tokens"

function PreparationDetailScreen({ ticketId }: { ticketId: string }) {
  const { branch, hasCapability } = useBranch()
  const [ticket, setTicket] = useState<PreparationTicket | null>(null)
  const [loading, setLoading] = useState(true)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [unknown, setUnknown] = useState(false)
  const intents = useRef(new CommandIntentRegistry())

  const load = useCallback(async () => {
    if (!branch) return
    setLoading(true)
    setError(null)
    try { setTicket(await readTicket(branch.id, ticketId)) }
    catch (caught: unknown) { setError(caught instanceof Error ? caught.message : "Không thể tải phiếu.") }
    finally { setLoading(false) }
  }, [branch, ticketId])

  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  const execute = async (slot: string, operation: (key: string) => Promise<PreparationTicket>) => {
    if (!ticket) return
    setBusy(true)
    setError(null)
    setUnknown(false)
    try {
      const next = await operation(intents.current.key(slot, `${ticket.id}:${ticket.version}:${slot}`))
      intents.current.resolved(slot)
      setTicket(next)
    } catch (caught: unknown) {
      intents.current.failed(slot, caught)
      setUnknown(caught instanceof ApiTransportError && caught.outcomeUnknown)
      setError(caught instanceof Error ? caught.message : "Không thể cập nhật phiếu.")
    } finally { setBusy(false) }
  }

  if (loading && !ticket) return <Screen><LoadingState /></Screen>
  if (!ticket || !branch) return <Screen><ErrorState message={error ?? "Không tìm thấy phiếu."} onRetry={() => void load()} /></Screen>

  return (
    <Screen onRefresh={() => void load()} refreshing={loading} subtitle={`Version ${ticket.version}`} title={`Pha chế · ${ticket.orderNumber}`}>
      {error ? <StatusBanner tone={unknown ? "warning" : "error"}>{error}</StatusBanner> : null}
      <Card>
        <View style={{ flexDirection: "row", justifyContent: "space-between", gap: spacing.sm }}>
          <AppText variant="section" weight="semibold">Phiếu</AppText>
          <StatusBadge>{ticket.status}</StatusBadge>
        </View>
        {ticket.items.map((item) => (
          <View key={item.id} style={{ gap: spacing.xs }}>
            <View style={{ flexDirection: "row", justifyContent: "space-between", gap: spacing.sm }}>
              <View style={{ flex: 1 }}>
                <AppText weight="semibold">{item.quantity} × {item.productName} · {item.variantName}</AppText>
                {item.note ? <AppText tone="muted">{item.note}</AppText> : null}
              </View>
              <StatusBadge>{item.status}</StatusBadge>
            </View>
            {item.status === "queued" && hasCapability("pos.preparation.work.execute") ? (
              <Button disabled={busy} variant="outline" onPress={() => void execute(`start:${item.id}`, (key) => startItem(branch.id, ticket, item.id, key))}>
                Bắt đầu món
              </Button>
            ) : null}
            {item.status === "in_progress" && hasCapability("pos.preparation.work.execute") ? (
              <Button disabled={busy} onPress={() => void execute(`complete:${item.id}`, (key) => completeItem(branch.id, ticket, item.id, key))}>
                Hoàn tất món
              </Button>
            ) : null}
          </View>
        ))}
        {ticket.status !== "completed" && hasCapability("pos.preparation.work.execute") ? (
          <Button disabled={busy || ticket.items.some((item) => item.status !== "completed")} onPress={() => void execute("complete-ticket", (key) => completeTicket(branch.id, ticket, key))}>
            Hoàn tất phiếu
          </Button>
        ) : null}
      </Card>
    </Screen>
  )
}

export { PreparationDetailScreen }
