import { useLocation } from "react-router"

import { AuthProvider } from "@/features/auth/auth-provider"
import { OwnerAuthProvider } from "@/features/owner-admin/owner-auth-provider"
import type { ReactNode } from "react"

function PublicPlaneApp({ children }: { children: ReactNode }) {
  const { pathname } = useLocation()
  const publicApp = <OwnerAuthProvider>{children}</OwnerAuthProvider>
  return pathname.startsWith("/owner") ? publicApp : <AuthProvider>{publicApp}</AuthProvider>
}

export { PublicPlaneApp }
