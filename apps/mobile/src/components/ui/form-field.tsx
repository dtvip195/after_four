import type { ComponentProps } from "react"
import { StyleSheet, TextInput, View } from "react-native"

import { AppText } from "@/components/ui/app-text"
import { colors, layout, radius, spacing, typography } from "@/theme/tokens"

type FormFieldProps = ComponentProps<typeof TextInput> & {
  label: string
  error?: string | null
}

function FormField({ label, error, style, ...props }: FormFieldProps) {
  return (
    <View style={styles.group}>
      <AppText variant="label" weight="semibold">{label}</AppText>
      <TextInput
        {...props}
        accessibilityLabel={props.accessibilityLabel ?? label}
        accessibilityHint={error ?? props.accessibilityHint}
        placeholderTextColor={colors.mutedForeground}
        style={[styles.input, error ? styles.inputError : null, style]}
      />
      {error ? <AppText variant="label" tone="danger">{error}</AppText> : null}
    </View>
  )
}

const styles = StyleSheet.create({
  group: { gap: spacing.xxs },
  input: {
    ...typography.body,
    minHeight: layout.touch,
    borderColor: colors.input,
    borderRadius: radius.control,
    borderWidth: 1,
    backgroundColor: colors.card,
    color: colors.foreground,
    paddingHorizontal: spacing.sm,
    paddingVertical: spacing.xs,
  },
  inputError: { borderColor: colors.destructive, borderWidth: 2 },
})

export { FormField }
