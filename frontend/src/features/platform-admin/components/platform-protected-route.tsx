import { LoaderCircle, ShieldCheck } from "lucide-react"
import { Navigate, Outlet, useLocation } from "react-router"

import { usePlatformAuth } from "@/features/platform-admin/platform-auth-context"

function PlatformProtectedRoute() {
  const { loading, session } = usePlatformAuth()
  const location = useLocation()
  if (loading) return <main role="status" className="platform-root grid min-h-svh place-items-center bg-background text-foreground"><div className="flex items-center gap-3"><LoaderCircle aria-hidden="true" className="size-5 animate-spin text-primary" /><ShieldCheck aria-hidden="true" className="size-5" />Đang xác minh phiên quản trị nền tảng…</div></main>
  if (!session) return <Navigate to="/platform/sign-in" replace state={{ from: location.pathname }} />
  return <Outlet />
}

export { PlatformProtectedRoute }
