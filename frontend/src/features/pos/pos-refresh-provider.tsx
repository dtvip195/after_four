import { useCallback, useMemo, useRef, useState } from "react"

import { PosRefreshContext } from "@/features/pos/pos-refresh-context"

import type { ReactNode } from "react"
import type { RefreshHandler } from "@/features/pos/pos-refresh-context"

function PosRefreshProvider({ children }: { children: ReactNode }) {
  const handler = useRef<RefreshHandler | null>(null)
  const inProgress = useRef(false)
  const [refreshing, setRefreshing] = useState(false)
  const [error, setError] = useState(false)
  const register = useCallback((next: RefreshHandler) => {
    handler.current = next
    return () => { if (handler.current === next) handler.current = null }
  }, [])
  const refresh = useCallback(async () => {
    if (inProgress.current || !handler.current) return
    inProgress.current = true
    setRefreshing(true)
    setError(false)
    try { await handler.current() } catch { setError(true) } finally {
      inProgress.current = false
      setRefreshing(false)
    }
  }, [])
  const value = useMemo(() => ({ register, refresh, refreshing, error }), [register, refresh, refreshing, error])
  return <PosRefreshContext.Provider value={value}>{children}</PosRefreshContext.Provider>
}

export { PosRefreshProvider }
