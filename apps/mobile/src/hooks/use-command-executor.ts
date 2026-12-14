import { useCallback, useRef } from "react"

import { useSession } from "@/features/auth/session-context"
import { useBranch } from "@/features/branch/branch-context"
import {
  CommandIntentUnavailableError,
  CommandPayloadConflictError,
  isCommandOutcomeUnknown,
} from "@/features/command-recovery/application/command-coordinator"
import type { CommandExecution } from "@/features/command-recovery/application/command-intent"
import { useCommandRecovery } from "@/features/command-recovery/command-recovery-context"
import { mobileCommandCoordinator } from "@/infrastructure/commands/mobile-command-coordinator"

type ScopedCommandExecution<T> = Omit<CommandExecution<T>, "scope"> & { interaction: string }

function useCommandExecutor() {
  const { session } = useSession()
  const { branch } = useBranch()
  const { refresh: refreshRecovery } = useCommandRecovery()
  const retryIntents = useRef(new Map<string, string>())

  return useCallback(async <T,>(execution: ScopedCommandExecution<T>) => {
    if (!session || !branch) return Promise.reject(new Error("Phiên người dùng và Branch đang hoạt động là bắt buộc."))
    const { interaction, ...command } = execution
    const scopedExecution = {
      ...command,
      scope: {
        actorId: session.userId,
        organizationId: session.organizationId,
        branchId: branch.id,
      },
    }
    const retryIntentId = retryIntents.current.get(interaction)
    try {
      const value = retryIntentId
        ? await mobileCommandCoordinator.retry(retryIntentId, scopedExecution)
        : await mobileCommandCoordinator.executeNew(scopedExecution)
      retryIntents.current.delete(interaction)
      void refreshRecovery()
      return value
    } catch (error: unknown) {
      if (isCommandOutcomeUnknown(error)) {
        retryIntents.current.set(interaction, error.intentId)
        void refreshRecovery()
      } else if (error instanceof CommandPayloadConflictError || error instanceof CommandIntentUnavailableError) {
        retryIntents.current.delete(interaction)
      } else {
        retryIntents.current.delete(interaction)
      }
      throw error
    }
  }, [branch, refreshRecovery, session])
}

export { useCommandExecutor }
export type { ScopedCommandExecution }
