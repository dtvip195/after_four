import { useCallback, useEffect, useMemo, useRef, useState } from "react"
import { Coffee, Plus, RefreshCw, Search, WifiOff, X } from "lucide-react"
import { useSearchParams } from "react-router"

import { Button } from "@/components/ui/button"
import { Card, CardContent } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { readBranchMenu } from "@/features/catalog/catalog-api"
import { useBrandOperationalAuth } from "@/features/auth/use-brand-operational-auth"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { PosOrderWorkspace } from "@/features/pos/components/pos-order-workspace"
import { OrderTaskQueues } from "@/features/pos/lib/order-task-queues"
import { usePosRefresh } from "@/features/pos/pos-refresh-context"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import { useNetworkHealth } from "@/hooks/use-network-health"
import { usePosIdleLock } from "@/hooks/use-pos-idle-lock"

import type { BranchCommercialMenu } from "@/features/catalog/types/catalog"
import type { Workspace, WorkspaceHandler } from "@/features/pos/components/pos-order-workspace"
import type { OrderOperation } from "@/features/pos/types/operations"

const orderIdPattern = /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i

function newWorkspace(startDraft = false): Workspace {
  return { key: crypto.randomUUID(), orderId: null, channel: "takeaway", startDraft }
}

function restoreWorkspaces(storageKey: string, requested: string | null): Workspace[] {
  const tabs: Workspace[] = []
  try {
    const saved: unknown = JSON.parse(localStorage.getItem(storageKey) ?? "[]")
    if (Array.isArray(saved)) for (const entry of saved as unknown[]) {
      if (typeof entry === "string" && orderIdPattern.test(entry)) {
        tabs.push({ key: entry, orderId: entry, channel: "takeaway" })
        continue
      }
      if (!entry || typeof entry !== "object" || !("key" in entry) || !("orderId" in entry)) continue
      const { key, orderId } = entry
      if (typeof key !== "string" || !orderIdPattern.test(key) ||
          (orderId !== null && (typeof orderId !== "string" || !orderIdPattern.test(orderId)))) continue
      const channel = "channel" in entry && entry.channel === "dine_in" ? "dine_in" : "takeaway"
      if (!tabs.some((tab) => tab.key === key || (orderId && tab.orderId === orderId))) {
        tabs.push({ key, orderId, channel, createAttempted: "createAttempted" in entry && entry.createAttempted === true })
      }
    }
  } catch {
    // A blocked or invalid browser store must not prevent opening POS.
  }
  if (requested && orderIdPattern.test(requested) && !tabs.some((tab) => tab.orderId === requested)) {
    tabs.push({ key: requested, orderId: requested, channel: "takeaway" })
  }
  // The cashier opens on a usable draft workspace. The draft itself is still
  // persisted lazily on the first mutation, so a reload does not create an
  // unbounded collection of empty server orders.
  return tabs.length ? tabs : [newWorkspace()]
}

function PosPage() {
  const { branch, loading, error, captureBranchScope } = useBranchScope()
  const { session, commandReady } = useBrandOperationalAuth()
  const [params] = useSearchParams()
  const [initialBranchId, setInitialBranchId] = useState<string | null>(null)
  if (branch && initialBranchId === null) setInitialBranchId(branch.id)

  if (loading) return <PageStatus label="Đang xác minh phạm vi Chi nhánh…" />
  if (error || !branch || !session) return <OperationFeedback error={error ?? new Error("Không có chi nhánh được cấp quyền.")} />

  const actor = "userId" in session ? session.userId : session.ownerIdentityId
  const storageKey = `after-four:pos-workspaces:${session.brandId}:${actor}:${branch.id}`
  const requested = !initialBranchId || initialBranchId === branch.id ? params.get("order") : null
  const scope = captureBranchScope()
  return <BranchWorkspace key={`${storageKey}:${scope.generation}`} branch={branch} requested={requested}
    storageKey={storageKey} commandReady={commandReady} />
}

function BranchWorkspace({ branch, requested, storageKey, commandReady }: {
  branch: { id: string; name: string }; requested: string | null; storageKey: string; commandReady: boolean
}) {
  const network = useNetworkHealth()
  const { signOut } = useBrandOperationalAuth()
  const lockPos = useCallback(() => {
    void signOut()
  }, [signOut])
  usePosIdleLock({ onLock: lockPos })
  const [searchParams, setSearchParams] = useSearchParams()
  const { captureBranchScope, isBranchScopeCurrent } = useBranchScope()
  const { register: registerRefresh } = usePosRefresh()
  const [workspaces, setWorkspaces] = useState(() => restoreWorkspaces(storageKey, requested))
  const [activeKey, setActiveKey] = useState(() => workspaces.find((tab) => tab.orderId === requested)?.key ?? "")
  const active = workspaces.find((tab) => tab.key === activeKey) ?? workspaces[0]
  const [states, setStates] = useState<Record<string, { busy: boolean; editable: boolean; number?: string }>>({})
  const [queues] = useState(() => new OrderTaskQueues())
  const handlers = useRef(new Map<string, WorkspaceHandler>())
  const [menu, setMenu] = useState<BranchCommercialMenu | null>(null)
  const [menuError, setMenuError] = useState<unknown>(null)
  const [menuLoading, setMenuLoading] = useState(true)
  const [query, setQuery] = useState("")
  const [category, setCategory] = useState("all")
  const [customize, setCustomize] = useState(false)
  const searchRef = useRef<HTMLInputElement>(null)
  const plusPending = useRef(false)
  const activeState = states[active.key]
  // Add commands are serialized per order. Keep cards clickable while one is
  // in flight so repeated clicks become queued intents instead of being lost.
  const menuReady = commandReady && Boolean(activeState?.editable)

  const register = useCallback((key: string, handler: WorkspaceHandler) => {
    handlers.current.set(key, handler)
    return () => { if (handlers.current.get(key) === handler) handlers.current.delete(key) }
  }, [])
  const updateState = useCallback((key: string, state: { busy: boolean; editable: boolean; number?: string }) => {
    setStates((map) => ({ ...map, [key]: state }))
  }, [])
  const patchWorkspace = useCallback((key: string, patch: Partial<Pick<Workspace, "channel" | "createAttempted">>) => {
    setWorkspaces((tabs) => tabs.map((tab) => tab.key === key ? { ...tab, ...patch } : tab))
  }, [])
  const persist = useCallback((key: string, order: OrderOperation) => {
    setWorkspaces((tabs) => tabs.map((tab) => tab.key === key
      ? { ...tab, orderId: order.id, startDraft: false } : tab))
  }, [])

  useEffect(() => () => queues.invalidate(), [queues])
  useEffect(() => {
    try {
      localStorage.setItem(storageKey, JSON.stringify(workspaces.map(({ key, orderId, channel, createAttempted }) => ({ key, orderId, channel, createAttempted }))))
    } catch {
      // Live order state remains available when browser storage is disabled.
    }
  }, [storageKey, workspaces])
  useEffect(() => {
    function syncWorkspaceIndex(event: StorageEvent) {
      if (event.storageArea !== localStorage || event.key !== storageKey || !event.newValue) return
      const incoming = restoreWorkspaces(storageKey, null)
      setWorkspaces((current) => {
        const known = new Set(incoming.map((workspace) => workspace.key))
        return [...incoming, ...current.filter((workspace) => !known.has(workspace.key) && workspace.orderId === null)]
      })
    }
    window.addEventListener("storage", syncWorkspaceIndex)
    return () => window.removeEventListener("storage", syncWorkspaceIndex)
  }, [storageKey])
  useEffect(() => {
    if (searchParams.get("order") === active.orderId) return
    const next = new URLSearchParams(searchParams)
    if (active.orderId) next.set("order", active.orderId)
    else next.delete("order")
    setSearchParams(next, { replace: true })
  }, [active.orderId, searchParams, setSearchParams])

  useEffect(() => {
    const controller = new AbortController()
    void readBranchMenu(branch.id, controller.signal).then((value) => {
      if (!controller.signal.aborted && value.branchId === branch.id) setMenu(value)
    }).catch((error: unknown) => {
      if (!controller.signal.aborted) setMenuError(error)
    }).finally(() => {
      if (!controller.signal.aborted) setMenuLoading(false)
    })
    return () => controller.abort()
  }, [branch.id])

  useEffect(() => registerRefresh(async () => {
    const scope = captureBranchScope()
    const [next] = await Promise.all([
      readBranchMenu(branch.id),
      ...Array.from(handlers.current.values(), (handler) => handler.refresh()),
    ])
    if (isBranchScopeCurrent(scope) && next.branchId === branch.id) {
      setMenu(next)
      setMenuError(null)
    }
  }), [branch.id, captureBranchScope, isBranchScopeCurrent, registerRefresh])

  useEffect(() => {
    function focusSearch(event: KeyboardEvent) {
      if (event.key !== "F3") return
      event.preventDefault()
      searchRef.current?.focus()
    }
    window.addEventListener("keydown", focusSearch)
    return () => window.removeEventListener("keydown", focusSearch)
  }, [])

  useEffect(() => { plusPending.current = false }, [active.key])

  function addWorkspace() {
    if (plusPending.current) return
    plusPending.current = true
    // A user explicitly requested a second order, so persist this workspace
    // immediately. The initial `/pos` workspace remains lazy to avoid creating
    // empty server drafts during reloads.
    const workspace = newWorkspace(true)
    setWorkspaces((tabs) => [...tabs, workspace])
    setActiveKey(workspace.key)
  }

  function closeWorkspace(key: string) {
    const remaining = workspaces.filter((tab) => tab.key !== key)
    const next = remaining.length ? remaining : [newWorkspace()]
    setWorkspaces(next)
    if (key === active.key) setActiveKey(next[0].key)
    setStates((map) => {
      const copy = { ...map }
      delete copy[key]
      return copy
    })
  }

  const items = useMemo(() => {
    const normalized = query.trim().toLocaleLowerCase("vi")
    return (menu?.items ?? []).filter((item) => (category === "all" || item.category.id === category) && (!normalized ||
      `${item.product.name} ${item.variant_name} ${item.category.name}`.toLocaleLowerCase("vi").includes(normalized)))
  }, [menu, query, category])
  const categories = useMemo(() => Array.from(new Map((menu?.items ?? []).map((item) => [item.category.id, item.category])).values()), [menu])

  return (
    <div className="pos-page pos-workspace flex min-h-0 flex-1 flex-col gap-2 text-xs">
      <h1 className="sr-only">Bán hàng tại quầy</h1>
      {!network.online && <div className="pointer-events-none fixed right-2 bottom-8 z-30" role="status" aria-live="polite">
        <span className="inline-flex items-center gap-1.5 rounded-md border border-white/30 bg-[var(--brand-hover)] px-2 py-1 text-[11px] font-medium text-white">
          <WifiOff aria-hidden="true" className="size-3.5" /> Mất kết nối
        </span>
      </div>}
      <div className="pos-columns grid min-h-0 min-w-0 flex-1 grid-rows-[minmax(22rem,1fr)_minmax(22rem,1fr)] gap-2 lg:grid-cols-[minmax(0,1.25fr)_minmax(420px,1fr)] lg:grid-rows-1">
        <section className="pos-menu-panel pos-panel min-h-0 min-w-0 overflow-hidden rounded-[var(--radius-card)] border border-[var(--border-strong)] bg-[var(--bg-surface)]" aria-label="Thực đơn thương mại">
          <div className="pos-menu-toolbar shrink-0 space-y-1.5 border-b p-2">
            <div className="flex min-w-0 items-center gap-2">
              <h2 className="shrink-0 text-xs font-semibold">Món</h2>
              <div className="relative min-w-0 flex-1">
                <Search aria-hidden="true" className="absolute top-1/2 left-2.5 size-3.5 -translate-y-1/2 text-muted-foreground" />
                <Label htmlFor="pos-menu-search" className="sr-only">Tìm món</Label>
                <Input ref={searchRef} id="pos-menu-search" className="h-8 pl-8 text-xs" value={query} onChange={(event) => setQuery(event.target.value)} placeholder="Tìm món (F3)" />
              </div>
              <label className="hidden shrink-0 items-center gap-1.5 text-xs text-muted-foreground sm:flex">
                <input type="checkbox" checked={customize} onChange={(event) => setCustomize(event.target.checked)} />
                Ghi chú
              </label>
            </div>
            <div className="pos-category-tabs flex min-w-0 items-center gap-1.5 overflow-x-auto pb-0.5" aria-label="Danh mục món">
              <Button type="button" size="sm" variant={category === "all" ? "default" : "outline"} className="h-7 min-h-7 rounded-md px-2 text-xs" aria-pressed={category === "all"} onClick={() => setCategory("all")}>Tất cả</Button>
              {categories.map((item) => <Button key={item.id} type="button" size="sm" variant={category === item.id ? "default" : "outline"} className="h-7 min-h-7 rounded-md px-2 text-xs" aria-pressed={category === item.id} onClick={() => setCategory(item.id)}>{item.name}</Button>)}
            </div>
            <label className="flex min-h-7 items-center gap-1.5 text-xs text-muted-foreground sm:hidden">
              <input type="checkbox" checked={customize} onChange={(event) => setCustomize(event.target.checked)} />
              Ghi chú món
            </label>
          </div>
          <div className="pos-menu-scroll min-h-0 flex-1 overflow-y-auto p-2">
            {menuLoading && <MenuSkeleton />}
            <OperationFeedback error={menuError} />
            {!menuLoading && items.length === 0 && !menuError && <EmptyState label="Không có món phù hợp trong thực đơn Chi nhánh." />}
          <div className="pos-product-grid grid min-w-0 grid-cols-5 gap-2">
            {items.map((item) => (
              <button
                key={item.variant_id}
                type="button"
                disabled={!item.sellable || !menuReady}
                className="pos-product-card min-w-0 rounded-lg text-left outline-none focus-visible:ring-2 focus-visible:ring-ring disabled:cursor-not-allowed disabled:opacity-55"
                onClick={() => handlers.current.get(active.key)?.pick(item)}
              >
                <Card className="h-full min-w-0 items-center gap-1.5 rounded-lg border border-[var(--border-subtle)] p-2 shadow-none ring-0 transition-colors hover:border-[var(--brand-primary)]/45 hover:bg-[var(--brand-soft)]/45">
                  <Coffee aria-hidden="true" className="size-4 shrink-0 text-primary" />
                  <p className="w-full min-w-0 truncate text-center text-xs leading-4 font-semibold text-foreground">{item.product.name}</p>
                  <div className="w-full min-w-0 text-center">{item.price ? <strong className="money-num block truncate text-[11px] font-semibold text-primary">{formatVnd(item.price.amount_minor)}</strong> : <span className="block truncate text-[11px] text-destructive">Chưa có giá</span>}</div>
                </Card>
              </button>
            ))}
          </div>
          </div>
        </section>

        <aside className="pos-order-panel pos-panel flex h-full min-h-0 min-w-0 flex-col overflow-hidden rounded-[var(--radius-card)] border border-[var(--border-strong)] bg-[var(--bg-surface)]" aria-label="Đơn hiện tại">
          <div className="pos-order-scroll flex min-h-0 flex-1 flex-col overflow-y-auto">
            <div className="pos-order-tabs sticky top-0 z-10 flex shrink-0 items-center gap-1 overflow-x-auto px-2 py-1.5" role="group" aria-label="Các đơn đang mở">
              {workspaces.map((tab, index) => {
                const label = states[tab.key]?.number ?? `Đơn mới ${index + 1}`
                return <div key={tab.key} className="flex min-w-0 shrink-0 items-center">
                  <Button type="button" size="sm" variant={active.key === tab.key ? "default" : "ghost"}
                    className="h-7 min-h-7 max-w-44 truncate px-2 text-xs" aria-pressed={active.key === tab.key} onClick={() => setActiveKey(tab.key)}>
                    {label}{states[tab.key]?.busy && <RefreshCw className="size-4 animate-spin" aria-label="Đang xử lý" />}
                  </Button>
                  <Button type="button" size="icon-sm" variant="ghost" aria-label={`Đóng ${label}`}
                    disabled={!states[tab.key] || states[tab.key]?.busy} onClick={() => closeWorkspace(tab.key)}>
                    <X aria-hidden="true" />
                  </Button>
                </div>
              })}
              <Button type="button" size="icon" variant="outline" className="h-7 min-h-7 w-7" aria-label="Mở đơn mới"
                disabled={!commandReady || Boolean(active.startDraft && activeState?.busy)} onClick={addWorkspace}>
                <Plus aria-hidden="true" />
              </Button>
            </div>
            {workspaces.map((tab) => <PosOrderWorkspace key={tab.key} workspace={tab} branch={branch}
              active={tab.key === active.key} queues={queues} commandReady={commandReady} customize={customize}
              onPersist={persist} onPatch={patchWorkspace} onState={updateState} register={register} />)}
          </div>
        </aside>
      </div>
      <footer className="pos-footer flex shrink-0 flex-wrap items-center justify-between gap-2 border-t px-1 text-xs"><span>{branch.name}</span><span>F3 · Tìm món</span></footer>
    </div>
  )
}

function PageStatus({ label }: { label: string }) {
  return <div role="status" className="flex items-center gap-2 py-8 text-sm text-muted-foreground"><RefreshCw aria-hidden="true" className="size-4 animate-spin" />{label}</div>
}

function EmptyState({ label }: { label: string }) {
  return <Card><CardContent className="py-6 text-center text-sm text-muted-foreground">{label}</CardContent></Card>
}

function MenuSkeleton() {
  return <div role="status" aria-label="Đang tải thực đơn" className="pos-product-grid grid min-w-0 grid-cols-5 gap-2">
    <span className="sr-only">Đang tải thực đơn đã công bố…</span>
    {Array.from({ length: 8 }, (_, index) => <div key={index} className="h-24 animate-pulse rounded-lg bg-[var(--bg-subtle)]" />)}
  </div>
}

export { PosPage }
