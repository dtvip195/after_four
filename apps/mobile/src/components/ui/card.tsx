import type { PropsWithChildren } from "react"
import { StyleSheet, View, type ViewProps } from "react-native"

import { colors, radius, spacing } from "@/theme/tokens"

function Card({ children, style, ...props }: PropsWithChildren<ViewProps>) {
  return <View {...props} style={[styles.card, style]}>{children}</View>
}

const styles = StyleSheet.create({
  card: {
    backgroundColor: colors.card,
    borderColor: colors.border,
    borderRadius: radius.card,
    borderWidth: StyleSheet.hairlineWidth,
    padding: spacing.md,
    gap: spacing.sm,
  },
})

export { Card }
