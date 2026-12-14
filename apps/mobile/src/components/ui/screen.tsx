import type { PropsWithChildren, ReactNode } from "react"
import { RefreshControl, ScrollView, StyleSheet, View } from "react-native"
import { SafeAreaView } from "react-native-safe-area-context"

import { AppText } from "@/components/ui/app-text"
import { colors, layout, spacing } from "@/theme/tokens"

type ScreenProps = PropsWithChildren<{
  title?: string
  subtitle?: string
  action?: ReactNode
  scroll?: boolean
  refreshing?: boolean
  onRefresh?: () => void
  testID?: string
}>

function Screen({
  title,
  subtitle,
  action,
  scroll = true,
  refreshing = false,
  onRefresh,
  testID,
  children,
}: ScreenProps) {
  const content = (
    <View style={styles.content} testID={testID}>
      {title ? (
        <View style={styles.headingRow}>
          <View style={styles.headingCopy}>
            <AppText variant="page" weight="bold">{title}</AppText>
            {subtitle ? <AppText tone="muted">{subtitle}</AppText> : null}
          </View>
          {action}
        </View>
      ) : null}
      {children}
    </View>
  )

  return (
    <SafeAreaView edges={["top", "left", "right"]} style={styles.safeArea}>
      {scroll ? (
        <ScrollView
          contentContainerStyle={styles.scrollContent}
          keyboardShouldPersistTaps="handled"
          refreshControl={onRefresh ? <RefreshControl refreshing={refreshing} onRefresh={onRefresh} /> : undefined}
        >
          {content}
        </ScrollView>
      ) : content}
    </SafeAreaView>
  )
}

const styles = StyleSheet.create({
  safeArea: { flex: 1, backgroundColor: colors.background },
  scrollContent: { flexGrow: 1, alignItems: "center" },
  content: {
    width: "100%",
    maxWidth: layout.contentMaxWidth,
    flex: 1,
    padding: spacing.md,
    gap: spacing.md,
  },
  headingRow: { flexDirection: "row", alignItems: "flex-start", justifyContent: "space-between", gap: spacing.md },
  headingCopy: { flex: 1, gap: spacing.xxs },
})

export { Screen }
