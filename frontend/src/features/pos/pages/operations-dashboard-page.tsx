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

  if (branchLoading) return <p role="status">Đang xác minh Chi nhánh…</p>
  if (branchError || !branch) return <OperationFeedback error={branchError ?? new Error("Không có chi nhánh được cấp quyền.")} />

  return <div className="space-y-6">
    <section className="overflow-hidden rounded-2xl bg-primary px-5 py-6 text-primary-foreground shadow-sm sm:px-7 sm:py-8">
      <div className="flex flex-col gap-5 lg:flex-row lg:items-end lg:justify-between">
        <div><p className="text-xs font-semibold tracking-[0.16em] text-primary-foreground/70 uppercase">Không gian vận hành</p><h1 className="mt-2 text-2xl font-semibold tracking-tight sm:text-3xl">Tổng quan ca vận hành</h1><p className="mt-2 max-w-2xl text-sm leading-6 text-primary-foreground/80">Theo dõi đơn hàng, pha chế và các điểm cần xử lý tại {branch.name}.</p></div>
        <Button variant="secondary" className="min-h-target self-start sm:self-auto" disabled={loading} aria-busy={loading} onClick={() => void reload()}><RefreshCw className={loading ? "animate-spin" : ""} />Làm mới</Button>
      </div>
    </section>
    <OperationFeedback error={error} />
    <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
      <Metric icon={ClipboardList} label="Đơn đã xác nhận trong trang đầu" value={orderCount} />
      <Metric icon={ChefHat} label="Phiếu đang thực hiện" value={ticketCount} />
    </div>
    <div className="grid gap-4 md:grid-cols-3">
      <ActionCard to="/pos" icon={ShoppingBag} title="Mở POS" description="Tạo bản nháp, thêm món, xác nhận và thu tiền." />
      <ActionCard to="/orders" icon={CircleDollarSign} title="Đơn hàng và Thanh toán" description="Kiểm tra quyết toán, bằng chứng, hoàn tiền và hoạt động." />
      <ActionCard to="/kitchen" icon={ChefHat} title="Pha chế" description="Thực hiện món và hoàn tất phiếu." />
      <ActionCard to="/service" icon={HandPlatter} title="Bàn giao & in" description="Sẵn sàng, khách nhận và bằng chứng lần in." />
      <ActionCard to="/availability" icon={PackageX} title="Tạm hết món" description="Tạm hết hàng nhanh theo Chi nhánh, là nguồn chính thức và có kiểm toán." />
      <ActionCard to="/cash" icon={WalletCards} title="Ca tiền mặt" description="Quản lý bàn giao ngăn kéo, kiểm đếm và chênh lệch." />
      <ActionCard to="/daily-closing" icon={CalendarCheck2} title="Chốt ngày" description="Đối soát nguồn, điều kiện chặn và các phiên bản bất biến." />
    </div>
  </div>
}

function Metric({ icon: Icon, label, value }: { icon: typeof ClipboardList; label: string; value: number | null }) { return <Card><CardHeader><Icon className="size-5 text-primary" /><CardDescription>{label}</CardDescription><CardTitle className="text-3xl">{value ?? "—"}</CardTitle></CardHeader></Card> }
function ActionCard({ to, icon: Icon, title, description }: { to: string; icon: typeof ClipboardList; title: string; description: string }) { return <Link to={to} className="rounded-xl outline-none focus-visible:ring-2 focus-visible:ring-ring"><Card className="h-full hover:bg-accent/40"><CardHeader><Icon className="size-5 text-primary" /><CardTitle>{title}</CardTitle><CardDescription>{description}</CardDescription></CardHeader><CardContent className="text-sm font-medium text-primary">Mở khu vực làm việc →</CardContent></Card></Link> }

export { OperationsDashboardPage }
