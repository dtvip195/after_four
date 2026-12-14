type CommandScope = {
  actorId: string
  organizationId: string
  branchId: string
}

type CommandIntentState = "prepared" | "unknown"

type CommandIntent = CommandScope & {
  operation: string
  target: string
  payloadFingerprint: string
  idempotencyKey: string
  state: CommandIntentState
  createdAt: string
  updatedAt: string
}

type NewCommandIntent = Omit<CommandIntent, "idempotencyKey" | "state" | "createdAt" | "updatedAt">

type AcquireCommandIntentResult =
  | { kind: "acquired"; intent: CommandIntent; created: boolean }
  | { kind: "payload_conflict"; intent: CommandIntent }

interface CommandIntentStore {
  acquire(intent: NewCommandIntent, createIdempotencyKey: () => string): Promise<AcquireCommandIntentResult>
  markUnknown(idempotencyKey: string): Promise<void>
  resolve(idempotencyKey: string): Promise<void>
  unresolved(scope: CommandScope): Promise<CommandIntent[]>
}

function commandLogicalKey(input: CommandScope & { operation: string; target: string }) {
  return JSON.stringify([
    input.actorId,
    input.organizationId,
    input.branchId,
    input.operation,
    input.target,
  ])
}

export { commandLogicalKey }
export type {
  AcquireCommandIntentResult,
  CommandIntent,
  CommandIntentState,
  CommandIntentStore,
  CommandScope,
  NewCommandIntent,
}
