import { useCallback, useEffect, useState } from "react"
import { View } from "react-native"

import { messages, type BranchAvailability } from "@after-four/contracts"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { EmptyState, ErrorState, LoadingState } from "@/components/ui/async-state"
import { FormField } from "@/components/ui/form-field"
import { Screen } from "@/components/ui/screen"
import { StatusBadge, StatusBanner } from "@/components/ui/status"
import { useBranch } from "@/features/branch/branch-context"
import { changeAvailability, readAvailability } from "@/features/operations/frontline-api"
import { useCommandExecutor } from "@/hooks/use-command-executor"
import { spacing } from "@/theme/tokens"

function AvailabilityScreen() {
  const { branch, hasCapability } = useBranch()
  const [items, setItems] = useState<BranchAvailability[]>([])
  const [selected, setSelected] = useState<BranchAvailability | null>(null)
  const [reason, setReason] = useState("")
  const [loading, setLoading] = useState(true)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const executeCommand = useCommandExecutor()

  const load = useCallback(async () => {
    if (!branch) return
    setLoading(true)
    setError(null)
    try { setItems(await readAvailability(branch.id)) }
    catch (caught: unknown) { setError(caught instanceof Error ? caught.message : messages.operations.errors.availability_load_failed) }
    finally { setLoading(false) }
  }, [branch])

  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  const submit = async () => {
    if (!branch || !selected) return
    const nextAvailable = !selected.available
    const payload = {
      variantId: selected.variantId,
      version: selected.version,
      available: nextAvailable,
      reason: reason.trim() || null,
      expectedRestoredAt: null,
    }
    setBusy(true)
    setError(null)
    try {
      const next = await executeCommand({
        interaction: `availability:${selected.variantId}`,
        operation: "catalog.availability.change",
        target: { kind: "variant", variantId: selected.variantId },
        payload,
        dispatch: (command) => changeAvailability(branch.id, selected, {
          available: nextAvailable,
          reason: reason.trim() || null,
          expectedRestoredAt: null,
        }, command),
      })
      setItems((current) => current.map((item) => item.variantId === next.variantId ? next : item))
      setSelected(null)
      setReason("")
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.operations.errors.availability_update_failed)
    } finally { setBusy(false) }
  }

  return (
    <Screen onRefresh={() => void load()} refreshing={loading} subtitle="Thay đổi chỉ ảnh hưởng chi nhánh hiện tại và được máy chủ xác minh phiên bản." title="Khả dụng món">
      {loading && items.length === 0 ? <LoadingState /> : null}
      {error ? <StatusBanner tone="error">{error}</StatusBanner> : null}
      {!loading && !error && items.length === 0 ? <EmptyState title="Không có biến thể" /> : null}
      {selected ? (
        <Card>
          <AppText variant="section" weight="semibold">{selected.productName} · {selected.variantName}</AppText>
          <AppText>Chuyển sang: {selected.available ? "Không khả dụng" : "Có thể bán"}</AppText>
          <FormField label="Lý do (nếu có)" maxLength={500} onChangeText={setReason} value={reason} />
          <View style={{ flexDirection: "row", gap: spacing.sm }}>
            <Button style={{ flex: 1 }} variant="outline" onPress={() => setSelected(null)}>Hủy</Button>
            <Button style={{ flex: 1 }} loading={busy} onPress={() => void submit()}>Xác nhận</Button>
          </View>
        </Card>
      ) : null}
      <View style={{ gap: spacing.sm }}>
        {items.map((item) => (
          <Card key={item.variantId}>
            <View style={{ flexDirection: "row", justifyContent: "space-between", gap: spacing.sm }}>
              <View style={{ flex: 1 }}>
                <AppText weight="semibold">{item.productName} · {item.variantName}</AppText>
                {item.reason ? <AppText tone="muted">{item.reason}</AppText> : null}
              </View>
              <StatusBadge tone={item.available ? "success" : "warning"}>{item.available ? "Có thể bán" : "Tạm hết"}</StatusBadge>
            </View>
            {hasCapability("pos.catalog.availability.manage") ? (
              <Button disabled={busy} variant="outline" onPress={() => setSelected(item)}>Thay đổi</Button>
            ) : null}
          </Card>
        ))}
      </View>
      {error && items.length === 0 ? <ErrorState message={error} onRetry={() => void load()} /> : null}
    </Screen>
  )
}

export { AvailabilityScreen }
