import { Navigate } from "react-router"

import { brandOperationalLanding } from "@/features/auth/brand-operational-landing"
import { useBranchScope } from "@/features/pos/branch-scope-context"

function BrandOperationalLandingRoute() {
  const { effectiveCapabilities, loading } = useBranchScope()

  if (loading) return <p role="status">Đang xác định khu vực làm việc…</p>
  return <Navigate to={brandOperationalLanding(effectiveCapabilities)} replace />
}

export { BrandOperationalLandingRoute }
