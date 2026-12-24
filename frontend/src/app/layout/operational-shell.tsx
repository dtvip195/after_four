import type { ReactNode } from "react"
import { Coffee, Palette } from "lucide-react"
import { Link } from "react-router"

import { AppHeader } from "@/app/layout/app-header"
import { ApplicationNavigation } from "@/app/navigation/application-navigation"
import { Button } from "@/components/ui/button"

type OperationalShellProps = {
  children: ReactNode
  pageTitle: string
  posWorkspace?: boolean
}

function OperationalShell({ children, pageTitle, posWorkspace = false }: OperationalShellProps) {
  return (
    <div className={posWorkspace
      ? "operational-workspace pos-workspace flex h-dvh min-w-0 overflow-hidden bg-background text-foreground"
      : "operational-workspace flex min-h-svh min-w-0 bg-background text-foreground"}>
      <a
        href="#main-content"
        className="fixed top-2 left-2 z-50 -translate-y-20 rounded-lg bg-primary px-4 py-2 text-sm font-medium text-primary-foreground outline-none transition-transform focus:translate-y-0 focus:ring-2 focus:ring-ring focus:ring-offset-2"
      >
        Chuyển đến nội dung chính
      </a>
      {!posWorkspace && <aside className="hidden w-60 shrink-0 flex-col border-r border-sidebar-border bg-sidebar lg:flex">
        <div className="flex h-12 shrink-0 items-center gap-2 border-b border-sidebar-border px-4">
          <Coffee aria-hidden="true" className="size-4 shrink-0 text-sidebar-primary" />
          <div className="min-w-0"><p className="truncate text-xs font-bold tracking-[0.14em] text-sidebar-primary">AFTER FOUR</p><p className="truncate text-[11px] text-sidebar-foreground/70">Vận hành chi nhánh</p></div>
        </div>
        <div className="min-h-0 flex-1 overflow-y-auto px-2.5 py-3"><ApplicationNavigation mode="responsive" /></div>
        <div className="border-t border-sidebar-border p-2.5"><Button asChild variant="ghost" className="h-8 w-full justify-start gap-2 px-2.5 text-xs text-sidebar-foreground hover:bg-sidebar-accent hover:text-sidebar-accent-foreground"><Link to="/design-system"><Palette aria-hidden="true" className="size-4" />Hệ thống thiết kế</Link></Button></div>
      </aside>}
      <div className="flex min-h-0 min-w-0 flex-1 flex-col">
        <AppHeader pageTitle={pageTitle} posWorkspace={posWorkspace} operationalWorkspace />
        <main
          id="main-content"
          className={posWorkspace
            ? "flex min-h-0 min-w-0 flex-1 flex-col overflow-hidden p-2"
            : "min-w-0 flex-1 overflow-y-auto px-4 py-8 sm:px-6 md:py-10 lg:px-8"}
        >
          <div className={posWorkspace
            ? "mx-auto flex min-h-0 w-full max-w-[96rem] flex-1 flex-col"
            : "mx-auto w-full max-w-[96rem]"}
          >
            {children}
          </div>
        </main>
      </div>
    </div>
  )
}

export { OperationalShell }
