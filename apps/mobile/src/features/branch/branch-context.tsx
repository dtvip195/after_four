import { createContext, type ReactNode, useCallback, useContext, useEffect, useMemo, useState } from "react"
import { messages } from "@after-four/contracts"

import {
  branchHasCapability,
  readAuthorizedBranches,
  selectAuthorizedBranch,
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
  selectBranch: (branchId: string) => Promise<void>
  reload: () => Promise<void>
}

const BranchContext = createContext<BranchContextValue | null>(null)

function BranchProvider({ children }: { children: ReactNode }) {
  const [directory, setDirectory] = useState<BranchDirectory | null>(null)
  const [membershipId, setMembershipId] = useState("")
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)

  const reload = useCallback(async () => {
    setLoading(true)
    setError(null)
    try {
      const next = await readAuthorizedBranches()
      setDirectory(next)
      const branches = next.brands.flatMap((brand) => brand.branches)
      let selected = next.selectedMembershipId ?? ""
      if (!selected && branches.length === 1) {
        await selectAuthorizedBranch(branches[0].membershipId)
        selected = branches[0].membershipId
      }
      setMembershipId(selected)
    } catch (caught: unknown) {
      setDirectory(null)
      setMembershipId("")
      setError(caught instanceof Error ? caught.message : messages.branch.errors.branch_load_failed)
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
    const candidate = brand.branches.find((item) => item.membershipId === membershipId)
    if (candidate) {
      branch = candidate
      brandId = brand.id
      break
    }
  }

  const selectBranch = useCallback(async (nextBranchId: string) => {
    const authorized = directory?.brands.flatMap((brand) => brand.branches)
      .find((item) => item.id === nextBranchId)
    if (!authorized) return
    setLoading(true)
    setError(null)
    try {
      await selectAuthorizedBranch(authorized.membershipId)
      setMembershipId(authorized.membershipId)
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.branch.errors.branch_selection_failed)
    } finally {
      setLoading(false)
    }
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
