const platformCsrfKey = "after-four.platform-root-csrf-token"

type RequestOptions = {
  method?: "GET" | "POST" | "PATCH" | "DELETE"
  body?: unknown
  csrf?: boolean
}

class PlatformApiError extends Error {
  readonly status: number
  readonly code: string

  constructor(status: number, code: string, message: string) {
    super(message)
    this.name = "PlatformApiError"
    this.status = status
    this.code = code
  }
}

function asRecord(value: unknown): Record<string, unknown> {
  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    throw new PlatformApiError(502, "invalid_response", "The server returned an invalid representation.")
  }
  return value as Record<string, unknown>
}

async function platformRequest(path: string, options: RequestOptions = {}) {
  const headers = new Headers({ Accept: "application/json" })
  if (options.body !== undefined) headers.set("Content-Type", "application/json")
  if (options.csrf) {
    const token = sessionStorage.getItem(platformCsrfKey)
    if (!token) throw new PlatformApiError(422, "csrf_unavailable", "Reauthenticate before sending a privileged command.")
    headers.set("X-Platform-CSRF-Token", token)
  }
  const response = await fetch(path, {
    method: options.method ?? "GET",
    credentials: "include",
    headers,
    body: options.body === undefined ? undefined : JSON.stringify(options.body),
  })
  if (response.status === 401) window.dispatchEvent(new Event("after-four:platform-session-expired"))
  if (response.status === 204) {
    if (!response.ok) throw new PlatformApiError(response.status, "request_failed", "The request failed.")
    return undefined
  }
  const payload: unknown = await response.json().catch(() => ({}))
  if (!response.ok) {
    const error = asRecord(asRecord(payload).error ?? {})
    throw new PlatformApiError(
      response.status,
      typeof error.code === "string" ? error.code : "request_failed",
      typeof error.message === "string" ? error.message : "The request could not be completed.",
    )
  }
  return payload
}

function credentialJson(credential: PublicKeyCredential) {
  return (credential as PublicKeyCredential & { toJSON: () => unknown }).toJSON()
}

async function getAssertion(publicKeyJson: unknown) {
  const statics = PublicKeyCredential as typeof PublicKeyCredential & {
    parseRequestOptionsFromJSON: (options: PublicKeyCredentialRequestOptionsJSON) => PublicKeyCredentialRequestOptions
  }
  const publicKey = statics.parseRequestOptionsFromJSON(publicKeyJson as PublicKeyCredentialRequestOptionsJSON)
  const credential = await navigator.credentials.get({ publicKey })
  if (!(credential instanceof PublicKeyCredential)) throw new PlatformApiError(400, "webauthn_cancelled", "Security-key verification was cancelled.")
  return credentialJson(credential)
}

async function createCredential(publicKeyJson: unknown) {
  const statics = PublicKeyCredential as typeof PublicKeyCredential & {
    parseCreationOptionsFromJSON: (options: PublicKeyCredentialCreationOptionsJSON) => PublicKeyCredentialCreationOptions
  }
  const publicKey = statics.parseCreationOptionsFromJSON(publicKeyJson as PublicKeyCredentialCreationOptionsJSON)
  const credential = await navigator.credentials.create({ publicKey })
  if (!(credential instanceof PublicKeyCredential)) throw new PlatformApiError(400, "webauthn_cancelled", "Passkey registration was cancelled.")
  const response = credential.response as AuthenticatorAttestationResponse
  return {
    credential: credentialJson(credential),
    transports: typeof response.getTransports === "function" ? response.getTransports() : [],
    authenticator_attachment: credential.authenticatorAttachment,
  }
}

async function readPlatformSession() {
  const payload = asRecord(await platformRequest("/api/v1/platform/root/session"))
  const session = asRecord(payload.session)
  if (typeof session.root_identity_id !== "string") throw new PlatformApiError(502, "invalid_response", "Invalid Root session response.")
  return { rootIdentityId: session.root_identity_id }
}

async function signInPlatformRoot() {
  const options = asRecord(await platformRequest("/api/v1/platform/root/authentication/options", { method: "POST", body: {} }))
  const assertion = await getAssertion(options.public_key)
  const payload = asRecord(await platformRequest("/api/v1/platform/root/authentication/verification", {
    method: "POST",
    body: { ceremony_id: options.ceremony_id, credential: assertion },
  }))
  const session = asRecord(payload.session)
  if (typeof session.root_identity_id !== "string" || typeof session.csrf_token !== "string") {
    throw new PlatformApiError(502, "invalid_response", "Invalid Root session response.")
  }
  sessionStorage.setItem(platformCsrfKey, session.csrf_token)
  return { rootIdentityId: session.root_identity_id }
}

async function signOutPlatformRoot() {
  await platformRequest("/api/v1/platform/root/session", { method: "DELETE", csrf: true })
  sessionStorage.removeItem(platformCsrfKey)
}

async function registerRootBootstrapFactor(token: string, nickname: string) {
  const options = asRecord(await platformRequest("/api/v1/platform/root/bootstrap/options", {
    method: "POST", body: { token },
  }))
  const created = await createCredential(options.public_key)
  return asRecord(await platformRequest("/api/v1/platform/root/bootstrap/verification", {
    method: "POST",
    body: { token, ceremony_id: options.ceremony_id, nickname, ...created },
  }))
}

type RootBootstrapStatus = {
  rootIdentityId: string
  rootStatus: "pending_bootstrap"
  factorCount: number
  nextFactorOrdinal: number
  policySatisfied: boolean
  policyVersion: string
  existingCredentialAssertionAvailable: boolean
  tokenExpiresAt: string
}

async function readRootBootstrapStatus(token: string): Promise<RootBootstrapStatus> {
  const payload = asRecord(await platformRequest("/api/v1/platform/root/bootstrap/status", {
    method: "POST", body: { token },
  }))
  if (
    typeof payload.root_identity_id !== "string"
    || payload.root_status !== "pending_bootstrap"
    || typeof payload.factor_count !== "number"
    || !Number.isInteger(payload.factor_count)
    || payload.factor_count < 0
    || typeof payload.next_factor_ordinal !== "number"
    || payload.next_factor_ordinal !== payload.factor_count + 1
    || typeof payload.policy_satisfied !== "boolean"
    || typeof payload.policy_version !== "string"
    || typeof payload.existing_credential_assertion_available !== "boolean"
    || typeof payload.token_expires_at !== "string"
  ) {
    throw new PlatformApiError(502, "invalid_response", "Invalid Root bootstrap status response.")
  }
  return {
    rootIdentityId: payload.root_identity_id,
    rootStatus: payload.root_status,
    factorCount: payload.factor_count,
    nextFactorOrdinal: payload.next_factor_ordinal,
    policySatisfied: payload.policy_satisfied,
    policyVersion: payload.policy_version,
    existingCredentialAssertionAvailable: payload.existing_credential_assertion_available,
    tokenExpiresAt: payload.token_expires_at,
  }
}

async function verifyExistingRootBootstrapCredential(token: string) {
  const options = asRecord(await platformRequest(
    "/api/v1/platform/root/bootstrap/existing-credential/options",
    { method: "POST", body: { token } },
  ))
  const assertion = await getAssertion(options.public_key)
  return asRecord(await platformRequest(
    "/api/v1/platform/root/bootstrap/existing-credential/verification",
    {
      method: "POST",
      body: { token, ceremony_id: options.ceremony_id, credential: assertion },
    },
  ))
}

async function registerRootRecoveryFactor(token: string, nickname: string) {
  const options = asRecord(await platformRequest("/api/v1/platform/root/recovery/options", {
    method: "POST", body: { token },
  }))
  const created = await createCredential(options.public_key)
  return asRecord(await platformRequest("/api/v1/platform/root/recovery/verification", {
    method: "POST",
    body: { token, ceremony_id: options.ceremony_id, nickname, ...created },
  }))
}

async function platformStepUp(actionCode: string, targetId?: string) {
  const options = asRecord(await platformRequest("/api/v1/platform/root/step-up/options", {
    method: "POST", csrf: true, body: { action_code: actionCode, target_id: targetId },
  }))
  const assertion = await getAssertion(options.public_key)
  await platformRequest("/api/v1/platform/root/step-up/verification", {
    method: "POST", csrf: true,
    body: { ceremony_id: options.ceremony_id, credential: assertion, target_id: targetId },
  })
}

async function revokeRootFactor(credentialId: string, reason: string) {
  await platformStepUp("platform.root.factor.revoke", credentialId)
  const payload = await platformRequest(`/api/v1/platform/root/factors/${credentialId}`, {
    method: "DELETE", csrf: true, body: { reason },
  })
  sessionStorage.removeItem(platformCsrfKey)
  window.dispatchEvent(new Event("after-four:platform-session-expired"))
  return asRecord(payload)
}

async function registerRootFactor(nickname: string) {
  await platformStepUp("platform.root.factor.manage")
  const options = asRecord(await platformRequest("/api/v1/platform/root/factors/options", {
    method: "POST", csrf: true, body: {},
  }))
  const created = await createCredential(options.public_key)
  return asRecord(await platformRequest("/api/v1/platform/root/factors/verification", {
    method: "POST", csrf: true,
    body: { ceremony_id: options.ceremony_id, nickname, ...created },
  }))
}

async function rotateRootRecoveryMaterials(reason: string) {
  await platformStepUp("platform.root.recovery_material.rotate")
  return asRecord(await platformRequest("/api/v1/platform/root/recovery-materials/rotation", {
    method: "POST", csrf: true, body: { reason },
  }))
}

async function readAdministration(path: string) {
  const envelope = asRecord(await platformRequest(`/api/v1/platform/administration/${path}`))
  return asRecord(envelope.data)
}

async function commandAdministration(
  path: string,
  actionCode: string,
  body: unknown,
  options: { method?: "POST" | "PATCH" | "DELETE"; targetId?: string } = {},
) {
  await platformStepUp(actionCode, options.targetId)
  const envelope = asRecord(await platformRequest(`/api/v1/platform/administration/${path}`, {
    method: options.method ?? "POST", csrf: true, body,
  }))
  return asRecord(envelope.data)
}

function hasPlatformCsrf() {
  return Boolean(sessionStorage.getItem(platformCsrfKey))
}

function clearPlatformCsrf() {
  sessionStorage.removeItem(platformCsrfKey)
}

export {
  PlatformApiError,
  asRecord,
  clearPlatformCsrf,
  commandAdministration,
  createCredential,
  getAssertion,
  hasPlatformCsrf,
  platformRequest,
  readAdministration,
  readRootBootstrapStatus,
  readPlatformSession,
  registerRootFactor,
  registerRootBootstrapFactor,
  registerRootRecoveryFactor,
  rotateRootRecoveryMaterials,
  revokeRootFactor,
  signInPlatformRoot,
  signOutPlatformRoot,
  verifyExistingRootBootstrapCredential,
}
