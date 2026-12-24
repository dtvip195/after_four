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
    return <NavLink key={item.id} to={`/platform/administration/${item.id}`} onClick={close} className={({ isActive }) => cn("flex min-h-9 items-center gap-2 rounded-lg px-2.5 text-[13px] font-medium text-muted-foreground transition-colors hover:bg-accent hover:text-accent-foreground focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring", isActive && "bg-secondary text-secondary-foreground shadow-xs")}><Icon aria-hidden="true" className="size-4" /><span>{item.label}</span></NavLink>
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

  return <div className="min-h-svh bg-background text-foreground">
    <aside className="fixed inset-y-0 left-0 hidden w-60 border-r border-border bg-card px-3 py-3 shadow-xs lg:flex lg:flex-col">
      <div className="mb-5 flex items-center gap-2 px-2 py-2"><span className="grid size-8 place-items-center rounded-lg bg-secondary text-secondary-foreground"><ShieldCheck aria-hidden="true" className="size-4" /></span><div><p className="text-xs font-bold tracking-[0.12em]">AFTER FOUR</p><p className="font-mono text-[10px] tracking-[0.12em] text-muted-foreground uppercase">QUẢN TRỊ NỀN TẢNG</p></div></div>
      <NavigationItems />
      <div className="mt-auto space-y-2 border-t border-border pt-3"><div className="px-2 text-xs text-muted-foreground"><p className="truncate font-mono">{session?.rootIdentityId}</p><p className={commandReady ? "mt-1 text-success-foreground" : "mt-1 text-warning-foreground"}>{commandReady ? "Sẵn sàng thực hiện lệnh" : "Cần xác thực lại"}</p></div><Button size="sm" variant="ghost" className="w-full justify-start text-muted-foreground hover:bg-accent hover:text-foreground" onClick={() => void exit()}><LogOut aria-hidden="true" />Đăng xuất</Button></div>
    </aside>
    <header className="sticky top-0 z-20 flex min-h-12 items-center justify-between border-b border-border bg-card/95 px-3 shadow-xs backdrop-blur lg:ml-60 lg:px-5"><div className="flex items-center gap-2 lg:hidden"><Sheet open={mobileOpen} onOpenChange={setMobileOpen}><SheetTrigger asChild><Button size="icon" variant="outline" aria-label="Mở điều hướng"><Menu aria-hidden="true" /></Button></SheetTrigger><SheetContent side="left" className="border-border bg-card text-foreground"><SheetTitle className="mb-5 flex items-center gap-2 text-foreground"><ShieldCheck aria-hidden="true" className="text-primary" />Quản trị nền tảng</SheetTitle><NavigationItems close={() => setMobileOpen(false)} /></SheetContent></Sheet><span className="text-sm font-semibold">Quản trị nền tảng</span></div><div className="ml-auto flex items-center gap-2 text-xs text-muted-foreground"><span className="size-2 rounded-full bg-success-foreground" />Phạm vi quản trị nền tảng</div></header>
    <main className="lg:ml-60"><Outlet /></main>
  </div>
}

export { PlatformAdminShell }
