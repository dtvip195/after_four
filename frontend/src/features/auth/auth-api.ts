import { apiRequest, clearCsrfToken, storeCsrfToken } from "@/lib/api-client"

import type { AuthSession, SignInInput } from "@/features/auth/types/auth"

type SessionResponse = {
  session: {
    user_id: string
    organization_id: string
    csrf_token?: string
  }
}

function mapSession(response: SessionResponse): AuthSession {
  return {
    userId: response.session.user_id,
    organizationId: response.session.organization_id,
  }
}

async function readSession() {
  return mapSession(await apiRequest<SessionResponse>("/api/v1/auth/session"))
}

async function signIn(input: SignInInput) {
  const response = await apiRequest<SessionResponse>("/api/v1/auth/session", {
    method: "POST",
    body: {
      organization_id: input.organizationId,
      username: input.username,
      password: input.password,
    },
  })
  if (!response.session.csrf_token) {
    throw new Error("Sign-in response did not include CSRF evidence")
  }
  storeCsrfToken(response.session.csrf_token)
  return mapSession(response)
}

async function signOut() {
  await apiRequest<void>("/api/v1/auth/session", { method: "DELETE", csrf: true })
  clearCsrfToken()
}

export { readSession, signIn, signOut }
