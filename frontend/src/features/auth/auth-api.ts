import { ApiRepresentationError, apiRequest, clearCsrfToken, storeCsrfToken } from "@/lib/api-client"
import { array, integer, optionalString, record, string } from "@/lib/contract-decoder"

import type { AuthSession, BranchMembership, SignInInput } from "@/features/auth/types/auth"

type SessionResponse = {
  session: {
    user_id: string
    brand_id: string
    branch_id: string | null
    workforce_branch_membership_id: string | null
    role_key: string | null
    effective_capabilities: string[]
    csrf_token?: string
  }
}

function decodeSession(value: unknown): SessionResponse {
  const data = record(record(value).session)
  return { session: {
    user_id: string(data.user_id),
    brand_id: string(data.brand_id),
    branch_id: optionalString(data.branch_id),
    workforce_branch_membership_id: optionalString(data.workforce_branch_membership_id),
    role_key: optionalString(data.role_key),
    effective_capabilities: array(data.effective_capabilities).map(string),
    csrf_token: data.csrf_token === undefined ? undefined : string(data.csrf_token),
  } }
}

function mapSession(response: SessionResponse): AuthSession {
  return {
    userId: response.session.user_id,
    brandId: response.session.brand_id,
    branchId: response.session.branch_id,
    workforceBranchMembershipId: response.session.workforce_branch_membership_id,
    roleKey: response.session.role_key,
    effectiveCapabilities: response.session.effective_capabilities,
  }
}

async function readSession(options: { signal?: AbortSignal } = {}) {
  return mapSession(decodeSession(await apiRequest("/api/v1/auth/session", {
    sessionScope: "workforce",
    signal: options.signal,
    notifySessionExpired: false,
  })))
}

async function signIn(input: SignInInput) {
  const response = decodeSession(await apiRequest("/api/v1/auth/session", {
    method: "POST",
    sessionScope: "workforce",
    body: {
      brand_id: input.brandId,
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
  await apiRequest("/api/v1/auth/session", { method: "DELETE", csrf: true, sessionScope: "workforce" })
  clearCsrfToken()
}

async function readBranchMemberships() {
  const payload = record(await apiRequest("/api/v1/auth/session/branches", { sessionScope: "workforce" }))
  const memberships: BranchMembership[] = array(payload.memberships).map((value) => {
    const item = record(value)
    return {
      id: string(item.id),
      brandId: string(item.brand_id),
      brandName: string(item.brand_name),
      branchId: string(item.branch_id),
      branchName: string(item.branch_name),
      branchTimezoneName: string(item.branch_timezone_name),
      permissionProfileName: string(item.permission_profile_name),
      permissionProfileVersion: integer(item.permission_profile_version),
      roleKey: optionalString(item.role_key),
      effectiveCapabilities: array(item.capability_codes).map(string),
    }
  })
  return {
    memberships,
    selectedMembershipId: optionalString(payload.selected_membership_id),
    version: integer(payload.version),
  }
}

async function selectBranchMembership(membershipId: string, expectedVersion: number) {
  const payload = record(await apiRequest("/api/v1/auth/session/branch", {
    method: "PATCH",
    body: { membership_id: membershipId },
    csrf: true,
    sessionScope: "workforce",
    headers: { "If-Match": `"v${expectedVersion}"` },
  }))
  const attributes = record(record(payload.data).attributes)
  return {
    selectedMembershipId: string(attributes.selected_membership_id),
    version: integer(attributes.version),
  }
}

export { readBranchMemberships, readSession, selectBranchMembership, signIn, signOut }
