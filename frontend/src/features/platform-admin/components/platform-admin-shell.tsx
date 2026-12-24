import { LogOut, Menu, ShieldCheck } from "lucide-react"
import { useState } from "react"
import { NavLink, Outlet, useNavigate } from "react-router"

import { Button } from "@/components/ui/button"
import { Sheet, SheetContent, SheetTitle, SheetTrigger } from "@/components/ui/sheet"
import { usePlatformAuth } from "@/features/platform-admin/platform-auth-context"
import { platformNavigation } from "@/features/platform-admin/platform-navigation"
import { cn } from "@/lib/utils"

function NavigationItems({ close }: { close?: () => void }) {
  return <nav aria-label="Quản trị nền tảng" className="space-y-1">{platformNavigation.map((item) => {
    const Icon = item.icon
    return <NavLink key={item.id} to={`/platform/administration/${item.id}`} onClick={close} className={({ isActive }) => cn("flex min-h-11 items-center gap-3 rounded-lg px-3 text-sm font-medium text-platform-muted-foreground transition-colors hover:bg-accent hover:text-accent-foreground focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring", isActive && "bg-secondary text-secondary-foreground shadow-xs")}><Icon aria-hidden="true" className="size-4" /><span>{item.label}</span></NavLink>
  })}</nav>
}

function PlatformAdminShell() {
  const [mobileOpen, setMobileOpen] = useState(false)
  const { session, commandReady, signOut } = usePlatformAuth()
  const navigate = useNavigate()

  async function exit() {
    await signOut()
    navigate("/platform/sign-in", { replace: true })
  }

  return <div className="min-h-svh bg-platform-background text-platform-ink">
    <aside className="fixed inset-y-0 left-0 hidden w-72 border-r border-platform-border bg-platform-surface p-5 shadow-xs lg:flex lg:flex-col">
      <div className="mb-8 flex items-center gap-3 px-2 py-2"><span className="grid size-10 place-items-center rounded-xl bg-secondary text-secondary-foreground"><ShieldCheck aria-hidden="true" className="size-5" /></span><div><p className="text-sm font-bold">AFTER FOUR</p><p className="font-mono text-[10px] tracking-[0.16em] text-platform-muted-foreground uppercase">QUẢN TRỊ NỀN TẢNG</p></div></div>
      <NavigationItems />
      <div className="mt-auto space-y-3 border-t border-platform-border pt-4"><div className="px-2 text-xs text-platform-muted-foreground"><p className="truncate font-mono">{session?.rootIdentityId}</p><p className={commandReady ? "mt-1 text-platform-success" : "mt-1 text-platform-warning"}>{commandReady ? "Sẵn sàng thực hiện lệnh" : "Cần xác thực lại"}</p></div><Button variant="ghost" className="w-full justify-start text-platform-muted-foreground hover:bg-accent hover:text-foreground" onClick={() => void exit()}><LogOut aria-hidden="true" />Đăng xuất</Button></div>
    </aside>
    <header className="sticky top-0 z-20 flex min-h-16 items-center justify-between border-b border-platform-border bg-platform-surface/95 px-4 shadow-xs backdrop-blur lg:ml-72 lg:px-8"><div className="flex items-center gap-3 lg:hidden"><Sheet open={mobileOpen} onOpenChange={setMobileOpen}><SheetTrigger asChild><Button size="icon" variant="outline" aria-label="Mở điều hướng"><Menu aria-hidden="true" /></Button></SheetTrigger><SheetContent side="left" className="border-platform-border bg-platform-surface text-platform-ink"><SheetTitle className="mb-6 flex items-center gap-2 text-foreground"><ShieldCheck aria-hidden="true" className="text-primary" />Quản trị nền tảng</SheetTitle><NavigationItems close={() => setMobileOpen(false)} /></SheetContent></Sheet><span className="text-sm font-semibold">Quản trị nền tảng</span></div><div className="ml-auto flex items-center gap-2 text-xs text-platform-muted-foreground"><span className="size-2 rounded-full bg-platform-success" />Phạm vi quản trị nền tảng</div></header>
    <main className="lg:ml-72"><Outlet /></main>
  </div>
}

export { PlatformAdminShell }
