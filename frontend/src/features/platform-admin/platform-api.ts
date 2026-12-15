import { messages } from "@after-four/contracts"

import { asRecord, PlatformApiError } from "@/lib/representation"

const platformCsrfKey = "after-four.platform-root-csrf-token"

type RequestOptions = {
  method?: "GET" | "POST" | "PATCH" | "DELETE"
  body?: unknown
  csrf?: boolean
}

async function platformRequest(path: string, options: RequestOptions = {}) {
  const headers = new Headers({ Accept: "application/json" })
  if (options.body !== undefined) headers.set("Content-Type", "application/json")
  if (options.csrf) {
    const token = sessionStorage.getItem(platformCsrfKey)
    if (!token) throw new PlatformApiError(422, "csrf_unavailable", messages.authentication.errors.csrf_unavailable)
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
    if (!response.ok) throw new PlatformApiError(response.status, "request_failed", messages.common.errors.request_failed)
    return undefined
  }
  const payload: unknown = await response.json().catch(() => ({}))
  if (!response.ok) {
    const error = asRecord(asRecord(payload).error ?? {})
    throw new PlatformApiError(
      response.status,
      typeof error.code === "string" ? error.code : "request_failed",
      typeof error.message === "string" ? error.message : messages.common.errors.request_failed,
    )
  }
  return payload
}

async function readPlatformSession() {
  const payload = asRecord(await platformRequest("/api/v1/platform/root/session"))
  const session = asRecord(payload.session)
  if (typeof session.root_identity_id !== "string") throw new PlatformApiError(502, "invalid_response", messages.platform_root.errors.session_invalid)
  return { rootIdentityId: session.root_identity_id }
}

type RootSignInInput = {
  accountIdentifier: string
  pin: string
  totpCode: string
}

async function signInPlatformRoot(input: RootSignInInput) {
  const payload = asRecord(await platformRequest("/api/v1/platform/root/authentication/verification", {
    method: "POST",
    body: {
      account_identifier: input.accountIdentifier,
      pin: input.pin,
      totp_code: input.totpCode,
    },
  }))
  const session = asRecord(payload.session)
  if (typeof session.root_identity_id !== "string" || typeof session.csrf_token !== "string") {
    throw new PlatformApiError(502, "invalid_response", messages.platform_root.errors.session_invalid)
  }
  sessionStorage.setItem(platformCsrfKey, session.csrf_token)
  return { rootIdentityId: session.root_identity_id }
}

async function signOutPlatformRoot() {
  await platformRequest("/api/v1/platform/root/session", { method: "DELETE", csrf: true })
  sessionStorage.removeItem(platformCsrfKey)
}

async function initializePlatformRoot(input: {
  token: string
  accountIdentifier: string
  pin: string
  pinConfirmation: string
}) {
  return asRecord(await platformRequest("/api/v1/platform/root/bootstrap/initialize", {
    method: "POST",
    body: {
      token: input.token,
      account_identifier: input.accountIdentifier,
      pin: input.pin,
      pin_confirmation: input.pinConfirmation,
    },
  }))
}

async function restartPlatformRootBootstrap(token: string) {
  await platformRequest("/api/v1/platform/root/bootstrap/restart", {
    method: "POST",
    body: { token },
  })
}

async function confirmPlatformRootBootstrap(input: {
  token: string
  totpCode: string
  recoveryMaterialsAcknowledged: boolean
}) {
  return asRecord(await platformRequest("/api/v1/platform/root/bootstrap/confirmation", {
    method: "POST",
    body: {
      token: input.token,
      totp_code: input.totpCode,
      recovery_materials_acknowledged: input.recoveryMaterialsAcknowledged,
    },
  }))
}

async function platformStepUp(actionCode: string, targetId?: string) {
  await platformRequest("/api/v1/platform/root/step-up/options", {
    method: "POST", csrf: true, body: { action_code: actionCode, target_id: targetId },
  })
  const totpCode = window.prompt("Enter the current six-digit Platform Root authenticator code.")?.trim() ?? ""
  if (!/^\d{6}$/.test(totpCode)) {
    throw new PlatformApiError(422, "totp_required", messages.platform_root.errors.totp_required)
  }
  await platformRequest("/api/v1/platform/root/step-up/verification", {
    method: "POST", csrf: true,
    body: { action_code: actionCode, totp_code: totpCode, target_id: targetId },
  })
}

async function startRootPinReset(accountIdentifier: string, pinResetKey: string) {
  return asRecord(await platformRequest("/api/v1/platform/root/recovery/pin-reset", {
    method: "POST",
    body: { account_identifier: accountIdentifier, pin_reset_key: pinResetKey },
  }))
}

async function completeRootPinReset(input: {
  ceremonyId: string
  ceremonyToken: string
  newPin: string
  newPinConfirmation: string
}) {
  return asRecord(await platformRequest("/api/v1/platform/root/recovery/pin-reset/confirmation", {
    method: "POST",
    body: {
      ceremony_id: input.ceremonyId,
      ceremony_token: input.ceremonyToken,
      new_pin: input.newPin,
      new_pin_confirmation: input.newPinConfirmation,
    },
  }))
}

async function startRootTotpRecovery(accountIdentifier: string, totpRecoveryKey: string) {
  return asRecord(await platformRequest("/api/v1/platform/root/recovery/totp", {
    method: "POST",
    body: { account_identifier: accountIdentifier, totp_recovery_key: totpRecoveryKey },
  }))
}

async function confirmRootTotpRecovery(input: {
  ceremonyId: string
  ceremonyToken: string
  totpCode: string
}) {
  return asRecord(await platformRequest("/api/v1/platform/root/recovery/totp/confirmation", {
    method: "POST",
    body: {
      ceremony_id: input.ceremonyId,
      ceremony_token: input.ceremonyToken,
      totp_code: input.totpCode,
    },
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
  completeRootPinReset,
  confirmPlatformRootBootstrap,
  confirmRootTotpRecovery,
  hasPlatformCsrf,
  initializePlatformRoot,
  platformRequest,
  readAdministration,
  readPlatformSession,
  signInPlatformRoot,
  signOutPlatformRoot,
  restartPlatformRootBootstrap,
  startRootPinReset,
  startRootTotpRecovery,
}
export type { RootSignInInput }
