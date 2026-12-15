import { useEffect, useMemo, useState } from "react"

import { clearOwnerCsrf, hasOwnerCsrf, readOwnerSession, signInOwner, signOutOwner } from "@/features/owner-admin/owner-api"
import { OwnerAuthContext } from "@/features/owner-admin/owner-auth-context"

import type { OwnerSession } from "@/features/owner-admin/owner-auth-context"
import type { ReactNode } from "react"

function OwnerAuthProvider({ children }: { children: ReactNode }) {
  const [session, setSession] = useState<OwnerSession | null>(null)
  const [loading, setLoading] = useState(true)
  useEffect(() => {
    let active = true
    void readOwnerSession().then((value) => { if (active) setSession(value) }).catch(() => { if (active) setSession(null) }).finally(() => { if (active) setLoading(false) })
    return () => { active = false }
  }, [])
  useEffect(() => {
    const expire = () => { clearOwnerCsrf(); setSession(null) }
    window.addEventListener("after-four:owner-session-expired", expire)
    return () => window.removeEventListener("after-four:owner-session-expired", expire)
  }, [])
  const value = useMemo(() => ({ session, loading, commandReady: hasOwnerCsrf(),
    signIn: async (brandId: string, ownerId: string, password: string) => setSession(await signInOwner(brandId, ownerId, password)),
    signOut: async () => { await signOutOwner(); setSession(null) },
  }), [loading, session])
  return <OwnerAuthContext.Provider value={value}>{children}</OwnerAuthContext.Provider>
}

export { OwnerAuthProvider }
