import { createContext, type ReactNode, useCallback, useContext, useEffect, useMemo, useState } from "react"

import {
  branchHasCapability,
  readAuthorizedBranches,
  type Branch,
  type BranchDirectory,
} from "@/features/branch/branch-api"

type BranchContextValue = {
  directory: BranchDirectory | null
  branch: Branch | null
  brandId: string | null
  loading: boolean
  error: string | null
  hasCapability: (capability: string) => boolean
  selectBranch: (branchId: string) => void
  reload: () => Promise<void>
}

const BranchContext = createContext<BranchContextValue | null>(null)

function BranchProvider({ children }: { children: ReactNode }) {
  const [directory, setDirectory] = useState<BranchDirectory | null>(null)
  const [branchId, setBranchId] = useState("")
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)

  const reload = useCallback(async () => {
    setLoading(true)
    setError(null)
    try {
      const next = await readAuthorizedBranches()
      setDirectory(next)
      const branches = next.brands.flatMap((brand) => brand.branches)
      setBranchId((current) => {
        if (branches.some((branch) => branch.id === current)) return current
        return branches.length === 1 ? branches[0].id : ""
      })
    } catch (caught: unknown) {
      setDirectory(null)
      setBranchId("")
      setError(caught instanceof Error ? caught.message : "Không thể tải Branch được ủy quyền.")
    } finally {
      setLoading(false)
    }
  }, [])

  useEffect(() => {
    queueMicrotask(() => { void reload() })
  }, [reload])

  let branch: Branch | null = null
  let brandId: string | null = null
  for (const brand of directory?.brands ?? []) {
    const candidate = brand.branches.find((item) => item.id === branchId)
    if (candidate) {
      branch = candidate
      brandId = brand.id
      break
    }
  }

  const selectBranch = useCallback((nextBranchId: string) => {
    const authorized = directory?.brands.some((brand) => brand.branches.some((item) => item.id === nextBranchId))
    if (authorized) setBranchId(nextBranchId)
  }, [directory])

  const hasCapability = useCallback((capability: string) => (
    branchHasCapability(branch, capability)
  ), [branch])

  const value = useMemo<BranchContextValue>(() => ({
    directory,
    branch,
    brandId,
    loading,
    error,
    hasCapability,
    selectBranch,
    reload,
  }), [brandId, branch, directory, error, hasCapability, loading, reload, selectBranch])

  return <BranchContext.Provider value={value}>{children}</BranchContext.Provider>
}

function useBranch() {
  const value = useContext(BranchContext)
  if (!value) throw new Error("useBranch must be used within BranchProvider")
  return value
}

export { BranchProvider, useBranch }
export type { BranchContextValue }
