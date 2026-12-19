import { Bell, ChevronDown, CircleCheck, LogOut, RefreshCw, UserRound } from "lucide-react"
import { Link } from "react-router"
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuLabel,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { OwnerDashboardMobileNavigation } from "@/features/owner-admin/components/owner-dashboard-navigation"
import { operationalStatusLabel } from "@/lib/operational-status"

import type { OwnerDashboardBranchOption } from "@/features/owner-admin/types/owner-dashboard"

type OwnerDashboardHeaderProps = {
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
    <header className="sticky top-0 z-30 border-b border-border/80 bg-background/90 backdrop-blur-md">
      <div className="flex min-h-16 items-center gap-3 px-4 sm:px-6 xl:px-8">
        <OwnerDashboardMobileNavigation onSignOut={onSignOut} />

        <div className="min-w-0 flex-1">
          <p className="hidden text-[0.6875rem] font-bold tracking-[0.16em] text-brand-clay uppercase sm:block">AFTER FOUR</p>
          <p className="truncate text-sm font-semibold sm:mt-0.5 sm:text-base">Nền tảng chủ sở hữu</p>
        </div>

        <div className="hidden items-center gap-2 lg:flex">
          <div className="max-w-52 rounded-xl border border-border/70 bg-card px-3 py-1.5">
            <p className="text-[0.6875rem] font-medium tracking-wide text-muted-foreground uppercase">Thương hiệu</p>
            <p className="truncate text-sm font-semibold">{brandName}</p>
          </div>
          <BranchSelector
            branches={branches}
            selectedBranchId={selectedBranchId}
            loading={branchLoading}
            onChange={onBranchChange}
          />
        </div>

        <Badge
          variant="outline"
          className={statusIsActive
            ? "hidden border-success-foreground/20 bg-success text-success-foreground sm:inline-flex"
            : "hidden border-warning-foreground/20 bg-warning text-warning-foreground sm:inline-flex"}
        >
          <CircleCheck aria-hidden="true" />
          {operationalStatusLabel(brandStatus)}
        </Badge>

        <Button
          type="button"
          variant="ghost"
          size="icon"
          className="min-h-target min-w-target"
          disabled={dashboardLoading}
          onClick={onRefresh}
          aria-label="Làm mới tổng quan"
        >
          <RefreshCw aria-hidden="true" className={dashboardLoading ? "animate-spin" : undefined} />
        </Button>

        <Button asChild type="button" variant="ghost" size="icon" className="min-h-target min-w-target">
          <Link to="/owner/notifications" aria-label="Mở thông báo chủ sở hữu">
            <Bell aria-hidden="true" />
          </Link>
        </Button>

        <DropdownMenu>
          <DropdownMenuTrigger asChild>
            <Button type="button" variant="ghost" className="min-h-target gap-2 px-1.5 sm:px-2" aria-label="Mở danh mục tài khoản chủ sở hữu">
              <span className="grid size-8 place-items-center rounded-lg bg-secondary text-secondary-foreground">
                <UserRound aria-hidden="true" className="size-4" />
              </span>
              <span className="hidden text-sm font-medium xl:inline">Chủ sở hữu</span>
              <ChevronDown aria-hidden="true" className="hidden size-4 text-muted-foreground sm:block" />
            </Button>
          </DropdownMenuTrigger>
          <DropdownMenuContent align="end" className="w-64">
            <DropdownMenuLabel>
              <span className="block">Tài khoản chủ sở hữu</span>
              <span className="mt-1 block text-xs font-normal text-muted-foreground">Đang quản trị thương hiệu hiện tại</span>
            </DropdownMenuLabel>
          </DropdownMenuContent>
        </DropdownMenu>

        <Button type="button" variant="ghost" className="min-h-target gap-2 px-2" onClick={onSignOut} aria-label="Đăng xuất">
          <LogOut aria-hidden="true" />
          <span className="hidden text-sm font-medium sm:inline">Đăng xuất</span>
        </Button>
      </div>

      <div className="flex items-center gap-2 border-t border-border/50 px-4 py-2 lg:hidden sm:px-6">
        <div className="min-w-0 flex-1">
          <p className="text-[0.6875rem] font-medium tracking-wide text-muted-foreground uppercase">Thương hiệu</p>
          <p className="truncate text-sm font-semibold">{brandName}</p>
        </div>
        <BranchSelector
          branches={branches}
          selectedBranchId={selectedBranchId}
          loading={branchLoading}
          onChange={onBranchChange}
          compact
        />
      </div>
    </header>
  )
}

function BranchSelector({
  branches,
  selectedBranchId,
  loading,
  onChange,
  compact = false,
}: {
  branches: OwnerDashboardBranchOption[]
  selectedBranchId: string | null
  loading: boolean
  onChange: (branchId: string) => void
  compact?: boolean
}) {
  const selectedBranch = branches.find((branch) => branch.id === selectedBranchId)
  const label = selectedBranch?.name ?? (branches.length > 0 ? "Chọn chi nhánh" : "Chưa có chi nhánh")

  return (
    <label className={compact ? "flex min-w-0 items-center gap-2" : "block w-52 rounded-xl border border-border/70 bg-card px-3 py-1.5"}>
      {!compact && <span className="block text-[0.6875rem] font-medium tracking-wide text-muted-foreground uppercase">Chi nhánh đang xem</span>}
      <span className="sr-only">Chi nhánh đang xem</span>
      <select
        aria-label="Chi nhánh đang xem"
        className={compact
          ? "min-h-target min-w-0 max-w-[12rem] rounded-lg border border-border bg-card px-2 text-sm font-medium outline-none focus-visible:ring-2 focus-visible:ring-ring"
          : "mt-0.5 w-full truncate bg-transparent text-sm font-semibold outline-none focus-visible:ring-2 focus-visible:ring-ring"}
        value={selectedBranchId ?? ""}
        disabled={loading || branches.length === 0}
        onChange={(event) => onChange(event.target.value)}
      >
        <option value="" disabled={branches.length > 0}>{label}</option>
        {branches.map((branch) => <option key={branch.id} value={branch.id}>{branch.name}</option>)}
      </select>
      {loading && <RefreshCw aria-hidden="true" className="size-3.5 animate-spin text-muted-foreground" />}
    </label>
  )
}

export { OwnerDashboardHeader }
