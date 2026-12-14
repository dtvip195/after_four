import { ActivityIndicator, View } from "react-native"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { StatusBanner } from "@/components/ui/status"
import { colors, spacing } from "@/theme/tokens"

function LoadingState({ label = "Đang tải…" }: { label?: string }) {
  return (
    <View accessibilityRole="progressbar" style={{ alignItems: "center", gap: spacing.sm, padding: spacing.lg }}>
      <ActivityIndicator color={colors.primary} />
      <AppText tone="muted">{label}</AppText>
    </View>
  )
}

function EmptyState({ title, detail }: { title: string; detail?: string }) {
  return (
    <View style={{ alignItems: "center", gap: spacing.xs, padding: spacing.lg }}>
      <AppText variant="section" weight="semibold">{title}</AppText>
      {detail ? <AppText tone="muted" style={{ textAlign: "center" }}>{detail}</AppText> : null}
    </View>
  )
}

function ErrorState({ message, onRetry }: { message: string; onRetry?: () => void }) {
  return (
    <View style={{ gap: spacing.sm }}>
      <StatusBanner tone="error">{message}</StatusBanner>
      {onRetry ? <Button variant="outline" onPress={onRetry}>Thử lại</Button> : null}
    </View>
  )
}

export { EmptyState, ErrorState, LoadingState }
