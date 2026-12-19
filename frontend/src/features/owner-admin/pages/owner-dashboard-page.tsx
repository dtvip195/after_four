import { CircleAlert, RefreshCw } from "lucide-react"
import { useCallback, useEffect, useRef, useState } from "react"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent } from "@/components/ui/card"
import { OwnerPlatformShell, useOwnerPlatformContext } from "@/features/owner-admin/components/owner-platform-shell"
import {
  OwnerDashboardBusinessData,
  OwnerDashboardBranches,
  OwnerDashboardKpis,
  OwnerDashboardQuickActions,
  OwnerDashboardRecentActivity,
  OwnerDashboardSummary,
} from "@/features/owner-admin/components/owner-dashboard-widgets"
import { readOwnerDashboard } from "@/features/owner-admin/owner-api"
import { decodeOwnerDashboard } from "@/features/owner-admin/lib/owner-dashboard-model"
import type { OwnerDashboardData } from "@/features/owner-admin/types/owner-dashboard"

function OwnerDashboardPage() {
  return (
    <OwnerPlatformShell showPageHeader={false}>
      <OwnerDashboardContent />
    </OwnerPlatformShell>
  )
}

function OwnerDashboardContent() {
  const { branches, selectedBranchId, contextLoading, registerRefresh } = useOwnerPlatformContext()
  const [dashboard, setDashboard] = useState<OwnerDashboardData | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [message, setMessage] = useState<string | null>(null)
  const initialLoadStarted = useRef(false)

  const load = useCallback(async (announce = false) => {
    setLoading(true)
    setError(null)
    setMessage(null)
    try {
      const dashboardResult = await readOwnerDashboard()
      setDashboard(decodeOwnerDashboard(dashboardResult))
      if (announce) setMessage(messages.owner_dashboard.success.refreshed)
    } catch {
      setDashboard(null)
      setError(messages.owner_dashboard.errors.load_failed)
    }
    setLoading(false)
  }, [])

  // Load the authenticated Owner's server-resolved Brand and Branch context after route admission.
  // oxlint-disable-next-line react/set-state-in-effect
  useEffect(() => {
    if (initialLoadStarted.current) return
    initialLoadStarted.current = true
    void load()
  }, [load])

  useEffect(() => registerRefresh(() => { void load(true) }), [load, registerRefresh])

  return (
      <div id="owner-dashboard-main" className="space-y-7" aria-busy={loading || contextLoading}>
            {error && (
              <Alert variant="destructive" className="flex items-start gap-3" role="alert">
                <CircleAlert aria-hidden="true" className="mt-0.5 shrink-0" />
                <div className="min-w-0 flex-1">
                  <AlertTitle>Không thể tải tổng quan</AlertTitle>
                  <AlertDescription>{error}</AlertDescription>
                </div>
                <Button type="button" variant="outline" size="sm" onClick={() => { void load(true) }}>Thử lại</Button>
              </Alert>
            )}

            {message && <Alert role="status" className="border-success-foreground/20 bg-success"><AlertDescription className="text-success-foreground">{message}</AlertDescription></Alert>}

            {loading && !dashboard ? <OwnerDashboardSkeleton /> : dashboard ? (
              <>
                <OwnerDashboardHero data={dashboard} selectedBranchName={branches.find((branch) => branch.id === selectedBranchId)?.name ?? null} />
                <OwnerDashboardKpis data={dashboard} />
                <OwnerDashboardSummary data={dashboard} />
                <OwnerDashboardBusinessData />
                <section className="grid gap-4 xl:grid-cols-[1.05fr_0.95fr]" aria-label="Theo dõi thương hiệu">
                  <OwnerDashboardBranches data={dashboard} />
                  <OwnerDashboardRecentActivity />
                </section>
                <OwnerDashboardQuickActions />
              </>
            ) : (
              <OwnerDashboardFailure onRetry={() => { void load(true) }} />
            )}
      </div>
  )
}

function OwnerDashboardHero({ data, selectedBranchName }: { data: OwnerDashboardData; selectedBranchName: string | null }) {
  return (
    <section className="relative overflow-hidden rounded-2xl bg-primary px-5 py-6 text-primary-foreground shadow-md sm:px-7 sm:py-8">
      <div className="pointer-events-none absolute -right-16 -top-20 size-56 rounded-full border border-primary-foreground/10" />
      <div className="pointer-events-none absolute -right-4 -bottom-24 size-48 rounded-full border border-primary-foreground/10" />
      <div className="relative flex flex-col gap-5 lg:flex-row lg:items-end lg:justify-between">
        <div className="max-w-2xl">
          <p className="text-xs font-semibold tracking-[0.16em] text-primary-foreground/70 uppercase">Không gian chủ sở hữu</p>
          <h1 className="mt-2 text-2xl font-semibold tracking-tight sm:text-3xl">Tổng quan {data.brand.name}</h1>
          <p className="mt-3 max-w-xl text-sm leading-6 text-primary-foreground/75">Theo dõi cấu trúc thương hiệu, nhân sự và quyền truy cập từ một màn hình.</p>
        </div>
        <div className="rounded-xl border border-primary-foreground/15 bg-primary-foreground/10 px-4 py-3 text-sm">
          <p className="text-xs text-primary-foreground/65">Phạm vi đang xem</p>
          <p className="mt-1 font-medium">{selectedBranchName ?? "Toàn thương hiệu"}</p>
          <p className="mt-1 text-xs text-primary-foreground/65">Các chỉ số quản trị theo thương hiệu</p>
        </div>
      </div>
    </section>
  )
}

function OwnerDashboardSkeleton() {
  return (
    <div role="status" aria-label="Đang tải tổng quan thương hiệu" className="space-y-7">
      <span className="sr-only">Đang tải tổng quan thương hiệu</span>
      <div className="h-48 animate-pulse rounded-2xl bg-muted" />
      <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
        {Array.from({ length: 4 }, (_, index) => <div key={index} className="h-36 animate-pulse rounded-xl bg-muted" />)}
      </div>
      <div className="grid gap-4 xl:grid-cols-2"><div className="h-80 animate-pulse rounded-xl bg-muted" /><div className="h-80 animate-pulse rounded-xl bg-muted" /></div>
      <div className="h-56 animate-pulse rounded-xl bg-muted" />
    </div>
  )
}

function OwnerDashboardFailure({ onRetry }: { onRetry: () => void }) {
  return (
    <Card className="border-dashed">
      <CardContent className="flex flex-col items-center justify-center px-6 py-16 text-center">
        <span className="grid size-12 place-items-center rounded-2xl bg-error text-error-foreground"><CircleAlert aria-hidden="true" className="size-5" /></span>
        <h1 className="mt-4 text-lg font-semibold">Chưa thể hiển thị tổng quan</h1>
        <p className="mt-2 max-w-md text-sm leading-6 text-muted-foreground">Dữ liệu tổng quan chưa sẵn sàng. Hãy thử tải lại; nếu tình trạng tiếp diễn, liên hệ quản trị nền tảng.</p>
        <Button type="button" variant="outline" className="mt-5" onClick={onRetry}><RefreshCw aria-hidden="true" />Thử tải lại</Button>
      </CardContent>
    </Card>
  )
}

export { OwnerDashboardPage }
