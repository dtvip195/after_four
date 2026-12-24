import type { ReactNode } from "react"

import { AppHeader } from "@/app/layout/app-header"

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
      <div className="flex min-h-0 min-w-0 flex-1 flex-col">
        <AppHeader pageTitle={pageTitle} posWorkspace={posWorkspace} operationalWorkspace />
        <main
          id="main-content"
          className={posWorkspace
            ? "flex min-h-0 min-w-0 flex-1 flex-col overflow-hidden px-3 py-3 sm:px-5"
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
