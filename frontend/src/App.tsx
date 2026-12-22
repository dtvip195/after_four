import { PlatformRootApp } from "@/app/platform-root-app"
import { PublicApp } from "@/app/public-app"
import { AuthProvider } from "@/features/auth/auth-provider"
import { PlatformAuthProvider } from "@/features/platform-admin/platform-auth-provider"
import { OwnerAuthProvider } from "@/features/owner-admin/owner-auth-provider"
import { useEffect } from "react"
import { useLocation } from "react-router"

function App() {
  const { pathname } = useLocation()

  useEffect(() => {
    const isPlatformRoot = pathname.startsWith("/platform")
    document.body.classList.toggle("public-theme", !isPlatformRoot)
    return () => {
      if (!isPlatformRoot) document.body.classList.remove("public-theme")
    }
  }, [pathname])

  if (pathname.startsWith("/platform")) {
    return <PlatformAuthProvider><PlatformRootApp /></PlatformAuthProvider>
  }

  const publicApp = <OwnerAuthProvider><PublicApp /></OwnerAuthProvider>
  return pathname.startsWith("/owner") ? publicApp : <AuthProvider>{publicApp}</AuthProvider>
}

export default App
