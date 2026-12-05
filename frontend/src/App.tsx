import { lazy, Suspense } from "react"
import { Coffee } from "lucide-react"
import { Navigate, Route, Routes } from "react-router"

import { AppShell } from "@/app/layout/app-shell"
import { NotFoundPage } from "@/app/pages/not-found-page"
import { ProtectedRoute } from "@/features/auth/components/protected-route"
import { SignInPage } from "@/features/auth/pages/sign-in-page"

const DesignSystemPage = lazy(() => import("@/app/design-system/design-system-page").then((module) => ({ default: module.DesignSystemPage })))
const PosPage = lazy(() => import("@/features/pos/pages/pos-page").then((module) => ({ default: module.PosPage })))
const OrdersPage = lazy(() => import("@/features/pos/pages/orders-page").then((module) => ({ default: module.OrdersPage })))
const KitchenPage = lazy(() => import("@/features/pos/pages/kitchen-page").then((module) => ({ default: module.KitchenPage })))
const OperationsDashboardPage = lazy(() => import("@/features/pos/pages/operations-dashboard-page").then((module) => ({ default: module.OperationsDashboardPage })))
const CatalogAdminPage = lazy(() => import("@/features/catalog/pages/catalog-admin-page").then((module) => ({ default: module.CatalogAdminPage })))

function PageLoading() {
  return <main role="status" className="flex min-h-svh items-center justify-center bg-background p-6 text-foreground"><div className="flex items-center gap-3 text-sm font-medium"><Coffee aria-hidden="true" className="size-5 text-primary" />Đang tải AFTER FOUR…</div></main>
}

function suspended(element: React.ReactNode) { return <Suspense fallback={<PageLoading />}>{element}</Suspense> }

function App() {
  return <Routes>
    <Route path="/" element={<Navigate to="/dashboard" replace />} />
    <Route path="/sign-in" element={<SignInPage />} />
    <Route element={<ProtectedRoute />}>
      <Route path="/design-system" element={suspended(<DesignSystemPage />)} />
      <Route element={<AppShell />}>
        <Route path="/dashboard" element={suspended(<OperationsDashboardPage />)} />
        <Route path="/pos" element={suspended(<PosPage />)} />
        <Route path="/orders" element={suspended(<OrdersPage />)} />
        <Route path="/kitchen" element={suspended(<KitchenPage />)} />
        <Route path="/menu" element={suspended(<CatalogAdminPage />)} />
        <Route path="*" element={<NotFoundPage />} />
      </Route>
    </Route>
  </Routes>
}

export default App
