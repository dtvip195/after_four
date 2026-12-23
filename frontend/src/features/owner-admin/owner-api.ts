import { messages } from "@after-four/contracts"

import { clearOwnerCsrfToken, hasOwnerCsrfToken, ownerCsrfToken, storeOwnerCsrfToken } from "@/lib/api-client"
import { array, integer, oneOf, optionalString, record, resource, string } from "@/lib/contract-decoder"
import { asRecord, PlatformApiError } from "@/lib/representation"

type IntentValue = boolean | number | string | null | IntentValue[] | { [key: string]: IntentValue }

type BusinessActionIntent = {
  resource_type: string
  resource_reference: string
  approval_decision: string
  attributes: Record<string, IntentValue>
}

async function ownerRequest(path: string, options: {
  method?: "GET" | "POST" | "PUT" | "PATCH" | "DELETE"
  body?: unknown
  csrf?: boolean
  headers?: Record<string, string>
  signal?: AbortSignal
  notifySessionExpired?: boolean
} = {}) {
  const headers = new Headers({ Accept: "application/json", ...options.headers })
  if (options.body !== undefined) headers.set("Content-Type", "application/json")
  if (options.csrf) {
    const token = ownerCsrfToken()
    if (!token) throw new PlatformApiError(422, "csrf_unavailable", messages.authentication.errors.csrf_unavailable)
    headers.set("X-Owner-CSRF-Token", token)
  }
  const response = await fetch(path, { method: options.method ?? "GET", credentials: "include", headers, signal: options.signal,
    body: options.body === undefined ? undefined : JSON.stringify(options.body) })
  if (response.status === 401 && options.notifySessionExpired !== false) window.dispatchEvent(new Event("after-four:owner-session-expired"))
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

async function readOwnerSession(options: { signal?: AbortSignal } = {}) {
  const session = asRecord(asRecord(await ownerRequest("/api/v1/owner/session", {
    signal: options.signal,
    notifySessionExpired: false,
  })).session)
  if (typeof session.owner_identity_id !== "string" || typeof session.brand_id !== "string") throw new PlatformApiError(502, "invalid_response", messages.owner.errors.owner_session_invalid)
  return {
    ownerIdentityId: session.owner_identity_id,
    ownerName: session.owner_name === undefined ? undefined : optionalString(session.owner_name) ?? undefined,
    brandId: session.brand_id,
    selectedBranchId: optionalString(session.selected_branch_id),
  }
}

async function signInOwner(brandId: string, ownerId: string, password: string) {
  const session = asRecord(asRecord(await ownerRequest("/api/v1/owner/authentication/verification", {
    method: "POST", body: { brand_id: brandId, owner_id: ownerId, password },
  })).session)
  if (typeof session.owner_identity_id !== "string" || typeof session.brand_id !== "string" || typeof session.csrf_token !== "string") throw new PlatformApiError(502, "invalid_response", messages.owner.errors.owner_session_invalid)
  storeOwnerCsrfToken(session.csrf_token)
  return {
    ownerIdentityId: session.owner_identity_id,
    ownerName: session.owner_name === undefined ? undefined : optionalString(session.owner_name) ?? undefined,
    brandId: session.brand_id,
    selectedBranchId: null,
  }
}

function decodeOwnerBranchContext(value: unknown) {
  const item = resource(value, "owner_branch_context")
  const attributes = item.attributes
  return {
    selectedBranchId: optionalString(attributes.selected_branch_id),
    version: integer(attributes.version),
    roleKey: oneOf(attributes.role_key, ["owner"] as const),
    effectiveCapabilities: array(attributes.capability_codes).map(string),
    branches: array(attributes.branches).map((value) => {
      const branch = record(value)
      return {
        id: string(branch.id),
        name: string(branch.name),
        timezoneName: string(branch.timezone_name),
      }
    }),
  }
}

async function readOwnerBranchContext() {
  return decodeOwnerBranchContext(asRecord(await ownerRequest("/api/v1/owner/session/branches")).data)
}

async function selectOwnerBranch(branchId: string, expectedVersion: number) {
  return decodeOwnerBranchContext(asRecord(await ownerRequest("/api/v1/owner/session/branch", {
    method: "PATCH", csrf: true, body: { branch_id: branchId },
    headers: { "If-Match": `"v${expectedVersion}"` },
  })).data)
}

async function signOutOwner() {
  await ownerRequest("/api/v1/owner/session", { method: "DELETE", csrf: true })
  clearOwnerCsrfToken()
}

async function ownerStepUp(actionCode: string, targetId?: string, intent?: BusinessActionIntent) {
  await ownerRequest("/api/v1/owner/step-up/options", {
    method: "POST", csrf: true,
    body: { action_code: actionCode, target_id: targetId, ...(intent ? { intent } : {}) },
  })
  const password = window.prompt("Nhập mật khẩu chủ sở hữu để cho phép thay đổi nhạy cảm này.")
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
  return asRecord(asRecord(await ownerRequest("/api/v1/workforce/invitations/acceptance", {
    method: "POST", body: { token, password, password_confirmation: passwordConfirmation },
  })).data)
}

async function acceptOwnerInvitation(token: string, ownerId: string, password: string) {
  return asRecord(asRecord(await ownerRequest("/api/v1/owner/invitations/acceptance", {
    method: "POST", body: { token, owner_id: ownerId, password },
  })).data)
}

async function recoverWorkforceAccount(token: string, password: string, passwordConfirmation: string) {
  return asRecord(asRecord(await ownerRequest("/api/v1/workforce/recoveries", {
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

async function updateOwnerBrandBranch(id: string, name: string, timezoneName: string, version: number) {
  return asRecord(await ownerRequest(`/api/v1/owner/brand/branches/${id}`, {
    method: "PATCH",
    csrf: true,
    body: { name, timezone_name: timezoneName },
    headers: { "If-Match": `"v${version}"` },
  }))
}

async function readOwnerBrandAccounts() {
  return asRecord(await ownerRequest("/api/v1/owner/brand/accounts"))
}

async function readOwnerEmployees() {
  return asRecord(await ownerRequest("/api/v1/owner/brand/employees"))
}

export type OwnerEmployeeAssignmentInput = {
  branch_id: string
  permission_profile_revision_id: string
}

export type OwnerEmployeeInput = {
  employee_code: string
  display_name: string
  phone: string
  national_id: string
  date_of_birth: string
  gender: "" | "male" | "female" | "other"
  address: string
  province_city: string
  district: string
  ward: string
  note: string
  employee_type: "manager" | "staff"
  status: "active" | "suspended" | "deactivated"
  assignments: OwnerEmployeeAssignmentInput[]
  password?: string
  password_confirmation?: string
}

async function createOwnerEmployee(input: OwnerEmployeeInput) {
  return asRecord(await ownerRequest("/api/v1/owner/brand/employees", {
    method: "POST",
    csrf: true,
    body: input,
  }))
}

async function updateOwnerEmployee(id: string, input: OwnerEmployeeInput, version: number) {
  return asRecord(await ownerRequest(`/api/v1/owner/brand/employees/${id}`, {
    method: "PATCH",
    csrf: true,
    body: input,
    headers: { "If-Match": `"v${version}"` },
  }))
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

async function transitionOwnerBrandBranch(id: string, status: "active" | "suspended" | "closed", version: number) {
  return asRecord(await ownerRequest(`/api/v1/owner/brand/branches/${id}/status`, {
    method: "PATCH",
    csrf: true,
    body: { status },
    headers: { "If-Match": `"v${version}"` },
  }))
}

async function transitionOwnerBrandAccount(id: string, status: "active" | "suspended" | "deactivated", version: number) {
  return asRecord(await ownerRequest(`/api/v1/owner/brand/accounts/${id}/status`, {
    method: "PATCH",
    csrf: true,
    body: { status },
    headers: { "If-Match": `"v${version}"` },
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

function clearOwnerCsrf() { clearOwnerCsrfToken() }
function hasOwnerCsrf() { return hasOwnerCsrfToken() }

export { acceptOwnerInvitation, acceptWorkforceInvitation, clearOwnerCsrf, commandOwnerAdministration,
  assignPermissionProfile, createOwnerBrandAccount, createOwnerBrandBranch, createPermissionProfile,
  commandOwnerAdministrationWithStepUp,
  endPermissionAssignment,
  hasOwnerCsrf, readOwnerAdministration, readOwnerSession,
  readOwnerBranchContext, selectOwnerBranch,
  readOwnerDashboard,
  publishPermissionRevision, readOwnerBrandAccounts, readOwnerBrandBranches, readOwnerEmployees,
  readPermissionSettings,
  recoverWorkforceAccount, signInOwner, signOutOwner, transitionOwnerBrandAccount,
  transitionOwnerBrandBranch, updateOwnerBrandBranch, createOwnerEmployee, updateOwnerEmployee,
  ownerRequest }
