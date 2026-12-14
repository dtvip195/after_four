import type { PropsWithChildren } from "react"
import { StyleSheet, Text, type TextProps } from "react-native"

import { colors, typography } from "@/theme/tokens"

type AppTextProps = PropsWithChildren<TextProps & {
  variant?: keyof typeof typography
  tone?: "default" | "muted" | "danger" | "success" | "warning" | "information"
  weight?: "regular" | "medium" | "semibold" | "bold"
  numeric?: boolean
}>

const toneColors = {
  default: colors.foreground,
  muted: colors.mutedForeground,
  danger: colors.errorForeground,
  success: colors.successForeground,
  warning: colors.warningForeground,
  information: colors.informationForeground,
} as const

const weights = { regular: "400", medium: "500", semibold: "600", bold: "700" } as const

function AppText({
  children,
  variant = "body",
  tone = "default",
  weight = "regular",
  numeric = false,
  style,
  ...props
}: AppTextProps) {
  return (
    <Text
      {...props}
      style={[
        typography[variant],
        { color: toneColors[tone], fontWeight: weights[weight] },
        numeric && styles.numeric,
        style,
      ]}
    >
      {children}
    </Text>
  )
}

const styles = StyleSheet.create({
  numeric: {
    fontVariant: ["tabular-nums"],
  },
})

export { AppText }
