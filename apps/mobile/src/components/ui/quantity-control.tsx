import { StyleSheet, View } from "react-native"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { colors, layout, radius, spacing } from "@/theme/tokens"

type QuantityControlProps = {
  value: number
  label: string
  onDecrement: () => void
  onIncrement: () => void
  decrementDisabled?: boolean
  incrementDisabled?: boolean
}

function QuantityControl({ value, label, onDecrement, onIncrement, decrementDisabled = false, incrementDisabled = false }: QuantityControlProps) {
  return (
    <View accessibilityRole="adjustable" accessibilityLabel={`Điều chỉnh số lượng ${label}`} style={styles.control}>
      <Button variant="ghost" accessibilityLabel={`Giảm ${label}`} disabled={decrementDisabled} onPress={onDecrement} style={styles.iconButton}>−</Button>
      <AppText numeric weight="semibold" accessibilityLabel={`Số lượng ${label}`} style={styles.value}>{value}</AppText>
      <Button variant="ghost" accessibilityLabel={`Tăng ${label}`} disabled={incrementDisabled} onPress={onIncrement} style={styles.iconButton}>+</Button>
    </View>
  )
}

const styles = StyleSheet.create({
  control: {
    minHeight: 44,
    minWidth: layout.quantityControlMinWidth,
    flexDirection: "row",
    alignItems: "center",
    justifyContent: "space-between",
    gap: spacing.xxs,
    paddingHorizontal: spacing.xxs,
    borderWidth: 1,
    borderColor: colors.primary,
    borderRadius: radius.pill,
    backgroundColor: colors.card,
  },
  iconButton: {
    minHeight: layout.quantityControlButtonSize,
    minWidth: layout.quantityControlButtonSize,
    paddingHorizontal: spacing.xs,
    borderWidth: 0,
    borderRadius: radius.pill,
  },
  value: { minWidth: 28, textAlign: "center" },
})

export { QuantityControl }
