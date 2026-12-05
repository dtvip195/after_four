import { useCallback, useRef, useState } from "react"

import { CommandIntentRegistry } from "@/features/pos/lib/command-intent"
import { ApiTransportError } from "@/lib/api-client"

function useCommandIntent() {
  const [busySlot, setBusySlot] = useState<string | null>(null)
  const [commandError, setCommandError] = useState<unknown>(null)
  const [unknownOutcome, setUnknownOutcome] = useState(false)
  const intents = useRef(new CommandIntentRegistry())
  const clearCommandState = useCallback(() => {
    setCommandError(null)
    setUnknownOutcome(false)
  }, [])

  const runCommand = useCallback(async <T,>(slot: string, fingerprint: string, operation: (key: string) => Promise<T>) => {
    const key = intents.current.key(slot, fingerprint)
    setBusySlot(slot)
    setCommandError(null)
    setUnknownOutcome(false)
    try {
      const result = await operation(key)
      intents.current.resolved(slot)
      return result
    } catch (caught: unknown) {
      intents.current.failed(slot, caught)
      setCommandError(caught)
      setUnknownOutcome(caught instanceof ApiTransportError)
      throw caught
    } finally {
      setBusySlot(null)
    }
  }, [])

  return { busySlot, clearCommandState, commandError, runCommand, unknownOutcome }
}

export { useCommandIntent }
