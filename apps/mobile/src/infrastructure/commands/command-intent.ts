import * as Crypto from "expo-crypto"

import { ApiTransportError } from "@/infrastructure/api/errors"

type Intent = { fingerprint: string; key: string }

class CommandIntentRegistry {
  private readonly intents = new Map<string, Intent>()
  private readonly createKey: () => string

  constructor(createKey: () => string = () => `mobile-${Crypto.randomUUID()}`) {
    this.createKey = createKey
  }

  key(slot: string, fingerprint: string) {
    const existing = this.intents.get(slot)
    if (existing?.fingerprint === fingerprint) return existing.key
    const key = this.createKey()
    this.intents.set(slot, { fingerprint, key })
    return key
  }

  resolved(slot: string) {
    this.intents.delete(slot)
  }

  failed(slot: string, error: unknown) {
    if (!(error instanceof ApiTransportError) || !error.outcomeUnknown) this.intents.delete(slot)
  }

  pending(slot: string) {
    return this.intents.get(slot)?.key ?? null
  }
}

export { CommandIntentRegistry }
