import { useCallback, useEffect, useMemo, useRef, useState } from "react"

import { readBranchMemberships, selectBranchMembership } from "@/features/auth/auth-api"
import { BranchScopeContext } from "@/features/pos/branch-scope-context"
import { ApiError } from "@/lib/api-client"

import type { BranchMembership } from "@/features/auth/types/auth"
import type { CatalogContextDirectory } from "@/features/catalog/types/catalog"
import type { BranchScopeContextValue } from "@/features/pos/branch-scope-context"
import type { ReactNode } from "react"

function PosBranchScopeProvider({ children }: { children: ReactNode }) {
  const [memberships, setMemberships] = useState<BranchMembership[]>([])
  const [selectedMembershipId, setSelectedMembershipId] = useState<string | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<ApiError | null>(null)
  const generation = useRef(0)

  const reload = useCallback(async () => {
    const requestGeneration = ++generation.current
    setLoading(true)
    setError(null)
    try {
      const result = await readBranchMemberships()
      if (requestGeneration !== generation.current) return
      setMemberships(result.memberships)
      setSelectedMembershipId(result.selectedMembershipId)
      if (!result.selectedMembershipId && result.memberships.length === 1) {
        await selectBranchMembership(result.memberships[0].id)
        if (requestGeneration === generation.current) {
          setSelectedMembershipId(result.memberships[0].id)
        }
      }
    } catch (caught: unknown) {
      if (requestGeneration !== generation.current) return
      setMemberships([])
      setSelectedMembershipId(null)
      setError(caught instanceof ApiError ? caught : new ApiError(500, {}))
    } finally {
      if (requestGeneration === generation.current) setLoading(false)
    }
  }, [])

  useEffect(() => {
    queueMicrotask(() => { void reload() })
    return () => { generation.current += 1 }
  }, [reload])

  const selected = memberships.find((membership) => membership.id === selectedMembershipId) ?? null
  const directory = useMemo<CatalogContextDirectory>(() => {
    const groups = new Map<string, BranchMembership[]>()
    memberships.forEach((membership) => {
      const current = groups.get(membership.brandId) ?? []
      current.push(membership)
      groups.set(membership.brandId, current)
    })
    return {
      scopeName: "Các chi nhánh được phép",
      brands: Array.from(groups, ([brandId, items]) => ({
        id: brandId,
        name: items[0]?.brandName ?? brandId,
        branches: items.map((membership) => ({
          id: membership.branchId,
          name: membership.branchName,
          timezone_name: membership.branchTimezoneName,
        })),
      })),
    }
  }, [memberships])

  const selectBranch = useCallback((branchId: string) => {
    const membership = memberships.find((item) => item.branchId === branchId)
    if (!membership) return
    setLoading(true)
    setError(null)
    void selectBranchMembership(membership.id)
      .then(() => setSelectedMembershipId(membership.id))
      .catch((caught: unknown) => {
        setError(caught instanceof ApiError ? caught : new ApiError(500, {}))
      })
      .finally(() => setLoading(false))
  }, [memberships])

  const value = useMemo<BranchScopeContextValue>(() => ({
    directory,
    branch: selected ? {
      id: selected.branchId,
      name: selected.branchName,
      timezone_name: selected.branchTimezoneName,
    } : null,
    brandId: selected?.brandId ?? null,
    loading,
    error,
    selectBranch,
    reload,
  }), [directory, error, loading, reload, selectBranch, selected])

  return <BranchScopeContext.Provider value={value}>{children}</BranchScopeContext.Provider>
}

export { PosBranchScopeProvider }
