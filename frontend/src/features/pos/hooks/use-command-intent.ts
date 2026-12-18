import { useCallback, useEffect, useRef, useState } from "react"

import {
  CommandIntentRegistry,
  isUnknownCommandOutcome,
} from "@/features/pos/lib/command-intent"
import {
  commandOutcomeStore,
} from "@/features/pos/lib/command-outcome-store"
import { reconcileCommand } from "@/features/pos/command-reconciliation-api"
import { useBranchScope } from "@/features/pos/branch-scope-context"

import type { CommandReconciliationDescriptor } from "@/features/pos/lib/command-outcome-store"

type CommandIntentOptions = Readonly<{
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
    try {
      commandOutcomeStore.assertRetryAllowed(slot, fingerprint, scope.branchId)
    } catch (caught: unknown) {
      setCommandError(caught)
      throw caught
    }
    const run = ++activeRun.current
    const key = intents.current.key(slot, fingerprint)
    try {
      await commandOutcomeStore.pending({
        idempotencyKey: key,
        slot,
        fingerprint,
        branchId: scope.branchId,
        branchName: branch?.name ?? "Chi nhánh chưa xác định",
        commandLabel: options.commandLabel ?? "Thao tác POS",
        resourceReference: options.resourceReference ?? "Đang chờ dữ liệu đối chiếu",
        reconciliation: options.reconciliation ?? null,
      })
    } catch (caught: unknown) {
      intents.current.resolved(slot)
      setCommandError(caught)
      throw caught
    }
    setBusySlot(slot)
    setCommandError(null)
    setUnknownOutcome(false)
    try {
      const result = await operation(key)
      await commandOutcomeStore.committed(key, resultReference(result))
      intents.current.resolved(slot)
      if (!isBranchScopeCurrent(scope)) throw new StaleBranchCommandResponseError()
      return result
    } catch (caught: unknown) {
      if (caught instanceof StaleBranchCommandResponseError) throw caught
      intents.current.failed(slot, caught)
      if (isUnknownCommandOutcome(caught)) {
        await commandOutcomeStore.unknown(key)
        if (options.reconciliation && isBranchScopeCurrent(scope)) {
          await reconcileUnknownCommand(
            scope.branchId, key, slot, options.reconciliation, intents.current
          )
        }
      } else await commandOutcomeStore.failed(key)
      if (run === activeRun.current && isBranchScopeCurrent(scope)) {
        setCommandError(caught)
        setUnknownOutcome(isUnknownCommandOutcome(caught))
      }
      throw caught
    } finally {
      if (run === activeRun.current && isBranchScopeCurrent(scope)) setBusySlot(null)
    }
  }, [branch, captureBranchScope, isBranchScopeCurrent])

  return { busySlot, clearCommandState, commandError, runCommand, unknownOutcome }
}

async function reconcileUnknownCommand(
  branchId: string,
  idempotencyKey: string,
  slot: string,
  descriptor: CommandReconciliationDescriptor,
  intents: CommandIntentRegistry,
) {
  await commandOutcomeStore.reconciling(idempotencyKey)
  try {
    const result = await reconcileCommand(branchId, idempotencyKey, descriptor)
    await commandOutcomeStore.reconciled(idempotencyKey, result.outcome, result.resultReference)
    if (result.outcome !== "unknown") intents.resolved(slot)
  } catch {
    await commandOutcomeStore.unknown(idempotencyKey)
  }
}

function resultReference(result: unknown) {
  if (typeof result !== "object" || result === null) return null
  const candidate = "id" in result ? result.id : null
  return typeof candidate === "string" && candidate.length > 0 ? candidate : null
}

export { useCommandIntent }
export type { CommandIntentOptions }
