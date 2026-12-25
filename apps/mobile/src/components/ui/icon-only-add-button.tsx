import { StyleSheet } from "react-native"

import { Button } from "@/components/ui/button"
import { colors, layout, radius, spacing } from "@/theme/tokens"

type IconOnlyAddButtonProps = {
  label: string
  onPress: () => void
  disabled?: boolean
  testID?: string
}

function IconOnlyAddButton({ label, onPress, disabled = false, testID }: IconOnlyAddButtonProps) {
  return (
    <Button
      variant="outline"
      accessibilityLabel={label}
      disabled={disabled}
      onPress={onPress}
      testID={testID}
      style={styles.button}
    >
      +
    </Button>
  )
}

const styles = StyleSheet.create({
  button: {
    width: layout.iconOnlyAddButtonSize,
    height: layout.iconOnlyAddButtonSize,
    minWidth: layout.iconOnlyAddButtonSize,
    minHeight: layout.iconOnlyAddButtonSize,
    paddingHorizontal: spacing.xxs,
    paddingVertical: 0,
    borderColor: colors.primary,
    borderRadius: radius.pill,
  },
})

export { IconOnlyAddButton }
