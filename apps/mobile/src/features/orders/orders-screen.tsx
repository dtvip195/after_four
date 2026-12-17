import { useCallback, useEffect, useState } from "react"
import { Pressable, View } from "react-native"
import { router } from "expo-router"
import { messages } from "@after-four/contracts"

import { formatVnd, type OrderSummary } from "@after-four/contracts"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { EmptyState, ErrorState, LoadingState } from "@/components/ui/async-state"
import { Screen } from "@/components/ui/screen"
import { StatusBadge } from "@/components/ui/status"
import { operationalStatusLabel } from "@/lib/operational-status"
import { useBranch } from "@/features/branch/branch-context"
import { readOrders } from "@/features/orders/order-api"
import { spacing } from "@/theme/tokens"

function formatDateTime(value: string) {
  return new Intl.DateTimeFormat("vi-VN", { dateStyle: "short", timeStyle: "short" }).format(new Date(value))
}

function OrdersScreen() {
  const { branch } = useBranch()
  const [orders, setOrders] = useState<OrderSummary[]>([])
  const [nextCursor, setNextCursor] = useState<string | null>(null)
  const [loading, setLoading] = useState(true)
  const [refreshing, setRefreshing] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const load = useCallback(async (append = false) => {
    if (!branch) return
    if (append) setLoading(true)
    else setRefreshing(true)
    setError(null)
    try {
      const page = await readOrders(branch.id, { after: append ? nextCursor : null })
      setOrders((current) => append
        ? [...current, ...page.items.filter((item) => !current.some((known) => known.id === item.id))]
        : page.items)
      setNextCursor(page.nextCursor)
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.pos.errors.orders_load_failed)
    } finally {
      setLoading(false)
      setRefreshing(false)
    }
  }, [branch, nextCursor])

  useEffect(() => {
    queueMicrotask(() => {
      setLoading(true)
      void load()
    })
  // The initial branch load must not be retriggered by pagination cursor changes.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [branch?.id])

  return (
    <Screen
      onRefresh={() => void load()}
      refreshing={refreshing}
      subtitle="Danh sách chính thức theo chi nhánh."
      title={`Đơn hàng · ${branch?.name ?? ""}`}
    >
      {loading && orders.length === 0 ? <LoadingState label="Đang tải đơn…" /> : null}
      {error ? <ErrorState message={error} onRetry={() => void load()} /> : null}
      {!loading && !error && orders.length === 0 ? <EmptyState title="Chưa có đơn" /> : null}
      <View style={{ gap: spacing.sm }}>
        {orders.map((order) => (
          <Pressable
            accessibilityRole="button"
            key={order.id}
            onPress={() => router.push({ pathname: "/orders/[id]", params: { id: order.id } })}
            style={({ pressed }) => ({ opacity: pressed ? 0.75 : 1 })}
          >
            <Card>
              <View style={{ flexDirection: "row", alignItems: "flex-start", gap: spacing.sm }}>
                <View style={{ flex: 1 }}>
                  <AppText variant="section" weight="semibold">{order.orderNumber}</AppText>
                  <AppText variant="meta" tone="muted">{order.channel} · {formatDateTime(order.createdAt)}</AppText>
                </View>
                <StatusBadge>{operationalStatusLabel(order.status)}</StatusBadge>
              </View>
              <AppText numeric weight="bold">{formatVnd(order.total.amount)}</AppText>
            </Card>
          </Pressable>
        ))}
      </View>
      {nextCursor ? <Button loading={loading} variant="outline" onPress={() => void load(true)}>Tải thêm</Button> : null}
    </Screen>
  )
}

export { OrdersScreen }
