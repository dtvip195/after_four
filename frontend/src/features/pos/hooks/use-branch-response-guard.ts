import { useCallback } from "react"

import { useBranchScope } from "@/features/pos/branch-scope-context"

class StaleBranchResponseError extends Error {
  constructor() {
    super("Phản hồi thuộc Chi nhánh trước đã bị bỏ qua.")
    this.name = "StaleBranchResponseError"
  }
}

function useBranchResponseGuard() {
  const { captureBranchScope, isBranchScopeCurrent } = useBranchScope()

  return useCallback(async <T,>(operation: () => Promise<T>) => {
    const token = captureBranchScope()
    const result = await operation()
    if (!isBranchScopeCurrent(token)) throw new StaleBranchResponseError()
    return result
  }, [captureBranchScope, isBranchScopeCurrent])
}

export { StaleBranchResponseError, useBranchResponseGuard }
