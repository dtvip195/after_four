import { Bell, ChartNoAxesCombined, ClipboardList, Coins, LayoutDashboard, Menu, Settings2, Store, UsersRound, Warehouse } from "lucide-react"
import { useState } from "react"
import { Link, useLocation } from "react-router"

import { Button } from "@/components/ui/button"
import {
  Sheet,
  SheetContent,
  SheetDescription,
  SheetHeader,
  SheetTitle,
  SheetTrigger,
} from "@/components/ui/sheet"

const navigationItems = [
  { label: "Tổng quan", href: "/owner/dashboard", icon: LayoutDashboard },
  { label: "Thực đơn", href: "/owner/menu", icon: ClipboardList },
  { label: "Quản trị thương hiệu", href: "/owner/administration", icon: Store },
  { label: "Chi nhánh", href: "/owner/administration#owner-branches", icon: Store },
  { label: "Quản lý và nhân viên", href: "/owner/administration#owner-workforce", icon: UsersRound },
  { label: "Quyền truy cập", href: "/owner/settings/permissions", icon: Settings2 },
  { label: "Tăng trưởng", href: "/owner/growth", icon: ChartNoAxesCombined },
  { label: "Thông báo", href: "/owner/notifications", icon: Bell },
  { label: "Khách hàng & thân thiết", href: "/owner/customers", icon: UsersRound },
  { label: "Kho", href: "/owner/inventory", icon: Warehouse },
  { label: "Giá vốn", href: "/owner/cost", icon: Coins },
] as const

function isActivePath(currentPath: string, currentHash: string, href: string) {
  const [path, hash] = href.split("#")
  return currentPath === path && (hash ? currentHash === `#${hash}` : currentHash === "")
}

function OwnerNavigationLinks({ onNavigate, horizontal = false }: { onNavigate?: () => void; horizontal?: boolean }) {
  const location = useLocation()

  return (
    <nav aria-label="Điều hướng chủ sở hữu" className={horizontal ? "flex min-w-max items-center gap-1" : "space-y-1"}>
      {navigationItems.map(({ label, href, icon: Icon }) => {
        const active = isActivePath(location.pathname, location.hash, href)
        return (
          <Link
            key={href}
            to={href}
            onClick={onNavigate}
            aria-current={active ? "page" : undefined}
            className={[
              horizontal
                ? "group flex min-h-target items-center gap-2 rounded-lg px-3 text-sm font-semibold outline-none transition-colors"
                : "group flex min-h-target items-center gap-3 rounded-xl px-3 text-sm font-medium outline-none transition-colors",
              "focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2",
              active
                ? "bg-primary text-primary-foreground shadow-xs"
                : "text-muted-foreground hover:bg-muted hover:text-foreground",
            ].join(" ")}
          >
            <Icon aria-hidden="true" className="size-4 shrink-0" />
            <span>{label}</span>
          </Link>
        )
      })}
    </nav>
  )
}

function OwnerDashboardTopNavigation() {
  return <OwnerNavigationLinks horizontal />
}

function OwnerDashboardMobileNavigation() {
  const [open, setOpen] = useState(false)

  return (
    <Sheet open={open} onOpenChange={setOpen}>
      <SheetTrigger asChild>
        <Button type="button" variant="outline" size="icon" className="min-h-target min-w-target xl:hidden" aria-label="Mở điều hướng chủ sở hữu">
          <Menu aria-hidden="true" />
        </Button>
      </SheetTrigger>
      <SheetContent side="left" className="w-[min(20rem,calc(100vw-2rem))] gap-0 bg-sidebar p-0 text-sidebar-foreground sm:max-w-xs">
        <SheetHeader className="border-b border-sidebar-border px-5 py-5 text-left">
          <SheetTitle className="pr-10 text-sidebar-foreground">Điều hướng chủ sở hữu</SheetTitle>
          <SheetDescription className="text-sidebar-foreground/60">Các khu vực quản trị thương hiệu</SheetDescription>
        </SheetHeader>
        <div className="flex-1 overflow-y-auto px-3 py-6">
          <p className="mb-3 px-3 text-[0.6875rem] font-semibold tracking-[0.14em] text-sidebar-foreground/60 uppercase">Điều hướng</p>
          <OwnerNavigationLinks onNavigate={() => setOpen(false)} />
        </div>
      </SheetContent>
    </Sheet>
  )
}

export { OwnerDashboardMobileNavigation, OwnerDashboardTopNavigation }
