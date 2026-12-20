import { useCallback, useEffect, useMemo, useRef, useState } from "react"

import { ApiError, clearCsrfToken, hasCsrfToken } from "@/lib/api-client"
import { readSession, signIn as requestSignIn, signOut as requestSignOut } from "@/features/auth/auth-api"
import { AuthContext } from "@/features/auth/auth-context"
import { OperationEpoch } from "@/lib/operation-epoch"
import { discoverOperationalSession, invalidateOperationalSessionDiscovery } from "@/lib/operational-session-discovery"

import type { AuthContextValue } from "@/features/auth/auth-context"
import type { AuthSession } from "@/features/auth/types/auth"
import type { ReactNode } from "react"

function AuthProvider({ children }: { children: ReactNode }) {
  const [session, setSession] = useState<AuthSession | null>(null)
  const [loading, setLoading] = useState(true)
  const operationEpoch = useRef(new OperationEpoch())
  const restoreController = useRef<AbortController | null>(null)
  const commandQueue = useRef(Promise.resolve())

  const enqueueCommand = useCallback(<T,>(operation: () => Promise<T>) => {
    const result = commandQueue.current.catch(() => undefined).then(operation)
    commandQueue.current = result.then(() => undefined, () => undefined)
    return result
  }, [])

  useEffect(() => {
    const epoch = operationEpoch.current
    const requestEpoch = epoch.begin()
    const controller = new AbortController()
    restoreController.current = controller
    void discoverOperationalSession()
      .then((kind) => kind === "workforce" && !controller.signal.aborted
        ? readSession({ signal: controller.signal }) : null)
      .then((value) => {
        if (epoch.isCurrent(requestEpoch)) setSession(value)
      })
      .catch((error: unknown) => {
        if (controller.signal.aborted || !epoch.isCurrent(requestEpoch)) return
        if (!(error instanceof ApiError && error.status === 401)) {
          console.error("Unable to restore authenticated session", error)
        }
        setSession(null)
      })
      .finally(() => {
        if (epoch.isCurrent(requestEpoch)) setLoading(false)
      })
    return () => {
      controller.abort()
      if (restoreController.current === controller) restoreController.current = null
      epoch.invalidate()
    }
  }, [])

  useEffect(() => {
    const expire = () => {
      operationEpoch.current.invalidate()
      invalidateOperationalSessionDiscovery()
      restoreController.current?.abort()
      clearCsrfToken()
      setSession(null)
      setLoading(false)
    }
    window.addEventListener("after-four:session-expired", expire)
    return () => window.removeEventListener("after-four:session-expired", expire)
  }, [])

  const value = useMemo<AuthContextValue>(
    () => ({
      session,
      loading,
      commandReady: hasCsrfToken(),
      signIn: async (input) => {
        const requestEpoch = operationEpoch.current.begin()
        invalidateOperationalSessionDiscovery()
        restoreController.current?.abort()
        return enqueueCommand(async () => {
          const authenticatedSession = await requestSignIn(input)
          if (operationEpoch.current.isCurrent(requestEpoch)) {
            setSession(authenticatedSession)
            setLoading(false)
          }
          return authenticatedSession
        })
      },
      signOut: async () => {
        const requestEpoch = operationEpoch.current.begin()
        invalidateOperationalSessionDiscovery()
        restoreController.current?.abort()
        return enqueueCommand(async () => {
          await requestSignOut()
          if (operationEpoch.current.isCurrent(requestEpoch)) {
            setSession(null)
            setLoading(false)
          }
        })
      },
    }),
    [enqueueCommand, loading, session]
  )

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>
}

export { AuthProvider }
