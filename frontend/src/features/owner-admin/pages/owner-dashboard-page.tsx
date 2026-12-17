import {
  ArrowRight,
  Building2,
  ChartNoAxesCombined,
  CircleAlert,
  KeyRound,
  LayoutDashboard,
  RefreshCw,
  Settings2,
  UsersRound,
} from "lucide-react"
import { useCallback, useEffect, useState } from "react"
import { messages } from "@after-four/contracts"
import { Link } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { readOwnerDashboard } from "@/features/owner-admin/owner-api"
import { operationalStatusLabel } from "@/lib/operational-status"
import { asRecord } from "@/lib/representation"

type Row = Record<string, unknown>

function rows(value: unknown) { return Array.isArray(value) ? value.map(asRecord) : [] }
function text(value: unknown) { return typeof value === "string" ? value : "—" }
function count(value: unknown) { return typeof value === "number" ? value : 0 }

function OwnerDashboardPage() {
  const [dashboard, setDashboard] = useState<Row | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [message, setMessage] = useState<string | null>(null)

  const load = useCallback(async (announce = false) => {
    setLoading(true)
    setError(null)
    setMessage(null)
    try {
      setDashboard(await readOwnerDashboard())
      if (announce) setMessage(messages.owner_dashboard.success.refreshed)
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.owner_dashboard.errors.load_failed)
    } finally {
      setLoading(false)
    }
  }, [])

  // Load the authenticated Owner's server-resolved Brand summary after route admission.
  // oxlint-disable-next-line react/set-state-in-effect
  useEffect(() => { void load() }, [load])

  const brand = asRecord(dashboard?.brand ?? {})
  const branches = asRecord(dashboard?.branches ?? {})
  const workforce = asRecord(dashboard?.workforce ?? {})
  const permissions = asRecord(dashboard?.permissions ?? {})
  const attention = count(branches.suspended) + count(permissions.unassigned_accounts)

  return <div className="min-h-svh bg-background">
    <header className="sticky top-0 z-20 border-b bg-background/95 backdrop-blur">
      <div className="mx-auto flex min-h-16 max-w-7xl items-center gap-3 px-4 sm:px-6">
        <span className="grid size-10 place-items-center rounded-xl bg-primary/10 text-primary"><LayoutDashboard className="size-5" /></span>
        <div className="min-w-0 flex-1"><p className="font-semibold">Tổng quan chủ sở hữu</p><p className="truncate text-xs text-muted-foreground">{text(brand.name)}</p></div>
        <Button variant="outline" disabled={loading} onClick={() => void load(true)}><RefreshCw className={loading ? "animate-spin" : ""} /><span className="hidden sm:inline">Làm mới</span></Button>
      </div>
    </header>

    <main className="mx-auto max-w-7xl space-y-6 p-4 sm:p-6 lg:p-8">
      {error && <Alert variant="destructive"><CircleAlert /><AlertTitle>{messages.common.errors.operation_failed_title}</AlertTitle><AlertDescription>{error}</AlertDescription></Alert>}
      {message && <Alert><AlertDescription>{message}</AlertDescription></Alert>}

      <section className="flex flex-col gap-4 rounded-2xl border bg-card p-5 sm:flex-row sm:items-end sm:justify-between sm:p-6">
        <div><p className="text-xs font-medium tracking-[0.16em] text-primary uppercase">QUẢN TRỊ THƯƠNG HIỆU</p><h1 className="mt-2 text-3xl font-semibold tracking-tight">{text(brand.name)}</h1><p className="mt-2 font-mono text-xs text-muted-foreground">{text(brand.id)}</p></div>
        <Badge variant={brand.status === "active" ? "default" : "secondary"} className="w-fit">{operationalStatusLabel(text(brand.status))}</Badge>
      </section>

      <section aria-label="Tổng quan thương hiệu" className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
        <Metric label="Chi nhánh" value={count(branches.total)} detail={`${count(branches.active)} đang hoạt động`} />
        <Metric label="Tài khoản quản lý" value={count(workforce.managers)} detail={`${count(workforce.active)} tài khoản đang hoạt động`} />
        <Metric label="Tài khoản nhân viên" value={count(workforce.staff)} detail={`${count(workforce.total)} tài khoản nhân sự`} />
        <Metric label="Cần chú ý" value={attention} detail="Chi nhánh tạm ngưng và tài khoản chưa phân công" attention={attention > 0} />
      </section>

      <section className="space-y-3">
        <div><h2 className="text-xl font-semibold">Khu vực quản lý</h2><p className="text-sm text-muted-foreground">Cấu hình, quản trị quyền truy cập và giám sát toàn thương hiệu là các quy trình riêng biệt.</p></div>
        <div className="grid gap-4 md:grid-cols-3">
          <AreaCard icon={Settings2} title="Quản trị thương hiệu" description="Tạo chi nhánh và tài khoản quản lý, nhân viên." href="/owner/administration" action="Mở trang quản trị" />
          <AreaCard icon={KeyRound} title="Quản trị quyền" description={`${count(permissions.profiles)} hồ sơ · ${count(permissions.assigned_memberships)} phân công đang hoạt động`} href="/owner/settings/permissions" action="Mở cài đặt quyền" />
          <AreaCard icon={ChartNoAxesCombined} title="Tăng trưởng và mức độ hoàn thiện" description="Xem so sánh chi nhánh, tổng số khách hàng/thân thiết, trạng thái tiếp nhận và tích hợp từ nguồn chính thức." href="/owner/growth" action="Mở trang tăng trưởng" badge="Đang giám sát" />
        </div>
      </section>

      <section className="space-y-3">
        <div className="flex items-end justify-between gap-3"><div><h2 className="text-xl font-semibold">Chi nhánh</h2><p className="text-sm text-muted-foreground">Chi nhánh trực thuộc thương hiệu; nhân sự chỉ vận hành khi có phân công được cấp quyền.</p></div><Button asChild variant="outline" size="sm"><Link to="/owner/administration">Quản lý <ArrowRight /></Link></Button></div>
        <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
          {rows(branches.items).map((branch) => <Card key={text(branch.id)}><CardHeader className="pb-3"><div className="flex items-start justify-between gap-3"><span className="grid size-9 place-items-center rounded-lg bg-muted"><Building2 className="size-4" /></span><Badge variant={branch.status === "active" ? "secondary" : "outline"}>{operationalStatusLabel(text(branch.status))}</Badge></div><CardTitle className="pt-2 text-base">{text(branch.name)}</CardTitle><CardDescription>{text(branch.timezone_name)}</CardDescription></CardHeader></Card>)}
          {!loading && rows(branches.items).length === 0 && <Card className="sm:col-span-2 xl:col-span-3"><CardContent className="flex items-center gap-3 py-6 text-sm text-muted-foreground"><Building2 className="size-5" />Thương hiệu này chưa có chi nhánh.</CardContent></Card>}
        </div>
      </section>

      <Alert><UsersRound /><AlertTitle>Phạm vi thực thi</AlertTitle><AlertDescription>Chủ sở hữu quản lý cấu trúc thương hiệu và ủy quyền. POS, tiền mặt, pha chế, đơn hàng, khách hàng và chốt ngày được thực hiện bằng tài khoản nhân sự đăng nhập riêng với Hồ sơ quyền rõ ràng tại chi nhánh.</AlertDescription></Alert>
    </main>
  </div>
}

function Metric({ label, value, detail, attention = false }: { label: string; value: number; detail: string; attention?: boolean }) {
  return <Card><CardHeader className="pb-2"><CardDescription>{label}</CardDescription><CardTitle className={attention ? "text-3xl text-destructive" : "text-3xl"}>{value}</CardTitle></CardHeader><CardContent><p className="text-xs text-muted-foreground">{detail}</p></CardContent></Card>
}

function AreaCard({ icon: Icon, title, description, href, action, badge }: { icon: typeof Building2; title: string; description: string; href: string; action: string; badge?: string }) {
  return <Card className="flex flex-col"><CardHeader><div className="flex items-start justify-between gap-3"><span className="grid size-10 place-items-center rounded-xl bg-primary/10 text-primary"><Icon className="size-5" /></span>{badge && <Badge variant="outline">{badge}</Badge>}</div><CardTitle className="pt-2 text-lg">{title}</CardTitle><CardDescription>{description}</CardDescription></CardHeader><CardContent className="mt-auto"><Button asChild variant="outline" className="w-full justify-between"><Link to={href}>{action}<ArrowRight /></Link></Button></CardContent></Card>
}

export { OwnerDashboardPage }
