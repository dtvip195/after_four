import { useCallback, useEffect, useState } from "react"

import { formatVnd, messages } from "@after-four/contracts"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { ErrorState, LoadingState } from "@/components/ui/async-state"
import { FormField } from "@/components/ui/form-field"
import { Screen } from "@/components/ui/screen"
import { StatusBadge, StatusBanner } from "@/components/ui/status"
import { operationalStatusLabel } from "@/lib/operational-status"
import { useBranch } from "@/features/branch/branch-context"
import { countCashSession, openCashSession, readCashSession, type CashSession } from "@/features/cash/cash-api"
import { useCommandExecutor } from "@/hooks/use-command-executor"

function canonicalVnd(value: string) {
  const normalized = value.replaceAll(/[.,\s]/g, "")
  return /^(0|[1-9]\d*)$/.test(normalized) ? normalized : null
}

function formatSignedVnd(value: string) {
  return value.startsWith("-") ? `−${formatVnd(value.slice(1))}` : formatVnd(value)
}

function CashSessionScreen() {
  const { branch, hasCapability } = useBranch()
  const [session, setSession] = useState<CashSession | null>(null)
  const [amount, setAmount] = useState("")
  const [reason, setReason] = useState("")
  const [loading, setLoading] = useState(true)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [amountError, setAmountError] = useState<string | null>(null)
  const executeCommand = useCommandExecutor()

  const load = useCallback(async () => {
    if (!branch) return
    setLoading(true)
    setError(null)
    try { setSession(await readCashSession(branch.id)) }
    catch (caught: unknown) { setError(caught instanceof Error ? caught.message : messages.cashier.errors.session_load_failed) }
    finally { setLoading(false) }
  }, [branch])

  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  const submit = async () => {
    if (!branch) return
    const value = canonicalVnd(amount)
    if (!value) {
      setAmountError(amount ? messages.cashier.errors.amount_must_be_non_negative_integer : messages.validation.errors.required)
      return
    }
    const operation = session ? "cash.session.count" as const : "cash.session.open" as const
    const target = session
      ? { kind: "cash_session" as const, cashSessionId: session.id }
      : { kind: "branch" as const, branchId: branch.id }
    const payload = { amount: value, reason: reason.trim() || null, cashSessionId: session?.id ?? null }
    setBusy(true)
    setError(null)
    try {
      const next = await executeCommand({ interaction: "cash-session:submit", operation, target, payload, dispatch: (command) => session
        ? countCashSession(branch.id, value, reason.trim() || null, command)
        : openCashSession(branch.id, value, reason.trim() || null, command) })
      setSession(next)
      setAmount("")
      setReason("")
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.cashier.errors.session_update_failed)
    } finally { setBusy(false) }
  }

  return (
    <Screen onRefresh={() => void load()} refreshing={loading} subtitle="Không suy diễn chênh lệch hoặc chính sách đóng ca ở client." title="Ca tiền mặt">
      {loading && !session ? <LoadingState /> : null}
      {error ? <StatusBanner tone="error">{error}</StatusBanner> : null}
      {session ? (
        <Card>
          <AppText variant="section" weight="semibold">Ngày vận hành {session.operatingDay}</AppText>
          <StatusBadge>{operationalStatusLabel(session.status)}</StatusBadge>
          <AppText>Dự kiến: {formatVnd(session.expectedCash.amount)}</AppText>
          <AppText>Mở ca: {formatVnd(session.openingCounted.amount)}</AppText>
          {session.closingCounted ? <AppText>Đã đếm: {formatVnd(session.closingCounted.amount)}</AppText> : null}
          {session.variance ? <AppText tone={session.variance.amount === "0" ? "success" : "warning"}>Chênh lệch: {formatSignedVnd(session.variance.amount)}</AppText> : null}
        </Card>
      ) : null}
      {!loading ? (
        <Card>
          <AppText variant="section" weight="semibold">{session ? "Kiểm đếm" : "Mở ca"}</AppText>
          <FormField error={amountError} label="Số tiền VND" inputMode="numeric" onChangeText={(value) => { setAmount(value); setAmountError(null) }} value={amount} />
          <FormField label="Lý do (nếu có)" maxLength={500} onChangeText={setReason} value={reason} />
          <Button
            disabled={!hasCapability(session ? "pos.cash.sessions.count" : "pos.cash.sessions.open")}
            loading={busy}
            onPress={() => void submit()}
          >{session ? "Ghi nhận kiểm đếm" : "Mở ca"}</Button>
        </Card>
      ) : null}
      <StatusBanner>
        Đóng cưỡng bức, xử lý chênh lệch và chốt ngày chỉ khả dụng khi Hồ sơ quyền tại chi nhánh cấp đúng quyền hạn.
      </StatusBanner>
      {error && !session ? <ErrorState message={error} onRetry={() => void load()} /> : null}
    </Screen>
  )
}

export { CashSessionScreen, canonicalVnd }
