import {
  BarChart3,
  ClipboardList,
  Coins,
  ChevronDown,
  LayoutDashboard,
  Menu,
  Settings2,
  Store,
  UsersRound,
  Warehouse,
} from "lucide-react"
import { useState } from "react"
import { Link, useLocation } from "react-router"

import { Button } from "@/components/ui/button"
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from "@/components/ui/dropdown-menu"
import { Sheet, SheetContent, SheetDescription, SheetHeader, SheetTitle, SheetTrigger } from "@/components/ui/sheet"

const primaryNavigationItems = [
  { label: "Tổng quan", href: "/owner/dashboard", icon: LayoutDashboard },
  { label: "Thực đơn", href: "/owner/menu", icon: ClipboardList },
  { label: "Chi nhánh", href: "/owner/branches", icon: Store },
] as const

const secondaryNavigationItems = [
  { label: "Nhân sự", href: "/owner/employees", icon: UsersRound },
  { label: "Quyền truy cập", href: "/owner/settings/permissions", icon: Settings2 },
  { label: "Tăng trưởng", href: "/owner/growth", icon: BarChart3 },
  { label: "Khách hàng", href: "/owner/customers", icon: UsersRound },
  { label: "Kho", href: "/owner/inventory", icon: Warehouse },
  { label: "Giá vốn", href: "/owner/cost", icon: Coins },
] as const

type NavigationItem = (typeof primaryNavigationItems)[number] | (typeof secondaryNavigationItems)[number]

const topNavigationItems: NavigationItem[] = [
  primaryNavigationItems[0],
  primaryNavigationItems[1],
  secondaryNavigationItems[4],
  primaryNavigationItems[2],
  secondaryNavigationItems[3],
  secondaryNavigationItems[0],
]

const moreNavigationItems: NavigationItem[] = [
  secondaryNavigationItems[1],
  secondaryNavigationItems[2],
  secondaryNavigationItems[5],
]

function isActivePath(currentPath: string, currentHash: string, href: string) {
  const [path, hash] = href.split("#")
  return currentPath === path && (hash ? currentHash === `#${hash}` : currentHash === "")
}

function NavigationLink({ item, onNavigate, collapsed = false, inverse = false }: { item: NavigationItem; onNavigate?: () => void; collapsed?: boolean; inverse?: boolean }) {
  const location = useLocation()
  const active = isActivePath(location.pathname, location.hash, item.href)
  const Icon = item.icon

  return (
    <Link
      to={item.href}
      onClick={onNavigate}
      aria-current={active ? "page" : undefined}
      aria-label={collapsed ? item.label : undefined}
      title={collapsed ? item.label : undefined}
      data-owner-nav-active={active ? "true" : "false"}
      className={[
        "group flex min-h-9 items-center rounded-[var(--radius-control)] text-[13px] font-medium outline-none transition-colors",
        collapsed ? "justify-center px-2" : "gap-3 px-3",
        "focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2",
        inverse
          ? active
            ? "bg-white/20 text-white"
            : "text-white/90 hover:bg-white/12 hover:text-white"
          : active
            ? "bg-[var(--brand-soft)] text-[var(--brand-primary)]"
            : "text-[var(--text-secondary)] hover:bg-[var(--bg-subtle)] hover:text-[var(--text-primary)]",
      ].join(" ")}
    >
      <Icon aria-hidden="true" className="size-[1.125rem] shrink-0" />
      {!collapsed && <span className="truncate">{item.label}</span>}
      {!collapsed && active && <span aria-hidden="true" className={inverse ? "ml-auto size-1.5 rounded-full bg-white" : "ml-auto size-1.5 rounded-full bg-[var(--brand-primary)]"} />}
    </Link>
  )
}

function OwnerDashboardTopNavigation() {
  const location = useLocation()
  const moreActive = moreNavigationItems.some((item) => isActivePath(location.pathname, location.hash, item.href))
  return (
    <nav aria-label="Điều hướng nền tảng chủ sở hữu" className="hidden min-w-0 flex-1 overflow-x-auto lg:block">
      <div className="flex min-w-max items-center gap-0.5 rounded-xl bg-white/10 p-1">
        {topNavigationItems.map((item) => <NavigationLink key={item.href} item={item} inverse />)}
        <DropdownMenu>
          <DropdownMenuTrigger asChild>
            <Button type="button" variant="ghost" className={moreActive ? "h-9 min-h-9 gap-1 rounded-lg bg-white/20 px-2.5 text-[13px] text-white hover:bg-white/25 hover:text-white" : "h-9 min-h-9 gap-1 rounded-lg px-2.5 text-[13px] text-white/90 hover:bg-white/12 hover:text-white"} aria-label="Mở các khu vực khác">
              Khác <ChevronDown aria-hidden="true" className="size-3.5" />
            </Button>
          </DropdownMenuTrigger>
          <DropdownMenuContent align="start" className="w-52">
            {moreNavigationItems.map((item) => <DropdownMenuItem key={item.href} asChild>
              <Link to={item.href} aria-current={isActivePath(location.pathname, location.hash, item.href) ? "page" : undefined}>{item.label}</Link>
            </DropdownMenuItem>)}
          </DropdownMenuContent>
        </DropdownMenu>
      </div>
    </nav>
  )
}

function OwnerDashboardMobileNavigation() {
  const [open, setOpen] = useState(false)
  const items = [...primaryNavigationItems, ...secondaryNavigationItems]

  return (
    <Sheet open={open} onOpenChange={setOpen}>
        <SheetTrigger asChild>
        <Button type="button" variant="outline" size="icon" className="min-h-11 min-w-11 shrink-0 border-white/30 bg-white/10 text-white hover:bg-white/20 hover:text-white lg:hidden" aria-label="Mở điều hướng chủ sở hữu" title="Mở điều hướng chủ sở hữu"><Menu aria-hidden="true" /></Button>
      </SheetTrigger>
      <SheetContent side="left" data-testid="owner-navigation-drawer" className="w-[min(20rem,calc(100vw-1rem))] gap-0 border-r-[var(--border-strong)] bg-[var(--bg-surface)] p-0 text-[var(--text-primary)] sm:max-w-sm">
        <SheetHeader className="border-b border-[var(--border-strong)] px-5 py-5 text-left">
          <SheetTitle className="text-[var(--text-primary)]">AFTER FOUR</SheetTitle>
          <SheetDescription className="text-[var(--text-secondary)]">Các khu vực quản trị thương hiệu</SheetDescription>
        </SheetHeader>
        <div className="min-h-0 flex-1 overflow-y-auto px-3 py-5">
          <nav aria-label="Điều hướng chủ sở hữu trong ngăn" className="space-y-1">
            {items.map((item) => <NavigationLink key={item.href} item={item} onNavigate={() => setOpen(false)} />)}
          </nav>
        </div>
      </SheetContent>
    </Sheet>
  )
}

export { OwnerDashboardMobileNavigation, OwnerDashboardTopNavigation }
