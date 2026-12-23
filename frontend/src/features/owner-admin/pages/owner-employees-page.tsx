import { ChevronDown, ChevronUp, Link2, Plus, RefreshCw, Search, Trash2, UsersRound } from "lucide-react"
import { useCallback, useEffect, useMemo, useState, type FormEvent } from "react"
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
  assignPermissionProfile,
  createOwnerBrandAccount,
  endPermissionAssignment,
  readOwnerBrandAccounts,
  readPermissionSettings,
  transitionOwnerBrandAccount,
} from "@/features/owner-admin/owner-api"
import { ownerErrorMessage } from "@/features/owner-admin/lib/owner-error"
import { operationalStatusLabel } from "@/lib/operational-status"
import { asRecord } from "@/lib/representation"

type Row = Record<string, unknown>
type AccountStatus = "active" | "suspended" | "deactivated"
type Settings = Awaited<ReturnType<typeof readPermissionSettings>>

function rows(value: unknown): Row[] { return Array.isArray(value) ? value.map(asRecord) : [] }
function text(value: unknown) { return typeof value === "string" || typeof value === "number" ? String(value) : "—" }
function version(value: unknown) { return typeof value === "number" && Number.isInteger(value) && value >= 0 ? value : null }

function OwnerEmployeesPage() {
  const [accounts, setAccounts] = useState<Row[]>([])
  const [settings, setSettings] = useState<Settings | null>(null)
  const [query, setQuery] = useState("")
  const [statusFilter, setStatusFilter] = useState("all")
  const [roleFilter, setRoleFilter] = useState("all")
  const [expandedId, setExpandedId] = useState<string | null>(null)
  const [accountId, setAccountId] = useState("")
  const [accountName, setAccountName] = useState("")
  const [classification, setClassification] = useState<"manager" | "staff">("staff")
  const [password, setPassword] = useState("")
  const [passwordConfirmation, setPasswordConfirmation] = useState("")
  const [assignmentBranchId, setAssignmentBranchId] = useState("")
  const [assignmentRevisionId, setAssignmentRevisionId] = useState("")
  const [busy, setBusy] = useState(false)
  const [loading, setLoading] = useState(true)
  const [message, setMessage] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)

  const load = useCallback(async () => {
    setLoading(true); setError(null)
    try {
      const [accountPayload, permissionPayload] = await Promise.all([readOwnerBrandAccounts(), readPermissionSettings()])
      setAccounts(rows(accountPayload.accounts)); setSettings(permissionPayload)
    } catch (caught: unknown) { setError(ownerErrorMessage(caught, messages.permissions.errors.permission_settings_load_failed)) }
    finally { setLoading(false) }
  }, [])

  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  const branches = rows(settings?.directory.branches)
  const revisions = rows(settings?.directory.published_revisions)
  const assignments = rows(settings?.assignments.assignments)
  const visibleAccounts = useMemo(() => accounts.filter((account) => {
    const haystack = `${text(account.account_id)} ${text(account.account_name)}`.toLocaleLowerCase("vi-VN")
    return haystack.includes(query.trim().toLocaleLowerCase("vi-VN")) &&
      (statusFilter === "all" || text(account.status) === statusFilter) &&
      (roleFilter === "all" || text(account.classification) === roleFilter)
  }), [accounts, query, roleFilter, statusFilter])

  async function createAccount(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    if (!accountId.trim() || !accountName.trim() || password.length < 12 || password !== passwordConfirmation) {
      setError(messages.workforce.errors.account_form_invalid); return
    }
    setBusy(true); setError(null); setMessage(null)
    try {
      await createOwnerBrandAccount({ accountId: accountId.trim(), accountName: accountName.trim(), classification, password, passwordConfirmation })
      setAccountId(""); setAccountName(""); setPassword(""); setPasswordConfirmation("")
      setMessage(messages.workforce.success.account_created_owner); await load()
    } catch (caught: unknown) { setError(ownerErrorMessage(caught, messages.workforce.errors.workforce_account_creation_failed)) }
    finally { setBusy(false) }
  }

  async function changeStatus(account: Row, nextStatus: AccountStatus) {
    const id = text(account.id); const currentVersion = version(account.version)
    if (id === "—" || currentVersion === null) { setError(messages.workforce.errors.account_data_invalid); return }
    setBusy(true); setError(null); setMessage(null)
    try {
      await transitionOwnerBrandAccount(id, nextStatus, currentVersion)
      setMessage(nextStatus === "active" ? messages.workforce.success.account_activated : nextStatus === "suspended" ? messages.workforce.success.account_suspended : messages.workforce.success.account_deactivated)
      await load()
    } catch (caught: unknown) { setError(ownerErrorMessage(caught, messages.workforce.errors.account_status_update_failed)) }
    finally { setBusy(false) }
  }

  async function assign(account: Row) {
    if (!assignmentBranchId || !assignmentRevisionId) { setError(messages.permissions.errors.assignment_selection_required); return }
    setBusy(true); setError(null); setMessage(null)
    try {
      await assignPermissionProfile({ userId: text(account.id), branchId: assignmentBranchId, permissionProfileRevisionId: assignmentRevisionId })
      setAssignmentBranchId(""); setAssignmentRevisionId(""); setMessage(messages.permissions.success.account_assigned); await load()
    } catch (caught: unknown) { setError(ownerErrorMessage(caught, messages.permissions.errors.permission_settings_update_failed)) }
    finally { setBusy(false) }
  }

  async function endAssignment(assignment: Row) {
    setBusy(true); setError(null); setMessage(null)
    try { await endPermissionAssignment(text(assignment.id), "Đã kết thúc tại hồ sơ tài khoản bởi chủ sở hữu"); setMessage(messages.permissions.success.assignment_ended); await load() }
    catch (caught: unknown) { setError(ownerErrorMessage(caught, messages.permissions.errors.permission_settings_update_failed)) }
    finally { setBusy(false) }
  }

  return <OwnerPlatformShell
    pageTitle="Nhân sự"
    pageDescription="Danh sách tài khoản quản lý và nhân viên của thương hiệu. Chỉ chủ sở hữu mới được thay đổi trạng thái và phân công chi nhánh."
    pageActions={<Button type="button" variant="outline" className="min-h-target" disabled={busy || loading} onClick={() => void load()}><RefreshCw aria-hidden="true" className={loading ? "animate-spin" : undefined} />Làm mới</Button>}
  >
    <div className="space-y-6">
      {error && <Alert variant="destructive" role="alert"><AlertDescription>{error}</AlertDescription></Alert>}
      {message && <Alert role="status"><AlertDescription>{message}</AlertDescription></Alert>}

      <Card>
        <CardHeader><CardTitle className="flex items-center gap-2"><Plus aria-hidden="true" className="size-5" />Tạo tài khoản</CardTitle><CardDescription>Phân loại chỉ mô tả tài khoản; quyền vận hành đến từ Hồ sơ quyền được phân công tại từng chi nhánh.</CardDescription></CardHeader>
        <CardContent><form className="grid gap-4 md:grid-cols-2 lg:grid-cols-4" onSubmit={(event) => { void createAccount(event) }}>
          <div className="space-y-2"><Label htmlFor="employee-account-id">Mã tài khoản</Label><Input id="employee-account-id" className="min-h-target" value={accountId} onChange={(event) => setAccountId(event.target.value)} /></div>
          <div className="space-y-2"><Label htmlFor="employee-account-name">Tên tài khoản</Label><Input id="employee-account-name" className="min-h-target" value={accountName} onChange={(event) => setAccountName(event.target.value)} /></div>
          <div className="space-y-2"><Label htmlFor="employee-classification">Phân loại</Label><select id="employee-classification" className="min-h-target w-full rounded-md border bg-background px-3 text-sm" value={classification} onChange={(event) => setClassification(event.target.value as "manager" | "staff")}><option value="manager">Quản lý</option><option value="staff">Nhân viên</option></select></div>
          <div className="space-y-2"><Label htmlFor="employee-password">Mật khẩu</Label><Input id="employee-password" className="min-h-target" type="password" autoComplete="new-password" value={password} onChange={(event) => setPassword(event.target.value)} /></div>
          <div className="space-y-2"><Label htmlFor="employee-password-confirmation">Xác nhận mật khẩu</Label><Input id="employee-password-confirmation" className="min-h-target" type="password" autoComplete="new-password" value={passwordConfirmation} onChange={(event) => setPasswordConfirmation(event.target.value)} /></div>
          <Button type="submit" className="min-h-target md:col-span-2 lg:col-span-3" disabled={busy}><Plus aria-hidden="true" />Tạo tài khoản</Button>
        </form></CardContent>
      </Card>

      <Card>
        <CardHeader><div className="flex flex-col gap-4 xl:flex-row xl:items-end xl:justify-between"><div><CardTitle className="flex items-center gap-2"><UsersRound aria-hidden="true" className="size-5" />Danh sách tài khoản</CardTitle><CardDescription className="mt-1">Tìm kiếm theo mã hoặc tên tài khoản; bộ lọc chỉ dùng các trạng thái và phân loại có thật.</CardDescription></div><div className="grid gap-2 sm:grid-cols-[minmax(16rem,1fr)_10rem_10rem]"><div className="relative"><Search aria-hidden="true" className="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-muted-foreground" /><Label htmlFor="employee-search" className="sr-only">Tìm tài khoản</Label><Input id="employee-search" className="min-h-target pl-9" placeholder="Tìm mã hoặc tên tài khoản" value={query} onChange={(event) => setQuery(event.target.value)} /></div><select aria-label="Lọc trạng thái tài khoản" className="min-h-target rounded-md border bg-background px-3 text-sm" value={statusFilter} onChange={(event) => setStatusFilter(event.target.value)}><option value="all">Tất cả trạng thái</option><option value="active">Đang hoạt động</option><option value="suspended">Tạm ngưng</option><option value="deactivated">Đã vô hiệu hóa</option></select><select aria-label="Lọc phân loại tài khoản" className="min-h-target rounded-md border bg-background px-3 text-sm" value={roleFilter} onChange={(event) => setRoleFilter(event.target.value)}><option value="all">Tất cả phân loại</option><option value="manager">Quản lý</option><option value="staff">Nhân viên</option></select></div></div></CardHeader>
        <CardContent className="space-y-3">
          {loading && <p className="rounded-lg border border-dashed p-6 text-center text-sm text-muted-foreground">Đang tải danh sách tài khoản…</p>}
          {!loading && visibleAccounts.length === 0 && <p className="rounded-lg border border-dashed p-6 text-center text-sm text-muted-foreground">Chưa có tài khoản phù hợp với bộ lọc hiện tại.</p>}
          {visibleAccounts.map((account) => {
            const id = text(account.id); const status = text(account.status); const expanded = expandedId === id
            const accountAssignments = assignments.filter((assignment) => text(assignment.user_id) === id)
            return <div key={id} className="rounded-xl border bg-card">
              <div className="flex flex-col gap-4 p-4 lg:flex-row lg:items-center lg:justify-between"><div className="min-w-0"><p className="font-semibold">{text(account.account_name)}</p><p className="mt-1 font-mono text-sm text-muted-foreground">{text(account.account_id)}</p><div className="mt-2 flex flex-wrap gap-2"><Badge variant="outline">{text(account.classification) === "manager" ? "Quản lý" : "Nhân viên"}</Badge><Badge variant="secondary">{operationalStatusLabel(status)}</Badge><Badge variant="outline">{accountAssignments.filter((assignment) => text(assignment.status) === "active").length} phân công đang hoạt động</Badge></div></div><div className="flex flex-wrap items-center gap-2"><Button type="button" variant="outline" className="min-h-target" onClick={() => setExpandedId(expanded ? null : id)}>{expanded ? <ChevronUp aria-hidden="true" /> : <ChevronDown aria-hidden="true" />}{expanded ? "Thu gọn" : "Chi tiết và phân công"}</Button>{status === "active" && <ConfirmCommandButton confirmLabel="Tạm ngưng" title="Tạm ngưng tài khoản?" description="Mọi phiên đăng nhập đang hoạt động sẽ bị thu hồi; chỉ chủ sở hữu mới có thể kích hoạt lại." disabled={busy} variant="destructive" onConfirm={() => { void changeStatus(account, "suspended") }}>Tạm ngưng</ConfirmCommandButton>}{(status === "active" || status === "suspended") && <ConfirmCommandButton confirmLabel="Vô hiệu hóa" title="Vô hiệu hóa tài khoản?" description="Tài khoản sẽ không thể đăng nhập cho đến khi chủ sở hữu kích hoạt lại." disabled={busy} variant="destructive" onConfirm={() => { void changeStatus(account, "deactivated") }}>Vô hiệu hóa</ConfirmCommandButton>}{(status === "suspended" || status === "deactivated") && <ConfirmCommandButton confirmLabel="Kích hoạt" title="Kích hoạt tài khoản?" description="Tài khoản sẽ được phép đăng nhập lại theo các phân công đang hoạt động." disabled={busy} onConfirm={() => { void changeStatus(account, "active") }}>Kích hoạt</ConfirmCommandButton>}</div></div>
              {expanded && <div className="border-t bg-muted/20 p-4"><div className="mb-4 flex items-start gap-2"><Link2 aria-hidden="true" className="mt-0.5 size-4 shrink-0 text-primary" /><div><p className="font-medium">Phân công tại chi nhánh</p><p className="text-sm text-muted-foreground">Mỗi phân công gắn với một Hồ sơ quyền đã xuất bản. Kết thúc một phân công không ảnh hưởng các chi nhánh khác.</p></div></div><div className="grid gap-3 rounded-lg border bg-card p-4 lg:grid-cols-[1fr_1fr_auto] lg:items-end"><div className="space-y-2"><Label htmlFor={`assignment-branch-${id}`}>Chi nhánh</Label><select id={`assignment-branch-${id}`} className="min-h-target w-full rounded-md border bg-background px-3 text-sm" value={assignmentBranchId} onChange={(event) => setAssignmentBranchId(event.target.value)}><option value="">Chọn chi nhánh</option>{branches.map((branch) => <option key={text(branch.id)} value={text(branch.id)}>{text(branch.name)}</option>)}</select></div><div className="space-y-2"><Label htmlFor={`assignment-revision-${id}`}>Hồ sơ quyền đã xuất bản</Label><select id={`assignment-revision-${id}`} className="min-h-target w-full rounded-md border bg-background px-3 text-sm" value={assignmentRevisionId} onChange={(event) => setAssignmentRevisionId(event.target.value)}><option value="">Chọn Hồ sơ quyền</option>{revisions.map((revision) => <option key={text(revision.id)} value={text(revision.id)}>{text(revision.profile_name)} · phiên bản {text(revision.version)}</option>)}</select></div><Button type="button" className="min-h-target" disabled={busy || status !== "active" || revisions.length === 0} onClick={() => { void assign(account) }}><Plus aria-hidden="true" />Phân công</Button></div>{revisions.length === 0 && <p className="mt-3 text-sm text-muted-foreground">Chưa có Hồ sơ quyền đã xuất bản để phân công.</p>}<div className="mt-4 space-y-2">{accountAssignments.length === 0 && <p className="rounded-lg border border-dashed p-4 text-sm text-muted-foreground">Tài khoản chưa có phân công chi nhánh.</p>}{accountAssignments.map((assignment) => <div key={text(assignment.id)} className="flex flex-col gap-3 rounded-lg border bg-card p-4 sm:flex-row sm:items-center sm:justify-between"><div><p className="font-medium">{text(assignment.branch_name)}</p><p className="text-sm text-muted-foreground">{text(assignment.permission_profile_name)} · phiên bản {text(assignment.permission_profile_version)}</p></div><div className="flex flex-wrap items-center gap-2"><Badge variant="secondary">{operationalStatusLabel(text(assignment.status))}</Badge>{text(assignment.status) !== "ended" && <ConfirmCommandButton confirmLabel="Kết thúc" title="Kết thúc phân công?" description="Tài khoản sẽ không còn quyền từ Hồ sơ quyền này tại chi nhánh đó." disabled={busy} variant="destructive" onConfirm={() => { void endAssignment(assignment) }}><Trash2 aria-hidden="true" />Kết thúc</ConfirmCommandButton>}</div></div>)}</div></div>}
            </div>
          })}
        </CardContent>
      </Card>
    </div>
  </OwnerPlatformShell>
}

export { OwnerEmployeesPage }
