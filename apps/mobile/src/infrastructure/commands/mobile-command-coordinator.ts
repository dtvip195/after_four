import * as Crypto from "expo-crypto"

import { CommandCoordinator } from "@/features/command-recovery/application/command-coordinator"
import { fingerprintCommand } from "@/infrastructure/commands/sha256-command-fingerprint"
import { SQLiteCommandIntentStore } from "@/infrastructure/commands/sqlite-command-intent-store"

const mobileCommandJournal = new SQLiteCommandIntentStore()
const mobileCommandCoordinator = new CommandCoordinator(mobileCommandJournal, {
  createIntentId: () => Crypto.randomUUID(),
  createIdempotencyKey: () => `mobile-${Crypto.randomUUID()}`,
  fingerprint: fingerprintCommand,
})

export { mobileCommandCoordinator, mobileCommandJournal }
