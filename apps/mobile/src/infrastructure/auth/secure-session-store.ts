import * as SecureStore from "expo-secure-store"

import { SecureStorageUnavailableError } from "@/infrastructure/api/errors"

const storageKey = "after-four.mobile-session.v2"
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const tokenPattern = /^[0-9a-f-]{36}\.[-_A-Za-z0-9]{32,128}$/

type StoredMobileSession = {
  id: string
  userId: string
  brandId: string
  branchId: string | null
  workforceBranchMembershipId: string | null
  username: string
  token: string
  idleExpiresAt: string
  absoluteExpiresAt: string
}

function validSession(value: unknown): value is StoredMobileSession {
  if (typeof value !== "object" || value === null || Array.isArray(value)) return false
  const session = value as Record<string, unknown>
  return typeof session.id === "string" && uuidPattern.test(session.id) &&
    typeof session.userId === "string" && uuidPattern.test(session.userId) &&
    typeof session.brandId === "string" && uuidPattern.test(session.brandId) &&
    (session.branchId === null || (typeof session.branchId === "string" && uuidPattern.test(session.branchId))) &&
    (session.workforceBranchMembershipId === null ||
      (typeof session.workforceBranchMembershipId === "string" && uuidPattern.test(session.workforceBranchMembershipId))) &&
    typeof session.username === "string" && session.username.length > 0 &&
    typeof session.token === "string" && tokenPattern.test(session.token) &&
    session.token.startsWith(`${session.id}.`) &&
    typeof session.idleExpiresAt === "string" && Number.isFinite(Date.parse(session.idleExpiresAt)) &&
    typeof session.absoluteExpiresAt === "string" && Number.isFinite(Date.parse(session.absoluteExpiresAt))
}

async function readStoredSession(): Promise<StoredMobileSession | null> {
  try {
    const encoded = await SecureStore.getItemAsync(storageKey)
    if (!encoded) return null
    const decoded: unknown = JSON.parse(encoded)
    if (!validSession(decoded)) {
      await SecureStore.deleteItemAsync(storageKey)
      return null
    }
    return decoded
  } catch {
    throw new SecureStorageUnavailableError()
  }
}

async function writeStoredSession(session: StoredMobileSession) {
  if (!validSession(session)) throw new Error("Không thể lưu bằng chứng phiên di động không hợp lệ")
  try {
    await SecureStore.setItemAsync(storageKey, JSON.stringify(session), {
      keychainAccessible: SecureStore.WHEN_UNLOCKED_THIS_DEVICE_ONLY,
    })
  } catch {
    throw new SecureStorageUnavailableError()
  }
}

async function clearStoredSession() {
  try {
    await SecureStore.deleteItemAsync(storageKey)
  } catch {
    throw new SecureStorageUnavailableError()
  }
}

export { clearStoredSession, readStoredSession, writeStoredSession }
export type { StoredMobileSession }
