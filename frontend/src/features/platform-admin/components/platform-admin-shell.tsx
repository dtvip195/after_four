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
    return <NavLink key={item.id} to={`/platform/administration/${item.id}`} onClick={close} className={({ isActive }) => cn("flex min-h-10 items-center gap-3 rounded-lg px-3 text-sm font-medium text-slate-400 transition-colors hover:bg-white/5 hover:text-slate-100 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-emerald-400", isActive && "bg-emerald-400/10 text-emerald-300")}><Icon className="size-4" /><span>{item.label}</span></NavLink>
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

  return <div className="min-h-svh bg-[#0f1518] text-slate-100">
    <aside className="fixed inset-y-0 left-0 hidden w-64 border-r border-white/8 bg-[#131b1f] p-4 lg:flex lg:flex-col">
      <div className="mb-7 flex items-center gap-3 px-2 py-2"><span className="grid size-9 place-items-center rounded-lg bg-emerald-400/10 text-emerald-300"><ShieldCheck className="size-5" /></span><div><p className="text-sm font-semibold">AFTER FOUR</p><p className="font-mono text-[10px] tracking-[0.16em] text-slate-500 uppercase">QUẢN TRỊ NỀN TẢNG</p></div></div>
      <NavigationItems />
      <div className="mt-auto space-y-3 border-t border-white/8 pt-4"><div className="px-2 text-xs text-slate-500"><p className="truncate font-mono">{session?.rootIdentityId}</p><p className={commandReady ? "mt-1 text-emerald-400" : "mt-1 text-amber-300"}>{commandReady ? "Sẵn sàng thực hiện lệnh" : "Cần xác thực lại"}</p></div><Button variant="ghost" className="w-full justify-start text-slate-400 hover:bg-white/5 hover:text-slate-100" onClick={() => void exit()}><LogOut />Đăng xuất</Button></div>
    </aside>
    <header className="sticky top-0 z-20 flex h-14 items-center justify-between border-b border-white/8 bg-[#0f1518]/95 px-4 backdrop-blur lg:ml-64 lg:px-8"><div className="flex items-center gap-3 lg:hidden"><Sheet open={mobileOpen} onOpenChange={setMobileOpen}><SheetTrigger asChild><Button size="icon" variant="ghost" aria-label="Mở điều hướng"><Menu /></Button></SheetTrigger><SheetContent side="left" className="border-white/10 bg-[#131b1f] text-slate-100"><SheetTitle className="mb-6 flex items-center gap-2 text-slate-100"><ShieldCheck className="text-emerald-300" />Quản trị nền tảng</SheetTitle><NavigationItems close={() => setMobileOpen(false)} /></SheetContent></Sheet><span className="text-sm font-semibold">Quản trị nền tảng</span></div><div className="ml-auto flex items-center gap-2 text-xs text-slate-500"><span className="size-2 rounded-full bg-emerald-400" />Phạm vi quản trị nền tảng</div></header>
    <main className="lg:ml-64"><Outlet /></main>
  </div>
}

export { PlatformAdminShell }
