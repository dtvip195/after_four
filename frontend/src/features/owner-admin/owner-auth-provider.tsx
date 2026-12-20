import { useCallback, useEffect, useMemo, useRef, useState } from "react"

import { clearOwnerCsrf, hasOwnerCsrf, readOwnerSession, signInOwner, signOutOwner } from "@/features/owner-admin/owner-api"
import { OwnerAuthContext } from "@/features/owner-admin/owner-auth-context"
import { OperationEpoch } from "@/lib/operation-epoch"
import { discoverOperationalSession, invalidateOperationalSessionDiscovery } from "@/lib/operational-session-discovery"

import type { OwnerSession } from "@/features/owner-admin/owner-auth-context"
import type { ReactNode } from "react"

function OwnerAuthProvider({ children }: { children: ReactNode }) {
  const [session, setSession] = useState<OwnerSession | null>(null)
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
      .then((kind) => kind === "owner" && !controller.signal.aborted
        ? readOwnerSession({ signal: controller.signal }) : null)
      .then((value) => { if (epoch.isCurrent(requestEpoch)) setSession(value) })
      .catch(() => {
        if (!controller.signal.aborted && epoch.isCurrent(requestEpoch)) setSession(null)
      })
      .finally(() => { if (epoch.isCurrent(requestEpoch)) setLoading(false) })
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
      clearOwnerCsrf()
      setSession(null)
      setLoading(false)
    }
    window.addEventListener("after-four:owner-session-expired", expire)
    return () => window.removeEventListener("after-four:owner-session-expired", expire)
  }, [])
  const value = useMemo(() => ({ session, loading, commandReady: hasOwnerCsrf(),
    signIn: async (brandId: string, ownerId: string, password: string) => {
      const requestEpoch = operationEpoch.current.begin()
      invalidateOperationalSessionDiscovery()
      restoreController.current?.abort()
      await enqueueCommand(async () => {
        const next = await signInOwner(brandId, ownerId, password)
        if (operationEpoch.current.isCurrent(requestEpoch)) {
          setSession(next)
          setLoading(false)
        }
      })
    },
    signOut: async () => {
      const requestEpoch = operationEpoch.current.begin()
      invalidateOperationalSessionDiscovery()
      restoreController.current?.abort()
      return enqueueCommand(async () => {
        await signOutOwner()
        if (operationEpoch.current.isCurrent(requestEpoch)) {
          setSession(null)
          setLoading(false)
        }
      })
    },
  }), [enqueueCommand, loading, session])
  return <OwnerAuthContext.Provider value={value}>{children}</OwnerAuthContext.Provider>
}

export { OwnerAuthProvider }
