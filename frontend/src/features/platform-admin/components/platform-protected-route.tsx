import { LoaderCircle, ShieldCheck } from "lucide-react"
import { Navigate, Outlet, useLocation } from "react-router"

import { usePlatformAuth } from "@/features/platform-admin/platform-auth-context"

function PlatformProtectedRoute() {
  const { loading, session } = usePlatformAuth()
  const location = useLocation()
  if (loading) return <main role="status" className="grid min-h-svh place-items-center bg-[#101619] text-slate-100"><div className="flex items-center gap-3"><LoaderCircle className="size-5 animate-spin text-emerald-400" /><ShieldCheck className="size-5" />Verifying privileged session…</div></main>
  if (!session) return <Navigate to="/platform/sign-in" replace state={{ from: location.pathname }} />
  return <Outlet />
}

export { PlatformProtectedRoute }
