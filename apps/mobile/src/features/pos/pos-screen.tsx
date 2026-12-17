import { useCallback, useEffect, useMemo, useRef, useState } from "react"
import { Pressable, ScrollView, StyleSheet, useWindowDimensions, View } from "react-native"
import { router } from "expo-router"
import { messages } from "@after-four/contracts"

import { formatVnd, type OrderOperation } from "@after-four/contracts"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { ErrorState, LoadingState } from "@/components/ui/async-state"
import { FormField } from "@/components/ui/form-field"
import { Screen } from "@/components/ui/screen"
import { StatusBadge, StatusBanner } from "@/components/ui/status"
import { operationalStatusLabel } from "@/lib/operational-status"
import { useBranch } from "@/features/branch/branch-context"
import {
  filterMenu,
  quoteVariant,
  readBranchMenu,
  type BranchMenu,
  type CommercialMenuItem,
} from "@/features/catalog/catalog-api"
import { addItem, changeQuantity, confirmOrder, createDraft, removeItem, repriceOrder } from "@/features/orders/order-api"
import { confirmCash } from "@/features/payments/payment-api"
import { posPaneMode, productColumns } from "@/features/pos/pos-layout"
import { ProductDialog } from "@/features/pos/product-dialog"
import { isCommandOutcomeUnknown } from "@/features/command-recovery/application/command-coordinator"
import type { CommandDispatchContext } from "@/features/command-recovery/application/command-intent"
import type { CommandOperation, CommandTargetByOperation } from "@/features/command-recovery/application/command-operation"
import { useCommandExecutor } from "@/hooks/use-command-executor"
import { colors, spacing } from "@/theme/tokens"

type PosScreenProps = { scannedVariantId?: string }

function PosScreen({ scannedVariantId }: PosScreenProps) {
  const { width } = useWindowDimensions()
  const { branch, hasCapability } = useBranch()
  const [menu, setMenu] = useState<BranchMenu | null>(null)
  const [loading, setLoading] = useState(true)
  const [refreshing, setRefreshing] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [commandError, setCommandError] = useState<string | null>(null)
  const [unknownOutcome, setUnknownOutcome] = useState(false)
  const [query, setQuery] = useState("")
  const [categoryId, setCategoryId] = useState<string | null>(null)
  const [channel, setChannel] = useState<"takeaway" | "dine_in">("takeaway")
  const [tableReference, setTableReference] = useState("")
  const [order, setOrder] = useState<OrderOperation | null>(null)
  const [selected, setSelected] = useState<CommercialMenuItem | null>(null)
  const [busy, setBusy] = useState<string | null>(null)
  const [showCart, setShowCart] = useState(false)
  const executeCommand = useCommandExecutor()
  const handledScan = useRef<string | null>(null)

  const mode = posPaneMode(width)
  const columns = productColumns(width, mode === "two-pane")
  const canCreate = hasCapability("pos.orders.create")
  const canUpdate = hasCapability("pos.orders.update")
  const canConfirm = hasCapability("pos.orders.confirm")
  const canConfirmCash = hasCapability("pos.payments.cash.confirm")

  const loadMenu = useCallback(async (refresh = false) => {
    if (!branch) return
    if (refresh) setRefreshing(true)
    else setLoading(true)
    setError(null)
    try {
      setMenu(await readBranchMenu(branch.id))
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.pos.errors.menu_load_failed)
    } finally {
      setLoading(false)
      setRefreshing(false)
    }
  }, [branch])

  useEffect(() => {
    queueMicrotask(() => {
      setMenu(null)
      setOrder(null)
      setShowCart(false)
      void loadMenu()
    })
  }, [loadMenu])

  useEffect(() => {
    if (!scannedVariantId || !menu || handledScan.current === scannedVariantId) return
    queueMicrotask(() => {
      handledScan.current = scannedVariantId
      const item = menu.items.find((candidate) => candidate.variantId === scannedVariantId)
      if (item) setSelected(item)
      else setCommandError("Mã đã quét không khớp UUID biến thể trong thực đơn chi nhánh hiện tại.")
    })
  }, [menu, scannedVariantId])

  const runCommand = async <T, O extends CommandOperation>(busySlot: string, operation: O, target: CommandTargetByOperation[O], payload: unknown, dispatch: (context: CommandDispatchContext) => Promise<T>) => {
    setBusy(busySlot)
    setCommandError(null)
    setUnknownOutcome(false)
    try {
      const value = await executeCommand({ interaction: busySlot, operation, target, payload, dispatch })
      return value
    } catch (caught: unknown) {
      setUnknownOutcome(isCommandOutcomeUnknown(caught))
      setCommandError(caught instanceof Error ? caught.message : "Không thể hoàn tất lệnh.")
      throw caught
    } finally {
      setBusy(null)
    }
  }

  const categories = useMemo(() => {
    const map = new Map<string, string>()
    menu?.items.forEach((item) => map.set(item.category.id, item.category.name))
    return [...map].map(([id, name]) => ({ id, name }))
  }, [menu])

  const items = useMemo(
    () => filterMenu(menu?.items ?? [], query, categoryId),
    [categoryId, menu, query],
  )

  const createOrder = async () => {
    if (!branch) return
    const reference = channel === "dine_in" ? tableReference.trim() || null : null
    try {
      const next = await runCommand("create", "order.create", { kind: "branch", branchId: branch.id }, { channel, tableReference: reference }, (command) =>
        createDraft(branch.id, channel, reference, command))
      setOrder(next)
      if (mode === "single") setShowCart(true)
    } catch {
      // Feedback is rendered from command state. The same intent keeps its key.
    }
  }

  const addSelected = async (input: { selections: Record<string, string[]>; note: string | null }) => {
    if (!branch || !order || !selected) return
    let quote
    try {
      quote = await quoteVariant(branch.id, selected.variantId, input.selections)
    } catch (caught: unknown) {
      setUnknownOutcome(false)
      setCommandError(caught instanceof Error ? caught.message : "Không thể xác minh báo giá hiện tại.")
      return
    }
    if (!quote.accepted || !quote.selectionsValid) {
      setUnknownOutcome(false)
      setCommandError(quote.selectionReasons.join(" · ") || "Báo giá hiện tại không được chấp nhận.")
      return
    }
    try {
      const payload = {
        orderId: order.id,
        version: order.version,
        variantId: selected.variantId,
        selections: input.selections,
        quantity: 1,
        note: input.note,
      }
      const next = await runCommand(`add:${selected.variantId}`, "order.item.add", { kind: "order", orderId: order.id }, payload, (command) => (
        addItem(branch.id, order, {
          variantId: selected.variantId,
          selections: input.selections,
          quantity: 1,
          note: input.note,
        }, command)
      ))
      setOrder(next)
      setSelected(null)
      if (mode === "single") setShowCart(true)
    } catch {
      // Keep configuration visible for a safe same-intent retry.
    }
  }

  if (!branch) return <ErrorState message={messages.branch.errors.branch_not_selected} />

  const cart = (
    <CartPanel
      busy={busy !== null}
      onCash={async () => {
        if (!order) return
        try {
          await runCommand("cash", "payment.cash.confirm", { kind: "order", orderId: order.id }, { orderId: order.id }, (command) => confirmCash(branch.id, order.id, command))
          router.push({ pathname: "/orders/[id]", params: { id: order.id } })
        } catch { /* feedback is visible */ }
      }}
      canConfirm={canConfirm}
      canConfirmCash={canConfirmCash}
      canUpdate={canUpdate}
      onConfirm={async () => {
        if (!order) return
        try {
          const next = await runCommand("confirm", "order.confirm", { kind: "order", orderId: order.id }, { orderId: order.id, version: order.version }, (command) =>
            confirmOrder(branch.id, order, command))
          setOrder(next)
        } catch { /* feedback is visible */ }
      }}
      onQuantity={async (itemId, quantity) => {
        if (!order) return
        try {
          setOrder(await runCommand(`quantity:${itemId}`, "order.item.quantity.change", { kind: "order_item", orderId: order.id, itemId }, { orderId: order.id, version: order.version, itemId, quantity }, (command) =>
            changeQuantity(branch.id, order, itemId, quantity, command)))
        } catch { /* feedback is visible */ }
      }}
      onRemove={async (itemId) => {
        if (!order) return
        try {
          setOrder(await runCommand(`remove:${itemId}`, "order.item.remove", { kind: "order_item", orderId: order.id, itemId }, { orderId: order.id, version: order.version, itemId }, (command) =>
            removeItem(branch.id, order, itemId, command)))
        } catch { /* feedback is visible */ }
      }}
      onReprice={async () => {
        if (!order) return
        try {
          setOrder(await runCommand("reprice", "order.reprice", { kind: "order", orderId: order.id }, { orderId: order.id, version: order.version }, (command) =>
            repriceOrder(branch.id, order, command)))
        } catch { /* feedback is visible */ }
      }}
      order={order}
    />
  )

  return (
    <Screen scroll={false} testID="pos-screen">
      <View style={styles.header}>
        <View style={{ flex: 1 }}>
          <AppText variant="page" weight="bold">POS · {branch.name}</AppText>
          <AppText tone="muted">Giá, khả dụng và trạng thái do máy chủ quyết định.</AppText>
        </View>
        <Button variant="outline" onPress={() => router.push("/scanner")}>Quét mã</Button>
        {mode === "single" && order ? (
          <Button variant="secondary" onPress={() => setShowCart((value) => !value)}>
            {showCart ? "Xem thực đơn" : `Giỏ (${order.items.length})`}
          </Button>
        ) : null}
      </View>

      {commandError ? <StatusBanner tone={unknownOutcome ? "warning" : "error"}>{commandError}</StatusBanner> : null}
      {unknownOutcome ? (
        <StatusBanner tone="warning">
          Kết quả đang chưa xác định. Không tạo lệnh mới; thử lại đúng thao tác để giữ nguyên mã chống trùng lặp hoặc kiểm tra danh sách đơn.
        </StatusBanner>
      ) : null}

      <View style={[styles.workspace, mode === "two-pane" && styles.twoPane]}>
        {mode === "two-pane" || !showCart ? (
          <ScrollView
            contentContainerStyle={{ gap: spacing.md, paddingBottom: spacing.xxl }}
            keyboardShouldPersistTaps="handled"
            refreshControl={undefined}
            style={styles.catalogPane}
          >
            {!order ? (
              <Card>
                <AppText variant="section" weight="semibold">Bắt đầu đơn nháp</AppText>
                <View style={styles.channelRow}>
                  <Button
                    style={{ flex: 1 }}
                    variant={channel === "takeaway" ? "secondary" : "outline"}
                    onPress={() => setChannel("takeaway")}
                  >Mang đi</Button>
                  <Button
                    style={{ flex: 1 }}
                    variant={channel === "dine_in" ? "secondary" : "outline"}
                    onPress={() => setChannel("dine_in")}
                  >Tại quán</Button>
                </View>
                {channel === "dine_in" ? (
                  <FormField label="Bàn / vị trí (tùy chọn)" maxLength={32} onChangeText={setTableReference} value={tableReference} />
                ) : null}
                <Button disabled={!canCreate} loading={busy === "create"} onPress={() => void createOrder()}>Tạo đơn nháp</Button>
              </Card>
            ) : null}

            <FormField label="Tìm món" onChangeText={setQuery} placeholder="Tên sản phẩm hoặc biến thể" value={query} />
            <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: spacing.xs }}>
              <Button variant={categoryId === null ? "secondary" : "outline"} onPress={() => setCategoryId(null)}>Tất cả</Button>
              {categories.map((category) => (
                <Button
                  key={category.id}
                  variant={categoryId === category.id ? "secondary" : "outline"}
                  onPress={() => setCategoryId(category.id)}
                >{category.name}</Button>
              ))}
            </ScrollView>

            {loading ? <LoadingState label="Đang tải thực đơn published…" /> : null}
            {error ? <ErrorState message={error} onRetry={() => void loadMenu()} /> : null}
            {!loading && !error && items.length === 0 ? <StatusBanner>Không có món phù hợp.</StatusBanner> : null}
            <View style={styles.products}>
              {items.map((item) => (
                <ProductCard
                  disabled={!canUpdate || !order || order.status !== "draft" || !item.sellable}
                  item={item}
                  key={item.variantId}
                  onPress={() => setSelected(item)}
                  width={`${100 / columns}%`}
                />
              ))}
            </View>
            <Button variant="ghost" loading={refreshing} onPress={() => void loadMenu(true)}>Làm mới thực đơn</Button>
          </ScrollView>
        ) : null}
        {mode === "two-pane" || showCart ? <View style={styles.cartPane}>{cart}</View> : null}
      </View>

      <ProductDialog key={selected?.variantId ?? "no-product"} busy={busy?.startsWith("add:") ?? false} item={selected} onAdd={(input) => void addSelected(input)} onClose={() => setSelected(null)} />
    </Screen>
  )
}

function ProductCard({ item, disabled, onPress, width }: {
  item: CommercialMenuItem
  disabled: boolean
  onPress: () => void
  width: `${number}%`
}) {
  return (
    <Pressable
      accessibilityLabel={`${item.product.name}, ${item.variantName}`}
      accessibilityRole="button"
      disabled={disabled}
      onPress={onPress}
      style={({ pressed }) => [{ width, padding: spacing.xxs, opacity: disabled ? 0.5 : pressed ? 0.75 : 1 }]}
    >
      <Card style={{ flex: 1, minHeight: 140 }}>
        <StatusBadge tone={item.sellable ? "success" : "warning"}>{item.sellable ? "Có thể bán" : "Không khả dụng"}</StatusBadge>
        <AppText variant="section" weight="semibold">{item.product.name}</AppText>
        <AppText tone="muted">{item.variantName} · {item.category.name}</AppText>
        <AppText numeric weight="bold">{item.price ? formatVnd(item.price.amount) : "Chưa có giá"}</AppText>
      </Card>
    </Pressable>
  )
}

function CartPanel({ order, busy, canUpdate, canConfirm, canConfirmCash, onQuantity, onRemove, onReprice, onConfirm, onCash }: {
  order: OrderOperation | null
  busy: boolean
  canUpdate: boolean
  canConfirm: boolean
  canConfirmCash: boolean
  onQuantity: (id: string, quantity: number) => Promise<void>
  onRemove: (id: string) => Promise<void>
  onReprice: () => Promise<void>
  onConfirm: () => Promise<void>
  onCash: () => Promise<void>
}) {
  if (!order) return <Card><AppText tone="muted">Tạo đơn nháp để bắt đầu.</AppText></Card>
  const editable = order.status === "draft"
  return (
    <ScrollView contentContainerStyle={{ gap: spacing.md, paddingBottom: spacing.xxl }}>
      <Card>
        <View style={styles.header}>
          <View style={{ flex: 1 }}>
            <AppText variant="section" weight="bold">Đơn {order.orderNumber}</AppText>
            <AppText variant="meta" tone="muted">Version {order.version} · {order.channel}</AppText>
          </View>
          <StatusBadge>{operationalStatusLabel(order.status)}</StatusBadge>
        </View>
        {order.items.length === 0 ? <AppText tone="muted">Đơn chưa có món.</AppText> : order.items.map((item) => (
          <View key={item.id} style={styles.lineItem}>
            <View style={{ flex: 1 }}>
              <AppText weight="semibold">{item.product.name} · {item.variant.name}</AppText>
              <AppText variant="meta" tone="muted">{formatVnd(item.unitPrice.amount)} × {item.quantity}</AppText>
              {item.note ? <AppText variant="meta" tone="muted">{item.note}</AppText> : null}
            </View>
            <AppText numeric weight="semibold">{formatVnd(item.lineTotal.amount)}</AppText>
            {editable && canUpdate ? (
              <View style={styles.quantityActions}>
                <Button disabled={busy || item.quantity <= 1} variant="outline" onPress={() => void onQuantity(item.id, item.quantity - 1)}>−</Button>
                <Button disabled={busy} variant="outline" onPress={() => void onQuantity(item.id, item.quantity + 1)}>+</Button>
                <Button disabled={busy} variant="danger" onPress={() => void onRemove(item.id)}>Xóa</Button>
              </View>
            ) : null}
          </View>
        ))}
        <View style={styles.totalRow}>
          <AppText weight="semibold">Tổng chính thức</AppText>
          <AppText variant="page" numeric weight="bold">{formatVnd(order.total.amount)}</AppText>
        </View>
        {editable ? (
          <View style={styles.channelRow}>
            <Button disabled={!canUpdate || busy || order.items.length === 0} style={{ flex: 1 }} variant="outline" onPress={() => void onReprice()}>
              Định giá lại
            </Button>
            <Button disabled={!canConfirm || busy || order.items.length === 0} style={{ flex: 1 }} onPress={() => void onConfirm()}>
              Xác nhận đơn
            </Button>
          </View>
        ) : null}
        {order.status === "confirmed" && canConfirmCash ? (
          <Button disabled={busy} onPress={() => void onCash()}>Xác nhận đã thu đủ tiền mặt</Button>
        ) : null}
        <Button variant="ghost" onPress={() => router.push({ pathname: "/orders/[id]", params: { id: order.id } })}>
          Mở chi tiết đơn
        </Button>
      </Card>
    </ScrollView>
  )
}

const styles = StyleSheet.create({
  header: { flexDirection: "row", alignItems: "center", gap: spacing.sm, flexWrap: "wrap" },
  workspace: { flex: 1, gap: spacing.md },
  twoPane: { flexDirection: "row" },
  catalogPane: { flex: 1 },
  cartPane: { flex: 1, minWidth: 300, maxWidth: 420 },
  channelRow: { flexDirection: "row", gap: spacing.sm },
  products: { flexDirection: "row", flexWrap: "wrap", marginHorizontal: -spacing.xxs },
  lineItem: { borderBottomColor: colors.border, borderBottomWidth: StyleSheet.hairlineWidth, gap: spacing.xs, paddingVertical: spacing.sm },
  quantityActions: { flexDirection: "row", gap: spacing.xs, flexWrap: "wrap" },
  totalRow: { flexDirection: "row", alignItems: "center", justifyContent: "space-between", gap: spacing.sm, paddingTop: spacing.sm },
})

export { PosScreen }
