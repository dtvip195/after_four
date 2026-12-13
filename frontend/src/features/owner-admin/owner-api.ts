import { asRecord, PlatformApiError } from "@/features/platform-admin/platform-api"
import { createCredential, getAssertion } from "@/lib/webauthn"

import type { BusinessActionIntent } from "@/features/auth/business-webauthn-api"

const ownerCsrfKey = "after-four.owner-csrf-token"

async function ownerRequest(path: string, options: { method?: "GET" | "POST" | "PATCH" | "DELETE"; body?: unknown; csrf?: boolean; headers?: Record<string, string> } = {}) {
  const headers = new Headers({ Accept: "application/json", ...options.headers })
  if (options.body !== undefined) headers.set("Content-Type", "application/json")
  if (options.csrf) {
    const token = sessionStorage.getItem(ownerCsrfKey)
    if (!token) throw new PlatformApiError(422, "csrf_unavailable", "Sign in again before sending an Owner command.")
    headers.set("X-Owner-CSRF-Token", token)
  }
  const response = await fetch(path, { method: options.method ?? "GET", credentials: "include", headers,
    body: options.body === undefined ? undefined : JSON.stringify(options.body) })
  if (response.status === 401) window.dispatchEvent(new Event("after-four:owner-session-expired"))
  if (response.status === 204) return undefined
  const payload: unknown = await response.json().catch(() => ({}))
  if (!response.ok) {
    const error = asRecord(asRecord(payload).error ?? {})
    throw new PlatformApiError(response.status,
      typeof error.code === "string" ? error.code : "request_failed",
      typeof error.message === "string" ? error.message : "The Owner request failed.")
  }
  return payload
}

async function readOwnerSession() {
  const session = asRecord(asRecord(await ownerRequest("/api/v1/owner/session")).session)
  if (typeof session.owner_identity_id !== "string") throw new PlatformApiError(502, "invalid_response", "Invalid Owner session.")
  return { ownerIdentityId: session.owner_identity_id }
}

async function signInOwner(email: string) {
  const options = asRecord(await ownerRequest("/api/v1/owner/authentication/options", { method: "POST", body: { email } }))
  const assertion = await getAssertion(options.public_key)
  const session = asRecord(asRecord(await ownerRequest("/api/v1/owner/authentication/verification", {
    method: "POST", body: { ceremony_id: options.ceremony_id, credential: assertion },
  })).session)
  if (typeof session.owner_identity_id !== "string" || typeof session.csrf_token !== "string") throw new PlatformApiError(502, "invalid_response", "Invalid Owner session.")
  sessionStorage.setItem(ownerCsrfKey, session.csrf_token)
  return { ownerIdentityId: session.owner_identity_id }
}

async function signOutOwner() {
  await ownerRequest("/api/v1/owner/session", { method: "DELETE", csrf: true })
  sessionStorage.removeItem(ownerCsrfKey)
}

async function acceptOwnerInvitation(token: string, nickname: string) {
  const options = asRecord(await ownerRequest("/api/v1/owner/invitation/options", { method: "POST", body: { token } }))
  const created = await createCredential(options.public_key)
  return asRecord(await ownerRequest("/api/v1/owner/invitation/verification", {
    method: "POST", body: { token, ceremony_id: options.ceremony_id, nickname, ...created },
  }))
}

async function ownerStepUp(actionCode: string, targetId?: string, intent?: BusinessActionIntent) {
  const options = asRecord(await ownerRequest("/api/v1/owner/step-up/options", {
    method: "POST", csrf: true,
    body: { action_code: actionCode, target_id: targetId, ...(intent ? { intent } : {}) },
  }))
  const assertion = await getAssertion(options.public_key)
  await ownerRequest("/api/v1/owner/step-up/verification", {
    method: "POST", csrf: true,
    body: {
      ceremony_id: options.ceremony_id,
      credential: assertion,
      target_id: targetId,
      ...(intent ? { intent } : {}),
    },
  })
}

async function registerOwnerFactor(nickname: string) {
  await ownerStepUp("platform.owner.factor.manage")
  const options = asRecord(await ownerRequest("/api/v1/owner/factors/options", {
    method: "POST", csrf: true, body: {},
  }))
  const created = await createCredential(options.public_key)
  return asRecord(await ownerRequest("/api/v1/owner/factors/verification", {
    method: "POST", csrf: true,
    body: { ceremony_id: options.ceremony_id, nickname, ...created },
  }))
}

async function revokeOwnerFactor(credentialId: string, reason: string) {
  await ownerStepUp("platform.owner.factor.revoke", credentialId)
  const result = asRecord(await ownerRequest(`/api/v1/owner/factors/${credentialId}`, {
    method: "DELETE", csrf: true, body: { reason },
  }))
  clearOwnerCsrf()
  window.dispatchEvent(new Event("after-four:owner-session-expired"))
  return result
}

async function recoverOwnerIdentity(token: string, nickname: string) {
  const options = asRecord(await ownerRequest("/api/v1/owner/recovery/options", {
    method: "POST", body: { token },
  }))
  const created = await createCredential(options.public_key)
  return asRecord(await ownerRequest("/api/v1/owner/recovery/verification", {
    method: "POST", body: { token, ceremony_id: options.ceremony_id, nickname, ...created },
  }))
}

async function readOwnerAdministration(path: string) {
  return asRecord(asRecord(await ownerRequest(`/api/v1/owner/administration/${path}`)).data)
}

async function commandOwnerAdministration(path: string, body: unknown, method: "POST" | "PATCH" | "DELETE" = "POST", version?: number) {
  const headers = version === undefined ? undefined : { "If-Match": `"v${version}"` }
  return asRecord(asRecord(await ownerRequest(`/api/v1/owner/administration/${path}`, { method, body, csrf: true, headers })).data)
}

async function commandOwnerAdministrationWithStepUp(
  path: string,
  body: unknown,
  actionCode: string,
  targetId: string,
  intent: BusinessActionIntent,
  method: "POST" | "PATCH" | "DELETE" = "POST",
  version?: number,
) {
  await ownerStepUp(actionCode, targetId, intent)
  return commandOwnerAdministration(path, body, method, version)
}

async function acceptWorkforceInvitation(token: string, password: string, passwordConfirmation: string) {
  return asRecord(asRecord(await ownerRequest("/api/v1/workforce-invitations/acceptance", {
    method: "POST", body: { token, password, password_confirmation: passwordConfirmation },
  })).data)
}

async function recoverWorkforceAccount(token: string, password: string, passwordConfirmation: string) {
  return asRecord(asRecord(await ownerRequest("/api/v1/workforce-recoveries", {
    method: "POST", body: { token, password, password_confirmation: passwordConfirmation },
  })).data)
}

function clearOwnerCsrf() { sessionStorage.removeItem(ownerCsrfKey) }
function hasOwnerCsrf() { return Boolean(sessionStorage.getItem(ownerCsrfKey)) }

export { acceptOwnerInvitation, acceptWorkforceInvitation, clearOwnerCsrf, commandOwnerAdministration,
  commandOwnerAdministrationWithStepUp,
  hasOwnerCsrf, readOwnerAdministration, readOwnerSession, recoverOwnerIdentity,
  recoverWorkforceAccount, registerOwnerFactor, revokeOwnerFactor, signInOwner, signOutOwner, ownerRequest }
