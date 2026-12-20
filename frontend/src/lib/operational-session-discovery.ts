import { ApiRepresentationError, apiRequest } from "@/lib/api-client"

type SessionKind = "owner" | "workforce" | null

// Share only an in-flight discovery between providers, never a cached identity.
let pending: Promise<SessionKind> | null = null
let cancelPending: (() => void) | null = null

function discoverOperationalSession(): Promise<SessionKind> {
  if (pending) return pending
  const request = apiRequest("/api/v1/auth/session-availability", { notifySessionExpired: false })
    .then((value): SessionKind => {
      if (value === undefined) return null
      if (typeof value !== "object" || value === null || !("kind" in value)) {
        throw new ApiRepresentationError()
      }
      if (value.kind === "owner" || value.kind === "workforce") return value.kind
      throw new ApiRepresentationError()
    })
  const cancelled = new Promise<SessionKind>((resolve) => { cancelPending = () => resolve(null) })
  const current = Promise.race([request, cancelled]).finally(() => {
    if (pending === current) { pending = null; cancelPending = null }
  })
  pending = current
  return current
}

function invalidateOperationalSessionDiscovery() {
  cancelPending?.()
  pending = null
  cancelPending = null
}

export { discoverOperationalSession, invalidateOperationalSessionDiscovery }
