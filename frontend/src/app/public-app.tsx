import { lazy, Suspense } from "react"
import { Navigate, Route, Routes } from "react-router"

import { AppShell } from "@/app/layout/app-shell"
import { PageLoading } from "@/app/page-loading"
import { NotFoundPage } from "@/app/pages/not-found-page"
import { ProtectedRoute } from "@/features/auth/components/protected-route"
import { OwnerProtectedRoute } from "@/features/owner-admin/components/owner-protected-route"

const SignInPage = lazy(() => import("@/features/auth/pages/sign-in-page").then((module) => ({ default: module.SignInPage })))
const OwnerPlatformPage = lazy(() => import("@/features/owner-admin/pages/owner-platform-page").then((module) => ({ default: module.OwnerPlatformPage })))
const OwnerDashboardPage = lazy(() => import("@/features/owner-admin/pages/owner-dashboard-page").then((module) => ({ default: module.OwnerDashboardPage })))
const PermissionSettingsPage = lazy(() => import("@/features/owner-admin/pages/permission-settings-page").then((module) => ({ default: module.PermissionSettingsPage })))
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

function suspended(element: React.ReactNode) { return <Suspense fallback={<PageLoading />}>{element}</Suspense> }

function PublicApp() {
  return <Routes>
    <Route path="/" element={<Navigate to="/dashboard" replace />} />
    <Route path="/sign-in" element={suspended(<SignInPage />)} />
    <Route path="/owner/sign-in" element={suspended(<OwnerSignInPage />)} />
    <Route path="/owner/migration/webauthn/invitation" element={suspended(<OwnerInvitationPage />)} />
    <Route path="/owner/migration/webauthn/recovery" element={suspended(<OwnerRecoveryPage />)} />
    <Route path="/workforce/migration/webauthn/invitation" element={suspended(<WorkforceInvitationPage />)} />
    <Route path="/workforce/migration/webauthn/recovery" element={suspended(<WorkforceRecoveryPage />)} />
    <Route element={<OwnerProtectedRoute />}>
      <Route path="/owner/dashboard" element={suspended(<OwnerDashboardPage />)} />
      <Route path="/owner/administration" element={suspended(<OwnerPlatformPage />)} />
      <Route path="/owner/settings/permissions" element={suspended(<PermissionSettingsPage />)} />
      <Route path="/owner/growth" element={suspended(<OwnerGrowthPage />)} />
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
        <Route path="/menu" element={suspended(<CatalogAdminPage />)} />
        <Route path="*" element={<NotFoundPage />} />
      </Route>
    </Route>
  </Routes>
}

export { PublicApp }
