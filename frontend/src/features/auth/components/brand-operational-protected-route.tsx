import { Coffee } from "lucide-react"
import { Navigate, Outlet, useLocation } from "react-router"

import { useBrandOperationalAuth } from "@/features/auth/use-brand-operational-auth"

function BrandOperationalProtectedRoute() {
  const { loading, session } = useBrandOperationalAuth()
  const location = useLocation()

  if (loading) {
    return <main role="status" className="flex min-h-svh items-center justify-center gap-3 p-6">
      <Coffee aria-hidden="true" className="size-5 animate-pulse text-primary" />
      Đang xác minh phiên vận hành thương hiệu…
    </main>
  }
  if (!session) return <Navigate to="/sign-in" replace state={{ from: `${location.pathname}${location.search}${location.hash}` }} />
  return <Outlet />
}

export { BrandOperationalProtectedRoute }
