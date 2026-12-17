import { useCallback, useEffect, useState } from "react"
import { View } from "react-native"

import { formatVnd, messages, type BankTransferInstructions, type OrderOperation, type PaymentStatus } from "@after-four/contracts"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { ErrorState, LoadingState } from "@/components/ui/async-state"
import { FormField } from "@/components/ui/form-field"
import { Screen } from "@/components/ui/screen"
import { StatusBadge, StatusBanner } from "@/components/ui/status"
import { operationalStatusLabel } from "@/lib/operational-status"
import { useBranch } from "@/features/branch/branch-context"
import { readCancellation, requestCancellation, type CancellationCase } from "@/features/orders/cancellation-api"
import { readOrder } from "@/features/orders/order-api"
import { confirmCash, readBankInstructions, readPaymentStatus } from "@/features/payments/payment-api"
import { isCommandOutcomeUnknown } from "@/features/command-recovery/application/command-coordinator"
import type { CommandDispatchContext } from "@/features/command-recovery/application/command-intent"
import type { CommandOperation, CommandTargetByOperation } from "@/features/command-recovery/application/command-operation"
import { useCommandExecutor } from "@/hooks/use-command-executor"
import { spacing } from "@/theme/tokens"

function OrderDetailScreen({ orderId }: { orderId: string }) {
  const { branch, hasCapability } = useBranch()
  const [order, setOrder] = useState<OrderOperation | null>(null)
  const [payment, setPayment] = useState<PaymentStatus | null>(null)
  const [bank, setBank] = useState<BankTransferInstructions | null>(null)
  const [cancellation, setCancellation] = useState<CancellationCase | null>(null)
  const [reason, setReason] = useState("")
  const [reasonError, setReasonError] = useState<string | null>(null)
  const [loading, setLoading] = useState(true)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [unknown, setUnknown] = useState(false)
  const executeCommand = useCommandExecutor()

  const load = useCallback(async () => {
    if (!branch) return
    setLoading(true)
    setError(null)
    try {
      const nextOrder = await readOrder(branch.id, orderId)
      setOrder(nextOrder)
      const [nextPayment, nextCancellation] = await Promise.all([
        nextOrder.status === "draft" ? Promise.resolve(null) : readPaymentStatus(branch.id, orderId),
        readCancellation(branch.id, orderId),
      ])
      setPayment(nextPayment)
      setCancellation(nextCancellation)
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.pos.errors.order_detail_load_failed)
    } finally {
      setLoading(false)
    }
  }, [branch, orderId])

  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  const command = async <T, O extends CommandOperation>(operation: O, target: CommandTargetByOperation[O], payload: unknown, dispatch: (context: CommandDispatchContext) => Promise<T>) => {
    setBusy(true)
    setError(null)
    setUnknown(false)
    try {
      const value = await executeCommand({ interaction: operation, operation, target, payload, dispatch })
      return value
    } catch (caught: unknown) {
      setUnknown(isCommandOutcomeUnknown(caught))
      setError(caught instanceof Error ? caught.message : messages.pos.errors.pos_command_failed)
      throw caught
    } finally {
      setBusy(false)
    }
  }

  if (loading && !order) return <Screen><LoadingState label="Đang tải đơn chính thức…" /></Screen>
  if (!order) return <Screen><ErrorState message={error ?? messages.pos.errors.order_not_found} onRetry={() => void load()} /></Screen>

  return (
    <Screen onRefresh={() => void load()} refreshing={loading} subtitle={`Version ${order.version} · ${order.channel}`} title={`Đơn ${order.orderNumber}`}>
      {error ? <StatusBanner tone={unknown ? "warning" : "error"}>{error}</StatusBanner> : null}
      {unknown ? <StatusBanner tone="warning">Kết quả chưa xác định; kiểm tra lại trạng thái trước khi thử cùng thao tác.</StatusBanner> : null}
      <Card>
        <View style={{ flexDirection: "row", justifyContent: "space-between", gap: spacing.sm }}>
          <AppText variant="section" weight="semibold">Chi tiết</AppText>
          <StatusBadge>{operationalStatusLabel(order.status)}</StatusBadge>
        </View>
        {order.items.map((item) => (
          <View key={item.id} style={{ gap: spacing.xxs }}>
            <AppText weight="semibold">{item.product.name} · {item.variant.name}</AppText>
            <AppText tone="muted">{formatVnd(item.unitPrice.amount)} × {item.quantity} = {formatVnd(item.lineTotal.amount)}</AppText>
          </View>
        ))}
        <View style={{ flexDirection: "row", justifyContent: "space-between", alignItems: "center" }}>
          <AppText weight="semibold">Tổng chính thức</AppText>
          <AppText variant="page" numeric weight="bold">{formatVnd(order.total.amount)}</AppText>
        </View>
      </Card>

      {payment ? (
        <Card>
          <AppText variant="section" weight="semibold">Thanh toán</AppText>
          <StatusBadge tone={payment.fullySettledAt ? "success" : "warning"}>{operationalStatusLabel(payment.fundingStatus)}</StatusBadge>
          <AppText>Đã nhận: {formatVnd(payment.amounts.successful.amount)}</AppText>
          <AppText>Đã hoàn: {formatVnd(payment.amounts.refunded.amount)}</AppText>
          {order.status === "confirmed" && !payment.fullySettledAt && hasCapability("pos.payments.cash.confirm") ? (
            <Button disabled={busy} onPress={async () => {
              try {
                await command("payment.cash.confirm", { kind: "order", orderId: order.id }, { orderId: order.id }, (context) => confirmCash(branch!.id, order.id, context))
                await load()
              } catch { /* state carries feedback */ }
            }}>Xác nhận đã thu đủ tiền mặt</Button>
          ) : null}
          <Button disabled={busy} variant="outline" onPress={async () => {
            try {
              setBank(await readBankInstructions(branch!.id, order.id))
            } catch (caught: unknown) {
              setError(caught instanceof Error ? caught.message : messages.payments.errors.bank_instructions_load_failed)
            }
          }}>Xem chỉ dẫn chuyển khoản</Button>
        </Card>
      ) : null}

      {bank ? (
        <Card>
          <AppText variant="section" weight="semibold">Chuyển khoản ngân hàng</AppText>
          <StatusBadge tone={bank.state === "ready" ? "success" : "warning"}>{operationalStatusLabel(bank.state)}</StatusBadge>
          <AppText>Mã tham chiếu: {bank.transferReference}</AppText>
          {bank.beneficiary ? (
            <>
              <AppText>{bank.beneficiary.bankName}</AppText>
              <AppText>{bank.beneficiary.accountHolder} · {bank.beneficiary.accountNumber}</AppText>
            </>
          ) : null}
          <AppText variant="meta" tone="muted">Ứng dụng không tự xác nhận thanh toán ngân hàng.</AppText>
        </Card>
      ) : null}

      <Card>
        <AppText variant="section" weight="semibold">Ngoại lệ đơn</AppText>
        {cancellation ? (
          <>
            <StatusBadge tone="warning">{operationalStatusLabel(cancellation.status)}</StatusBadge>
            <AppText>{cancellation.reason}</AppText>
            <AppText tone="muted">Hoàn tiền yêu cầu: {formatVnd(cancellation.refundRequired.amount)}</AppText>
          </>
        ) : hasCapability("pos.orders.cancel") ? (
          <>
            <FormField error={reasonError} label="Lý do hủy" maxLength={500} onChangeText={(value) => { setReason(value); setReasonError(null) }} value={reason} />
            <Button disabled={busy} variant="danger" onPress={async () => {
              if (!reason.trim()) {
                setReasonError(messages.common.errors.reason_required)
                return
              }
              try {
                const next = await command("order.cancellation.request", { kind: "order", orderId: order.id }, { orderId: order.id, reason: reason.trim() }, (context) =>
                  requestCancellation(branch!.id, order.id, reason.trim(), context))
                setCancellation(next)
                setReason("")
              } catch { /* state carries feedback */ }
            }}>Yêu cầu hủy đơn</Button>
          </>
        ) : <AppText tone="muted">Phiên này không có quyền yêu cầu hủy đơn.</AppText>}
        <AppText variant="meta" tone="muted">
          Phê duyệt hủy, hoàn tiền và thao tác nhạy cảm luôn được máy chủ kiểm tra theo Hồ sơ quyền tại chi nhánh.
        </AppText>
      </Card>
    </Screen>
  )
}

export { OrderDetailScreen }
