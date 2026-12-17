import { useCallback, useEffect, useRef, useState } from "react"

import { CommandIntentRegistry } from "@/features/pos/lib/command-intent"
import { ApiTransportError } from "@/lib/api-client"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import { StaleBranchResponseError } from "@/features/pos/hooks/use-branch-response-guard"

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
      setCommandError(null)
      setUnknownOutcome(false)
    })
  }, [branch?.id])

  const runCommand = useCallback(async <T,>(slot: string, fingerprint: string, operation: (key: string) => Promise<T>) => {
    const scope = captureBranchScope()
    const run = ++activeRun.current
    const key = intents.current.key(slot, fingerprint)
    setBusySlot(slot)
    setCommandError(null)
    setUnknownOutcome(false)
    try {
      const result = await operation(key)
      if (!isBranchScopeCurrent(scope)) throw new StaleBranchResponseError()
      intents.current.resolved(slot)
      return result
    } catch (caught: unknown) {
      if (caught instanceof StaleBranchResponseError) throw caught
      intents.current.failed(slot, caught)
      if (run === activeRun.current && isBranchScopeCurrent(scope)) {
        setCommandError(caught)
        setUnknownOutcome(caught instanceof ApiTransportError)
      }
      throw caught
    } finally {
      if (run === activeRun.current && isBranchScopeCurrent(scope)) setBusySlot(null)
    }
  }, [captureBranchScope, isBranchScopeCurrent])

  return { busySlot, clearCommandState, commandError, runCommand, unknownOutcome }
}

export { useCommandIntent }
