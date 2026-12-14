import type { StoredMobileSession } from "@/infrastructure/auth/secure-session-store"

type SessionPhase = "hydrating" | "signed_out" | "authenticated" | "locked" | "unavailable"

type SessionState = {
  phase: SessionPhase
  session: StoredMobileSession | null
  message: string | null
}

type SessionEvent =
  | { type: "HYDRATE" }
  | { type: "RESTORED"; session: StoredMobileSession }
  | { type: "AUTHENTICATED"; session: StoredMobileSession }
  | { type: "LOCK" }
  | { type: "SIGNED_OUT"; message?: string }
  | { type: "UNAVAILABLE"; message: string; session?: StoredMobileSession | null }

const initialSessionState: SessionState = {
  phase: "hydrating",
  session: null,
  message: null,
}

function sessionReducer(state: SessionState, event: SessionEvent): SessionState {
  switch (event.type) {
    case "HYDRATE":
      return { ...state, phase: "hydrating", message: null }
    case "RESTORED":
      return { phase: "locked", session: event.session, message: null }
    case "AUTHENTICATED":
      return { phase: "authenticated", session: event.session, message: null }
    case "LOCK":
      return state.session
        ? { phase: "locked", session: state.session, message: null }
        : { phase: "signed_out", session: null, message: null }
    case "SIGNED_OUT":
      return { phase: "signed_out", session: null, message: event.message ?? null }
    case "UNAVAILABLE":
      return {
        phase: "unavailable",
        session: event.session === undefined ? state.session : event.session,
        message: event.message,
      }
  }
}

export { initialSessionState, sessionReducer }
export type { SessionEvent, SessionPhase, SessionState }
