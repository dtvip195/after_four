import { Bell, ChevronDown, CircleCheck, LogOut, RefreshCw, UserRound } from "lucide-react"
import { Link } from "react-router"

import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuLabel, DropdownMenuSeparator, DropdownMenuTrigger } from "@/components/ui/dropdown-menu"
import { OwnerDashboardMobileNavigation, OwnerDashboardTopNavigation } from "@/features/owner-admin/components/owner-dashboard-navigation"
import { operationalStatusLabel } from "@/lib/operational-status"

import type { OwnerDashboardBranchOption } from "@/features/owner-admin/types/owner-dashboard"

type OwnerDashboardHeaderProps = {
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
    <header className="sticky top-0 z-40 w-full border-b border-primary/20 bg-primary text-primary-foreground shadow-sm">
      <div className="mx-auto flex min-h-16 w-full min-w-0 items-center gap-1 px-2 sm:gap-3 sm:px-5 xl:px-8">
        <OwnerDashboardMobileNavigation />

        <Link to="/owner/dashboard" aria-label="AFTER FOUR · Nền tảng chủ sở hữu" className="flex w-16 shrink-0 flex-col rounded-md px-1 py-1 outline-none transition-colors hover:bg-primary-foreground/10 focus-visible:ring-2 focus-visible:ring-primary-foreground/80 focus-visible:ring-offset-2 focus-visible:ring-offset-primary sm:w-[9.5rem]">
          <span className="truncate text-[0.6875rem] font-bold tracking-[0.16em] text-primary-foreground uppercase">AFTER FOUR</span>
          <span className="truncate text-sm font-semibold sm:text-base">Nền tảng chủ sở hữu</span>
        </Link>

        <OwnerDashboardTopNavigation />
        <div className="min-w-0 flex-1" aria-hidden="true" />

        <BranchSelector branches={branches} selectedBranchId={selectedBranchId} loading={branchLoading} onChange={onBranchChange} />

        <Badge variant="outline" className={statusIsActive
          ? "hidden border-success-foreground/20 bg-success text-success-foreground xl:inline-flex"
          : "hidden border-warning-foreground/20 bg-warning text-warning-foreground xl:inline-flex"}>
          <CircleCheck aria-hidden="true" />
          {operationalStatusLabel(brandStatus)}
        </Badge>

        <Button type="button" variant="ghost" size="icon" className="min-h-target min-w-target shrink-0 text-primary-foreground hover:bg-primary-foreground/10 hover:text-primary-foreground" disabled={dashboardLoading} onClick={onRefresh} aria-label="Làm mới ngữ cảnh chủ sở hữu" title="Làm mới ngữ cảnh chủ sở hữu">
          <RefreshCw aria-hidden="true" className={dashboardLoading ? "animate-spin" : undefined} />
        </Button>

        <Button asChild type="button" variant="ghost" size="icon" className="relative min-h-target min-w-target shrink-0 text-primary-foreground hover:bg-primary-foreground/10 hover:text-primary-foreground" title="Mở thông báo chủ sở hữu">
          <Link to="/owner/notifications" aria-label="Mở thông báo chủ sở hữu"><Bell aria-hidden="true" /></Link>
        </Button>

        <DropdownMenu>
          <DropdownMenuTrigger asChild>
            <Button type="button" variant="ghost" className="min-h-target min-w-target shrink-0 gap-2 px-1.5 text-primary-foreground hover:bg-primary-foreground/10 hover:text-primary-foreground sm:px-2" aria-label="Mở tài khoản chủ sở hữu">
              <span className="grid size-8 place-items-center rounded-lg bg-primary-foreground text-primary"><UserRound aria-hidden="true" className="size-4" /></span>
              <ChevronDown aria-hidden="true" className="hidden size-4 sm:block" />
            </Button>
          </DropdownMenuTrigger>
          <DropdownMenuContent align="end" className="w-72">
            <DropdownMenuLabel>
              <span className="block">Tài khoản chủ sở hữu</span>
              <span className="mt-2 block truncate text-sm font-semibold text-foreground">{ownerName}</span>
              <span className="mt-1 block truncate text-xs font-normal text-muted-foreground">{brandName}</span>
            </DropdownMenuLabel>
            <DropdownMenuSeparator />
            <DropdownMenuItem className="min-h-target" onSelect={onSignOut}>
              <LogOut aria-hidden="true" />
              Đăng xuất
            </DropdownMenuItem>
          </DropdownMenuContent>
        </DropdownMenu>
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
    <label className="flex h-11 w-[6.5rem] min-w-0 shrink-0 flex-col justify-center rounded-lg border border-primary-foreground/30 bg-primary-foreground/10 px-1.5 text-primary-foreground sm:h-12 sm:w-48 sm:px-3">
      <span className="hidden truncate text-[0.625rem] font-medium tracking-wide text-primary-foreground/70 uppercase sm:block">Chi nhánh đang xem</span>
      <select aria-label="Chi nhánh đang xem" className="w-full truncate bg-transparent text-xs font-semibold outline-none focus-visible:ring-2 focus-visible:ring-primary-foreground sm:text-sm" value={selectedBranchId ?? ""} disabled={loading || branches.length === 0} onChange={(event) => onChange(event.target.value)}>
        <option value="" disabled={branches.length > 0}>{label}</option>
        {branches.map((branch) => <option key={branch.id} value={branch.id}>{branch.name}</option>)}
      </select>
    </label>
  )
}

export { OwnerDashboardHeader }
