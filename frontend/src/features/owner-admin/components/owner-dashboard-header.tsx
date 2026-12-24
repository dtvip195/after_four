import { Bell, ChevronDown, LogOut, RefreshCw, UserRound } from "lucide-react"
import { Link } from "react-router"

import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuLabel, DropdownMenuSeparator, DropdownMenuTrigger } from "@/components/ui/dropdown-menu"
import { OwnerDashboardMobileNavigation, OwnerDashboardTopNavigation } from "@/features/owner-admin/components/owner-dashboard-navigation"
import { operationalStatusLabel } from "@/lib/operational-status"

import type { OwnerDashboardBranchOption } from "@/features/owner-admin/types/owner-dashboard"

type OwnerDashboardHeaderProps = {
  pageTitle?: string
  ownerName: string
  brandName: string
  brandStatus: string
  branches: OwnerDashboardBranchOption[]
  selectedBranchId: string | null
  branchLoading: boolean
  dashboardLoading: boolean
  onBranchChange: (branchId: string) => void
  onRefresh: () => void
  onSignOut: () => void
}

function OwnerDashboardHeader({
  pageTitle,
  ownerName,
  brandName,
  brandStatus,
  branches,
  selectedBranchId,
  branchLoading,
  dashboardLoading,
  onBranchChange,
  onRefresh,
  onSignOut,
}: OwnerDashboardHeaderProps) {
  const statusIsActive = brandStatus === "active"

  return (
    <header className="sticky top-0 z-40 w-full border-b border-white/20 bg-[var(--brand-primary)] text-white">
      <div className="mx-auto flex min-h-14 w-full min-w-0 items-center gap-2 px-3 sm:gap-3 sm:px-6 xl:px-8">
        <OwnerDashboardMobileNavigation />

        <Link to="/owner/dashboard" aria-label={`AFTER FOUR · ${pageTitle ?? "Tổng quan"}`} className="flex w-[7.5rem] shrink-0 flex-col rounded-md px-1 py-1 outline-none transition-colors hover:bg-white/10 focus-visible:ring-2 focus-visible:ring-white/80 focus-visible:ring-offset-2 focus-visible:ring-offset-[var(--brand-primary)] sm:w-[8.5rem]">
          <span className="truncate text-[0.6875rem] font-bold tracking-[0.16em] text-white">AFTER FOUR</span>
          <span className="truncate text-[11px] font-medium text-white/75">Nền tảng chủ sở hữu</span>
        </Link>

        <OwnerDashboardTopNavigation />

        <div className="ml-auto flex min-w-0 shrink-0 items-center gap-1.5 sm:gap-2">
          <BranchSelector branches={branches} selectedBranchId={selectedBranchId} loading={branchLoading} onChange={onBranchChange} />

          <Badge variant="outline" className={statusIsActive
            ? "hidden border-success-foreground/20 bg-success text-success-foreground xl:inline-flex"
            : "hidden border-warning-foreground/20 bg-warning text-warning-foreground xl:inline-flex"}>
            {operationalStatusLabel(brandStatus)}
          </Badge>

          <Button type="button" variant="ghost" size="icon" className="min-h-target min-w-target shrink-0 text-white hover:bg-white/15 hover:text-white" disabled={dashboardLoading} onClick={onRefresh} aria-label="Làm mới ngữ cảnh chủ sở hữu" title="Làm mới ngữ cảnh chủ sở hữu">
            <RefreshCw aria-hidden="true" className={dashboardLoading ? "animate-spin" : undefined} />
          </Button>

          <Button asChild type="button" variant="ghost" size="icon" className="relative min-h-target min-w-target shrink-0 text-white hover:bg-white/15 hover:text-white" title="Mở thông báo chủ sở hữu">
            <Link to="/owner/notifications" aria-label="Mở thông báo chủ sở hữu"><Bell aria-hidden="true" /></Link>
          </Button>

          <DropdownMenu>
            <DropdownMenuTrigger asChild>
              <Button type="button" variant="ghost" className="min-h-target min-w-target shrink-0 gap-2 px-1.5 text-white hover:bg-white/15 hover:text-white sm:px-2" aria-label="Mở tài khoản chủ sở hữu">
                <UserRound aria-hidden="true" className="size-4 text-white" />
                <ChevronDown aria-hidden="true" className="hidden size-4 sm:block" />
              </Button>
            </DropdownMenuTrigger>
            <DropdownMenuContent align="end" className="w-72">
              <DropdownMenuLabel>
                <span className="block">Tài khoản chủ sở hữu</span>
                <span className="mt-2 block truncate text-sm font-semibold text-foreground">{ownerName}</span>
                <span className="mt-1 block truncate text-xs font-normal text-foreground/70">{brandName}</span>
              </DropdownMenuLabel>
              <DropdownMenuSeparator />
              <DropdownMenuItem className="min-h-target" onSelect={onSignOut}>
                <LogOut aria-hidden="true" />
                Đăng xuất
              </DropdownMenuItem>
            </DropdownMenuContent>
          </DropdownMenu>
        </div>
      </div>
    </header>
  )
}

function BranchSelector({
  branches,
  selectedBranchId,
  loading,
  onChange,
}: {
  branches: OwnerDashboardBranchOption[]
  selectedBranchId: string | null
  loading: boolean
  onChange: (branchId: string) => void
}) {
  const selectedBranch = branches.find((branch) => branch.id === selectedBranchId)
  const label = selectedBranch?.name ?? (branches.length > 0 ? "Chọn chi nhánh" : "Chưa có chi nhánh")

  return (
    <label className="flex min-h-9 w-[6.5rem] min-w-0 shrink-0 flex-col justify-center rounded-lg border border-white/30 bg-white/10 px-2 text-white sm:w-52 sm:px-3">
      <span className="hidden truncate text-[0.625rem] font-medium tracking-wide text-white/70 uppercase sm:block">Chi nhánh đang xem</span>
      <select aria-label="Chi nhánh đang xem" className="w-full truncate bg-transparent text-xs font-semibold text-white outline-none focus-visible:ring-2 focus-visible:ring-white sm:text-sm" value={selectedBranchId ?? ""} disabled={loading || branches.length === 0} onChange={(event) => onChange(event.target.value)}>
        <option value="" disabled={branches.length > 0}>{label}</option>
        {branches.map((branch) => <option key={branch.id} value={branch.id}>{branch.name}</option>)}
      </select>
    </label>
  )
}

export { OwnerDashboardHeader }
