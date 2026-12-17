import { useCallback, useEffect, useState } from "react"
import { Pressable, View } from "react-native"
import { router } from "expo-router"
import { messages } from "@after-four/contracts"

import type { PreparationTicketSummary } from "@after-four/contracts"

import { AppText } from "@/components/ui/app-text"
import { Card } from "@/components/ui/card"
import { EmptyState, ErrorState, LoadingState } from "@/components/ui/async-state"
import { Screen } from "@/components/ui/screen"
import { StatusBadge } from "@/components/ui/status"
import { operationalStatusLabel } from "@/lib/operational-status"
import { useBranch } from "@/features/branch/branch-context"
import { readTickets } from "@/features/preparation/preparation-api"
import { spacing } from "@/theme/tokens"

function PreparationScreen() {
  const { branch } = useBranch()
  const [tickets, setTickets] = useState<PreparationTicketSummary[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)

  const load = useCallback(async () => {
    if (!branch) return
    setLoading(true)
    setError(null)
    try {
      setTickets((await readTickets(branch.id)).items)
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.preparation.errors.ticket_load_failed)
    } finally {
      setLoading(false)
    }
  }, [branch])

  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  return (
    <Screen onRefresh={() => void load()} refreshing={loading} subtitle="Thực thi theo phiên bản và quyền tại chi nhánh." title="Pha chế">
      {loading && tickets.length === 0 ? <LoadingState /> : null}
      {error ? <ErrorState message={error} onRetry={() => void load()} /> : null}
      {!loading && !error && tickets.length === 0 ? <EmptyState title="Không có phiếu pha chế" /> : null}
      <View style={{ gap: spacing.sm }}>
        {tickets.map((ticket) => (
          <Pressable
            accessibilityRole="button"
            key={ticket.id}
            onPress={() => router.push({ pathname: "/preparation/[id]", params: { id: ticket.id } })}
            style={({ pressed }) => ({ opacity: pressed ? 0.75 : 1 })}
          >
            <Card>
              <View style={{ flexDirection: "row", gap: spacing.sm }}>
                <View style={{ flex: 1 }}>
                  <AppText variant="section" weight="semibold">{ticket.orderNumber}</AppText>
                  <AppText tone="muted">{ticket.completedItemCount}/{ticket.itemCount} món · {ticket.serviceChannel}</AppText>
                </View>
                <StatusBadge>{operationalStatusLabel(ticket.status)}</StatusBadge>
              </View>
            </Card>
          </Pressable>
        ))}
      </View>
    </Screen>
  )
}

export { PreparationScreen }
