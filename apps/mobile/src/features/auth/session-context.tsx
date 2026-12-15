import { createContext, type ReactNode, useCallback, useContext, useEffect, useMemo, useReducer, useRef, useState } from "react"
import { AppState, type AppStateStatus, View } from "react-native"
import { messages } from "@after-four/contracts"

import { ApiError } from "@/infrastructure/api/errors"
import { configureApiAuthentication } from "@/infrastructure/api/api-client"
import {
  createMobileSession,
  hydrateMobileSession,
  revokeMobileSession,
} from "@/infrastructure/auth/mobile-session-api"
import {
  clearStoredSession,
  readStoredSession,
  writeStoredSession,
  type StoredMobileSession,
} from "@/infrastructure/auth/secure-session-store"
import { initialSessionState, sessionReducer, type SessionState } from "@/features/auth/session-machine"

const idleLockMilliseconds = 2 * 60 * 1_000

type Credentials = { brandId: string; username: string; password: string }

type SessionContextValue = SessionState & {
  resumeSequence: number
  signIn: (credentials: Credentials) => Promise<void>
  unlock: (password: string) => Promise<void>
  signOut: () => Promise<void>
  retryHydration: () => Promise<void>
  recordActivity: () => void
  lock: () => void
}

const SessionContext = createContext<SessionContextValue | null>(null)

function safeMessage(error: unknown) {
  if (error instanceof ApiError) return error.message
  if (error instanceof Error) return error.message
  return messages.common.errors.request_failed
}

function SessionProvider({ children }: { children: ReactNode }) {
  const [state, dispatch] = useReducer(sessionReducer, initialSessionState)
  const [resumeSequence, setResumeSequence] = useState(0)
  const sessionRef = useRef<StoredMobileSession | null>(null)
  const lastActivityAt = useRef(0)
  const backgroundAt = useRef<number | null>(null)

  const forgetLocalSession = useCallback(async (message?: string) => {
    sessionRef.current = null
    try {
      await clearStoredSession()
      dispatch({ type: "SIGNED_OUT", message })
    } catch (error: unknown) {
      dispatch({ type: "UNAVAILABLE", session: null, message: safeMessage(error) })
    }
  }, [])

  const handleUnauthorized = useCallback(() => {
    void forgetLocalSession(messages.authentication.errors.session_expired_or_revoked)
  }, [forgetLocalSession])

  useEffect(() => {
    configureApiAuthentication({
      tokenProvider: () => sessionRef.current?.token ?? null,
      onUnauthorized: handleUnauthorized,
    })
  }, [handleUnauthorized])

  const retryHydration = useCallback(async () => {
    dispatch({ type: "HYDRATE" })
    let stored: StoredMobileSession | null = null
    try {
      stored = await readStoredSession()
      if (!stored) {
        sessionRef.current = null
        dispatch({ type: "SIGNED_OUT" })
        return
      }
      if (Date.parse(stored.absoluteExpiresAt) <= Date.now()) {
        await clearStoredSession()
        sessionRef.current = null
        dispatch({ type: "SIGNED_OUT", message: messages.authentication.errors.session_expired })
        return
      }

      const hydrated = await hydrateMobileSession(stored.token)
      if (
        hydrated.id !== stored.id ||
        hydrated.userId !== stored.userId ||
        hydrated.brandId !== stored.brandId
      ) {
        await clearStoredSession()
        sessionRef.current = null
        dispatch({ type: "SIGNED_OUT", message: messages.authentication.errors.stored_session_invalid })
        return
      }
      sessionRef.current = stored
      dispatch({ type: "RESTORED", session: stored })
    } catch (error: unknown) {
      if (error instanceof ApiError && error.status === 401) {
        await forgetLocalSession(messages.authentication.errors.session_expired_or_revoked)
        return
      }
      dispatch({
        type: "UNAVAILABLE",
        session: stored,
        message: `${safeMessage(error)} ${messages.authentication.errors.pos_access_unavailable}`,
      })
    }
  }, [forgetLocalSession])

  useEffect(() => {
    void retryHydration()
  }, [retryHydration])

  const establishSession = useCallback(async (credentials: Credentials) => {
    const issued = await createMobileSession(credentials)
    const stored: StoredMobileSession = {
      ...issued,
      username: credentials.username,
    }
    try {
      await writeStoredSession(stored)
    } catch (error: unknown) {
      await revokeMobileSession(issued.token).catch(() => undefined)
      throw error
    }
    sessionRef.current = stored
    lastActivityAt.current = Date.now()
    dispatch({ type: "AUTHENTICATED", session: stored })
  }, [])

  const signIn = useCallback(async (credentials: Credentials) => {
    await establishSession(credentials)
  }, [establishSession])

  const unlock = useCallback(async (password: string) => {
    const current = sessionRef.current
    if (!current) {
      dispatch({ type: "SIGNED_OUT" })
      return
    }
    const issued = await createMobileSession({
      brandId: current.brandId,
      username: current.username,
      password,
    })
    if (issued.userId !== current.userId || issued.brandId !== current.brandId) {
      await revokeMobileSession(issued.token).catch(() => undefined)
      throw new Error(messages.authentication.errors.reauthentication_identity_mismatch)
    }

    try {
      await revokeMobileSession(current.token)
    } catch (error: unknown) {
      await revokeMobileSession(issued.token).catch(() => undefined)
      throw error
    }

    const replacement: StoredMobileSession = { ...issued, username: current.username }
    try {
      await writeStoredSession(replacement)
    } catch (error: unknown) {
      await revokeMobileSession(replacement.token).catch(() => undefined)
      await forgetLocalSession(messages.authentication.errors.session_save_failed)
      throw error
    }
    sessionRef.current = replacement
    lastActivityAt.current = Date.now()
    dispatch({ type: "AUTHENTICATED", session: replacement })
  }, [forgetLocalSession])

  const signOut = useCallback(async () => {
    const token = sessionRef.current?.token
    let revocationUnconfirmed = false
    if (token) {
      try {
        await revokeMobileSession(token)
      } catch {
        revocationUnconfirmed = true
      }
    }
    await forgetLocalSession(revocationUnconfirmed
      ? messages.authentication.errors.local_session_cleared_server_unconfirmed
      : undefined)
  }, [forgetLocalSession])

  const recordActivity = useCallback(() => {
    if (state.phase === "authenticated") lastActivityAt.current = Date.now()
  }, [state.phase])

  const lock = useCallback(() => {
    if (sessionRef.current) dispatch({ type: "LOCK" })
  }, [])

  useEffect(() => {
    const timer = setInterval(() => {
      if (state.phase === "authenticated" && Date.now() - lastActivityAt.current >= idleLockMilliseconds) {
        dispatch({ type: "LOCK" })
      }
    }, 10_000)
    return () => clearInterval(timer)
  }, [state.phase])

  useEffect(() => {
    const onChange = (next: AppStateStatus) => {
      if (next === "active") {
        const resumedFromBackground = backgroundAt.current !== null
        if (backgroundAt.current !== null && Date.now() - backgroundAt.current >= idleLockMilliseconds) {
          dispatch({ type: "LOCK" })
        } else {
          lastActivityAt.current = Date.now()
          if (resumedFromBackground) setResumeSequence((current) => current + 1)
        }
        backgroundAt.current = null
      } else if (backgroundAt.current === null) {
        backgroundAt.current = Date.now()
      }
    }
    const subscription = AppState.addEventListener("change", onChange)
    return () => subscription.remove()
  }, [])

  const value = useMemo<SessionContextValue>(() => ({
    ...state,
    resumeSequence,
    signIn,
    unlock,
    signOut,
    retryHydration,
    recordActivity,
    lock,
  }), [lock, recordActivity, resumeSequence, retryHydration, signIn, signOut, state, unlock])

  return (
    <SessionContext.Provider value={value}>
      <View onTouchStart={recordActivity} style={{ flex: 1 }}>{children}</View>
    </SessionContext.Provider>
  )
}

function useSession() {
  const value = useContext(SessionContext)
  if (!value) throw new Error("useSession must be used within SessionProvider")
  return value
}

export { SessionProvider, idleLockMilliseconds, useSession }
export type { Credentials, SessionContextValue }
