import { Bell, ChartNoAxesCombined, ClipboardList, LayoutDashboard, Menu, Settings2, Store, UsersRound } from "lucide-react"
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
] as const

function isActivePath(currentPath: string, currentHash: string, href: string) {
  const [path, hash] = href.split("#")
  return currentPath === path && (hash ? currentHash === `#${hash}` : currentHash === "")
}

function OwnerNavigationLinks({ onNavigate }: { onNavigate?: () => void }) {
  const location = useLocation()

  return (
    <nav aria-label="Điều hướng quản trị thương hiệu" className="space-y-1">
      {navigationItems.map(({ label, href, icon: Icon }) => {
        const active = isActivePath(location.pathname, location.hash, href)
        return (
          <Link
            key={href}
            to={href}
            onClick={onNavigate}
            aria-current={active ? "page" : undefined}
            className={[
              "group flex min-h-target items-center gap-3 rounded-xl px-3 text-sm font-medium outline-none transition-colors",
              "focus-visible:ring-2 focus-visible:ring-sidebar-ring focus-visible:ring-offset-2 focus-visible:ring-offset-sidebar",
              active
                ? "bg-sidebar-primary text-sidebar-primary-foreground shadow-xs"
                : "text-sidebar-foreground/70 hover:bg-sidebar-accent hover:text-sidebar-accent-foreground",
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

function OwnerDashboardSidebar() {
  return (
    <aside
      aria-label="Thanh điều hướng chủ sở hữu"
      className="sticky top-16 hidden h-[calc(100svh-4rem)] w-60 shrink-0 flex-col border-r border-sidebar-border bg-sidebar text-sidebar-foreground lg:flex"
    >
      <div className="min-h-0 flex-1 overflow-y-auto px-3 py-5">
        <p className="mb-3 px-3 text-[0.6875rem] font-semibold tracking-[0.14em] text-muted-foreground uppercase">
          Điều hướng
        </p>
        <OwnerNavigationLinks />
      </div>
    </aside>
  )
}

function OwnerDashboardMobileNavigation() {
  const [open, setOpen] = useState(false)

  return (
    <Sheet open={open} onOpenChange={setOpen}>
      <SheetTrigger asChild>
        <Button type="button" variant="outline" size="icon" className="min-h-target min-w-target lg:hidden" aria-label="Mở điều hướng chủ sở hữu">
          <Menu aria-hidden="true" />
        </Button>
      </SheetTrigger>
      <SheetContent side="left" className="w-[min(20rem,calc(100vw-2rem))] gap-0 bg-sidebar p-0 text-sidebar-foreground sm:max-w-xs">
        <SheetHeader className="border-b border-sidebar-border px-5 py-5 text-left">
          <SheetTitle className="pr-10 text-sidebar-foreground">Điều hướng chủ sở hữu</SheetTitle>
          <SheetDescription className="text-sidebar-foreground/60">Các khu vực quản trị thương hiệu</SheetDescription>
        </SheetHeader>
        <div className="flex-1 px-3 py-6">
          <p className="mb-3 px-3 text-[0.6875rem] font-semibold tracking-[0.14em] text-sidebar-foreground/60 uppercase">Điều hướng</p>
          <OwnerNavigationLinks onNavigate={() => setOpen(false)} />
        </div>
      </SheetContent>
    </Sheet>
  )
}

export { OwnerDashboardMobileNavigation, OwnerDashboardSidebar }
