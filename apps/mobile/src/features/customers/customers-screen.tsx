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
  const [searched, setSearched] = useState(false)
  const executeCommand = useCommandExecutor()

  const search = async () => {
    if (!branch || !query.trim()) return
    setLoading(true)
    setError(null)
    setSearched(true)
    try { setCustomers(await searchCustomers(branch.id, query.trim())) }
    catch (caught: unknown) { setError(caught instanceof Error ? caught.message : messages.customers.errors.customer_search_failed) }
    finally { setLoading(false) }
  }

  const register = async () => {
    if (!branch || !displayName.trim() || !phone.trim()) return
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
    <Screen subtitle="Hiển thị số điện thoại đã che; dữ liệu nhạy cảm do backend kiểm soát." title="Khách hàng">
      {error ? <StatusBanner tone="error">{error}</StatusBanner> : null}
      <Card>
        <AppText variant="section" weight="semibold">Tìm khách hàng</AppText>
        <FormField label="Tên hoặc số điện thoại" onChangeText={setQuery} onSubmitEditing={() => void search()} value={query} />
        <Button disabled={!query.trim()} loading={loading} onPress={() => void search()}>Tìm kiếm</Button>
      </Card>
      <Card>
        <AppText variant="section" weight="semibold">Đăng ký tại POS</AppText>
        <FormField label="Tên hiển thị" maxLength={120} onChangeText={setDisplayName} value={displayName} />
        <FormField label="Số điện thoại" inputMode="tel" maxLength={20} onChangeText={setPhone} value={phone} />
        <Button disabled={!hasCapability("pos.customers.register") || !displayName.trim() || !phone.trim()} loading={loading} onPress={() => void register()}>Đăng ký</Button>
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
              <StatusBadge>{customer.lifecycleStatus}</StatusBadge>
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
