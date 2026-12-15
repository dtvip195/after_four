import { createContext, useContext } from "react"

import type { RootSignInInput } from "@/features/platform-admin/platform-api"

type PlatformSession = { rootIdentityId: string }

type PlatformAuthContextValue = {
  session: PlatformSession | null
  loading: boolean
  commandReady: boolean
  signIn: (input: RootSignInInput) => Promise<void>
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
