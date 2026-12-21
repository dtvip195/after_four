import { Outlet, useLocation } from "react-router"

import { ApplicationErrorBoundary } from "@/app/components/application-error-boundary"
import { findNavigationItem } from "@/app/navigation/navigation-config"
import { OperationalShell } from "@/app/layout/operational-shell"
import { PosBranchScopeProvider } from "@/features/pos/pos-branch-scope-provider"
import { PosRefreshProvider } from "@/features/pos/pos-refresh-provider"

function AppShell() {
  const location = useLocation()
  const navigationItem = findNavigationItem(location.pathname)
  const pageTitle = navigationItem?.title ?? "Không tìm thấy trang"
  const posWorkspace = location.pathname === "/pos"

  return (
    <PosBranchScopeProvider>
    <PosRefreshProvider>
    <OperationalShell pageTitle={pageTitle} posWorkspace={posWorkspace}>
      <ApplicationErrorBoundary key={location.pathname}><Outlet /></ApplicationErrorBoundary>
    </OperationalShell>
    </PosRefreshProvider>
    </PosBranchScopeProvider>
  )
}

export { AppShell }
