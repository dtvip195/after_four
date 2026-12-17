import { useEffect, useState } from "react"
import { Gift, Search, UserRoundCheck } from "lucide-react"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import {
  associateCustomerWithOrder,
  readCustomer,
  redeemLoyaltyPoints,
  searchCustomers,
} from "@/features/customers/customer-api"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { useCommandIntent } from "@/features/pos/hooks/use-command-intent"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import { useFormValidation } from "@/hooks/use-form-validation"

import type { CustomerProfile, CustomerSummary } from "@/features/customers/types/customer"
import type { OrderOperation } from "@/features/pos/types/operations"
import type { FieldErrors } from "@/components/ui/form-validation"

type CustomerOrderField = "query" | "points"
const fieldIds: Record<CustomerOrderField, string> = { query: "pos-customer-search", points: "loyalty-points" }
const phonePattern = /^0\d{9}$/

function CustomerOrderPanel({ branchId, order, commandReady, onOrder }: {
  branchId: string
  order: OrderOperation
  commandReady: boolean
  onOrder: (order: OrderOperation) => void
}) {
  const { busySlot, commandError, runCommand, unknownOutcome } = useCommandIntent()
  const [query, setQuery] = useState("")
  const [results, setResults] = useState<CustomerSummary[]>([])
  const [profile, setProfile] = useState<CustomerProfile | null>(null)
  const [points, setPoints] = useState("10")
  const [readError, setReadError] = useState<unknown>(null)
  const validation = useFormValidation<CustomerOrderField>()

  // Order identity changes invalidate the previously hydrated Customer snapshot.
  useEffect(() => {
    const controller = new AbortController()
    // Resetting a snapshot is intentional when its authoritative Order association changes.
    // oxlint-disable-next-line react/set-state-in-effect
    setProfile(null)
    if (order.customerId) void readCustomer(branchId, order.customerId, controller.signal)
      .then(setProfile)
      .catch((caught: unknown) => {
        if (!(caught instanceof DOMException && caught.name === "AbortError")) setReadError(caught)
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

  function associate(customer: CustomerSummary) {
    void runCommand(`customer-associate:${order.id}`, `${order.id}:${order.version}:${customer.id}`, (idempotencyKey) =>
      associateCustomerWithOrder(branchId, order.id, customer.id, {
        idempotencyKey, version: order.version,
      }),
    ).then((next) => { onOrder(next); setResults([]); setQuery("") }).catch(() => undefined)
  }

  function redeem() {
    if (!order.customerId) return
    const requested = Number(points)
    const errors: FieldErrors<CustomerOrderField> = {}
    if (!Number.isInteger(requested) || requested < 10 || requested > (profile?.loyalty.pointsBalance ?? 0)) errors.points = messages.customers.errors.loyalty_points_invalid
    if (!validation.applyFieldErrors(errors)) return
    void runCommand(`loyalty-redeem:${order.id}`, `${order.id}:${order.version}:${requested}`, (idempotencyKey) =>
      redeemLoyaltyPoints(branchId, order.id, order.customerId!, requested, {
        idempotencyKey, version: order.version,
      }),
    ).then((result) => { onOrder(result.order); setProfile((current) => current && ({ ...current, loyalty: { ...current.loyalty, pointsBalance: result.pointsBalance } })) }).catch(() => undefined)
  }

  return <Card>
    <CardHeader><CardTitle className="flex items-center gap-2"><UserRoundCheck className="size-4" />Khách hàng</CardTitle><CardDescription>Liên kết là tùy chọn; không cản trở đơn hàng không định danh.</CardDescription></CardHeader>
    <CardContent className="space-y-3">
      <OperationFeedback error={readError} />
      <OperationFeedback error={commandError} unknownOutcome={unknownOutcome} />
      {Object.keys(validation.fieldErrors).length > 0 && <FormValidationSummary errors={validation.fieldErrors} fieldIds={fieldIds} />}
      {order.customerId ? <>
        <div className="flex items-center justify-between gap-3 rounded-lg border p-3"><div><p className="font-medium">{profile?.displayName ?? "Đang tải hồ sơ…"}</p><p className="text-xs text-muted-foreground">{profile?.phoneMasked} · {profile?.loyalty.pointsBalance ?? "—"} điểm</p></div><Badge>{profile?.lifecycleStatus === "active" ? "Đang hoạt động" : "Đã liên kết"}</Badge></div>
        {order.status === "draft" && order.loyaltyRedemption.amount === "0" && <div className="space-y-2"><Label htmlFor={fieldIds.points}>Đổi điểm (tối thiểu 10)</Label><div className="flex gap-2"><div className="flex-1"><Input id={fieldIds.points} inputMode="numeric" min="10" step="1" type="number" value={points} onChange={(event) => { setPoints(event.target.value); validation.clearFieldError("points") }} aria-invalid={Boolean(validation.fieldErrors.points)} aria-describedby={validation.fieldErrors.points ? `${fieldIds.points}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.points}-error`} error={validation.fieldErrors.points} /></div><Button className="min-h-target" disabled={!commandReady || busySlot !== null} onClick={redeem}><Gift />Áp dụng</Button></div><p className="text-xs text-muted-foreground">1 điểm = 1.000 VND; đơn hàng luôn còn ít nhất 1.000 VND cần thanh toán.</p></div>}
        {Number(order.loyaltyRedemption.amount) > 0 && <Alert><Gift /><AlertTitle>Đã áp dụng điểm thân thiết</AlertTitle><AlertDescription>Đã giảm {formatVnd(order.loyaltyRedemption.amount)}; tổng cần thanh toán {formatVnd(order.total.amount)}.</AlertDescription></Alert>}
      </> : <>
        <div className="flex gap-2"><Label htmlFor={fieldIds.query} className="sr-only">Tìm khách hàng bằng số điện thoại</Label><div className="flex-1"><Input id={fieldIds.query} value={query} onChange={(event) => { setQuery(event.target.value); validation.clearFieldError("query") }} placeholder="Số điện thoại 10 chữ số" onKeyDown={(event) => { if (event.key === "Enter") void search() }} aria-invalid={Boolean(validation.fieldErrors.query)} aria-describedby={validation.fieldErrors.query ? `${fieldIds.query}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.query}-error`} error={validation.fieldErrors.query} /></div><Button variant="outline" className="min-h-target" onClick={() => void search()}><Search />Tìm</Button></div>
        {results.map((customer) => <button type="button" key={customer.id} disabled={!commandReady || busySlot !== null || order.status !== "draft"} className="flex min-h-target w-full items-center justify-between rounded-lg border p-3 text-left focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50" onClick={() => associate(customer)}><span><strong>{customer.displayName}</strong><span className="ml-2 font-mono text-xs text-muted-foreground">{customer.phoneMasked}</span></span><Badge variant="outline">Liên kết</Badge></button>)}
      </>}
    </CardContent>
  </Card>
}

export { CustomerOrderPanel }
