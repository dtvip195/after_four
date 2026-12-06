import { createContext, useContext } from "react"

type PlatformSession = { rootIdentityId: string }

type PlatformAuthContextValue = {
  session: PlatformSession | null
  loading: boolean
  commandReady: boolean
  signIn: () => Promise<void>
  signOut: () => Promise<void>
}

const PlatformAuthContext = createContext<PlatformAuthContextValue | null>(null)

function usePlatformAuth() {
  const value = useContext(PlatformAuthContext)
  if (!value) throw new Error("usePlatformAuth must be used within PlatformAuthProvider")
  return value
}

export { PlatformAuthContext, usePlatformAuth }
export type { PlatformAuthContextValue, PlatformSession }
