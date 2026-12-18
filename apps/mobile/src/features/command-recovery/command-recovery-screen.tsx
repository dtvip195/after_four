import type { Href } from "expo-router"
import { useRouter } from "expo-router"
import { StyleSheet, useWindowDimensions, View, type ViewStyle } from "react-native"

import { AppText } from "@/components/ui/app-text"
import { Card } from "@/components/ui/card"
import { Button } from "@/components/ui/button"
import { Screen } from "@/components/ui/screen"
import { StatusBadge, StatusBanner, type StatusTone } from "@/components/ui/status"
import type { CommandIntent } from "@/features/command-recovery/application/command-intent"
import { commandOperationDefinitions } from "@/features/command-recovery/application/command-operation"
import { useCommandRecovery } from "@/features/command-recovery/command-recovery-context"
import { layout, spacing } from "@/theme/tokens"

function CommandRecoveryScreen() {
  const router = useRouter()
  const { width } = useWindowDimensions()
  const {
    history, loading, error, refresh,
    acknowledgedIntentIds, acknowledgeNewIntent,
  } = useCommandRecovery()
  return (
    <Screen
      title="Đối chiếu thao tác"
      subtitle="Nhật ký cục bộ theo tài khoản và chi nhánh hiện tại. Không thao tác nghiệp vụ nào được tự động gửi lại."
      refreshing={loading}
      onRefresh={() => void refresh()}
    >
      {error ? <StatusBanner tone="warning">{error}</StatusBanner> : null}
      {history.length === 0 && !loading ? (
        <StatusBanner tone="success">Không có thao tác nào cần đối chiếu trong lịch sử gần đây.</StatusBanner>
      ) : null}
      <View style={styles.grid}>
        {history.map((intent, index) => {
          const presentation = intentPresentation(intent)
          const acknowledged = acknowledgedIntentIds.has(intent.intentId)
          return (
          <Card key={intent.intentId} style={{ width: recoveryCardWidth(width) }}>
            <View style={styles.heading}>
              <AppText variant="section" weight="semibold" style={styles.title}>
                {commandOperationDefinitions[intent.operation].label}
              </AppText>
              <StatusBadge tone={presentation.tone}>{presentation.label}</StatusBadge>
            </View>
            <AppText tone="muted">{recoveryReferenceLabel(index)}</AppText>
            <AppText tone="muted">Ghi nhận: {formatTime(intent.createdAt)}</AppText>
            <AppText tone="muted">Đối tượng: {targetDescription(intent)}</AppText>
            {intent.state === "resolved" && intent.resultReference ? (
              <AppText tone="muted">Kết quả: {resultDescription(intent)}</AppText>
            ) : null}
            <AppText>{presentation.guidance}</AppText>
            <Button variant="outline" onPress={() => router.push(routeFor(intent))}>
              Mở khu vực liên quan
            </Button>
            {intent.state !== "resolved" ? (
              <Button
                disabled={acknowledged}
                variant="ghost"
                onPress={() => void acknowledgeNewIntent(intent.intentId)}
              >
                {acknowledged ? "Đã xác nhận ý định mới" : "Cho phép tạo một ý định mới riêng biệt"}
              </Button>
            ) : null}
          </Card>
          )
        })}
      </View>
    </Screen>
  )
}

function intentPresentation(intent: CommandIntent): { label: string; tone: StatusTone; guidance: string } {
  if (intent.state !== "resolved") {
    return {
      label: intent.state === "reconciling" ? "Đang đối chiếu" : "Chưa xác định",
      tone: "warning",
      guidance: "Kiểm tra dữ liệu máy chủ trước khi quyết định thao tác lại. Kéo xuống để đối chiếu lại.",
    }
  }
  if (intent.resolutionKind === "rejected" && intent.resolutionCode === "authoritative_command_failed") {
    return {
      label: "Đã xác nhận thất bại",
      tone: "error",
      guidance: "Máy chủ xác nhận thao tác không hoàn tất. Kiểm tra bằng chứng trước khi tạo một ý định mới.",
    }
  }
  switch (intent.resolutionKind) {
    case "committed": return {
      label: "Đã xác nhận",
      tone: "success",
      guidance: "Máy chủ đã xác nhận thao tác được ghi nhận. Không thực hiện lại lệnh cũ.",
    }
    case "rejected": return {
      label: "Đã từ chối",
      tone: "error",
      guidance: "Máy chủ xác nhận lệnh không được áp dụng. Sửa dữ liệu trước khi tạo một ý định mới.",
    }
    case "not_dispatched": return {
      label: "Chưa gửi",
      tone: "neutral",
      guidance: "Thiết bị xác nhận yêu cầu chưa bắt đầu gửi. Có thể tạo một ý định mới nếu vẫn cần.",
    }
    default: return {
      label: "Cần kiểm tra thủ công",
      tone: "warning",
      guidance: "Không gửi lại cho tới khi người vận hành xác minh trạng thái nghiệp vụ.",
    }
  }
}

function routeFor(intent: CommandIntent): Href {
  if (intent.resultReference?.type === "order") return `/orders/${intent.resultReference.id}` as Href
  if (intent.target.kind === "order" || intent.target.kind === "order_item") {
    return `/orders/${intent.target.orderId}` as Href
  }
  if (intent.target.kind === "preparation_item" || intent.target.kind === "preparation_ticket") {
    return `/preparation/${intent.target.ticketId}` as Href
  }
  if (intent.operation.startsWith("print_job.")) return "/print-jobs"
  if (intent.operation.startsWith("cash.session.")) return "/cash-session"
  if (intent.operation.startsWith("preparation.")) return "/preparation"
  if (intent.operation === "catalog.availability.change") return "/availability"
  if (intent.operation === "customer.register") return "/customers"
  if (intent.operation.startsWith("order.") || intent.operation.startsWith("payment.")) return "/orders"
  return "/"
}

function formatTime(value: string) {
  return new Intl.DateTimeFormat("vi-VN", { dateStyle: "short", timeStyle: "medium" }).format(new Date(value))
}

function recoveryReferenceLabel(index: number) { return `Mục đối chiếu #${index + 1}` }

function targetDescription(intent: CommandIntent) {
  switch (intent.target.kind) {
    case "legacy": return "Thông tin lệnh phiên bản cũ chưa đầy đủ"
    case "branch": return "Chi nhánh hiện tại"
    case "order": return "Đơn hàng đã chọn"
    case "order_item": return "Món trong đơn đã chọn"
    case "cash_session": return "Ca tiền mặt đã chọn"
    case "preparation_item": return "Món pha chế đã chọn"
    case "preparation_ticket": return "Phiếu pha chế đã chọn"
    case "preparation_handoff": return "Lần bàn giao đã chọn"
    case "variant": return "Biến thể sản phẩm đã chọn"
    case "customer_registration": return "Đăng ký khách hàng tại chi nhánh hiện tại"
    case "print_source": return intent.target.sourceKind === "customer_receipt"
      ? "Chứng từ biên nhận" : "Chứng từ pha chế"
    case "print_job": return "Lệnh in đã chọn"
  }
}

function resultDescription(intent: CommandIntent) {
  const reference = intent.resultReference
  if (!reference) return "Không có tham chiếu an toàn"
  const type = {
    order: "Đơn hàng",
    payment_attempt: "Thanh toán",
    cash_session: "Ca tiền mặt",
    preparation_ticket: "Phiếu pha chế",
    preparation_handoff: "Bàn giao",
    branch_availability: "Trạng thái khả dụng",
    customer: "Khách hàng",
    print_job: "Lệnh in",
    order_cancellation_case: "Yêu cầu hủy",
  }[reference.type] ?? "Tài nguyên nghiệp vụ"
  return reference.version === null ? type : `${type}, phiên bản ${reference.version}`
}

function recoveryCardWidth(width: number): ViewStyle["width"] {
  return width >= layout.twoPaneBreakpoint ? "49%" : "100%"
}

const styles = StyleSheet.create({
  grid: { flexDirection: "row", flexWrap: "wrap", gap: spacing.sm },
  heading: { alignItems: "flex-start", flexDirection: "row", gap: spacing.sm, justifyContent: "space-between" },
  title: { flex: 1 },
})

export {
  CommandRecoveryScreen,
  intentPresentation,
  recoveryCardWidth,
  recoveryReferenceLabel,
  resultDescription,
  routeFor,
  targetDescription,
}
