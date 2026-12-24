import { CircleAlert } from "lucide-react"
import { createContext, useCallback, useContext, useEffect, useRef, useState, type ReactNode } from "react"
import { Link, useNavigate } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { OwnerDashboardHeader } from "@/features/owner-admin/components/owner-dashboard-header"
import { useOwnerAuth } from "@/features/owner-admin/owner-auth-context"
import { decodeOwnerDashboard } from "@/features/owner-admin/lib/owner-dashboard-model"
import { readOwnerBranchContext, readOwnerDashboard, selectOwnerBranch } from "@/features/owner-admin/owner-api"

import type { OwnerDashboardBranchOption } from "@/features/owner-admin/types/owner-dashboard"

type OwnerPlatformContextValue = {
  brandName: string
  brandStatus: string
  branches: OwnerDashboardBranchOption[]
  selectedBranchId: string | null
  selectedBranchName: string | null
  branchLoading: boolean
  contextLoading: boolean
  registerRefresh: (handler: (() => void) | null) => () => void
}

type OwnerPlatformShellProps = {
  children: ReactNode
  pageTitle?: string
  pageDescription?: string
  pageActions?: ReactNode
  showPageHeader?: boolean
  pageEyebrow?: string
}

const OwnerPlatformContext = createContext<OwnerPlatformContextValue | null>(null)

function useOwnerPlatformContext() {
  const value = useContext(OwnerPlatformContext)
  if (!value) throw new Error("useOwnerPlatformContext must be used within OwnerPlatformShell")
  return value
}

function OwnerPlatformShell({
  children,
  pageTitle,
  pageDescription,
  pageActions,
  showPageHeader = true,
  pageEyebrow = "Nền tảng chủ sở hữu",
}: OwnerPlatformShellProps) {
  const { session, signOut } = useOwnerAuth()
  const navigate = useNavigate()
  const [brandName, setBrandName] = useState("Thương hiệu hiện tại")
  const [brandStatus, setBrandStatus] = useState("unknown")
  const [branches, setBranches] = useState<OwnerDashboardBranchOption[]>([])
  const [selectedBranchId, setSelectedBranchId] = useState<string | null>(null)
  const [branchVersion, setBranchVersion] = useState(0)
  const [branchLoading, setBranchLoading] = useState(false)
  const [contextLoading, setContextLoading] = useState(true)
  const [contextError, setContextError] = useState<string | null>(null)
  const [contextMessage, setContextMessage] = useState<string | null>(null)
  const contextLoadStarted = useRef(false)
  const refreshHandler = useRef<(() => void) | null>(null)

  const loadContext = useCallback(async () => {
    setContextLoading(true)
    setContextError(null)
    setContextMessage(null)
    const [dashboardResult, branchResult] = await Promise.allSettled([
      readOwnerDashboard(),
      readOwnerBranchContext(),
    ])

    if (dashboardResult.status === "fulfilled") {
      try {
        const dashboard = decodeOwnerDashboard(dashboardResult.value)
        setBrandName(dashboard.brand.name)
        setBrandStatus(dashboard.brand.status)
      } catch {
        setBrandName("Thương hiệu hiện tại")
        setBrandStatus("unknown")
      }
    }

    if (branchResult.status === "fulfilled") {
      setBranches(branchResult.value.branches)
      setSelectedBranchId(branchResult.value.selectedBranchId)
      setBranchVersion(branchResult.value.version)
    } else {
      setBranches([])
      setSelectedBranchId(null)
      setBranchVersion(0)
      setContextError("Không thể tải ngữ cảnh thương hiệu. Vui lòng thử lại.")
    }
    setContextLoading(false)
  }, [])

  useEffect(() => {
    if (contextLoadStarted.current) return
    contextLoadStarted.current = true
    void loadContext()
  }, [loadContext])

  const registerRefresh = useCallback((handler: (() => void) | null) => {
    refreshHandler.current = handler
    return () => {
      if (refreshHandler.current === handler) refreshHandler.current = null
    }
  }, [])

  function handleRefresh() {
    if (refreshHandler.current) {
      refreshHandler.current()
      return
    }
    void loadContext()
  }

  async function handleBranchChange(branchId: string) {
    if (!branchId) return
    setBranchLoading(true)
    setContextError(null)
    setContextMessage(null)
    try {
      const next = await selectOwnerBranch(branchId, branchVersion)
      setBranches(next.branches)
      setSelectedBranchId(next.selectedBranchId)
      setBranchVersion(next.version)
      setContextMessage("Đã cập nhật chi nhánh đang xem.")
      window.dispatchEvent(new Event("after-four:owner-branch-scope-changed"))
    } catch {
      setContextError("Không thể cập nhật chi nhánh đang xem. Vui lòng thử lại.")
    } finally {
      setBranchLoading(false)
    }
  }

  async function handleSignOut() {
    try {
      await signOut()
      navigate("/owner/sign-in", { replace: true })
    } catch {
      setContextError("Không thể đăng xuất. Vui lòng thử lại.")
    }
  }

  const contextValue: OwnerPlatformContextValue = {
    brandName,
    brandStatus,
    branches,
    selectedBranchId,
    selectedBranchName: branches.find((branch) => branch.id === selectedBranchId)?.name ?? null,
    branchLoading,
    contextLoading,
    registerRefresh,
  }

  return (
    <OwnerPlatformContext.Provider value={contextValue}>
      <div className="min-h-svh overflow-x-hidden bg-[var(--bg-canvas)] text-[var(--text-primary)]">
        <OwnerDashboardHeader
          pageTitle={pageTitle}
          ownerName={session?.ownerName ?? "Chủ sở hữu"}
          brandName={brandName}
          brandStatus={brandStatus}
          branches={branches}
          selectedBranchId={selectedBranchId}
          branchLoading={branchLoading || contextLoading}
          dashboardLoading={contextLoading}
          onBranchChange={(branchId) => { void handleBranchChange(branchId) }}
          onRefresh={handleRefresh}
          onSignOut={() => { void handleSignOut() }}
        />
        <main id="owner-platform-main" className="min-h-[calc(100svh-4rem)] min-w-0">
          <div className="mx-auto w-full max-w-[96rem] px-4 py-5 sm:px-6 sm:py-6 lg:px-8 xl:px-10">
              {contextError && (
                <Alert variant="destructive" className="mb-6 flex items-start gap-3" role="alert">
                  <CircleAlert aria-hidden="true" className="mt-0.5 shrink-0" />
                  <div className="min-w-0 flex-1">
                    <AlertTitle>Ngữ cảnh thương hiệu chưa sẵn sàng</AlertTitle>
                    <AlertDescription>{contextError}</AlertDescription>
                  </div>
                  <Button type="button" variant="outline" size="sm" onClick={() => { void loadContext() }}>Thử lại</Button>
                </Alert>
              )}
              {contextMessage && <Alert role="status" className="mb-6 border-success-foreground/20 bg-success"><AlertDescription className="text-success-foreground">{contextMessage}</AlertDescription></Alert>}
              {showPageHeader && pageTitle && (
                <OwnerPageHeader
                  eyebrow={pageEyebrow}
                  title={pageTitle}
                  description={pageDescription}
                  actions={pageActions}
                />
              )}
              {children}
          </div>
        </main>
        <footer className="border-t border-[var(--border-subtle)] bg-[var(--bg-surface)] px-4 py-3 text-xs text-[var(--text-secondary)] sm:px-6 lg:px-8 xl:px-10">
          <div className="mx-auto flex w-full max-w-[96rem] flex-wrap items-center justify-between gap-2">
            <p className="font-semibold text-[var(--text-primary)]">{brandName}</p>
            <p>Không gian quản lý dành cho chủ sở hữu</p>
          </div>
        </footer>
      </div>
    </OwnerPlatformContext.Provider>
  )
}

function OwnerPageHeader({
  eyebrow,
  title,
  description,
  actions,
}: {
  eyebrow: string
  title: string
  description?: string
  actions?: ReactNode
}) {
  return (
    <div className="mb-6 flex flex-col gap-4 border-b border-border pb-5 lg:flex-row lg:items-end lg:justify-between">
      <div className="min-w-0">
        <p className="text-meta font-semibold tracking-label text-primary uppercase"><Link to="/owner/dashboard" className="rounded-sm outline-none hover:underline focus-visible:ring-2 focus-visible:ring-ring">Tổng quan</Link><span aria-hidden="true"> / </span>{eyebrow}</p>
        <h1 className="mt-2 text-page font-bold sm:text-display">{title}</h1>
        {description && <p className="mt-2 max-w-3xl text-sm leading-5 text-muted-foreground">{description}</p>}
      </div>
      {actions && <div className="flex shrink-0 flex-wrap items-center gap-2">{actions}</div>}
    </div>
  )
}

// oxlint-disable-next-line react/only-export-components
export { OwnerPageHeader, OwnerPlatformShell, useOwnerPlatformContext }
export type { OwnerPlatformContextValue }
