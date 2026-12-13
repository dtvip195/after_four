function validAmount(value: string) {
  return /^[1-9]\d*$/.test(value)
}

function validDigest(value: string) {
  return /^[a-f0-9]{64}$/.test(value)
}

function validEvidenceReference(value: string) {
  const canonical = value.trim()
  const hasControlCharacter = Array.from(canonical).some((character) => {
    const codePoint = character.codePointAt(0) ?? 0
    return codePoint < 32 || codePoint === 127
  })
  return canonical.length > 0 && canonical.length <= 200 && !hasControlCharacter
}

function validRefundExecutionEvidence(
  refund: { method: string } | null,
  evidenceReference: string,
  externalReference: string,
) {
  if (!refund) return false
  if (refund.method === "cash_manual") return validEvidenceReference(evidenceReference)
  if (refund.method === "bank_transfer_manual") {
    return validEvidenceReference(evidenceReference) && validEvidenceReference(externalReference)
  }
  return false
}

export { validAmount, validDigest, validEvidenceReference, validRefundExecutionEvidence }
