import type { PropsWithChildren } from "react"
import { StyleSheet, View } from "react-native"

import { AppText } from "@/components/ui/app-text"
import { colors, radius, spacing } from "@/theme/tokens"

type StatusTone = "neutral" | "success" | "warning" | "error" | "information"

const palette = {
  neutral: { background: colors.muted, foreground: colors.mutedForeground },
  success: { background: colors.success, foreground: colors.successForeground },
  warning: { background: colors.warning, foreground: colors.warningForeground },
  error: { background: colors.error, foreground: colors.errorForeground },
  information: { background: colors.information, foreground: colors.informationForeground },
} as const

function StatusBadge({ children, tone = "neutral" }: PropsWithChildren<{ tone?: StatusTone }>) {
  return (
    <View style={[styles.badge, { backgroundColor: palette[tone].background }]}>
      <AppText variant="meta" weight="semibold" style={{ color: palette[tone].foreground }}>
        {children}
      </AppText>
    </View>
  )
}

function StatusBanner({ children, tone = "information" }: PropsWithChildren<{ tone?: StatusTone }>) {
  return (
    <View
      accessibilityRole={tone === "error" ? "alert" : undefined}
      style={[styles.banner, { backgroundColor: palette[tone].background }]}
    >
      <AppText style={{ color: palette[tone].foreground }}>{children}</AppText>
    </View>
  )
}

const styles = StyleSheet.create({
  badge: {
    alignSelf: "flex-start",
    borderRadius: radius.pill,
    paddingHorizontal: spacing.xs,
    paddingVertical: spacing.xxs,
  },
  banner: {
    borderRadius: radius.control,
    padding: spacing.sm,
  },
})

export { StatusBadge, StatusBanner }
export type { StatusTone }
