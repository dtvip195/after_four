import { useEffect, useMemo, useState } from "react"

import { ApiError, clearCsrfToken } from "@/lib/api-client"
import { readSession, signIn as requestSignIn, signOut as requestSignOut } from "@/features/auth/auth-api"
import { AuthContext } from "@/features/auth/auth-context"

import type { AuthContextValue } from "@/features/auth/auth-context"
import type { AuthSession } from "@/features/auth/types/auth"
import type { ReactNode } from "react"

function AuthProvider({ children }: { children: ReactNode }) {
  const [session, setSession] = useState<AuthSession | null>(null)
  const [loading, setLoading] = useState(true)

  useEffect(() => {
    let active = true
    void readSession()
      .then((value) => {
        if (active) setSession(value)
      })
      .catch((error: unknown) => {
        if (!(error instanceof ApiError && error.status === 401)) {
          console.error("Unable to restore authenticated session", error)
        }
        if (active) setSession(null)
      })
      .finally(() => {
        if (active) setLoading(false)
      })
    return () => {
      active = false
    }
  }, [])

  useEffect(() => {
    const expire = () => {
      clearCsrfToken()
      setSession(null)
    }
    window.addEventListener("after-four:session-expired", expire)
    return () => window.removeEventListener("after-four:session-expired", expire)
  }, [])

  const value = useMemo<AuthContextValue>(
    () => ({
      session,
      loading,
      signIn: async (input) => setSession(await requestSignIn(input)),
      signOut: async () => {
        try {
          await requestSignOut()
        } finally {
          clearCsrfToken()
          setSession(null)
        }
      },
    }),
    [loading, session]
  )

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>
}

export { AuthProvider }
