import type { Refund } from "@/features/pos/types/operations"

function validAmount(value: string) {
  return /^[1-9]\d*$/.test(value)
}

function validDigest(value: string) {
  return /^[a-f0-9]{64}$/.test(value)
}

function validExecutionEvidence(refund: Refund | null, digest: string, reference: string) {
  if (!refund) return false
  if (refund.method === "cash_manual") return validDigest(digest)
  if (refund.method === "bank_transfer_manual") return validDigest(digest) && reference.trim().length > 0
  return true
}

export { validAmount, validDigest, validExecutionEvidence }
