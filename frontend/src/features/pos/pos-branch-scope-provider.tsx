import { useCallback, useEffect, useMemo, useRef, useState } from "react"

import { readBranchMemberships, selectBranchMembership } from "@/features/auth/auth-api"
import { useAuth } from "@/features/auth/auth-context"
import { useOwnerAuth } from "@/features/owner-admin/owner-auth-context"
import { readOwnerBranchContext, selectOwnerBranch } from "@/features/owner-admin/owner-api"
import { BranchScopeContext } from "@/features/pos/branch-scope-context"

import type { CatalogContextDirectory } from "@/features/catalog/types/catalog"
import type { BranchScopeContextValue } from "@/features/pos/branch-scope-context"
import type { ReactNode } from "react"

type OperationalBranchAccess = {
  selectionId: string
  brandId: string
  brandName: string
  branchId: string
  branchName: string
  branchTimezoneName: string
  roleKey: string
  effectiveCapabilities: string[]
}

function PosBranchScopeProvider({ children }: { children: ReactNode }) {
  const { session: workforceSession } = useAuth()
  const { session: ownerSession } = useOwnerAuth()
  const [accesses, setAccesses] = useState<OperationalBranchAccess[]>([])
  const [selectedAccessId, setSelectedAccessId] = useState<string | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<Error | null>(null)
  const generation = useRef(0)
  const selectionGeneration = useRef(0)
  const branchGeneration = useRef(0)
  const selectedBranchId = useRef<string | null>(null)
  const authorityKind = workforceSession ? "workforce" : ownerSession ? "owner" : null

  const reload = useCallback(async () => {
    const requestGeneration = ++generation.current
    setLoading(true)
    setError(null)
    try {
      if (!authorityKind) throw new Error("Không có phiên vận hành thương hiệu hợp lệ.")
      let nextAccesses: OperationalBranchAccess[]
      let selectedId: string | null
      if (authorityKind === "workforce") {
        const result = await readBranchMemberships()
        nextAccesses = result.memberships.map((membership) => ({
          selectionId: membership.id,
          brandId: membership.brandId,
          brandName: membership.brandName,
          branchId: membership.branchId,
          branchName: membership.branchName,
          branchTimezoneName: membership.branchTimezoneName,
          roleKey: membership.roleKey,
          effectiveCapabilities: membership.effectiveCapabilities,
        }))
        selectedId = result.selectedMembershipId
      } else {
        if (!ownerSession) throw new Error("Không có phiên chủ sở hữu hợp lệ.")
        const result = await readOwnerBranchContext()
        nextAccesses = result.branches.map((branch) => ({
          selectionId: branch.id,
          brandId: ownerSession.brandId,
          brandName: ownerSession.brandId,
          branchId: branch.id,
          branchName: branch.name,
          branchTimezoneName: branch.timezoneName,
          roleKey: result.roleKey,
          effectiveCapabilities: result.effectiveCapabilities,
        }))
        selectedId = result.selectedBranchId
      }
      if (requestGeneration !== generation.current) return
      setAccesses(nextAccesses)
      const selectedBranch = nextAccesses.find((item) => item.selectionId === selectedId)?.branchId ?? null
      if (selectedBranchId.current !== selectedBranch) {
        selectedBranchId.current = selectedBranch
        branchGeneration.current += 1
      }
      setSelectedAccessId(selectedId)
      if (!selectedId && nextAccesses.length === 1) {
        if (authorityKind === "workforce") await selectBranchMembership(nextAccesses[0].selectionId)
        else await selectOwnerBranch(nextAccesses[0].branchId)
        if (requestGeneration === generation.current) {
          selectedBranchId.current = nextAccesses[0].branchId
          branchGeneration.current += 1
          setSelectedAccessId(nextAccesses[0].selectionId)
        }
      }
    } catch (caught: unknown) {
      if (requestGeneration !== generation.current) return
      setAccesses([])
      setSelectedAccessId(null)
      if (selectedBranchId.current !== null) {
        selectedBranchId.current = null
        branchGeneration.current += 1
      }
      setError(caught instanceof Error ? caught : new Error("Không thể tải phạm vi Chi nhánh."))
    } finally {
      if (requestGeneration === generation.current) setLoading(false)
    }
  }, [authorityKind, ownerSession])

  useEffect(() => {
    queueMicrotask(() => { void reload() })
    return () => {
      generation.current += 1
      selectionGeneration.current += 1
      branchGeneration.current += 1
      selectedBranchId.current = null
    }
  }, [reload])

  const selected = accesses.find((access) => access.selectionId === selectedAccessId) ?? null
  const directory = useMemo<CatalogContextDirectory>(() => {
    const groups = new Map<string, OperationalBranchAccess[]>()
    accesses.forEach((access) => {
      const current = groups.get(access.brandId) ?? []
      current.push(access)
      groups.set(access.brandId, current)
    })
    return {
      scopeName: authorityKind === "owner" ? "Các chi nhánh của thương hiệu" : "Các chi nhánh được phép",
      brands: Array.from(groups, ([brandId, items]) => ({
        id: brandId,
        name: items[0]?.brandName ?? brandId,
        branches: items.map((access) => ({
          id: access.branchId,
          name: access.branchName,
          timezone_name: access.branchTimezoneName,
        })),
      })),
    }
  }, [accesses, authorityKind])

  const selectBranch = useCallback((branchId: string) => {
    const access = accesses.find((item) => item.branchId === branchId)
    if (!access || !authorityKind) return
    const requestGeneration = ++selectionGeneration.current
    setLoading(true)
    setError(null)
    const request = authorityKind === "workforce"
      ? selectBranchMembership(access.selectionId).then(() => access.selectionId)
      : selectOwnerBranch(access.branchId).then((result) => result.selectedBranchId)
    void request
      .then((selectedId) => {
        if (requestGeneration !== selectionGeneration.current) return
        const committed = accesses.find((item) => item.selectionId === selectedId)
        if (!committed) throw new Error("Chi nhánh được chọn không còn trong phạm vi quyền.")
        if (selectedBranchId.current !== committed.branchId) {
          selectedBranchId.current = committed.branchId
          branchGeneration.current += 1
        }
        setSelectedAccessId(selectedId)
      })
      .catch((caught: unknown) => {
        if (requestGeneration !== selectionGeneration.current) return
        setError(caught instanceof Error ? caught : new Error("Không thể chọn Chi nhánh."))
      })
      .finally(() => {
        if (requestGeneration === selectionGeneration.current) setLoading(false)
      })
  }, [accesses, authorityKind])

  const captureBranchScope = useCallback(() => ({
    branchId: selectedBranchId.current,
    generation: branchGeneration.current,
  }), [])

  const isBranchScopeCurrent = useCallback((token: ReturnType<typeof captureBranchScope>) => (
    token.branchId === selectedBranchId.current && token.generation === branchGeneration.current
  ), [])

  const value = useMemo<BranchScopeContextValue>(() => ({
    directory,
    branch: selected ? {
      id: selected.branchId,
      name: selected.branchName,
      timezone_name: selected.branchTimezoneName,
    } : null,
    brandId: selected?.brandId ?? null,
    roleKey: selected?.roleKey ?? null,
    effectiveCapabilities: selected?.effectiveCapabilities ?? [],
    loading,
    error,
    selectBranch,
    reload,
    captureBranchScope,
    isBranchScopeCurrent,
  }), [captureBranchScope, directory, error, isBranchScopeCurrent, loading, reload, selectBranch, selected])

  return <BranchScopeContext.Provider value={value}>{children}</BranchScopeContext.Provider>
}

export { PosBranchScopeProvider }
