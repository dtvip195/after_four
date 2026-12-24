import { lazy, Suspense } from "react"
import { Navigate, Route, Routes } from "react-router"

import { PageLoading } from "@/app/page-loading"
import { PlatformAdminShell } from "@/features/platform-admin/components/platform-admin-shell"
import { PlatformProtectedRoute } from "@/features/platform-admin/components/platform-protected-route"

const PlatformBootstrapPage = lazy(() => import("@/features/platform-admin/pages/platform-bootstrap-page").then((module) => ({ default: module.PlatformBootstrapPage })))
const PlatformSignInPage = lazy(() => import("@/features/platform-admin/pages/platform-sign-in-page").then((module) => ({ default: module.PlatformSignInPage })))
const PlatformRecoveryPage = lazy(() => import("@/features/platform-admin/pages/platform-recovery-page").then((module) => ({ default: module.PlatformRecoveryPage })))
const PlatformAdministrationPage = lazy(() => import("@/features/platform-admin/pages/platform-administration-page").then((module) => ({ default: module.PlatformAdministrationPage })))

function suspended(element: React.ReactNode) { return <Suspense fallback={<PageLoading />}>{element}</Suspense> }

function PlatformRootApp() {
  return <div className="platform-root min-h-svh bg-background text-foreground">
    <Routes>
    <Route path="/platform/bootstrap" element={suspended(<PlatformBootstrapPage />)} />
    <Route path="/platform/recovery" element={suspended(<PlatformRecoveryPage />)} />
    <Route path="/platform/sign-in" element={suspended(<PlatformSignInPage />)} />
    <Route element={<PlatformProtectedRoute />}>
      <Route element={<PlatformAdminShell />}>
        <Route path="/platform/administration" element={<Navigate to="/platform/administration/overview" replace />} />
        <Route path="/platform/administration/:section" element={suspended(<PlatformAdministrationPage />)} />
      </Route>
    </Route>
    <Route path="*" element={<Navigate to="/platform/sign-in" replace />} />
    </Routes>
  </div>
}

export { PlatformRootApp }
