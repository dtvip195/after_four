import { useCallback, useEffect, useMemo, useRef, useState } from "react"

import { readPosCatalogContexts } from "@/features/catalog/catalog-api"
import { BranchScopeContext } from "@/features/pos/branch-scope-context"
import { ApiError } from "@/lib/api-client"

import type { CatalogContextDirectory } from "@/features/catalog/types/catalog"
import type { BranchScopeContextValue } from "@/features/pos/branch-scope-context"
import type { ReactNode } from "react"

const storageKey = "after-four.pos-branch"

function PosBranchScopeProvider({ children }: { children: ReactNode }) {
  const [directory, setDirectory] = useState<CatalogContextDirectory | null>(null)
  const [branchId, setBranchId] = useState(() => sessionStorage.getItem(storageKey) ?? "")
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<ApiError | null>(null)
  const generation = useRef(0)
  const branchIdRef = useRef(branchId)

  const reload = useCallback(async () => {
    const requestGeneration = ++generation.current
    setLoading(true)
    setError(null)
    try {
      const next = await readPosCatalogContexts()
      if (requestGeneration !== generation.current) return
      setDirectory(next)
      const currentBranchId = branchIdRef.current
      const valid = next.brands.flatMap((brand) => brand.branches).some((branch) => branch.id === currentBranchId)
      const nextBranchId = valid ? currentBranchId : (next.brands[0]?.branches[0]?.id ?? "")
      branchIdRef.current = nextBranchId
      setBranchId(nextBranchId)
      if (nextBranchId) sessionStorage.setItem(storageKey, nextBranchId)
      else sessionStorage.removeItem(storageKey)
    } catch (caught: unknown) {
      if (requestGeneration !== generation.current) return
      setDirectory(null)
      setError(caught instanceof ApiError ? caught : new ApiError(500, {}))
    } finally {
      if (requestGeneration === generation.current) setLoading(false)
    }
  }, [])

  useEffect(() => {
    queueMicrotask(() => { void reload() })
    return () => { generation.current += 1 }
  }, [reload])

  let selectedBranch = null
  let selectedBrandId = null
  for (const brand of directory?.brands ?? []) {
    const branch = brand.branches.find((candidate) => candidate.id === branchId)
    if (!branch) continue
    selectedBranch = branch
    selectedBrandId = brand.id
    break
  }

  const selectBranch = useCallback((nextBranchId: string) => {
    const allowed = directory?.brands.flatMap((brand) => brand.branches).some((branch) => branch.id === nextBranchId)
    if (!allowed) return
    sessionStorage.setItem(storageKey, nextBranchId)
    branchIdRef.current = nextBranchId
    setBranchId(nextBranchId)
  }, [directory])

  const value = useMemo<BranchScopeContextValue>(() => ({
    directory,
    branch: selectedBranch,
    brandId: selectedBrandId,
    loading,
    error,
    selectBranch,
    reload,
  }), [directory, error, loading, reload, selectBranch, selectedBranch, selectedBrandId])

  return <BranchScopeContext.Provider value={value}>{children}</BranchScopeContext.Provider>
}

export { PosBranchScopeProvider }
