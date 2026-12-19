import { Bell, ChartNoAxesCombined, LayoutDashboard, LogOut, Menu, Settings2, Store, UsersRound } from "lucide-react"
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

type OwnerDashboardNavigationProps = {
  onSignOut: () => void
}

const navigationItems = [
  { label: "Tổng quan", href: "/owner/dashboard", icon: LayoutDashboard },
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

function OwnerDashboardSidebar({ onSignOut }: OwnerDashboardNavigationProps) {
  return (
    <aside
      aria-label="Thanh điều hướng chủ sở hữu"
      className="sticky top-0 hidden h-svh w-64 shrink-0 flex-col border-r border-sidebar-border bg-sidebar text-sidebar-foreground md:flex"
    >
      <div className="border-b border-sidebar-border px-5 py-5">
        <Link
          to="/owner/dashboard"
          aria-label="AFTER FOUR · Tổng quan chủ sở hữu"
          className="flex items-center gap-3 rounded-xl outline-none focus-visible:ring-2 focus-visible:ring-sidebar-ring"
        >
          <span className="grid size-10 shrink-0 place-items-center rounded-xl bg-sidebar-primary text-sidebar-primary-foreground">
            <Store aria-hidden="true" className="size-5" />
          </span>
          <span className="min-w-0">
            <span className="block text-sm font-bold tracking-[0.16em] text-brand-clay">AFTER FOUR</span>
            <span className="mt-1 block truncate text-xs text-muted-foreground">Không gian chủ sở hữu</span>
          </span>
        </Link>
      </div>

      <div className="min-h-0 flex-1 overflow-y-auto px-3 py-6">
        <p className="mb-3 px-3 text-[0.6875rem] font-semibold tracking-[0.14em] text-muted-foreground uppercase">
          Quản trị thương hiệu
        </p>
        <OwnerNavigationLinks />
      </div>

      <div className="border-t border-sidebar-border p-3">
        <Button
          type="button"
          variant="ghost"
          className="min-h-target w-full justify-start gap-3 px-3 text-sidebar-foreground/70 hover:bg-sidebar-accent hover:text-sidebar-accent-foreground"
          onClick={onSignOut}
        >
          <LogOut aria-hidden="true" className="size-4" />
          Đăng xuất
        </Button>
      </div>
    </aside>
  )
}

function OwnerDashboardMobileNavigation({ onSignOut }: OwnerDashboardNavigationProps) {
  const [open, setOpen] = useState(false)

  return (
    <Sheet open={open} onOpenChange={setOpen}>
      <SheetTrigger asChild>
        <Button type="button" variant="outline" size="icon" className="min-h-target min-w-target md:hidden" aria-label="Mở điều hướng chủ sở hữu">
          <Menu aria-hidden="true" />
        </Button>
      </SheetTrigger>
      <SheetContent side="left" className="w-[min(20rem,calc(100vw-2rem))] gap-0 bg-sidebar p-0 text-sidebar-foreground sm:max-w-xs">
        <SheetHeader className="border-b border-sidebar-border px-5 py-5 text-left">
          <SheetTitle className="flex items-center gap-3 pr-10 text-sidebar-foreground">
            <span className="grid size-10 shrink-0 place-items-center rounded-xl bg-sidebar-primary text-sidebar-primary-foreground">
              <Store aria-hidden="true" className="size-5" />
            </span>
            AFTER FOUR
          </SheetTitle>
          <SheetDescription className="text-sidebar-foreground/60">Không gian quản trị thương hiệu</SheetDescription>
        </SheetHeader>
        <div className="flex-1 px-3 py-6">
          <p className="mb-3 px-3 text-[0.6875rem] font-semibold tracking-[0.14em] text-sidebar-foreground/60 uppercase">Quản trị thương hiệu</p>
          <OwnerNavigationLinks onNavigate={() => setOpen(false)} />
        </div>
        <div className="border-t border-sidebar-border p-3">
          <Button
            type="button"
            variant="ghost"
            className="min-h-target w-full justify-start gap-3 px-3 text-sidebar-foreground/70 hover:bg-sidebar-accent hover:text-sidebar-accent-foreground"
            onClick={() => {
              setOpen(false)
              onSignOut()
            }}
          >
            <LogOut aria-hidden="true" className="size-4" />
            Đăng xuất
          </Button>
        </div>
      </SheetContent>
    </Sheet>
  )
}

export { OwnerDashboardMobileNavigation, OwnerDashboardSidebar }
