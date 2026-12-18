import { ApiRepresentationError, ApiTransportError } from "@/lib/api-client"

type Intent = { fingerprint: string; key: string }

function createIdempotencyKey() {
  return `web-${crypto.randomUUID()}`
}

class CommandIntentRegistry {
  private intents = new Map<string, Intent>()

  key(slot: string, fingerprint: string) {
    const existing = this.intents.get(slot)
    if (existing?.fingerprint === fingerprint) return existing.key
    const key = createIdempotencyKey()
    this.intents.set(slot, { fingerprint, key })
    return key
  }

  resolved(slot: string) {
    this.intents.delete(slot)
  }

  failed(slot: string, error: unknown) {
    if (!isUnknownCommandOutcome(error)) this.intents.delete(slot)
  }

  pending(slot: string) {
    return this.intents.get(slot)?.key ?? null
  }
}

function isUnknownCommandOutcome(error: unknown) {
  return error instanceof ApiTransportError || error instanceof ApiRepresentationError
}

export { CommandIntentRegistry, isUnknownCommandOutcome }
