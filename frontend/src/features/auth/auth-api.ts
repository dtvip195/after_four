import { ApiRepresentationError, apiRequest, clearCsrfToken, storeCsrfToken } from "@/lib/api-client"
import { record, string } from "@/lib/contract-decoder"

import type { AuthSession, SignInInput } from "@/features/auth/types/auth"

type SessionResponse = {
  session: {
    user_id: string
    organization_id: string
    csrf_token?: string
  }
}

function decodeSession(value: unknown): SessionResponse {
  const data = record(record(value).session)
  return { session: {
    user_id: string(data.user_id),
    organization_id: string(data.organization_id),
    csrf_token: data.csrf_token === undefined ? undefined : string(data.csrf_token),
  } }
}

function mapSession(response: SessionResponse): AuthSession {
  return {
    userId: response.session.user_id,
    organizationId: response.session.organization_id,
  }
}

async function readSession() {
  return mapSession(decodeSession(await apiRequest("/api/v1/auth/session")))
}

async function signIn(input: SignInInput) {
  const response = decodeSession(await apiRequest("/api/v1/auth/session", {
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
  await apiRequest("/api/v1/auth/session", { method: "DELETE", csrf: true })
  clearCsrfToken()
}

export { readSession, signIn, signOut }
