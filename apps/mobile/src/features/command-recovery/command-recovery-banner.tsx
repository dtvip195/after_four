import { useRouter } from "expo-router"
import { StyleSheet, View } from "react-native"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { useCommandRecovery } from "@/features/command-recovery/command-recovery-context"
import { colors, spacing } from "@/theme/tokens"

function CommandRecoveryBanner() {
  const router = useRouter()
  const { pendingCount } = useCommandRecovery()
  if (pendingCount === 0) return null

  return (
    <View accessibilityRole="alert" style={styles.banner}>
      <AppText style={styles.text}>
        {pendingCount} thao tác có kết quả chưa xác định. Ứng dụng sẽ không tự động gửi lại.
      </AppText>
      <Button variant="outline" onPress={() => router.push("/command-recovery")}>Xem đối chiếu</Button>
    </View>
  )
}

const styles = StyleSheet.create({
  banner: {
    alignItems: "center",
    backgroundColor: colors.warning,
    flexDirection: "row",
    gap: spacing.sm,
    justifyContent: "space-between",
    paddingHorizontal: spacing.md,
    paddingVertical: spacing.xs,
  },
  text: { color: colors.warningForeground, flex: 1 },
})

export { CommandRecoveryBanner }
