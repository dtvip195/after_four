type BusinessActionIntent = {
  resource_type: string
  resource_reference: string
  approval_decision: string
  attributes: Record<string, unknown>
}

function sensitiveCommandHeaders(
  _branchId: string,
  _actionCode: string,
  _intent: BusinessActionIntent,
  idempotencyKey: string,
) {
  return { "Idempotency-Key": idempotencyKey }
}

export { sensitiveCommandHeaders }
