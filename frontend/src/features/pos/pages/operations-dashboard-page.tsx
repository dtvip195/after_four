import { useCallback, useEffect, useState } from "react"
import { CalendarCheck2, ChefHat, CircleDollarSign, ClipboardList, HandPlatter, PackageX, RefreshCw, ShoppingBag, WalletCards } from "lucide-react"
import { Link } from "react-router"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { readOrders } from "@/features/pos/order-api"
import { readPreparationTickets } from "@/features/pos/preparation-api"

function OperationsDashboardPage() {
  const { branch, loading: branchLoading, error: branchError } = useBranchScope()
  const [orderCount, setOrderCount] = useState<number | null>(null)
  const [ticketCount, setTicketCount] = useState<number | null>(null)
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<unknown>(null)

  const reload = useCallback(async () => {
    if (!branch) return
    setLoading(true)
    setError(null)
    const [orders, tickets] = await Promise.allSettled([
      readOrders(branch.id, { status: "confirmed" }),
      readPreparationTickets(branch.id, { status: "in_progress" }),
    ])
    if (orders.status === "fulfilled") setOrderCount(orders.value.items.length)
    else setError(orders.reason)
    if (tickets.status === "fulfilled") setTicketCount(tickets.value.items.length)
    else setError((current: unknown) => current ?? tickets.reason)
    setLoading(false)
  }, [branch])

  useEffect(() => {
    queueMicrotask(() => { void reload() })
  }, [reload])

  if (branchLoading) return <p role="status">Đang xác minh Branch…</p>
  if (branchError || !branch) return <OperationFeedback error={branchError ?? new Error("Không có Branch được cấp quyền.")} />

  return <div className="space-y-6">
    <header className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between"><div><p className="text-meta font-bold tracking-label text-brand-clay">OPERATIONS · {branch.name}</p><h1 className="mt-1 text-page font-bold tracking-heading">Tổng quan ca vận hành</h1><p className="mt-1 text-sm text-muted-foreground">Ảnh chụp bounded từ read model hiện tại, không phải báo cáo realtime.</p></div><Button variant="outline" className="min-h-target self-start sm:self-auto" disabled={loading} aria-busy={loading} onClick={() => void reload()}><RefreshCw className={loading ? "animate-spin" : ""} />Làm mới</Button></header>
    <OperationFeedback error={error} />
    <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
      <Metric icon={ClipboardList} label="Đơn confirmed trong trang đầu" value={orderCount} />
      <Metric icon={ChefHat} label="Ticket đang thực hiện" value={ticketCount} />
    </div>
    <div className="grid gap-4 md:grid-cols-3">
      <ActionCard to="/pos" icon={ShoppingBag} title="Mở POS" description="Tạo draft, thêm món, xác nhận và thu tiền." />
      <ActionCard to="/orders" icon={CircleDollarSign} title="Orders & Payment" description="Kiểm tra settlement, evidence, refund và activity." />
      <ActionCard to="/kitchen" icon={ChefHat} title="Preparation" description="Thực hiện item và hoàn tất ticket." />
      <ActionCard to="/service" icon={HandPlatter} title="Bàn giao & in" description="Sẵn sàng, khách nhận và bằng chứng lần in." />
      <ActionCard to="/availability" icon={PackageX} title="Tạm hết món" description="Stockout Branch nhanh, authoritative và có audit." />
      <ActionCard to="/cash" icon={WalletCards} title="Cash Session" description="Quản lý drawer custody, count và variance." />
      <ActionCard to="/daily-closing" icon={CalendarCheck2} title="Daily Closing" description="Đối soát nguồn, blocker và immutable revisions." />
    </div>
  </div>
}

function Metric({ icon: Icon, label, value }: { icon: typeof ClipboardList; label: string; value: number | null }) { return <Card><CardHeader><Icon className="size-5 text-primary" /><CardDescription>{label}</CardDescription><CardTitle className="text-3xl">{value ?? "—"}</CardTitle></CardHeader></Card> }
function ActionCard({ to, icon: Icon, title, description }: { to: string; icon: typeof ClipboardList; title: string; description: string }) { return <Link to={to} className="rounded-xl outline-none focus-visible:ring-2 focus-visible:ring-ring"><Card className="h-full hover:bg-accent/40"><CardHeader><Icon className="size-5 text-primary" /><CardTitle>{title}</CardTitle><CardDescription>{description}</CardDescription></CardHeader><CardContent className="text-sm font-medium text-primary">Mở workspace →</CardContent></Card></Link> }

export { OperationsDashboardPage }
