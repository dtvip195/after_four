import type { CommandOperation, CommandTarget, CommandTargetByOperation } from "@/features/command-recovery/application/command-operation"

type CommandScope = {
  actorId: string
  organizationId: string
  branchId: string
}

type CommandIntentState = "prepared" | "dispatching" | "unknown" | "reconciling" | "resolved"
type CommandDispatchPhase = "not_started" | "request_started" | "response_received" | "response_parsed" | "contract_validated"
type CommandResolutionKind = "committed" | "rejected" | "not_dispatched" | "manual_review"

type CommandResultReference = {
  type: string
  id: string
  version: number | null
}

type CommandIntent = CommandScope & {
  intentId: string
  operation: CommandOperation
  target: CommandTarget
  payloadFingerprint: string
  idempotencyKey: string
  state: CommandIntentState
  dispatchPhase: CommandDispatchPhase
  dispatchAttemptCount: number
  createdAt: string
  updatedAt: string
  firstDispatchAt: string | null
  lastDispatchAt: string | null
  lastReconciledAt: string | null
  resolvedAt: string | null
  resolutionKind: CommandResolutionKind | null
  resolutionCode: string | null
  resultReference: CommandResultReference | null
}

type NewCommandIntent = Omit<CommandIntent,
  "state" | "dispatchPhase" | "dispatchAttemptCount" | "createdAt" | "updatedAt" |
  "firstDispatchAt" | "lastDispatchAt" | "lastReconciledAt" | "resolvedAt" |
  "resolutionKind" | "resolutionCode" | "resultReference"
>

type CommandResolution = {
  kind: CommandResolutionKind
  code?: string | null
  resultReference?: CommandResultReference | null
}

interface CommandJournal {
  create(intent: NewCommandIntent): Promise<CommandIntent>
  find(intentId: string): Promise<CommandIntent | null>
  markDispatchStarted(intentId: string, occurredAt: string): Promise<void>
  markDispatchPhase(intentId: string, phase: CommandDispatchPhase, occurredAt: string): Promise<void>
  markUnknown(intentId: string, occurredAt: string): Promise<void>
  markReconciling(intentId: string, occurredAt: string): Promise<void>
  resolve(intentId: string, resolution: CommandResolution, occurredAt: string): Promise<void>
  unresolved(scope: CommandScope): Promise<CommandIntent[]>
  recent(scope: CommandScope, limit?: number): Promise<CommandIntent[]>
}

type CommandDescriptor<O extends CommandOperation = CommandOperation> = {
  operation: O
  target: CommandTargetByOperation[O]
  payload: unknown
}

type CommandTransportLifecycle = {
  requestStarted: () => Promise<void>
  responseReceived: () => Promise<void>
  responseParsed: () => Promise<void>
}

type CommandDispatchContext = {
  idempotencyKey: string
  transportLifecycle: CommandTransportLifecycle
}

type CommandExecution<T, O extends CommandOperation = CommandOperation> = CommandDescriptor<O> & {
  scope: CommandScope
  dispatch: (context: CommandDispatchContext) => Promise<T>
  resultReference?: (result: T) => CommandResultReference | null
}

export type {
  CommandDescriptor,
  CommandDispatchContext,
  CommandDispatchPhase,
  CommandExecution,
  CommandIntent,
  CommandIntentState,
  CommandJournal,
  CommandResolution,
  CommandResolutionKind,
  CommandResultReference,
  CommandScope,
  CommandTransportLifecycle,
  NewCommandIntent,
}
