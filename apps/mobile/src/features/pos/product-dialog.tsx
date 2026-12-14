import { useMemo, useState } from "react"
import { Modal, Pressable, ScrollView, StyleSheet, View } from "react-native"

import { formatVnd } from "@after-four/contracts"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { FormField } from "@/components/ui/form-field"
import type { CommercialMenuItem } from "@/features/catalog/catalog-api"
import { colors, radius, spacing } from "@/theme/tokens"

type ProductDialogProps = {
  item: CommercialMenuItem | null
  busy: boolean
  onClose: () => void
  onAdd: (input: { selections: Record<string, string[]>; note: string | null }) => void
}

function ProductDialog({ item, busy, onClose, onAdd }: ProductDialogProps) {
  const [selections, setSelections] = useState<Record<string, string[]>>({})
  const [note, setNote] = useState("")

  const valid = useMemo(() => item?.modifierGroups.every((group) => {
    const count = selections[group.id]?.length ?? 0
    return count >= group.minimumSelections && count <= group.maximumSelections
  }) ?? false, [item, selections])

  if (!item) return null

  const toggle = (groupId: string, optionId: string, maximum: number) => {
    const current = selections[groupId] ?? []
    const active = current.includes(optionId)
    const next = active
      ? current.filter((id) => id !== optionId)
      : current.length < maximum ? [...current, optionId] : current
    setSelections((value) => ({ ...value, [groupId]: next }))
  }

  return (
    <Modal animationType="slide" onRequestClose={onClose} transparent visible>
      <View style={styles.overlay}>
        <Card style={styles.sheet}>
          <View style={styles.heading}>
            <View style={{ flex: 1 }}>
              <AppText variant="page" weight="bold">{item.product.name}</AppText>
              <AppText tone="muted">{item.variantName} · {item.category.name}</AppText>
            </View>
            <AppText variant="section" numeric weight="bold">
              {item.price ? formatVnd(item.price.amount) : "Chưa có giá"}
            </AppText>
          </View>
          <ScrollView contentContainerStyle={{ gap: spacing.md }} keyboardShouldPersistTaps="handled">
            {item.modifierGroups.map((group) => (
              <View key={group.id} style={{ gap: spacing.xs }}>
                <AppText weight="semibold">{group.name}</AppText>
                <AppText variant="meta" tone="muted">
                  Chọn {group.minimumSelections}–{group.maximumSelections}
                </AppText>
                <View style={styles.options}>
                  {group.options.map((option) => {
                    const active = selections[group.id]?.includes(option.id) ?? false
                    return (
                      <Pressable
                        accessibilityRole="checkbox"
                        accessibilityState={{ checked: active }}
                        key={option.id}
                        onPress={() => toggle(group.id, option.id, group.maximumSelections)}
                        style={[styles.option, active && styles.optionActive]}
                      >
                        <AppText weight={active ? "semibold" : "regular"}>{option.name}</AppText>
                      </Pressable>
                    )
                  })}
                </View>
              </View>
            ))}
            <FormField
              label="Ghi chú món"
              maxLength={500}
              multiline
              onChangeText={setNote}
              value={note}
            />
          </ScrollView>
          <View style={styles.actions}>
            <Button style={{ flex: 1 }} variant="outline" onPress={onClose}>Đóng</Button>
            <Button
              disabled={!valid || !item.sellable}
              loading={busy}
              onPress={() => onAdd({ selections, note: note.trim() || null })}
              style={{ flex: 2 }}
            >
              Xác minh và thêm
            </Button>
          </View>
        </Card>
      </View>
    </Modal>
  )
}

const styles = StyleSheet.create({
  overlay: {
    flex: 1,
    justifyContent: "flex-end",
    backgroundColor: colors.overlay,
  },
  sheet: {
    borderBottomLeftRadius: 0,
    borderBottomRightRadius: 0,
    borderTopLeftRadius: radius.overlay,
    borderTopRightRadius: radius.overlay,
    maxHeight: "88%",
    padding: spacing.lg,
  },
  heading: { flexDirection: "row", alignItems: "flex-start", gap: spacing.sm },
  options: { flexDirection: "row", flexWrap: "wrap", gap: spacing.xs },
  option: {
    minHeight: 44,
    justifyContent: "center",
    borderColor: colors.border,
    borderRadius: radius.control,
    borderWidth: 1,
    paddingHorizontal: spacing.sm,
  },
  optionActive: { backgroundColor: colors.accent, borderColor: colors.primary, borderWidth: 2 },
  actions: { flexDirection: "row", gap: spacing.sm },
})

export { ProductDialog }
