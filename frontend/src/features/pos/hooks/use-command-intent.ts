import { useCallback, useEffect, useRef, useState } from "react"

import { CommandIntentRegistry } from "@/features/pos/lib/command-intent"
import {
  CommandRetryBlockedError,
  commandOutcomeStore,
} from "@/features/pos/lib/command-outcome-store"
import { reconcileCommand } from "@/features/pos/command-reconciliation-api"
import { ApiTransportError } from "@/lib/api-client"
import { useBranchScope } from "@/features/pos/branch-scope-context"

import type { CommandReconciliationDescriptor } from "@/features/pos/lib/command-outcome-store"

type CommandIntentOptions = Readonly<{
  isCurrent?: () => boolean
  allowNextIntent?: boolean
  idempotencyKey?: string
  commandLabel?: string
  resourceReference?: string
  reconciliation?: CommandReconciliationDescriptor
}>

class StaleBranchCommandResponseError extends Error {
  constructor() {
    super("Kết quả thuộc Chi nhánh trước và chỉ được lưu trong bằng chứng thao tác.")
    this.name = "StaleBranchCommandResponseError"
  }
}

function useCommandIntent() {
  const { branch, captureBranchScope, isBranchScopeCurrent } = useBranchScope()
  const [busySlot, setBusySlot] = useState<string | null>(null)
  const [commandError, setCommandError] = useState<unknown>(null)
  const [unknownOutcome, setUnknownOutcome] = useState(false)
  const intents = useRef(new CommandIntentRegistry())
  const activeRun = useRef(0)
  const clearCommandState = useCallback(() => {
    setCommandError(null)
    setUnknownOutcome(false)
  }, [])

  useEffect(() => {
    const branchRun = ++activeRun.current
    queueMicrotask(() => {
      if (branchRun !== activeRun.current) return

      setBusySlot(null)
    })
  }, [branch?.id])

  const runCommand = useCallback(async <T,>(
    slot: string,
    fingerprint: string,
    operation: (key: string) => Promise<T>,
    options: CommandIntentOptions = {},
  ) => {
    const scope = captureBranchScope()
    if (!scope.branchId) throw new Error("Chưa chọn Chi nhánh cho thao tác.")
    const isCurrent = () => isBranchScopeCurrent(scope) && (options.isCurrent?.() ?? true)
    try {
      commandOutcomeStore.assertRetryAllowed(slot, fingerprint, scope.branchId, options.allowNextIntent)
    } catch (caught: unknown) {
      if (caught instanceof CommandRetryBlockedError && isCurrent()) setCommandError(caught)
      throw caught
    }
    const run = ++activeRun.current
    const key = options.idempotencyKey ?? intents.current.key(slot, fingerprint)
    commandOutcomeStore.pending({
      idempotencyKey: key,
      allowNextIntent: options.allowNextIntent,
      slot,
      fingerprint,
      branchId: scope.branchId,
      branchName: branch?.name ?? "Chi nhánh chưa xác định",
      commandLabel: options.commandLabel ?? "Thao tác POS",
      resourceReference: options.resourceReference ?? "Đang chờ dữ liệu đối chiếu",
      reconciliation: options.reconciliation ?? null,
    })
    setBusySlot(slot)
    setCommandError(null)
    setUnknownOutcome(false)
    try {
      const result = await operation(key)
      commandOutcomeStore.committed(key, resultReference(result))
      intents.current.resolved(slot)
      if (!isCurrent()) throw new StaleBranchCommandResponseError()
      return result
    } catch (caught: unknown) {
      if (caught instanceof StaleBranchCommandResponseError) throw caught
      intents.current.failed(slot, caught)
      if (caught instanceof ApiTransportError) {
        commandOutcomeStore.unknown(key)
        if (options.reconciliation && isCurrent()) {
          await reconcileUnknownCommand(
            scope.branchId, key, slot, options.reconciliation, intents.current
          )
        }
      } else commandOutcomeStore.failed(key)
      if (run === activeRun.current && isCurrent()) {
        setCommandError(caught)
        setUnknownOutcome(caught instanceof ApiTransportError)
      }
      throw caught
    } finally {
      if (run === activeRun.current && isCurrent()) setBusySlot(null)
    }
  }, [branch?.name, captureBranchScope, isBranchScopeCurrent])

  return { busySlot, clearCommandState, commandError, runCommand, unknownOutcome }
}

async function reconcileUnknownCommand(
  branchId: string,
  idempotencyKey: string,
  slot: string,
  descriptor: CommandReconciliationDescriptor,
  intents: CommandIntentRegistry,
) {
  commandOutcomeStore.reconciling(idempotencyKey)
  try {
    const result = await reconcileCommand(branchId, idempotencyKey, descriptor)
    commandOutcomeStore.reconciled(idempotencyKey, result.outcome, result.resultReference)
    if (result.outcome !== "unknown") intents.resolved(slot)
  } catch {
    commandOutcomeStore.unknown(idempotencyKey)
  }
}

function resultReference(result: unknown) {
  if (typeof result !== "object" || result === null) return null
  const candidate = "id" in result ? result.id : null
  return typeof candidate === "string" && candidate.length > 0 ? candidate : null
}

export { useCommandIntent }
export type { CommandIntentOptions }
