import { ChartNoAxesCombined, ClipboardList, Coins, LayoutDashboard, Menu, Settings2, Store, UsersRound, Warehouse } from "lucide-react"
import { useState } from "react"
import { Link, useLocation } from "react-router"

import { Button } from "@/components/ui/button"
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from "@/components/ui/dropdown-menu"
import { Sheet, SheetContent, SheetDescription, SheetHeader, SheetTitle, SheetTrigger } from "@/components/ui/sheet"

const primaryNavigationItems = [
  { label: "Tổng quan", href: "/owner/dashboard", icon: LayoutDashboard },
  { label: "Thực đơn", href: "/owner/menu", icon: ClipboardList },
  { label: "Thương hiệu", href: "/owner/branches", icon: Store },
] as const

const secondaryNavigationItems = [
  { label: "Nhân sự", href: "/owner/employees", icon: UsersRound },
  { label: "Quyền truy cập", href: "/owner/settings/permissions", icon: Settings2 },
  { label: "Tăng trưởng", href: "/owner/growth", icon: ChartNoAxesCombined },
  { label: "Khách hàng & thân thiết", href: "/owner/customers", icon: UsersRound },
  { label: "Kho", href: "/owner/inventory", icon: Warehouse },
  { label: "Giá vốn", href: "/owner/cost", icon: Coins },
] as const

type NavigationItem = (typeof primaryNavigationItems)[number] | (typeof secondaryNavigationItems)[number]

function isActivePath(currentPath: string, currentHash: string, href: string) {
  const [path, hash] = href.split("#")
  return currentPath === path && (hash ? currentHash === `#${hash}` : currentHash === "")
}

function navigationClassName(active: boolean, compact = false, inHeader = false) {
  return [
    "group flex min-h-target items-center gap-2 rounded-lg outline-none transition-colors",
    compact ? "px-2 text-xs font-semibold xl:px-2.5 xl:text-sm" : "gap-3 px-3 text-sm font-medium",
    "focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2",
    active
      ? inHeader
        ? "bg-primary-foreground text-primary shadow-xs"
        : "bg-primary text-primary-foreground shadow-xs"
      : inHeader
        ? "text-primary-foreground/80 hover:bg-primary-foreground/10 hover:text-primary-foreground"
        : "text-muted-foreground hover:bg-accent hover:text-accent-foreground",
  ].join(" ")
}

function NavigationLink({ item, onNavigate, compact = false, inHeader = false }: { item: NavigationItem; onNavigate?: () => void; compact?: boolean; inHeader?: boolean }) {
  const location = useLocation()
  const active = isActivePath(location.pathname, location.hash, item.href)
  const Icon = item.icon
  return (
    <Link to={item.href} onClick={onNavigate} aria-current={active ? "page" : undefined} data-owner-nav-active={active ? "true" : "false"} className={navigationClassName(active, compact, inHeader)}>
      <Icon aria-hidden="true" className="size-4 shrink-0" />
      <span className="truncate">{item.label}</span>
    </Link>
  )
}

function OwnerDashboardTopNavigation() {
  const location = useLocation()
  const secondaryActive = secondaryNavigationItems.some((item) => isActivePath(location.pathname, location.hash, item.href))
  return (
    <nav aria-label="Điều hướng chủ sở hữu" className="hidden min-w-0 flex-1 items-center gap-0.5 lg:flex">
      {primaryNavigationItems.map((item) => <NavigationLink key={item.href} item={item} compact inHeader />)}
      <DropdownMenu>
        <DropdownMenuTrigger asChild>
          <Button type="button" variant="ghost" className={`${navigationClassName(secondaryActive, true, true)} min-h-target`} aria-label="Mở thêm khu vực chủ sở hữu">
            <span className="truncate">Khác</span>
          </Button>
        </DropdownMenuTrigger>
        <DropdownMenuContent align="start" className="w-60">
          {secondaryNavigationItems.map((item) => {
            const active = isActivePath(location.pathname, location.hash, item.href)
            const Icon = item.icon
            return (
              <DropdownMenuItem key={item.href} asChild className={active ? "bg-primary text-primary-foreground focus:bg-primary focus:text-primary-foreground" : undefined}>
                <Link to={item.href} aria-current={active ? "page" : undefined}><Icon aria-hidden="true" />{item.label}</Link>
              </DropdownMenuItem>
            )
          })}
        </DropdownMenuContent>
      </DropdownMenu>
    </nav>
  )
}

function OwnerDashboardMobileNavigation() {
  const [open, setOpen] = useState(false)
  const items = [...primaryNavigationItems, ...secondaryNavigationItems]

  return (
    <Sheet open={open} onOpenChange={setOpen}>
      <SheetTrigger asChild>
        <Button type="button" variant="outline" size="icon" className="min-h-target min-w-target shrink-0 border-primary-foreground/30 bg-primary-foreground/10 text-primary-foreground hover:bg-primary-foreground/20 hover:text-primary-foreground" aria-label="Mở điều hướng chủ sở hữu" title="Mở điều hướng chủ sở hữu">
          <Menu aria-hidden="true" />
        </Button>
      </SheetTrigger>
      <SheetContent side="right" data-testid="owner-navigation-drawer" className="w-[min(24rem,calc(100vw-1rem))] gap-0 border-l-border bg-card p-0 text-card-foreground sm:max-w-sm">
        <SheetHeader data-testid="owner-navigation-drawer-header" className="border-b border-primary/20 bg-primary px-5 py-5 text-left text-primary-foreground">
          <SheetTitle className="pr-10 text-primary-foreground">Điều hướng chủ sở hữu</SheetTitle>
          <SheetDescription className="text-primary-foreground/75">Các khu vực quản trị thương hiệu</SheetDescription>
        </SheetHeader>
        <div className="min-h-0 flex-1 overflow-y-auto px-3 py-5">
          <p className="mb-3 px-3 text-[0.6875rem] font-semibold tracking-[0.14em] text-primary uppercase">Khu vực chính</p>
          <nav aria-label="Điều hướng chủ sở hữu trong ngăn" className="space-y-1">
            {items.map((item) => <NavigationLink key={item.href} item={item} onNavigate={() => setOpen(false)} />)}
          </nav>
        </div>
      </SheetContent>
    </Sheet>
  )
}

export { OwnerDashboardMobileNavigation, OwnerDashboardTopNavigation }
