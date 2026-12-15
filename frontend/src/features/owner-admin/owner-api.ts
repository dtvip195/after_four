import { messages } from "@after-four/contracts"

import { createCredential } from "@/lib/webauthn"
import { asRecord, PlatformApiError } from "@/lib/representation"

import type { BusinessActionIntent } from "@/features/auth/business-webauthn-api"

const ownerCsrfKey = "after-four.owner-csrf-token"

async function ownerRequest(path: string, options: { method?: "GET" | "POST" | "PATCH" | "DELETE"; body?: unknown; csrf?: boolean; headers?: Record<string, string> } = {}) {
  const headers = new Headers({ Accept: "application/json", ...options.headers })
  if (options.body !== undefined) headers.set("Content-Type", "application/json")
  if (options.csrf) {
    const token = sessionStorage.getItem(ownerCsrfKey)
    if (!token) throw new PlatformApiError(422, "csrf_unavailable", messages.authentication.errors.csrf_unavailable)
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
      typeof error.message === "string" ? error.message : messages.common.errors.request_failed)
  }
  return payload
}

async function readOwnerSession() {
  const session = asRecord(asRecord(await ownerRequest("/api/v1/owner/session")).session)
  if (typeof session.owner_identity_id !== "string" || typeof session.brand_id !== "string") throw new PlatformApiError(502, "invalid_response", messages.owner.errors.owner_session_invalid)
  return { ownerIdentityId: session.owner_identity_id, brandId: session.brand_id }
}

async function signInOwner(brandId: string, ownerId: string, password: string) {
  const session = asRecord(asRecord(await ownerRequest("/api/v1/owner/authentication/verification", {
    method: "POST", body: { brand_id: brandId, owner_id: ownerId, password },
  })).session)
  if (typeof session.owner_identity_id !== "string" || typeof session.brand_id !== "string" || typeof session.csrf_token !== "string") throw new PlatformApiError(502, "invalid_response", messages.owner.errors.owner_session_invalid)
  sessionStorage.setItem(ownerCsrfKey, session.csrf_token)
  return { ownerIdentityId: session.owner_identity_id, brandId: session.brand_id }
}

async function signOutOwner() {
  await ownerRequest("/api/v1/owner/session", { method: "DELETE", csrf: true })
  sessionStorage.removeItem(ownerCsrfKey)
}

async function acceptOwnerInvitation(token: string, nickname: string) {
  const options = asRecord(await ownerRequest("/api/v1/owner/migration/webauthn/invitation/options", { method: "POST", body: { token } }))
  const created = await createCredential(options.public_key)
  return asRecord(await ownerRequest("/api/v1/owner/migration/webauthn/invitation/verification", {
    method: "POST", body: { token, ceremony_id: options.ceremony_id, nickname, ...created },
  }))
}

async function ownerStepUp(actionCode: string, targetId?: string, intent?: BusinessActionIntent) {
  await ownerRequest("/api/v1/owner/step-up/options", {
    method: "POST", csrf: true,
    body: { action_code: actionCode, target_id: targetId, ...(intent ? { intent } : {}) },
  })
  const password = window.prompt("Enter your Owner password to authorize this sensitive change.")
  if (!password) throw new PlatformApiError(422, "reauthentication_cancelled", messages.owner.errors.owner_reauthentication_cancelled)
  await ownerRequest("/api/v1/owner/step-up/verification", {
    method: "POST", csrf: true,
    body: {
      action_code: actionCode,
      password,
      target_id: targetId,
      ...(intent ? { intent } : {}),
    },
  })
}

async function registerOwnerFactor(nickname: string) {
  await ownerStepUp("platform.owner.factor.manage")
  const options = asRecord(await ownerRequest("/api/v1/owner/migration/webauthn/factors/options", {
    method: "POST", csrf: true, body: {},
  }))
  const created = await createCredential(options.public_key)
  return asRecord(await ownerRequest("/api/v1/owner/migration/webauthn/factors/verification", {
    method: "POST", csrf: true,
    body: { ceremony_id: options.ceremony_id, nickname, ...created },
  }))
}

async function revokeOwnerFactor(credentialId: string, reason: string) {
  await ownerStepUp("platform.owner.factor.revoke", credentialId)
  const result = asRecord(await ownerRequest(`/api/v1/owner/migration/webauthn/factors/${credentialId}`, {
    method: "DELETE", csrf: true, body: { reason },
  }))
  clearOwnerCsrf()
  window.dispatchEvent(new Event("after-four:owner-session-expired"))
  return result
}

async function recoverOwnerIdentity(token: string, nickname: string) {
  const options = asRecord(await ownerRequest("/api/v1/owner/migration/webauthn/recovery/options", {
    method: "POST", body: { token },
  }))
  const created = await createCredential(options.public_key)
  return asRecord(await ownerRequest("/api/v1/owner/migration/webauthn/recovery/verification", {
    method: "POST", body: { token, ceremony_id: options.ceremony_id, nickname, ...created },
  }))
}

async function readOwnerAdministration(path: string) {
  return asRecord(asRecord(await ownerRequest(`/api/v1/owner/administration/${path}`)).data)
}

async function readOwnerDashboard() {
  return asRecord(await ownerRequest("/api/v1/owner/dashboard"))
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
  return asRecord(asRecord(await ownerRequest("/api/v1/workforce/migration/webauthn/invitations/acceptance", {
    method: "POST", body: { token, password, password_confirmation: passwordConfirmation },
  })).data)
}

async function recoverWorkforceAccount(token: string, password: string, passwordConfirmation: string) {
  return asRecord(asRecord(await ownerRequest("/api/v1/workforce/migration/webauthn/recoveries", {
    method: "POST", body: { token, password, password_confirmation: passwordConfirmation },
  })).data)
}

async function readOwnerBrandBranches() {
  return asRecord(await ownerRequest("/api/v1/owner/brand/branches"))
}

async function createOwnerBrandBranch(name: string, timezoneName: string) {
  return asRecord(await ownerRequest("/api/v1/owner/brand/branches", {
    method: "POST", csrf: true, body: { name, timezone_name: timezoneName },
  }))
}

async function readOwnerBrandAccounts() {
  return asRecord(await ownerRequest("/api/v1/owner/brand/accounts"))
}

async function createOwnerBrandAccount(input: {
  accountId: string
  accountName: string
  classification: "manager" | "staff"
  password: string
  passwordConfirmation: string
}) {
  return asRecord(await ownerRequest("/api/v1/owner/brand/accounts", {
    method: "POST",
    csrf: true,
    body: {
      account_id: input.accountId,
      account_name: input.accountName,
      classification: input.classification,
      password: input.password,
      password_confirmation: input.passwordConfirmation,
    },
  }))
}

async function readPermissionSettings() {
  const [catalogue, profiles, directory, assignments] = await Promise.all([
    ownerRequest("/api/v1/owner/settings/permissions/catalogue"),
    ownerRequest("/api/v1/owner/settings/permissions/profiles"),
    ownerRequest("/api/v1/owner/settings/permissions/directory"),
    ownerRequest("/api/v1/owner/settings/permissions/assignments"),
  ])
  return {
    catalogue: asRecord(catalogue),
    profiles: asRecord(profiles),
    directory: asRecord(directory),
    assignments: asRecord(assignments),
  }
}

async function createPermissionProfile(input: {
  name: string
  description: string
  capabilityCodes: string[]
  reportGrants: { report_category: string; period_scope: string; branch_scope: string }[]
}) {
  return asRecord(await ownerRequest("/api/v1/owner/settings/permissions/profiles", {
    method: "POST",
    csrf: true,
    body: {
      name: input.name,
      description: input.description,
      capability_codes: input.capabilityCodes,
      report_grants: input.reportGrants,
    },
  }))
}

async function publishPermissionRevision(profileId: string, revisionId: string) {
  return asRecord(await ownerRequest(
    `/api/v1/owner/settings/permissions/profiles/${profileId}/revisions/${revisionId}/publication`,
    { method: "POST", csrf: true, body: {} },
  ))
}

async function assignPermissionProfile(input: {
  userId: string
  branchId: string
  permissionProfileRevisionId: string
}) {
  return asRecord(await ownerRequest("/api/v1/owner/settings/permissions/assignments", {
    method: "POST",
    csrf: true,
    body: {
      user_id: input.userId,
      branch_id: input.branchId,
      permission_profile_revision_id: input.permissionProfileRevisionId,
    },
  }))
}

async function endPermissionAssignment(membershipId: string, reason: string) {
  await ownerRequest(`/api/v1/owner/settings/permissions/assignments/${membershipId}`, {
    method: "DELETE", csrf: true, body: { reason },
  })
}

function clearOwnerCsrf() { sessionStorage.removeItem(ownerCsrfKey) }
function hasOwnerCsrf() { return Boolean(sessionStorage.getItem(ownerCsrfKey)) }

export { acceptOwnerInvitation, acceptWorkforceInvitation, clearOwnerCsrf, commandOwnerAdministration,
  assignPermissionProfile, createOwnerBrandAccount, createOwnerBrandBranch, createPermissionProfile,
  commandOwnerAdministrationWithStepUp,
  endPermissionAssignment,
  hasOwnerCsrf, readOwnerAdministration, readOwnerSession, recoverOwnerIdentity,
  readOwnerDashboard,
  publishPermissionRevision, readOwnerBrandAccounts, readOwnerBrandBranches, readPermissionSettings,
  recoverWorkforceAccount, registerOwnerFactor, revokeOwnerFactor, signInOwner, signOutOwner, ownerRequest }
