import { LoaderCircle } from "lucide-react"
import { Navigate, Outlet } from "react-router"

import { useOwnerAuth } from "@/features/owner-admin/owner-auth-context"

function OwnerProtectedRoute() {
  const { loading, session } = useOwnerAuth()
  if (loading) return <main role="status" className="grid min-h-svh place-items-center"><LoaderCircle className="animate-spin" /></main>
  return session ? <Outlet /> : <Navigate to="/owner/sign-in" replace />
}

export { OwnerProtectedRoute }
