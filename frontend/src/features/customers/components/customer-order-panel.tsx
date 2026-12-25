import { useEffect, useId, useState } from "react"
import { Gift, Plus, Search } from "lucide-react"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/components/ui/dialog"
import {
  associateCustomerWithOrder,
  readCustomer,
  registerCustomer,
  redeemLoyaltyPoints,
  searchCustomers,
} from "@/features/customers/customer-api"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import { useFormValidation } from "@/hooks/use-form-validation"
import { ApiError } from "@/lib/api-client"

import type { CustomerProfile, CustomerSummary } from "@/features/customers/types/customer"
import type { OrderMutationRunner } from "@/features/pos/hooks/use-pos-order-commands"
import type { OrderOperation } from "@/features/pos/types/operations"
import type { FieldErrors } from "@/components/ui/form-validation"

type CustomerOrderField = "query" | "points"
const phonePattern = /^0\d{9}$/

function CustomerOrderPanel({ branchId, order, commandReady, active, runOrderMutation }: {
  branchId: string
  order: OrderOperation
  commandReady: boolean
  active: boolean
  runOrderMutation: OrderMutationRunner
}) {
  const fieldPrefix = useId()
  const fieldIds = { query: `${fieldPrefix}-search`, points: `${fieldPrefix}-points` }
  const [query, setQuery] = useState("")
  const [results, setResults] = useState<CustomerSummary[]>([])
  const [profile, setProfile] = useState<CustomerProfile | null>(null)
  const [points, setPoints] = useState("10")
  const [readError, setReadError] = useState<unknown>(null)
  const [createOpen, setCreateOpen] = useState(false)
  const [newName, setNewName] = useState("")
  const [newPhone, setNewPhone] = useState("")
  const [newEmail, setNewEmail] = useState("")
  const [createError, setCreateError] = useState<string | null>(null)
  const [createdCustomer, setCreatedCustomer] = useState<CustomerSummary | null>(null)
  const validation = useFormValidation<CustomerOrderField>()

  // Order identity changes invalidate the previously hydrated Customer snapshot.
  useEffect(() => {
    const controller = new AbortController()
    // Resetting a snapshot is intentional when its authoritative Order association changes.
    // oxlint-disable-next-line react/set-state-in-effect
    setProfile(null)
    if (order.customerId) void readCustomer(branchId, order.customerId, controller.signal)
      .then((next) => { if (!controller.signal.aborted) setProfile(next) })
      .catch((caught: unknown) => {
        if (!controller.signal.aborted) setReadError(caught)
      })
    return () => controller.abort()
  }, [branchId, order.customerId])

  async function search() {
    const errors: FieldErrors<CustomerOrderField> = {}
    if (!query.trim()) errors.query = messages.customers.errors.customer_search_required
    else if (!phonePattern.test(query.trim())) errors.query = messages.customers.errors.customer_search_invalid
    if (!validation.applyFieldErrors(errors)) return
    setReadError(null)
    try { setResults(await searchCustomers(branchId, query.trim())) } catch (caught: unknown) { setReadError(caught) }
  }

  function linkCustomer(customerId: string) {
    return runOrderMutation({
      slot: "customer-associate",
      orderId: order.id,
      fingerprint: (latest) => `${latest?.version}:${customerId}`,
      commandLabel: "Liên kết khách hàng",
      resourceReference: order.orderNumber,
      operation: ({ branchId, order: latest, idempotencyKey }) =>
        associateCustomerWithOrder(branchId, order.id, customerId, { idempotencyKey, version: latest!.version }),
      orderFromResult: (result) => result,
    })
  }

  function associate(customer: CustomerSummary) {
    void linkCustomer(customer.id).then(() => { setResults([]); setQuery("") }).catch(() => undefined)
  }

  async function createAndAssociate() {
    if (!newName.trim() || !phonePattern.test(newPhone.trim())) {
      setCreateError("Hãy nhập tên khách hàng và số điện thoại hợp lệ gồm 10 chữ số.")
      return
    }
    setCreateError(null)
    let customer = createdCustomer
    try {
      const profile = { displayName: newName.trim(), phone: newPhone.trim(), email: newEmail.trim() || undefined }
      customer ??= await runOrderMutation({
        slot: "customer-register",
        orderId: order.id,
        fingerprint: JSON.stringify(profile),
        commandLabel: "Tạo khách hàng",
        resourceReference: order.orderNumber,
        reconciliation: { operation: "customer.register", target: { kind: "customer_registration", branch_id: branchId } },
        operation: ({ branchId, idempotencyKey }) => registerCustomer(branchId, profile, { idempotencyKey }),
      })
      setCreatedCustomer(customer)
      await linkCustomer(customer.id)
      setCreateOpen(false)
      setCreatedCustomer(null)
      setNewName("")
      setNewPhone("")
      setNewEmail("")
    } catch (error: unknown) {
      setCreateError(customer ? "Đã tạo khách hàng nhưng chưa thể liên kết đơn. Hãy kiểm tra trạng thái thao tác trước khi tiếp tục." : error instanceof ApiError ? error.message : "Chưa thể xác nhận tạo khách hàng. Hãy kiểm tra trạng thái thao tác trước khi tiếp tục.")
    }
  }

  function redeem() {
    const customerId = order.customerId
    if (!customerId) return
    const requested = Number(points)
    const errors: FieldErrors<CustomerOrderField> = {}
    if (!Number.isInteger(requested) || requested < 10 || requested > (profile?.loyalty.pointsBalance ?? 0)) errors.points = messages.customers.errors.loyalty_points_invalid
    if (!validation.applyFieldErrors(errors)) return
    void runOrderMutation({
      slot: "loyalty-redeem",
      orderId: order.id,
      fingerprint: (latest) => `${latest?.version}:${requested}`,
      commandLabel: "Đổi điểm khách hàng",
      resourceReference: order.orderNumber,
      operation: ({ branchId, order: latest, idempotencyKey }) =>
        redeemLoyaltyPoints(branchId, order.id, customerId, requested, { idempotencyKey, version: latest!.version }),
      orderFromResult: (result) => result.order,
    }).then((result) => setProfile((current) => current && ({ ...current, loyalty: { ...current.loyalty, pointsBalance: result.pointsBalance } }))).catch(() => undefined)
  }

  return <div className="min-w-0 flex-1 space-y-2">
      <OperationFeedback error={readError} />
      {Object.keys(validation.fieldErrors).length > 0 && <FormValidationSummary errors={validation.fieldErrors} fieldIds={fieldIds} />}
      {order.customerId ? <>
        <div className="flex items-center justify-between gap-2 rounded-lg border p-2"><div className="min-w-0"><p className="truncate text-[13px] font-medium">{profile?.displayName ?? "Đang tải hồ sơ…"}</p><p className="truncate text-xs text-muted-foreground">{profile?.phone ?? profile?.phoneMasked} · {profile?.loyalty.pointsBalance ?? "—"} điểm</p></div></div>
        {order.status === "draft" && order.loyaltyRedemption.amount === "0" && <div className="space-y-1.5"><Label htmlFor={fieldIds.points}>Đổi điểm (tối thiểu 10)</Label><div className="flex gap-1.5"><div className="min-w-0 flex-1"><Input className="h-8" id={fieldIds.points} inputMode="numeric" min="10" step="1" type="number" value={points} onChange={(event) => { setPoints(event.target.value); validation.clearFieldError("points") }} aria-invalid={Boolean(validation.fieldErrors.points)} aria-describedby={validation.fieldErrors.points ? `${fieldIds.points}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.points}-error`} error={validation.fieldErrors.points} /></div><Button size="sm" className="min-h-8" disabled={!commandReady} onClick={redeem}><Gift />Áp dụng</Button></div><p className="text-xs text-muted-foreground">1 điểm = 1.000 VND; đơn hàng luôn còn ít nhất 1.000 VND cần thanh toán.</p></div>}
        {Number(order.loyaltyRedemption.amount) > 0 && <Alert><Gift /><AlertTitle>Đã áp dụng điểm thân thiết</AlertTitle><AlertDescription>Đã giảm {formatVnd(order.loyaltyRedemption.amount)}; tổng cần thanh toán {formatVnd(order.total.amount)}.</AlertDescription></Alert>}
      </> : <>
          <div className="min-w-0 flex-1">
          <div role="group" aria-label="Tìm hoặc thêm khách hàng" className="flex min-h-target min-w-0 items-stretch">
          <Label htmlFor={fieldIds.query} className="sr-only">Tìm khách hàng theo số điện thoại</Label>
          <div className="flex min-w-0 flex-1 items-center rounded-[var(--radius-control)] border border-[var(--border-subtle)] bg-[var(--bg-surface)] focus-within:border-[var(--border-strong)] focus-within:ring-2 focus-within:ring-[var(--focus-ring)]/30">
            <Button type="button" variant="ghost" size="icon-sm" className="size-9 shrink-0 rounded-l-[var(--radius-control)] rounded-r-none text-muted-foreground hover:bg-[var(--brand-soft)] hover:text-[var(--brand-hover)]" aria-label="Tìm khách hàng" title="Tìm khách hàng" disabled={!commandReady || order.status !== "draft"} onClick={() => void search()}><Search aria-hidden="true" className="size-4" /></Button>
            <Input className="h-9 min-h-0 min-w-0 flex-1 border-0 bg-transparent px-2 shadow-none focus-visible:ring-0" type="tel" id={fieldIds.query} value={query} onChange={(event) => { setQuery(event.target.value); validation.clearFieldError("query") }} placeholder="Tìm khách hàng theo số điện thoại" onKeyDown={(event) => { if (event.key === "Enter") void search() }} aria-invalid={Boolean(validation.fieldErrors.query)} aria-describedby={validation.fieldErrors.query ? `${fieldIds.query}-error` : undefined} />
            <Button type="button" variant="ghost" size="icon-sm" className="size-9 shrink-0 rounded-l-none rounded-r-[var(--radius-control)] border-l border-[var(--border-subtle)] text-foreground hover:bg-[var(--brand-soft)] hover:text-[var(--brand-hover)]" aria-label="Thêm khách hàng" title="Thêm khách hàng" disabled={!commandReady || order.status !== "draft"} onClick={() => setCreateOpen(true)}><Plus aria-hidden="true" className="size-4" /></Button>
          </div>
          <FieldErrorMessage id={`${fieldIds.query}-error`} error={validation.fieldErrors.query} />
        </div>
        </div>
        <Dialog open={createOpen && active} onOpenChange={setCreateOpen}><DialogContent className="max-h-[calc(100svh-2rem)] overflow-y-auto"><DialogHeader><DialogTitle>Thêm khách hàng</DialogTitle><DialogDescription>Nhập thông tin để tạo và liên kết khách hàng với đơn hiện tại.</DialogDescription></DialogHeader><div className="space-y-4">{createError && <Alert variant="destructive" role="alert"><AlertDescription>{createError}</AlertDescription></Alert>}<div className="space-y-2"><Label htmlFor={`${fieldPrefix}-new-name`}>Tên khách hàng</Label><Input id={`${fieldPrefix}-new-name`} required value={newName} disabled={Boolean(createdCustomer)} onChange={(event) => { setNewName(event.target.value); setCreateError(null) }} /></div><div className="space-y-2"><Label htmlFor={`${fieldPrefix}-new-phone`}>Số điện thoại</Label><Input id={`${fieldPrefix}-new-phone`} type="tel" required value={newPhone} disabled={Boolean(createdCustomer)} onChange={(event) => { setNewPhone(event.target.value); setCreateError(null) }} /></div><div className="space-y-2"><Label htmlFor={`${fieldPrefix}-new-email`}>Email (không bắt buộc)</Label><Input id={`${fieldPrefix}-new-email`} type="email" value={newEmail} disabled={Boolean(createdCustomer)} onChange={(event) => { setNewEmail(event.target.value); setCreateError(null) }} /></div><Button className="w-full" disabled={!commandReady} onClick={() => void createAndAssociate()}>Lưu và liên kết</Button></div></DialogContent></Dialog>
        {results.map((customer) => <button type="button" key={customer.id} disabled={!commandReady || order.status !== "draft"} className="flex min-h-target w-full min-w-0 items-center justify-between gap-2 rounded-lg border p-2 text-left focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50" onClick={() => associate(customer)}><span className="min-w-0 truncate"><strong>{customer.displayName}</strong><span className="ml-2 font-mono text-xs text-muted-foreground">{customer.phone ?? customer.phoneMasked}</span></span><Badge variant="outline">Liên kết</Badge></button>)}
      </>}
  </div>
}

export { CustomerOrderPanel }
