import { useCallback, useContext, useEffect, useMemo, useRef, useState } from "react"

import { readBranchMemberships, selectBranchMembership } from "@/features/auth/auth-api"
import { AuthContext } from "@/features/auth/auth-context"
import { useOwnerAuth } from "@/features/owner-admin/owner-auth-context"
import { readOwnerBranchContext, selectOwnerBranch } from "@/features/owner-admin/owner-api"
import { BranchScopeContext } from "@/features/pos/branch-scope-context"
import { OperationEpoch } from "@/features/pos/lib/operation-epoch"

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
  roleKey: string | null
  effectiveCapabilities: string[]
}

function PosBranchScopeProvider({ children }: { children: ReactNode }) {
  const workforceContext = useContext(AuthContext)
  const workforceSession = workforceContext?.session ?? null
  const { session: ownerSession } = useOwnerAuth()
  const [accesses, setAccesses] = useState<OperationalBranchAccess[]>([])
  const [selectedAccessId, setSelectedAccessId] = useState<string | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<Error | null>(null)
  const operationEpoch = useRef(new OperationEpoch())
  const branchGeneration = useRef(0)
  const branchContextVersion = useRef<number | null>(null)
  const selectedBranchId = useRef<string | null>(null)
  const authorityKind = workforceSession ? "workforce" : ownerSession ? "owner" : null

  const performReload = useCallback(async (reconciliationError: Error | null) => {
    const requestEpoch = operationEpoch.current.begin()
    setLoading(true)
    if (!reconciliationError) setError(null)
    try {
      if (!authorityKind) throw new Error("Không có phiên vận hành thương hiệu hợp lệ.")
      let nextAccesses: OperationalBranchAccess[]
      let selectedId: string | null
      let nextVersion: number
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
        nextVersion = result.version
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
        nextVersion = result.version
      }
      if (!operationEpoch.current.isCurrent(requestEpoch)) return
      setAccesses(nextAccesses)
      branchContextVersion.current = nextVersion
      const selectedBranch = nextAccesses.find((item) => item.selectionId === selectedId)?.branchId ?? null
      if (selectedBranchId.current !== selectedBranch) {
        selectedBranchId.current = selectedBranch
        branchGeneration.current += 1
      }
      setSelectedAccessId(selectedId)
      if (!selectedId && nextAccesses.length === 1) {
        const selectedResult = authorityKind === "workforce"
          ? await selectBranchMembership(nextAccesses[0].selectionId, nextVersion)
          : await selectOwnerBranch(nextAccesses[0].branchId, nextVersion)
        if (operationEpoch.current.isCurrent(requestEpoch)) {
          branchContextVersion.current = selectedResult.version
          selectedBranchId.current = nextAccesses[0].branchId
          branchGeneration.current += 1
          setSelectedAccessId(nextAccesses[0].selectionId)
        }
      }
      if (operationEpoch.current.isCurrent(requestEpoch)) setError(reconciliationError)
    } catch (caught: unknown) {
      if (!operationEpoch.current.isCurrent(requestEpoch)) return
      setAccesses([])
      branchContextVersion.current = null
      setSelectedAccessId(null)
      if (selectedBranchId.current !== null) {
        selectedBranchId.current = null
        branchGeneration.current += 1
      }
      setError(caught instanceof Error ? caught : new Error("Không thể tải phạm vi Chi nhánh."))
    } finally {
      if (operationEpoch.current.isCurrent(requestEpoch)) setLoading(false)
    }
  }, [authorityKind, ownerSession])

  const reload = useCallback(() => performReload(null), [performReload])

  useEffect(() => {
    const mountedOperationEpoch = operationEpoch.current
    queueMicrotask(() => { void reload() })
    return () => {
      mountedOperationEpoch.invalidate()
      branchGeneration.current += 1
      branchContextVersion.current = null
      selectedBranchId.current = null
    }
  }, [reload])

  useEffect(() => {
    const handleOwnerBranchChange = () => { void reload() }
    window.addEventListener("after-four:owner-branch-scope-changed", handleOwnerBranchChange)
    return () => window.removeEventListener("after-four:owner-branch-scope-changed", handleOwnerBranchChange)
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
    const expectedVersion = branchContextVersion.current
    if (!access || !authorityKind || expectedVersion === null) return
    const requestEpoch = operationEpoch.current.begin()
    setLoading(true)
    setError(null)
    const request = authorityKind === "workforce"
      ? selectBranchMembership(access.selectionId, expectedVersion).then((result) => ({
        selectedId: result.selectedMembershipId,
        version: result.version,
      }))
      : selectOwnerBranch(access.branchId, expectedVersion).then((result) => ({
        selectedId: result.selectedBranchId,
        version: result.version,
      }))
    void request
      .then(({ selectedId, version }) => {
        if (!operationEpoch.current.isCurrent(requestEpoch)) return
        const committed = accesses.find((item) => item.selectionId === selectedId)
        if (!committed) throw new Error("Chi nhánh được chọn không còn trong phạm vi quyền.")
        branchContextVersion.current = version
        if (selectedBranchId.current !== committed.branchId) {
          selectedBranchId.current = committed.branchId
          branchGeneration.current += 1
        }
        setSelectedAccessId(selectedId)
      })
      .catch((caught: unknown) => {
        if (!operationEpoch.current.isCurrent(requestEpoch)) return
        const selectionError = caught instanceof Error
          ? caught
          : new Error("Không thể chọn Chi nhánh; đang đồng bộ lại trạng thái máy chủ.")
        void performReload(selectionError)
      })
      .finally(() => {
        if (operationEpoch.current.isCurrent(requestEpoch)) setLoading(false)
      })
  }, [accesses, authorityKind, performReload])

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
