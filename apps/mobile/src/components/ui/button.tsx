import type { ReactNode } from "react"
import { ActivityIndicator, Pressable, StyleSheet, type ViewStyle } from "react-native"

import { AppText } from "@/components/ui/app-text"
import { colors, layout, radius, spacing } from "@/theme/tokens"

type ButtonProps = {
  children: ReactNode
  onPress: () => void
  variant?: "primary" | "secondary" | "outline" | "danger" | "ghost"
  disabled?: boolean
  loading?: boolean
  accessibilityLabel?: string
  testID?: string
  style?: ViewStyle
}

const variants = StyleSheet.create({
  primary: { backgroundColor: colors.primary, borderColor: colors.primary },
  secondary: { backgroundColor: colors.secondary, borderColor: colors.secondary },
  outline: { backgroundColor: colors.card, borderColor: colors.input },
  danger: { backgroundColor: colors.destructive, borderColor: colors.destructive },
  ghost: { backgroundColor: "transparent", borderColor: "transparent" },
})

function Button({
  children,
  onPress,
  variant = "primary",
  disabled = false,
  loading = false,
  accessibilityLabel,
  testID,
  style,
}: ButtonProps) {
  const foreground = variant === "primary" || variant === "danger"
    ? colors.primaryForeground
    : colors.foreground

  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={accessibilityLabel}
      accessibilityState={{ disabled: disabled || loading, busy: loading }}
      disabled={disabled || loading}
      onPress={onPress}
      testID={testID}
      style={({ pressed }) => [
        styles.base,
        variants[variant],
        pressed && styles.pressed,
        (disabled || loading) && styles.disabled,
        style,
      ]}
    >
      {loading ? (
        <ActivityIndicator color={foreground} />
      ) : (
        <AppText weight="semibold" style={{ color: foreground, textAlign: "center" }}>
          {children}
        </AppText>
      )}
    </Pressable>
  )
}

const styles = StyleSheet.create({
  base: {
    minHeight: layout.touch,
    minWidth: layout.target,
    borderRadius: radius.control,
    borderWidth: 1,
    alignItems: "center",
    justifyContent: "center",
    paddingHorizontal: spacing.md,
    paddingVertical: spacing.xs,
  },
  pressed: { opacity: 0.82 },
  disabled: { opacity: 0.48 },
})

export { Button }
