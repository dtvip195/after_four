import { useCallback } from "react"

import { useSession } from "@/features/auth/session-context"
import { useBranch } from "@/features/branch/branch-context"
import type { CommandExecution } from "@/infrastructure/commands/command-coordinator"
import { mobileCommandCoordinator } from "@/infrastructure/commands/mobile-command-coordinator"

type ScopedCommandExecution<T> = Omit<CommandExecution<T>, "scope">

function useCommandExecutor() {
  const { session } = useSession()
  const { branch } = useBranch()

  return useCallback(<T,>(execution: ScopedCommandExecution<T>) => {
    if (!session || !branch) return Promise.reject(new Error("Phiên người dùng và Branch đang hoạt động là bắt buộc."))
    return mobileCommandCoordinator.execute({
      ...execution,
      scope: {
        actorId: session.userId,
        organizationId: session.organizationId,
        branchId: branch.id,
      },
    })
  }, [branch, session])
}

export { useCommandExecutor }
export type { ScopedCommandExecution }
