import {
  ArrowRight,
  Banknote,
  Building2,
  ChartNoAxesCombined,
  CheckCircle2,
  CircleAlert,
  Clock3,
  FileCheck2,
  KeyRound,
  PackageX,
  ShoppingBag,
  UsersRound,
} from "lucide-react"
import { Link } from "react-router"

import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Progress } from "@/components/ui/progress"
import { operationalStatusLabel } from "@/lib/operational-status"
import { timezoneLabel } from "@/features/owner-admin/lib/owner-dashboard-model"

import type { LucideIcon } from "lucide-react"
import type { OwnerDashboardData } from "@/features/owner-admin/types/owner-dashboard"

function formatCount(value: number) {
  return new Intl.NumberFormat("vi-VN").format(value)
}

function OwnerDashboardKpis({ data }: { data: OwnerDashboardData }) {
  const attention = data.branches.suspended + data.permissions.unassignedAccounts
  return (
    <section aria-labelledby="kpi-heading">
      <div className="mb-3 flex items-end justify-between gap-4">
        <div>
          <h2 id="kpi-heading" className="text-section font-semibold tracking-heading">Tổng quan nhanh</h2>
          <p className="mt-1 text-sm text-muted-foreground">Các chỉ số quản trị trong phạm vi thương hiệu hiện tại.</p>
        </div>
        <span className="hidden text-xs text-muted-foreground sm:inline">Dữ liệu theo thời điểm tải trang</span>
      </div>
      <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
        <MetricCard icon={Building2} label="Chi nhánh" value={formatCount(data.branches.total)} detail={`${formatCount(data.branches.active)} đang hoạt động`} tone="primary" />
        <MetricCard icon={UsersRound} label="Nhân sự hoạt động" value={formatCount(data.workforce.active)} detail={`${formatCount(data.workforce.total)} tài khoản trong thương hiệu`} tone="secondary" />
        <MetricCard icon={FileCheck2} label="Hồ sơ quyền" value={formatCount(data.permissions.profiles)} detail={`${formatCount(data.permissions.publishedProfiles)} hồ sơ đã phát hành`} tone="information" />
        <MetricCard icon={CircleAlert} label="Cần xử lý" value={formatCount(attention)} detail="Chi nhánh tạm ngưng hoặc tài khoản chưa phân công" tone={attention > 0 ? "warning" : "success"} attention={attention > 0} />
      </div>
    </section>
  )
}

function MetricCard({
  icon: Icon,
  label,
  value,
  detail,
  tone,
  attention = false,
}: {
  icon: LucideIcon
  label: string
  value: string
  detail: string
  tone: "primary" | "secondary" | "information" | "warning" | "success"
  attention?: boolean
}) {
  const toneClasses = {
    primary: "text-primary",
    secondary: "text-secondary-foreground",
    information: "text-information-foreground",
    warning: "text-warning-foreground",
    success: "text-success-foreground",
  }

  return (
    <Card className="min-h-36 justify-between">
      <CardHeader className="flex-row items-start justify-between gap-3 pb-1">
        <CardDescription className="font-medium">{label}</CardDescription>
        <Icon aria-hidden="true" className={`size-4 shrink-0 ${toneClasses[tone]}`} />
      </CardHeader>
      <CardContent>
        <p className={attention ? "numeric-data text-3xl font-semibold tracking-tight text-warning-foreground" : "numeric-data text-3xl font-semibold tracking-tight"}>{value}</p>
        <p className="mt-1 line-clamp-2 text-xs leading-5 text-muted-foreground">{detail}</p>
      </CardContent>
    </Card>
  )
}

function OwnerDashboardSummary({ data }: { data: OwnerDashboardData }) {
  const branchTotal = data.branches.total || 1
  const workforceTotal = data.workforce.total || 1
  const assignedAccounts = Math.max(data.workforce.total - data.permissions.unassignedAccounts, 0)
  const assignedPercentage = Math.min((assignedAccounts / workforceTotal) * 100, 100)

  return (
    <section className="grid gap-4 xl:grid-cols-[1.05fr_0.95fr]" aria-label="Tổng quan năng lực vận hành">
      <Card>
        <CardHeader className="border-b border-[var(--border-strong)] pb-4">
          <CardTitle className="flex items-center gap-2 text-base"><Building2 aria-hidden="true" className="size-4 text-primary" />Cơ cấu chi nhánh</CardTitle>
          <CardDescription>Trạng thái các chi nhánh thuộc thương hiệu.</CardDescription>
        </CardHeader>
        <CardContent className="space-y-5 pt-5">
          <SummaryBar label="Đang hoạt động" value={data.branches.active} total={data.branches.total} percentage={(data.branches.active / branchTotal) * 100} tone="bg-primary" />
          <SummaryBar label="Tạm ngưng" value={data.branches.suspended} total={data.branches.total} percentage={(data.branches.suspended / branchTotal) * 100} tone="bg-warning-foreground" />
          <SummaryBar label="Đã đóng" value={data.branches.closed} total={data.branches.total} percentage={(data.branches.closed / branchTotal) * 100} tone="bg-muted-foreground" />
          {data.branches.total === 0 && <InlineEmptyState text="Chưa có chi nhánh để hiển thị trạng thái." href="/owner/branches" action="Tạo chi nhánh" />}
        </CardContent>
      </Card>

      <Card>
        <CardHeader className="border-b border-[var(--border-strong)] pb-4">
          <CardTitle className="flex items-center gap-2 text-base"><KeyRound aria-hidden="true" className="size-4 text-primary" />Nhân sự và quyền truy cập</CardTitle>
          <CardDescription>Tiến độ phân công quyền cho tài khoản trong thương hiệu.</CardDescription>
        </CardHeader>
        <CardContent className="space-y-5 pt-5">
          <div>
            <div className="flex items-center justify-between gap-3 text-sm">
              <span className="font-medium">Tài khoản đã phân công</span>
              <span className="numeric-data text-muted-foreground">{formatCount(assignedAccounts)}/{formatCount(data.workforce.total)}</span>
            </div>
            <Progress aria-label="Tỷ lệ tài khoản đã được phân công quyền" value={assignedPercentage} className="mt-3 h-2" />
            <p className="mt-2 text-xs text-muted-foreground">{data.permissions.unassignedAccounts > 0 ? `${formatCount(data.permissions.unassignedAccounts)} tài khoản chưa có phân công đang hoạt động.` : "Tất cả tài khoản hiện đã có phân công đang hoạt động."}</p>
          </div>
          <div className="grid grid-cols-2 gap-3">
            <MiniStat label="Quản lý" value={data.workforce.managers} />
            <MiniStat label="Nhân viên" value={data.workforce.staff} />
            <MiniStat label="Phân công" value={data.permissions.assignedMemberships} />
            <MiniStat label="Chưa hoạt động" value={data.workforce.inactive} />
          </div>
        </CardContent>
      </Card>
    </section>
  )
}

function SummaryBar({ label, value, total, percentage, tone }: { label: string; value: number; total: number; percentage: number; tone: string }) {
  return (
    <div>
      <div className="flex items-center justify-between gap-3 text-sm">
        <span className="font-medium">{label}</span>
        <span className="numeric-data text-muted-foreground">{formatCount(value)} / {formatCount(total)}</span>
      </div>
      <div className="mt-3 h-2 overflow-hidden rounded-full bg-muted" role="progressbar" aria-label={`${label}: ${formatCount(value)} trên ${formatCount(total)}`} aria-valuemin={0} aria-valuemax={total} aria-valuenow={value}>
        <div className={`h-full rounded-full transition-[width] duration-500 ${tone}`} style={{ width: `${Math.min(Math.max(percentage, 0), 100)}%` }} />
      </div>
    </div>
  )
}

function MiniStat({ label, value }: { label: string; value: number }) {
  return <div className="rounded-xl bg-muted/60 px-3 py-3"><p className="numeric-data text-xl font-semibold">{formatCount(value)}</p><p className="mt-1 text-xs text-muted-foreground">{label}</p></div>
}

function OwnerDashboardBusinessData() {
  return (
    <section aria-labelledby="sales-kpi-heading" className="space-y-4">
      <div className="flex flex-col gap-1 sm:flex-row sm:items-end sm:justify-between">
        <div>
          <h2 id="sales-kpi-heading" className="text-section font-semibold tracking-heading">Hiệu quả bán hàng</h2>
          <p className="mt-1 text-sm text-muted-foreground">Khung theo dõi sẵn sàng nhận dữ liệu từ POS và tồn kho.</p>
        </div>
        <Badge variant="outline" className="w-fit">Đang chờ dữ liệu POS</Badge>
      </div>
      <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
        <SalesMetricCard icon={Banknote} label="Doanh thu" value="—" detail="Chưa có dữ liệu trong kỳ" money />
        <SalesMetricCard icon={ShoppingBag} label="Số đơn" value="—" detail="Chưa có dữ liệu trong kỳ" />
        <SalesMetricCard icon={ChartNoAxesCombined} label="Giá trị đơn trung bình" value="—" detail="Tự động tính khi có đơn" money />
        <SalesMetricCard icon={PackageX} label="Cảnh báo tồn kho" value="—" detail="Chưa có dữ liệu tồn kho" />
      </div>
      <Card className="overflow-hidden">
        <CardHeader className="border-b border-[var(--border-strong)] pb-4">
          <div className="flex items-start justify-between gap-4">
            <div>
              <CardTitle className="flex items-center gap-2 text-base"><Clock3 aria-hidden="true" className="size-4 text-primary" />Doanh thu theo khung giờ</CardTitle>
              <CardDescription className="mt-1">Biểu đồ sẽ hiển thị khi read model doanh thu được kết nối.</CardDescription>
            </div>
            <span aria-hidden="true" className="hidden h-2 w-16 rounded-full bg-[var(--brand-soft)] sm:block" />
          </div>
        </CardHeader>
        <CardContent className="pt-5">
          <div className="grid min-h-56 place-items-center rounded-xl border border-dashed border-[var(--border-subtle)] bg-[var(--bg-canvas)] px-6 text-center">
            <div>
              <ChartNoAxesCombined aria-hidden="true" className="mx-auto size-8 text-[var(--brand-primary)]/60" />
              <p className="mt-3 font-medium text-[var(--text-primary)]">Chưa có dữ liệu biểu đồ</p>
              <p className="mt-1 max-w-md text-sm leading-6 text-muted-foreground">Không tạo số liệu giả. Khi API cung cấp doanh thu theo giờ, biểu đồ xanh nước biển sẽ hiển thị tại đây.</p>
            </div>
          </div>
        </CardContent>
      </Card>
    </section>
  )
}

function SalesMetricCard({ icon: Icon, label, value, detail, money = false }: { icon: LucideIcon; label: string; value: string; detail: string; money?: boolean }) {
  return <Card className="min-h-32 justify-between">
    <CardHeader className="flex-row items-start justify-between gap-3 pb-1">
      <CardDescription className="font-medium">{label}</CardDescription>
      <Icon aria-hidden="true" className="size-4 shrink-0 text-[var(--brand-primary)]" />
    </CardHeader>
    <CardContent>
      <p className={`text-2xl font-semibold tracking-tight ${money ? "money-num" : "numeric-data"}`}>{value}</p>
      <p className="mt-1 text-xs leading-5 text-muted-foreground">{detail}</p>
    </CardContent>
  </Card>
}

function OwnerDashboardBranches({ data }: { data: OwnerDashboardData }) {
  return (
    <Card>
      <CardHeader className="border-b border-[var(--border-strong)] pb-4">
        <div className="flex items-start justify-between gap-4">
          <div>
          <CardTitle className="flex items-center gap-2 text-base"><Building2 aria-hidden="true" className="size-4 text-primary" />Chi nhánh trong thương hiệu</CardTitle>
            <CardDescription className="mt-1">Các điểm bán thuộc phạm vi quản trị của chủ sở hữu.</CardDescription>
          </div>
          <Button asChild variant="outline" size="sm" className="hidden sm:inline-flex">
            <Link to="/owner/branches">Quản lý <ArrowRight aria-hidden="true" /></Link>
          </Button>
        </div>
      </CardHeader>
      <CardContent className="p-0">
        {data.branches.items.length > 0 ? (
          <div className="divide-y divide-border/70">
            {data.branches.items.map((branch) => (
              <div key={branch.id} className="flex items-center gap-3 px-5 py-4 sm:px-6">
                <Building2 aria-hidden="true" className="size-4 shrink-0 text-muted-foreground" />
                <div className="min-w-0 flex-1">
                  <p className="truncate text-sm font-semibold">{branch.name}</p>
                  <p className="mt-1 text-xs text-muted-foreground">{timezoneLabel(branch.timezoneName)}</p>
                </div>
                <Badge variant="outline" className={branch.status === "active" ? "border-success-foreground/20 bg-success text-success-foreground" : "border-warning-foreground/20 bg-warning text-warning-foreground"}>{operationalStatusLabel(branch.status)}</Badge>
              </div>
            ))}
          </div>
        ) : (
          <EmptyPanel icon={Building2} title="Chưa có chi nhánh" description="Tạo chi nhánh đầu tiên để bắt đầu thiết lập vận hành cho thương hiệu." actionHref="/owner/branches" actionLabel="Mở quản trị thương hiệu" />
        )}
      </CardContent>
    </Card>
  )
}

function OwnerDashboardRecentActivity() {
  return (
    <Card>
      <CardHeader className="border-b border-border/70 pb-4">
        <CardTitle className="flex items-center gap-2 text-base"><Clock3 aria-hidden="true" className="size-4 text-primary" />Hoạt động gần đây</CardTitle>
        <CardDescription className="mt-1">Các thay đổi quản trị mới nhất trong thương hiệu.</CardDescription>
      </CardHeader>
      <CardContent>
        <EmptyPanel icon={CheckCircle2} title="Chưa có hoạt động để hiển thị" description="Khi có thay đổi về chi nhánh, tài khoản hoặc quyền, thông tin sẽ xuất hiện tại đây." />
      </CardContent>
    </Card>
  )
}

function OwnerDashboardQuickActions() {
  const actions = [
    { title: "Thương hiệu", description: "Thiết lập chi nhánh và tài khoản nhân sự.", href: "/owner/branches", icon: Building2 },
    { title: "Cài đặt quyền", description: "Kiểm tra hồ sơ quyền và phân công hiện tại.", href: "/owner/settings/permissions", icon: KeyRound },
    { title: "Theo dõi tăng trưởng", description: "Xem tiến độ hoàn thiện của thương hiệu.", href: "/owner/growth", icon: ChartNoAxesCombined },
  ]
  return (
    <section aria-labelledby="quick-actions-heading">
      <div className="mb-3"><h2 id="quick-actions-heading" className="text-section font-semibold tracking-heading">Tác vụ thường dùng</h2><p className="mt-1 text-sm text-muted-foreground">Đi nhanh đến các khu vực chủ sở hữu sử dụng thường xuyên.</p></div>
      <div className="grid gap-3 md:grid-cols-3">
        {actions.map(({ title, description, href, icon: Icon }) => (
          <Link key={href} to={href} className="group rounded-xl border border-[var(--border-subtle)] bg-card p-4 outline-none transition-colors hover:border-[var(--border-strong)] focus-visible:ring-2 focus-visible:ring-ring">
            <Icon aria-hidden="true" className="size-4 text-primary" />
            <span className="mt-4 flex items-center justify-between gap-3"><span className="text-sm font-semibold">{title}</span><ArrowRight aria-hidden="true" className="size-4 text-muted-foreground transition-transform group-hover:translate-x-0.5" /></span>
            <span className="mt-1 block text-xs leading-5 text-muted-foreground">{description}</span>
          </Link>
        ))}
      </div>
    </section>
  )
}

function InlineEmptyState({ text, href, action }: { text: string; href: string; action: string }) {
  return <div className="rounded-xl border border-dashed border-border bg-muted/30 p-4 text-sm text-muted-foreground"><p>{text}</p><Button asChild variant="link" className="mt-1 h-auto px-0"><Link to={href}>{action}<ArrowRight aria-hidden="true" /></Link></Button></div>
}

function EmptyPanel({ icon: Icon, title, description, actionHref, actionLabel }: { icon: LucideIcon; title: string; description: string; actionHref?: string; actionLabel?: string }) {
  return <div className="flex flex-col items-center justify-center px-5 py-10 text-center"><Icon aria-hidden="true" className="size-5 text-muted-foreground" /><p className="mt-4 text-sm font-semibold">{title}</p><p className="mt-1 max-w-sm text-sm leading-6 text-muted-foreground">{description}</p>{actionHref && actionLabel && <Button asChild variant="outline" size="sm" className="mt-4"><Link to={actionHref}>{actionLabel}<ArrowRight aria-hidden="true" /></Link></Button>}</div>
}

export { OwnerDashboardBusinessData, OwnerDashboardBranches, OwnerDashboardKpis, OwnerDashboardQuickActions, OwnerDashboardRecentActivity, OwnerDashboardSummary }
