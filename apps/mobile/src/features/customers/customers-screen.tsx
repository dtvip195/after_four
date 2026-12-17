import { useState } from "react"
import { View } from "react-native"
import { messages } from "@after-four/contracts"

import { AppText } from "@/components/ui/app-text"
import { Button } from "@/components/ui/button"
import { Card } from "@/components/ui/card"
import { EmptyState } from "@/components/ui/async-state"
import { FormField } from "@/components/ui/form-field"
import { Screen } from "@/components/ui/screen"
import { StatusBadge, StatusBanner } from "@/components/ui/status"
import { operationalStatusLabel } from "@/lib/operational-status"
import { useBranch } from "@/features/branch/branch-context"
import { registerCustomer, searchCustomers, type CustomerSummary } from "@/features/customers/customer-api"
import { useCommandExecutor } from "@/hooks/use-command-executor"
import { spacing } from "@/theme/tokens"

function CustomersScreen() {
  const { branch, hasCapability } = useBranch()
  const [query, setQuery] = useState("")
  const [customers, setCustomers] = useState<CustomerSummary[]>([])
  const [displayName, setDisplayName] = useState("")
  const [phone, setPhone] = useState("")
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [queryError, setQueryError] = useState<string | null>(null)
  const [displayNameError, setDisplayNameError] = useState<string | null>(null)
  const [phoneError, setPhoneError] = useState<string | null>(null)
  const [searched, setSearched] = useState(false)
  const executeCommand = useCommandExecutor()

  const search = async () => {
    if (!branch) return
    if (!query.trim()) {
      setQueryError(messages.validation.errors.required)
      return
    }
    setLoading(true)
    setError(null)
    setSearched(true)
    try { setCustomers(await searchCustomers(branch.id, query.trim())) }
    catch (caught: unknown) { setError(caught instanceof Error ? caught.message : messages.customers.errors.customer_search_failed) }
    finally { setLoading(false) }
  }

  const register = async () => {
    if (!branch) return
    const nextDisplayNameError = displayName.trim() ? null : messages.validation.errors.required
    const nextPhoneError = /^0\d{9}$/.test(phone.trim())
      ? null
      : phone.trim() ? messages.operations.errors.invalid_mobile_number : messages.validation.errors.required
    setDisplayNameError(nextDisplayNameError)
    setPhoneError(nextPhoneError)
    if (nextDisplayNameError || nextPhoneError) return
    setLoading(true)
    setError(null)
    try {
      const payload = { displayName: displayName.trim(), phone: phone.trim() }
      const customer = await executeCommand({
        interaction: "customer:register",
        operation: "customer.register",
        target: { kind: "customer_registration", branchId: branch.id },
        payload,
        dispatch: (command) => registerCustomer(branch.id, payload, command),
      })
      setCustomers((current) => [customer, ...current.filter((item) => item.id !== customer.id)])
      setDisplayName("")
      setPhone("")
      setSearched(true)
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.customers.errors.customer_registration_failed)
    } finally { setLoading(false) }
  }

  return (
    <Screen subtitle="Hiển thị số điện thoại đã che; dữ liệu nhạy cảm do máy chủ kiểm soát." title="Khách hàng">
      {error ? <StatusBanner tone="error">{error}</StatusBanner> : null}
      <Card>
        <AppText variant="section" weight="semibold">Tìm khách hàng</AppText>
        <FormField error={queryError} label="Tên hoặc số điện thoại" onChangeText={(value) => { setQuery(value); setQueryError(null) }} onSubmitEditing={() => void search()} value={query} />
        <Button loading={loading} onPress={() => void search()}>Tìm kiếm</Button>
      </Card>
      <Card>
        <AppText variant="section" weight="semibold">Đăng ký tại POS</AppText>
        <FormField error={displayNameError} label="Tên hiển thị" maxLength={120} onChangeText={(value) => { setDisplayName(value); setDisplayNameError(null) }} value={displayName} />
        <FormField error={phoneError} label="Số điện thoại" inputMode="tel" maxLength={20} onChangeText={(value) => { setPhone(value); setPhoneError(null) }} value={phone} />
        <Button disabled={!hasCapability("pos.customers.register")} loading={loading} onPress={() => void register()}>Đăng ký</Button>
      </Card>
      {searched && customers.length === 0 && !loading ? <EmptyState title="Không có kết quả" /> : null}
      <View style={{ gap: spacing.sm }}>
        {customers.map((customer) => (
          <Card key={customer.id}>
            <View style={{ flexDirection: "row", justifyContent: "space-between", gap: spacing.sm }}>
              <View style={{ flex: 1 }}>
                <AppText weight="semibold">{customer.displayName}</AppText>
                <AppText tone="muted">{customer.phoneMasked ?? "Không có số hiển thị"}</AppText>
              </View>
              <StatusBadge>{operationalStatusLabel(customer.lifecycleStatus)}</StatusBadge>
            </View>
          </Card>
        ))}
      </View>
      <AppText variant="meta" tone="muted">
        Loyalty redemption và liên kết vào đơn sẽ chỉ được mở khi luồng chọn khách hàng trong giỏ được kiểm thử end-to-end; ứng dụng không tự tính điểm.
      </AppText>
    </Screen>
  )
}

export { CustomersScreen }
