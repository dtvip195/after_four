import { Coffee } from "lucide-react"
import { Navigate, Outlet, useLocation } from "react-router"

import { useAuth } from "@/features/auth/auth-context"

function ProtectedRoute() {
  const { loading, session } = useAuth()
  const location = useLocation()

  if (loading) {
    return (
      <main role="status" className="flex min-h-svh items-center justify-center gap-3 p-6">
        <Coffee aria-hidden="true" className="size-5 animate-pulse text-primary" />
        Đang xác minh phiên làm việc…
      </main>
    )
  }
  if (!session) {
    return <Navigate to="/sign-in" replace state={{ from: `${location.pathname}${location.search}${location.hash}` }} />
  }
  return <Outlet />
}

export { ProtectedRoute }
