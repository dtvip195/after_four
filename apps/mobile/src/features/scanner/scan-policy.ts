const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i

type ScanDecision =
  | { kind: "accepted"; variantId: string }
  | { kind: "invalid" }
  | { kind: "duplicate" }

function parseVariantCode(value: string) {
  const normalized = value.trim()
  return uuidPattern.test(normalized) ? normalized.toLowerCase() : null
}

class ScanDebouncer {
  private lastValue: string | null = null
  private lastAt = 0

  constructor(private readonly intervalMilliseconds = 1_500) {}

  decide(value: string, now = Date.now()): ScanDecision {
    const variantId = parseVariantCode(value)
    if (!variantId) return { kind: "invalid" }
    if (variantId === this.lastValue && now - this.lastAt < this.intervalMilliseconds) {
      return { kind: "duplicate" }
    }
    this.lastValue = variantId
    this.lastAt = now
    return { kind: "accepted", variantId }
  }
}

export { ScanDebouncer, parseVariantCode }
export type { ScanDecision }
