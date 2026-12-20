import { PlatformRootApp } from "@/app/platform-root-app"
import { PublicApp } from "@/app/public-app"
import { AuthProvider } from "@/features/auth/auth-provider"
import { PlatformAuthProvider } from "@/features/platform-admin/platform-auth-provider"
import { OwnerAuthProvider } from "@/features/owner-admin/owner-auth-provider"
import { useLocation } from "react-router"

function App() {
  const { pathname } = useLocation()

  if (pathname.startsWith("/platform")) {
    return <PlatformAuthProvider><PlatformRootApp /></PlatformAuthProvider>
  }

  const publicApp = <OwnerAuthProvider><PublicApp /></OwnerAuthProvider>
  return pathname.startsWith("/owner") ? publicApp : <AuthProvider>{publicApp}</AuthProvider>
}

export default App
