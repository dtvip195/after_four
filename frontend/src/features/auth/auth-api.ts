import { ApiRepresentationError, apiRequest, clearCsrfToken, storeCsrfToken } from "@/lib/api-client"

import type { AuthSession, SignInInput } from "@/features/auth/types/auth"

type SessionResponse = {
  session: {
    user_id: string
    organization_id: string
    csrf_token?: string
  }
}

function decodeSession(value: unknown): SessionResponse {
  if (typeof value !== "object" || value === null || Array.isArray(value)) throw new ApiRepresentationError()
  const session = (value as Record<string, unknown>).session
  if (typeof session !== "object" || session === null || Array.isArray(session)) throw new ApiRepresentationError()
  const data = session as Record<string, unknown>
  if (typeof data.user_id !== "string" || typeof data.organization_id !== "string") throw new ApiRepresentationError()
  if (data.csrf_token !== undefined && typeof data.csrf_token !== "string") throw new ApiRepresentationError()
  return { session: { user_id: data.user_id, organization_id: data.organization_id, csrf_token: data.csrf_token as string | undefined } }
}

function mapSession(response: SessionResponse): AuthSession {
  return {
    userId: response.session.user_id,
    organizationId: response.session.organization_id,
  }
}

async function readSession() {
  return mapSession(decodeSession(await apiRequest<unknown>("/api/v1/auth/session")))
}

async function signIn(input: SignInInput) {
  const response = decodeSession(await apiRequest<unknown>("/api/v1/auth/session", {
    method: "POST",
    body: {
      organization_id: input.organizationId,
      username: input.username,
      password: input.password,
    },
  }))
  if (!response.session.csrf_token) {
    throw new ApiRepresentationError()
  }
  storeCsrfToken(response.session.csrf_token)
  return mapSession(response)
}

async function signOut() {
  await apiRequest<void>("/api/v1/auth/session", { method: "DELETE", csrf: true })
  clearCsrfToken()
}

export { readSession, signIn, signOut }
