import { useEffect, useMemo, useState } from "react"

import {
  clearPlatformCsrf,
  hasPlatformCsrf,
  PlatformApiError,
  readPlatformSession,
  signInPlatformRoot,
  signOutPlatformRoot,
} from "@/features/platform-admin/platform-api"
import { PlatformAuthContext } from "@/features/platform-admin/platform-auth-context"

import type { PlatformSession } from "@/features/platform-admin/platform-auth-context"
import type { RootSignInInput } from "@/features/platform-admin/platform-api"
import type { ReactNode } from "react"

function PlatformAuthProvider({ children }: { children: ReactNode }) {
  const [session, setSession] = useState<PlatformSession | null>(null)
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    let active = true
    void readPlatformSession()
      .then((value) => { if (active) setSession(value) })
      .catch((error: unknown) => {
        if (!(error instanceof PlatformApiError && error.status === 401)) console.error("Unable to restore Root session", error)
        if (active) setSession(null)
      })
      .finally(() => { if (active) setLoading(false) })
    return () => { active = false }
  }, [])

  useEffect(() => {
    const expire = () => { clearPlatformCsrf(); setSession(null) }
    window.addEventListener("after-four:platform-session-expired", expire)
    return () => window.removeEventListener("after-four:platform-session-expired", expire)
  }, [])

  const value = useMemo(() => ({
    session,
    loading,
    commandReady: hasPlatformCsrf(),
    signIn: async (input: RootSignInInput) => setSession(await signInPlatformRoot(input)),
    signOut: async () => { await signOutPlatformRoot(); setSession(null) },
  }), [loading, session])

  return <PlatformAuthContext.Provider value={value}>{children}</PlatformAuthContext.Provider>
}

export { PlatformAuthProvider }
