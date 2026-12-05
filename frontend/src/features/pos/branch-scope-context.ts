import { createContext, useContext } from "react"

import type { ApiError } from "@/lib/api-client"
import type { CatalogContextBranch, CatalogContextDirectory } from "@/features/catalog/types/catalog"

type BranchScopeContextValue = {
  directory: CatalogContextDirectory | null
  branch: CatalogContextBranch | null
  brandId: string | null
  loading: boolean
  error: ApiError | null
  selectBranch: (branchId: string) => void
  reload: () => Promise<void>
}

const BranchScopeContext = createContext<BranchScopeContextValue | null>(null)

function useBranchScope() {
  const value = useContext(BranchScopeContext)
  if (!value) throw new Error("useBranchScope must be used within PosBranchScopeProvider")
  return value
}

export { BranchScopeContext, useBranchScope }
export type { BranchScopeContextValue }
