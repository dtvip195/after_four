import { apiRequest } from "@/infrastructure/api/api-client"
import { record, string } from "@/infrastructure/api/contract-decoder"

type IssuedMobileSession = {
  id: string
  userId: string
  organizationId: string
  token: string
  idleExpiresAt: string
  absoluteExpiresAt: string
}

function decodeSession(value: unknown, includeToken: boolean) {
  const session = record(record(value).session)
  const decoded = {
    id: string(session.id),
    userId: string(session.user_id),
    organizationId: string(session.organization_id),
  }
  if (!includeToken) return decoded
  return {
    ...decoded,
    token: string(session.token),
    idleExpiresAt: string(session.idle_expires_at),
    absoluteExpiresAt: string(session.absolute_expires_at),
  } satisfies IssuedMobileSession
}

async function createMobileSession(input: { organizationId: string; username: string; password: string }) {
  const value = await apiRequest("/api/v1/mobile/session", {
    method: "POST",
    authentication: "none",
    body: {
      organization_id: input.organizationId,
      username: input.username,
      password: input.password,
    },
  })
  return decodeSession(value, true) as IssuedMobileSession
}

async function hydrateMobileSession(token: string) {
  return decodeSession(await apiRequest("/api/v1/mobile/session", { token }), false)
}

async function revokeMobileSession(token: string) {
  await apiRequest("/api/v1/mobile/session", { method: "DELETE", token })
}

export { createMobileSession, hydrateMobileSession, revokeMobileSession }
export type { IssuedMobileSession }
