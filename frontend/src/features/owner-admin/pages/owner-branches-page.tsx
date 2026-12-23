import { Building2, Check, Pencil, Plus, RefreshCw, X } from "lucide-react"
import { useCallback, useEffect, useMemo, useState } from "react"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { OwnerPlatformShell } from "@/features/owner-admin/components/owner-platform-shell"
import { ConfirmCommandButton } from "@/features/pos/components/confirm-command-button"
import {
  createOwnerBrandBranch,
  readOwnerBrandBranches,
  transitionOwnerBrandBranch,
  updateOwnerBrandBranch,
} from "@/features/owner-admin/owner-api"
import { ownerErrorMessage } from "@/features/owner-admin/lib/owner-error"
import { timezoneLabel } from "@/features/owner-admin/lib/owner-dashboard-model"
import { operationalStatusLabel } from "@/lib/operational-status"
import { asRecord } from "@/lib/representation"

type Row = Record<string, unknown>
type BranchStatus = "active" | "suspended" | "closed"

function rows(value: unknown): Row[] { return Array.isArray(value) ? value.map(asRecord) : [] }
function text(value: unknown) { return typeof value === "string" ? value : "—" }
function version(value: unknown) { return typeof value === "number" && Number.isInteger(value) && value >= 0 ? value : null }

function OwnerBranchesPage() {
  const [branches, setBranches] = useState<Row[]>([])
  const [name, setName] = useState("")
  const [timezone, setTimezone] = useState("Asia/Ho_Chi_Minh")
  const [query, setQuery] = useState("")
  const [statusFilter, setStatusFilter] = useState("all")
  const [editingId, setEditingId] = useState<string | null>(null)
  const [editingName, setEditingName] = useState("")
  const [editingTimezone, setEditingTimezone] = useState("")
  const [busy, setBusy] = useState(false)
  const [loading, setLoading] = useState(true)
  const [message, setMessage] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)

  const load = useCallback(async () => {
    setLoading(true)
    setError(null)
    try {
      const payload = await readOwnerBrandBranches()
      setBranches(rows(payload.branches))
    } catch (caught: unknown) {
      setError(ownerErrorMessage(caught, messages.branch.errors.branch_load_failed))
    } finally { setLoading(false) }
  }, [])

  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  const visibleBranches = useMemo(() => branches.filter((branch) => {
    const matchesQuery = `${text(branch.name)} ${text(branch.timezone_name)}`.toLocaleLowerCase("vi-VN").includes(query.trim().toLocaleLowerCase("vi-VN"))
    return matchesQuery && (statusFilter === "all" || text(branch.status) === statusFilter)
  }), [branches, query, statusFilter])

  async function createBranch(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (!name.trim() || !timezone.trim()) { setError(messages.common.errors.invalid_input); return }
    setBusy(true); setError(null); setMessage(null)
    try {
      await createOwnerBrandBranch(name.trim(), timezone.trim())
      setName(""); setMessage(messages.branch.success.created_suspended); await load()
    } catch (caught: unknown) { setError(ownerErrorMessage(caught, messages.branch.errors.branch_creation_failed)) }
    finally { setBusy(false) }
  }

  async function saveBranch(branch: Row) {
    const id = text(branch.id); const currentVersion = version(branch.version)
    if (id === "—" || currentVersion === null || !editingName.trim() || !editingTimezone.trim()) { setError(messages.branch.errors.branch_data_invalid); return }
    setBusy(true); setError(null); setMessage(null)
    try {
      await updateOwnerBrandBranch(id, editingName.trim(), editingTimezone.trim(), currentVersion)
      setEditingId(null); setMessage(messages.branch.success.updated); await load()
    } catch (caught: unknown) { setError(ownerErrorMessage(caught, messages.branch.errors.branch_update_failed)) }
    finally { setBusy(false) }
  }

  async function changeStatus(branch: Row, nextStatus: BranchStatus) {
    const id = text(branch.id); const currentVersion = version(branch.version)
    if (id === "—" || currentVersion === null) { setError(messages.branch.errors.branch_data_invalid); return }
    setBusy(true); setError(null); setMessage(null)
    try {
      await transitionOwnerBrandBranch(id, nextStatus, currentVersion)
      setMessage(nextStatus === "active" ? messages.brand.success.branch_activated : nextStatus === "suspended" ? messages.brand.success.branch_suspended : messages.branch.success.archived)
      await load()
    } catch (caught: unknown) { setError(ownerErrorMessage(caught, messages.branch.errors.branch_status_update_failed)) }
    finally { setBusy(false) }
  }

  return <OwnerPlatformShell
    pageTitle="Chi nhánh"
    pageDescription="Quản lý tên, múi giờ và vòng đời các chi nhánh thuộc thương hiệu hiện tại. Chỉ chủ sở hữu mới có các thao tác thay đổi."
    pageActions={<Button type="button" variant="outline" className="min-h-target" disabled={busy || loading} onClick={() => void load()}><RefreshCw aria-hidden="true" className={loading ? "animate-spin" : undefined} />Làm mới</Button>}
  >
    <div className="space-y-6">
      {error && <Alert variant="destructive" role="alert"><AlertDescription>{error}</AlertDescription></Alert>}
      {message && <Alert role="status"><AlertDescription>{message}</AlertDescription></Alert>}

      <Card>
        <CardHeader><CardTitle className="flex items-center gap-2"><Plus aria-hidden="true" className="size-5" />Tạo chi nhánh</CardTitle><CardDescription>Chi nhánh mới bắt đầu ở trạng thái tạm ngưng để chủ sở hữu hoàn tất cấu hình vận hành.</CardDescription></CardHeader>
        <CardContent><form className="grid gap-4 md:grid-cols-[1fr_1fr_auto] md:items-end" onSubmit={(event) => { void createBranch(event) }}>
          <div className="space-y-2"><Label htmlFor="new-branch-name">Tên chi nhánh</Label><Input id="new-branch-name" className="min-h-target" value={name} onChange={(event) => setName(event.target.value)} /></div>
          <div className="space-y-2"><Label htmlFor="new-branch-timezone">Múi giờ</Label><Input id="new-branch-timezone" className="min-h-target" value={timezone} onChange={(event) => setTimezone(event.target.value)} /></div>
          <Button type="submit" className="min-h-target" disabled={busy}><Plus aria-hidden="true" />Tạo chi nhánh</Button>
        </form></CardContent>
      </Card>

      <Card>
        <CardHeader><div className="flex flex-col gap-4 sm:flex-row sm:items-end sm:justify-between"><div><CardTitle className="flex items-center gap-2"><Building2 aria-hidden="true" className="size-5" />Danh sách chi nhánh</CardTitle><CardDescription className="mt-1">Dữ liệu trong cùng thương hiệu của phiên chủ sở hữu hiện tại.</CardDescription></div><div className="grid gap-2 sm:grid-cols-[minmax(14rem,1fr)_10rem]"><Label className="sr-only" htmlFor="branch-search">Tìm chi nhánh</Label><Input id="branch-search" className="min-h-target" placeholder="Tìm theo tên hoặc múi giờ" value={query} onChange={(event) => setQuery(event.target.value)} /><select aria-label="Lọc trạng thái chi nhánh" className="min-h-target rounded-md border bg-background px-3 text-sm" value={statusFilter} onChange={(event) => setStatusFilter(event.target.value)}><option value="all">Tất cả trạng thái</option><option value="active">Đang hoạt động</option><option value="suspended">Tạm ngưng</option><option value="closed">Đã lưu trữ</option></select></div></div></CardHeader>
        <CardContent className="space-y-3">
          {loading && <p className="rounded-lg border border-dashed p-6 text-center text-sm text-muted-foreground">Đang tải danh sách chi nhánh…</p>}
          {!loading && visibleBranches.length === 0 && <p className="rounded-lg border border-dashed p-6 text-center text-sm text-muted-foreground">Chưa có chi nhánh phù hợp với bộ lọc hiện tại.</p>}
          {visibleBranches.map((branch) => {
            const id = text(branch.id); const status = text(branch.status)
            const editing = editingId === id
            return <div key={id} className="rounded-xl border p-4">
              {editing ? <div className="grid gap-4 md:grid-cols-[1fr_1fr_auto_auto] md:items-end"><div className="space-y-2"><Label htmlFor={`edit-branch-name-${id}`}>Tên chi nhánh</Label><Input id={`edit-branch-name-${id}`} className="min-h-target" value={editingName} onChange={(event) => setEditingName(event.target.value)} /></div><div className="space-y-2"><Label htmlFor={`edit-branch-timezone-${id}`}>Múi giờ</Label><Input id={`edit-branch-timezone-${id}`} className="min-h-target" value={editingTimezone} onChange={(event) => setEditingTimezone(event.target.value)} /></div><Button type="button" className="min-h-target" disabled={busy} onClick={() => void saveBranch(branch)}><Check aria-hidden="true" />Lưu</Button><Button type="button" variant="outline" className="min-h-target" disabled={busy} onClick={() => setEditingId(null)}><X aria-hidden="true" />Hủy</Button></div> : <div className="flex flex-col gap-4 lg:flex-row lg:items-center lg:justify-between"><div className="min-w-0"><p className="font-semibold">{text(branch.name)}</p><p className="mt-1 text-sm text-muted-foreground">{timezoneLabel(text(branch.timezone_name))}</p></div><div className="flex flex-wrap items-center gap-2"><Badge variant="secondary">{status === "closed" ? "Đã lưu trữ" : operationalStatusLabel(status)}</Badge>{status !== "closed" && <Button type="button" variant="outline" className="min-h-target" disabled={busy} onClick={() => { setEditingId(id); setEditingName(text(branch.name)); setEditingTimezone(text(branch.timezone_name)) }}><Pencil aria-hidden="true" />Chỉnh sửa</Button>}{status === "active" && <ConfirmCommandButton confirmLabel="Tạm ngưng" title="Tạm ngưng chi nhánh?" description="Chi nhánh sẽ không tiếp tục nhận hoạt động vận hành cho đến khi được kích hoạt lại." disabled={busy} variant="destructive" onConfirm={() => { void changeStatus(branch, "suspended") }}>Tạm ngưng</ConfirmCommandButton>}{status === "suspended" && <ConfirmCommandButton confirmLabel="Kích hoạt" title="Kích hoạt chi nhánh?" description="Chi nhánh sẽ trở lại trạng thái hoạt động trong thương hiệu hiện tại." disabled={busy} onConfirm={() => { void changeStatus(branch, "active") }}>Kích hoạt</ConfirmCommandButton>}{status !== "closed" && <ConfirmCommandButton confirmLabel="Lưu trữ" title="Lưu trữ chi nhánh?" description="Chi nhánh sẽ đóng vĩnh viễn theo vòng đời hiện tại và không thể mở lại." disabled={busy} variant="destructive" onConfirm={() => { void changeStatus(branch, "closed") }}>Lưu trữ</ConfirmCommandButton>}</div></div>}
            </div>
          })}
        </CardContent>
      </Card>
    </div>
  </OwnerPlatformShell>
}

export { OwnerBranchesPage }
