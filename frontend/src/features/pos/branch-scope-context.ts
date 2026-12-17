import { createContext, useContext } from "react"

import type { CatalogContextBranch, CatalogContextDirectory } from "@/features/catalog/types/catalog"

type BranchScopeToken = Readonly<{
  branchId: string | null
  generation: number
}>

type BranchScopeContextValue = {
  directory: CatalogContextDirectory | null
  branch: CatalogContextBranch | null
  brandId: string | null
  roleKey: string | null
  effectiveCapabilities: readonly string[]
  loading: boolean
  error: Error | null
  selectBranch: (branchId: string) => void
  reload: () => Promise<void>
  captureBranchScope: () => BranchScopeToken
  isBranchScopeCurrent: (token: BranchScopeToken) => boolean
}

const BranchScopeContext = createContext<BranchScopeContextValue | null>(null)

function useBranchScope() {
  const value = useContext(BranchScopeContext)
  if (!value) throw new Error("useBranchScope must be used within PosBranchScopeProvider")
  return value
}

export { BranchScopeContext, useBranchScope }
export type { BranchScopeContextValue, BranchScopeToken }
