import { createContext, type ReactNode, useCallback, useContext, useEffect, useMemo, useRef, useState } from "react"
import { messages } from "@after-four/contracts"

import type { CommandIntent, CommandScope } from "@/features/command-recovery/application/command-intent"
import { useSession } from "@/features/auth/session-context"
import { useBranch } from "@/features/branch/branch-context"
import { mobileCommandCoordinator, mobileCommandJournal } from "@/infrastructure/commands/mobile-command-coordinator"
import { mobileCommandRecovery } from "@/infrastructure/commands/mobile-command-recovery"

type CommandRecoveryContextValue = {
  history: CommandIntent[]
  pendingCount: number
  loading: boolean
  error: string | null
  refresh: () => Promise<void>
  acknowledgedIntentIds: ReadonlySet<string>
  acknowledgeNewIntent: (intentId: string) => Promise<void>
}

const CommandRecoveryContext = createContext<CommandRecoveryContextValue | null>(null)

function CommandRecoveryProvider({ children }: { children: ReactNode }) {
  const { resumeSequence, session } = useSession()
  const { branch } = useBranch()
  const scope = useMemo<CommandScope>(() => {
    if (!session || !branch) throw new Error("Command recovery requires an authenticated Branch scope")
    return {
      actorId: session.userId,
      brandId: session.brandId,
      branchId: branch.id,
    }
  }, [branch, session])
  const [history, setHistory] = useState<CommandIntent[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [acknowledgedIntentIds, setAcknowledgedIntentIds] = useState<ReadonlySet<string>>(new Set())
  const running = useRef<Promise<void> | null>(null)

  const refresh = useCallback(() => {
    if (running.current) return running.current
    const task = (async () => {
      setLoading(true)
      setError(null)
      try {
        await mobileCommandRecovery.recover(scope)
      } catch (caught: unknown) {
        setError(caught instanceof Error
          ? caught.message
          : "Không thể đối chiếu lệnh đang chờ. Không lệnh nào được gửi lại tự động.")
      } finally {
        try {
          const [unresolved, recent] = await Promise.all([
            mobileCommandJournal.unresolved(scope),
            mobileCommandJournal.recent(scope),
          ])
          const unresolvedIds = new Set(unresolved.map((intent) => intent.intentId))
          setHistory(combineCommandHistory(unresolved, recent))
          setAcknowledgedIntentIds((current) => new Set(
            [...current].filter((intentId) => (
              unresolvedIds.has(intentId) && mobileCommandCoordinator.hasNewIntentAcknowledgement(intentId)
            )),
          ))
        } catch {
          setError(messages.operations.errors.command_journal_read_failed)
        }
        setLoading(false)
      }
    })()
    running.current = task
    return task.finally(() => {
      if (running.current === task) running.current = null
    })
  }, [scope])

  const acknowledgeNewIntent = useCallback(async (intentId: string) => {
    try {
      await mobileCommandCoordinator.acknowledgeNewIntent(intentId)
      setAcknowledgedIntentIds((current) => new Set([ ...current, intentId ]))
    } catch {
      setError(messages.operations.errors.command_intent_confirmation_failed)
    }
  }, [])

  useEffect(() => {
    queueMicrotask(() => { void refresh() })
  }, [refresh, resumeSequence])

  const value = useMemo<CommandRecoveryContextValue>(() => ({
    history,
    pendingCount: history.filter((intent) => intent.state !== "resolved").length,
    loading,
    error,
    refresh,
    acknowledgedIntentIds,
    acknowledgeNewIntent,
  }), [
    acknowledgeNewIntent, acknowledgedIntentIds, error, history, loading, refresh,
  ])

  return <CommandRecoveryContext.Provider value={value}>{children}</CommandRecoveryContext.Provider>
}

function combineCommandHistory(unresolved: CommandIntent[], recent: CommandIntent[]) {
  const unresolvedIds = new Set(unresolved.map((intent) => intent.intentId))
  return [ ...unresolved, ...recent.filter((intent) => !unresolvedIds.has(intent.intentId)) ]
}

function useCommandRecovery() {
  const value = useContext(CommandRecoveryContext)
  if (!value) throw new Error("useCommandRecovery must be used within CommandRecoveryProvider")
  return value
}

export { CommandRecoveryProvider, combineCommandHistory, useCommandRecovery }
