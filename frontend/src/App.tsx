import { lazy, Suspense } from "react"
import { Coffee } from "lucide-react"
import { Navigate, Route, Routes } from "react-router"

import { AppShell } from "@/app/layout/app-shell"
import { NotFoundPage } from "@/app/pages/not-found-page"
import { ProtectedRoute } from "@/features/auth/components/protected-route"
import { PlatformAdminShell } from "@/features/platform-admin/components/platform-admin-shell"
import { PlatformProtectedRoute } from "@/features/platform-admin/components/platform-protected-route"
import { OwnerProtectedRoute } from "@/features/owner-admin/components/owner-protected-route"

const SignInPage = lazy(() => import("@/features/auth/pages/sign-in-page").then((module) => ({ default: module.SignInPage })))
const SecurityPage = lazy(() => import("@/features/auth/pages/security-page").then((module) => ({ default: module.SecurityPage })))
const PlatformBootstrapPage = lazy(() => import("@/features/platform-admin/pages/platform-bootstrap-page").then((module) => ({ default: module.PlatformBootstrapPage })))
const PlatformSignInPage = lazy(() => import("@/features/platform-admin/pages/platform-sign-in-page").then((module) => ({ default: module.PlatformSignInPage })))
const PlatformRecoveryPage = lazy(() => import("@/features/platform-admin/pages/platform-recovery-page").then((module) => ({ default: module.PlatformRecoveryPage })))
const OwnerAdministrationPage = lazy(() => import("@/features/owner-admin/pages/owner-administration-page").then((module) => ({ default: module.OwnerAdministrationPage })))
const OwnerInvitationPage = lazy(() => import("@/features/owner-admin/pages/owner-invitation-page").then((module) => ({ default: module.OwnerInvitationPage })))
const OwnerRecoveryPage = lazy(() => import("@/features/owner-admin/pages/owner-recovery-page").then((module) => ({ default: module.OwnerRecoveryPage })))
const OwnerSignInPage = lazy(() => import("@/features/owner-admin/pages/owner-sign-in-page").then((module) => ({ default: module.OwnerSignInPage })))
const ManagerWorkforceInvitationPage = lazy(() => import("@/features/owner-admin/pages/manager-workforce-invitation-page").then((module) => ({ default: module.ManagerWorkforceInvitationPage })))
const WorkforceInvitationPage = lazy(() => import("@/features/owner-admin/pages/workforce-invitation-page").then((module) => ({ default: module.WorkforceInvitationPage })))
const WorkforceRecoveryPage = lazy(() => import("@/features/owner-admin/pages/workforce-recovery-page").then((module) => ({ default: module.WorkforceRecoveryPage })))
const WorkforceNotificationsPage = lazy(() => import("@/features/notifications/workforce-notifications-page").then((module) => ({ default: module.WorkforceNotificationsPage })))
const DesignSystemPage = lazy(() => import("@/app/design-system/design-system-page").then((module) => ({ default: module.DesignSystemPage })))
const PosPage = lazy(() => import("@/features/pos/pages/pos-page").then((module) => ({ default: module.PosPage })))
const OrdersPage = lazy(() => import("@/features/pos/pages/orders-page").then((module) => ({ default: module.OrdersPage })))
const KitchenPage = lazy(() => import("@/features/pos/pages/kitchen-page").then((module) => ({ default: module.KitchenPage })))
const OperationsDashboardPage = lazy(() => import("@/features/pos/pages/operations-dashboard-page").then((module) => ({ default: module.OperationsDashboardPage })))
const CashSessionPage = lazy(() => import("@/features/pos/pages/cash-session-page").then((module) => ({ default: module.CashSessionPage })))
const DailyClosingPage = lazy(() => import("@/features/pos/pages/daily-closing-page").then((module) => ({ default: module.DailyClosingPage })))
const ServiceOperationsPage = lazy(() => import("@/features/pos/pages/service-operations-page").then((module) => ({ default: module.ServiceOperationsPage })))
const AvailabilityPage = lazy(() => import("@/features/pos/pages/availability-page").then((module) => ({ default: module.AvailabilityPage })))
const InventoryPage = lazy(() => import("@/features/inventory/pages/inventory-page").then((module) => ({ default: module.InventoryPage })))
const CustomersPage = lazy(() => import("@/features/customers/pages/customers-page").then((module) => ({ default: module.CustomersPage })))
const OwnerGrowthPage = lazy(() => import("@/features/owner-admin/pages/owner-growth-page").then((module) => ({ default: module.OwnerGrowthPage })))
const CatalogAdminPage = lazy(() => import("@/features/catalog/pages/catalog-admin-page").then((module) => ({ default: module.CatalogAdminPage })))
const PlatformAdministrationPage = lazy(() => import("@/features/platform-admin/pages/platform-administration-page").then((module) => ({ default: module.PlatformAdministrationPage })))

function PageLoading() {
  return <main role="status" className="flex min-h-svh items-center justify-center bg-background p-6 text-foreground"><div className="flex items-center gap-3 text-sm font-medium"><Coffee aria-hidden="true" className="size-5 text-primary" />Đang tải AFTER FOUR…</div></main>
}

function suspended(element: React.ReactNode) { return <Suspense fallback={<PageLoading />}>{element}</Suspense> }

function App() {
  return <Routes>
    <Route path="/" element={<Navigate to="/dashboard" replace />} />
    <Route path="/sign-in" element={suspended(<SignInPage />)} />
    <Route path="/platform/bootstrap" element={suspended(<PlatformBootstrapPage />)} />
    <Route path="/platform/recovery" element={suspended(<PlatformRecoveryPage />)} />
    <Route path="/platform/sign-in" element={suspended(<PlatformSignInPage />)} />
    <Route path="/owner/sign-in" element={suspended(<OwnerSignInPage />)} />
    <Route path="/owner/invitation" element={suspended(<OwnerInvitationPage />)} />
    <Route path="/owner/recovery" element={suspended(<OwnerRecoveryPage />)} />
    <Route path="/workforce/invitation" element={suspended(<WorkforceInvitationPage />)} />
    <Route path="/workforce/recovery" element={suspended(<WorkforceRecoveryPage />)} />
    <Route element={<OwnerProtectedRoute />}>
      <Route path="/owner/administration" element={suspended(<OwnerAdministrationPage />)} />
      <Route path="/owner/growth" element={suspended(<OwnerGrowthPage />)} />
    </Route>
    <Route element={<PlatformProtectedRoute />}>
      <Route element={<PlatformAdminShell />}>
        <Route path="/platform/administration" element={<Navigate to="/platform/administration/overview" replace />} />
        <Route path="/platform/administration/:section" element={suspended(<PlatformAdministrationPage />)} />
      </Route>
    </Route>
    <Route element={<ProtectedRoute />}>
      <Route path="/design-system" element={suspended(<DesignSystemPage />)} />
      <Route path="/manager/workforce-invitations" element={suspended(<ManagerWorkforceInvitationPage />)} />
      <Route element={<AppShell />}>
        <Route path="/dashboard" element={suspended(<OperationsDashboardPage />)} />
        <Route path="/pos" element={suspended(<PosPage />)} />
        <Route path="/orders" element={suspended(<OrdersPage />)} />
        <Route path="/kitchen" element={suspended(<KitchenPage />)} />
        <Route path="/service" element={suspended(<ServiceOperationsPage />)} />
        <Route path="/availability" element={suspended(<AvailabilityPage />)} />
        <Route path="/inventory" element={suspended(<InventoryPage />)} />
        <Route path="/customers" element={suspended(<CustomersPage />)} />
        <Route path="/cash" element={suspended(<CashSessionPage />)} />
        <Route path="/daily-closing" element={suspended(<DailyClosingPage />)} />
        <Route path="/notifications" element={suspended(<WorkforceNotificationsPage />)} />
        <Route path="/security" element={suspended(<SecurityPage />)} />
        <Route path="/menu" element={suspended(<CatalogAdminPage />)} />
        <Route path="*" element={<NotFoundPage />} />
      </Route>
    </Route>
  </Routes>
}

export default App
