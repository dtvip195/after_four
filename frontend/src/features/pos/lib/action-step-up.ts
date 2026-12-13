import { stepUpBusinessAction } from "@/features/auth/business-webauthn-api"

import type { BusinessActionIntent } from "@/features/auth/business-webauthn-api"

async function sensitiveCommandHeaders(
  branchId: string,
  actionCode: string,
  intent: BusinessActionIntent,
  idempotencyKey: string,
) {
  const assuranceId = await stepUpBusinessAction(branchId, actionCode, intent)
  return {
    "Idempotency-Key": idempotencyKey,
    "X-Action-Assurance": assuranceId,
  }
}

export { sensitiveCommandHeaders }
