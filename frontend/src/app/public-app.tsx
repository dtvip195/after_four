import { lazy, Suspense } from "react"
import { Navigate, Route, Routes } from "react-router"

import { AppShell } from "@/app/layout/app-shell"
import { PageLoading } from "@/app/page-loading"
import { NotFoundPage } from "@/app/pages/not-found-page"
import { ProtectedRoute } from "@/features/auth/components/protected-route"
import { BrandOperationalProtectedRoute } from "@/features/auth/components/brand-operational-protected-route"
import { CapabilityProtectedRoute } from "@/features/auth/components/capability-protected-route"
import { BrandOperationalLandingRoute } from "@/features/auth/components/brand-operational-landing-route"
import { OwnerProtectedRoute } from "@/features/owner-admin/components/owner-protected-route"

const SignInPage = lazy(() => import("@/features/auth/pages/sign-in-page").then((module) => ({ default: module.SignInPage })))
const OwnerDashboardPage = lazy(() => import("@/features/owner-admin/pages/owner-dashboard-page").then((module) => ({ default: module.OwnerDashboardPage })))
const PermissionSettingsPage = lazy(() => import("@/features/owner-admin/pages/permission-settings-page").then((module) => ({ default: module.PermissionSettingsPage })))
const OwnerSignInPage = lazy(() => import("@/features/owner-admin/pages/owner-sign-in-page").then((module) => ({ default: module.OwnerSignInPage })))
const OwnerInvitationPage = lazy(() => import("@/features/owner-admin/pages/owner-invitation-page").then((module) => ({ default: module.OwnerInvitationPage })))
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
const OwnerGrowthPage = lazy(() => import("@/features/owner-admin/pages/owner-growth-page").then((module) => ({ default: module.OwnerGrowthPage })))
const OwnerNotificationsPage = lazy(() => import("@/features/owner-admin/pages/owner-notifications-page").then((module) => ({ default: module.OwnerNotificationsPage })))
const OwnerCatalogPage = lazy(() => import("@/features/owner-admin/pages/owner-catalog-page").then((module) => ({ default: module.OwnerCatalogPage })))
const OwnerCustomersPage = lazy(() => import("@/features/owner-admin/pages/owner-customers-page").then((module) => ({ default: module.OwnerCustomersPage })))
const OwnerInventoryPage = lazy(() => import("@/features/owner-admin/pages/owner-inventory-page").then((module) => ({ default: module.OwnerInventoryPage })))
const OwnerBranchesPage = lazy(() => import("@/features/owner-admin/pages/owner-branches-page").then((module) => ({ default: module.OwnerBranchesPage })))
const OwnerEmployeesPage = lazy(() => import("@/features/owner-admin/pages/owner-employees-page").then((module) => ({ default: module.OwnerEmployeesPage })))
const InventoryPage = lazy(() => import("@/features/inventory/pages/inventory-page").then((module) => ({ default: module.InventoryPage })))

function suspended(element: React.ReactNode) { return <Suspense fallback={<PageLoading />}>{element}</Suspense> }
function authorized(capability: string, element: React.ReactNode) {
  return <CapabilityProtectedRoute capability={capability}>{suspended(element)}</CapabilityProtectedRoute>
}

function PublicApp() {
  return <div className="public-theme min-h-svh bg-background text-foreground">
    <Routes>
    <Route path="/" element={<Navigate to="/start" replace />} />
    <Route path="/sign-in" element={suspended(<SignInPage />)} />
    <Route path="/owner/sign-in" element={suspended(<OwnerSignInPage />)} />
    <Route path="/owner/invitation" element={suspended(<OwnerInvitationPage />)} />
    <Route path="/workforce/invitation" element={suspended(<WorkforceInvitationPage />)} />
    <Route path="/workforce/recovery" element={suspended(<WorkforceRecoveryPage />)} />
    <Route element={<OwnerProtectedRoute />}>
      <Route path="/owner/dashboard" element={suspended(<OwnerDashboardPage />)} />
      <Route path="/owner/menu" element={suspended(<OwnerCatalogPage />)} />
      <Route path="/owner/administration" element={<Navigate to="/owner/branches" replace />} />
      <Route path="/owner/branches" element={suspended(<OwnerBranchesPage />)} />
      <Route path="/owner/employees" element={suspended(<OwnerEmployeesPage />)} />
      <Route path="/owner/settings/permissions" element={suspended(<PermissionSettingsPage />)} />
      <Route path="/owner/growth" element={suspended(<OwnerGrowthPage />)} />
      <Route path="/owner/notifications" element={suspended(<OwnerNotificationsPage />)} />
      <Route path="/owner/customers" element={suspended(<OwnerCustomersPage />)} />
      <Route path="/owner/inventory" element={suspended(<OwnerInventoryPage />)} />
      <Route path="/owner/cost" element={suspended(<OwnerInventoryPage initialTab="cost" />)} />
    </Route>
    <Route element={<ProtectedRoute />}>
      <Route path="/design-system" element={suspended(<DesignSystemPage />)} />
    </Route>
    <Route element={<BrandOperationalProtectedRoute />}>
      <Route element={<AppShell />}>
        <Route path="/start" element={<BrandOperationalLandingRoute />} />
        <Route path="/manager/workforce-invitations" element={authorized("workforce.staff.manage", <ManagerWorkforceInvitationPage />)} />
        <Route path="/dashboard" element={authorized("pos.orders.read", <OperationsDashboardPage />)} />
        <Route path="/pos" element={authorized("pos.orders.create", <PosPage />)} />
        <Route path="/orders" element={authorized("pos.orders.read", <OrdersPage />)} />
        <Route path="/kitchen" element={authorized("pos.preparation.work.read", <KitchenPage />)} />
        <Route path="/preparation" element={<Navigate to="/kitchen" replace />} />
        <Route path="/service" element={authorized("pos.preparation.handoff.read", <ServiceOperationsPage />)} />
        <Route path="/handoff" element={<Navigate to="/service" replace />} />
        <Route path="/availability" element={authorized("pos.catalog.availability.read", <AvailabilityPage />)} />
        <Route path="/sold-out" element={<Navigate to="/availability" replace />} />
        {/* Legacy operational deep-link remains available under the shared shell; new navigation points to Owner Platform. */}
        <Route path="/inventory" element={authorized("pos.inventory.read", <InventoryPage />)} />
        <Route path="/customers" element={<Navigate to="/owner/customers" replace />} />
        <Route path="/cash" element={authorized("pos.cash.sessions.read", <CashSessionPage />)} />
        <Route path="/daily-closing" element={authorized("pos.reporting.daily_close.read", <DailyClosingPage />)} />
        <Route path="/day-close" element={<Navigate to="/daily-closing" replace />} />
        <Route path="/notifications" element={suspended(<WorkforceNotificationsPage />)} />
        <Route path="/menu" element={<Navigate to="/owner/menu" replace />} />
        <Route path="*" element={<NotFoundPage />} />
      </Route>
    </Route>
    </Routes>
  </div>
}

export { PublicApp }
