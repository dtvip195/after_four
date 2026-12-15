import { ApiRepresentationError, apiRequest, storeCsrfToken } from "@/lib/api-client"
import { record, string } from "@/lib/contract-decoder"
import { createCredential, getAssertion } from "@/lib/webauthn"

type IntentValue = boolean | number | string | null | IntentValue[] | { [key: string]: IntentValue }

type LegacyBusinessWebAuthnSession = {
  userId: string
  organizationId: string
}

type BusinessActionIntent = {
  resource_type: string
  resource_reference: string
  approval_decision: string
  attributes: Record<string, IntentValue>
}

function ceremony(value: unknown) {
  const payload = record(value)
  return {
    id: string(payload.ceremony_id),
    publicKey: payload.public_key,
  }
}

function authenticatedSession(value: unknown): LegacyBusinessWebAuthnSession {
  const payload = record(record(value).session)
  const csrfToken = string(payload.csrf_token)
  storeCsrfToken(csrfToken)
  return {
    userId: string(payload.user_id),
    organizationId: string(payload.organization_id),
  }
}

async function signInWithBusinessPasskey(input: {
  organizationId: string
  username: string
  branchId: string
}) {
  const options = ceremony(await apiRequest("/api/v1/auth/migration/webauthn/authentication/options", {
    method: "POST",
    body: {
      organization_id: input.organizationId,
      username: input.username,
      branch_id: input.branchId,
    },
  }))
  const credential = await getAssertion(options.publicKey)
  return authenticatedSession(await apiRequest(
    "/api/v1/auth/migration/webauthn/authentication/verification",
    { method: "POST", body: { ceremony_id: options.id, credential } }
  ))
}

async function registerBusinessPasskey(branchId: string, nickname: string) {
  const options = ceremony(await apiRequest("/api/v1/auth/migration/webauthn/registration/options", {
    method: "POST", csrf: true, body: { branch_id: branchId },
  }))
  const created = await createCredential(options.publicKey)
  const payload = record(await apiRequest("/api/v1/auth/migration/webauthn/registration/verification", {
    method: "POST",
    csrf: true,
    body: { branch_id: branchId, ceremony_id: options.id, nickname, ...created },
  }))
  return string(payload.credential_id)
}

async function establishBusinessSessionMfa(branchId: string) {
  const options = ceremony(await apiRequest("/api/v1/auth/migration/webauthn/session/options", {
    method: "POST", csrf: true, body: { branch_id: branchId },
  }))
  const credential = await getAssertion(options.publicKey)
  const payload = record(await apiRequest("/api/v1/auth/migration/webauthn/session/verification", {
    method: "POST",
    csrf: true,
    body: { branch_id: branchId, ceremony_id: options.id, credential },
  }))
  if (typeof payload.expires_at !== "string") throw new ApiRepresentationError()
  return { assuranceId: string(payload.assurance_id), expiresAt: payload.expires_at }
}

async function stepUpBusinessAction(
  branchId: string,
  actionCode: string,
  intent: BusinessActionIntent,
) {
  const options = ceremony(await apiRequest("/api/v1/auth/migration/webauthn/action/options", {
    method: "POST", csrf: true, body: { branch_id: branchId, action_code: actionCode, intent },
  }))
  const credential = await getAssertion(options.publicKey)
  const payload = record(await apiRequest("/api/v1/auth/migration/webauthn/action/verification", {
    method: "POST",
    csrf: true,
    body: {
      branch_id: branchId,
      action_code: actionCode,
      intent,
      ceremony_id: options.id,
      credential,
    },
  }))
  return string(payload.assurance_id)
}

export {
  establishBusinessSessionMfa,
  registerBusinessPasskey,
  signInWithBusinessPasskey,
  stepUpBusinessAction,
}
export type { BusinessActionIntent, IntentValue }
