import { Outlet, useLocation } from "react-router"

import { AppHeader } from "@/app/layout/app-header"
import { AppSidebar } from "@/app/layout/app-sidebar"
import { ApplicationErrorBoundary } from "@/app/components/application-error-boundary"
import { findNavigationItem } from "@/app/navigation/navigation-config"
import { PosBranchScopeProvider } from "@/features/pos/pos-branch-scope-provider"
import { CommandOutcomeNotice } from "@/features/pos/components/command-outcome-notice"
import { PosRefreshProvider } from "@/features/pos/pos-refresh-provider"

function AppShell() {
  const location = useLocation()
  const navigationItem = findNavigationItem(location.pathname)
  const pageTitle = navigationItem?.title ?? "Không tìm thấy trang"
  const posWorkspace = location.pathname === "/pos"

  return (
    <PosBranchScopeProvider>
    <PosRefreshProvider>
    <div className={posWorkspace ? "pos-workspace flex h-dvh min-w-0 overflow-hidden bg-background text-foreground" : "flex min-h-svh min-w-0 bg-background text-foreground"}>
      <a
        href="#main-content"
        className="fixed top-2 left-2 z-50 -translate-y-20 rounded-lg bg-primary px-4 py-2 text-sm font-medium text-primary-foreground outline-none transition-transform focus:translate-y-0 focus:ring-2 focus:ring-ring focus:ring-offset-2"
      >
        Chuyển đến nội dung chính
      </a>
      {!posWorkspace && <AppSidebar />}
      <div className="flex min-h-0 min-w-0 flex-1 flex-col">
        <AppHeader pageTitle={pageTitle} posWorkspace={posWorkspace} />
        <main id="main-content" className={posWorkspace ? "flex min-h-0 min-w-0 flex-1 flex-col overflow-hidden px-3 py-3 sm:px-5" : "min-w-0 flex-1 px-4 py-6 sm:px-5 md:py-8 lg:px-8"}>
          <div className={posWorkspace ? "mx-auto flex min-h-0 w-full max-w-[96rem] flex-1 flex-col" : "mx-auto w-full max-w-[96rem]"}>
            {!posWorkspace && <CommandOutcomeNotice />}
            <ApplicationErrorBoundary key={location.pathname}><Outlet /></ApplicationErrorBoundary>
          </div>
        </main>
      </div>
    </div>
    </PosRefreshProvider>
    </PosBranchScopeProvider>
  )
}

export { AppShell }
