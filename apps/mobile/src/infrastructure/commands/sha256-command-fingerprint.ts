import * as Crypto from "expo-crypto"

import type { CommandFingerprint } from "@/features/command-recovery/application/command-coordinator"

function canonicalJson(value: unknown): string {
  if (value === null || typeof value === "string" || typeof value === "boolean") return JSON.stringify(value)
  if (typeof value === "number" && Number.isFinite(value)) return JSON.stringify(value)
  if (Array.isArray(value)) return `[${value.map((item) => canonicalJson(item)).join(",")}]`
  if (typeof value === "object") {
    const record = value as Record<string, unknown>
    return `{${Object.keys(record).sort().filter((key) => record[key] !== undefined).map((key) => (
      `${JSON.stringify(key)}:${canonicalJson(record[key])}`
    )).join(",")}}`
  }
  throw new TypeError("Command descriptor must be JSON-compatible")
}

const fingerprintCommand: CommandFingerprint = async ({ operation, target, payload }) => (
  Crypto.digestStringAsync(
    Crypto.CryptoDigestAlgorithm.SHA256,
    canonicalJson({ operation, target, payload }),
  )
)

export { canonicalJson, fingerprintCommand }
