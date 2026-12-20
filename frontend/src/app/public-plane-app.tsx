import { useLocation } from "react-router"

import { PublicApp } from "@/app/public-app"
import { AuthProvider } from "@/features/auth/auth-provider"
import { OwnerAuthProvider } from "@/features/owner-admin/owner-auth-provider"

function PublicPlaneApp() {
  const { pathname } = useLocation()
  const publicApp = <OwnerAuthProvider><PublicApp /></OwnerAuthProvider>
  return pathname.startsWith("/owner") ? publicApp : <AuthProvider>{publicApp}</AuthProvider>
}

export { PublicPlaneApp }
