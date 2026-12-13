import { useEffect, useState } from "react"
import { Gift, Search, UserRoundCheck } from "lucide-react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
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

import type { CustomerProfile, CustomerSummary } from "@/features/customers/types/customer"
import type { OrderOperation } from "@/features/pos/types/operations"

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
    if (!query.trim()) return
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
    void runCommand(`loyalty-redeem:${order.id}`, `${order.id}:${order.version}:${requested}`, (idempotencyKey) =>
      redeemLoyaltyPoints(branchId, order.id, order.customerId!, requested, {
        idempotencyKey, version: order.version,
      }),
    ).then((result) => { onOrder(result.order); setProfile((current) => current && ({ ...current, loyalty: { ...current.loyalty, pointsBalance: result.pointsBalance } })) }).catch(() => undefined)
  }

  return <Card>
    <CardHeader><CardTitle className="flex items-center gap-2"><UserRoundCheck className="size-4" />Customer</CardTitle><CardDescription>Liên kết optional; không cản anonymous Order.</CardDescription></CardHeader>
    <CardContent className="space-y-3">
      <OperationFeedback error={readError} />
      <OperationFeedback error={commandError} unknownOutcome={unknownOutcome} />
      {order.customerId ? <>
        <div className="flex items-center justify-between gap-3 rounded-lg border p-3"><div><p className="font-medium">{profile?.displayName ?? "Đang tải Profile…"}</p><p className="text-xs text-muted-foreground">{profile?.phoneMasked} · {profile?.loyalty.pointsBalance ?? "—"} điểm</p></div><Badge>{profile?.lifecycleStatus ?? "linked"}</Badge></div>
        {order.status === "draft" && order.loyaltyRedemption.amount === "0" && <div className="space-y-2"><Label htmlFor="loyalty-points">Redeem điểm (tối thiểu 10)</Label><div className="flex gap-2"><Input id="loyalty-points" inputMode="numeric" min="10" step="1" type="number" value={points} onChange={(event) => setPoints(event.target.value)} /><Button className="min-h-target" disabled={!commandReady || busySlot !== null || Number(points) < 10 || Number(points) > (profile?.loyalty.pointsBalance ?? 0)} onClick={redeem}><Gift />Áp dụng</Button></div><p className="text-xs text-muted-foreground">1 điểm = 1.000 VND; Order luôn còn ít nhất 1.000 VND payable.</p></div>}
        {Number(order.loyaltyRedemption.amount) > 0 && <Alert><Gift /><AlertTitle>Đã áp dụng Loyalty</AlertTitle><AlertDescription>{formatVnd(order.loyaltyRedemption.amount)} từ {order.grossTotal.amount === order.total.amount ? "0" : "điểm"}; total payable {formatVnd(order.total.amount)}.</AlertDescription></Alert>}
      </> : <>
        <div className="flex gap-2"><Label htmlFor="pos-customer-search" className="sr-only">Tìm Customer bằng số điện thoại</Label><Input id="pos-customer-search" value={query} onChange={(event) => setQuery(event.target.value)} placeholder="Số điện thoại 10 chữ số" onKeyDown={(event) => { if (event.key === "Enter") void search() }} /><Button variant="outline" className="min-h-target" onClick={() => void search()} disabled={!query.trim()}><Search />Tìm</Button></div>
        {results.map((customer) => <button type="button" key={customer.id} disabled={!commandReady || busySlot !== null || order.status !== "draft"} className="flex min-h-target w-full items-center justify-between rounded-lg border p-3 text-left focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50" onClick={() => associate(customer)}><span><strong>{customer.displayName}</strong><span className="ml-2 font-mono text-xs text-muted-foreground">{customer.phoneMasked}</span></span><Badge variant="outline">Liên kết</Badge></button>)}
      </>}
    </CardContent>
  </Card>
}

export { CustomerOrderPanel }
