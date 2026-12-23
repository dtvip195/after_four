import { CircleAlert, Filter, Plus, RefreshCw, Search, Trash2, UsersRound } from "lucide-react"
import { useCallback, useEffect, useMemo, useState, type FormEvent } from "react"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription } from "@/components/ui/alert"
import { AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle } from "@/components/ui/alert-dialog"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Dialog, DialogClose, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Sheet, SheetContent, SheetDescription, SheetHeader, SheetTitle } from "@/components/ui/sheet"
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table"
import { OwnerPlatformShell } from "@/features/owner-admin/components/owner-platform-shell"
import { createOwnerEmployee, readOwnerEmployees, readPermissionSettings, updateOwnerEmployee, type OwnerEmployeeAssignmentInput, type OwnerEmployeeInput } from "@/features/owner-admin/owner-api"
import { ownerErrorMessage } from "@/features/owner-admin/lib/owner-error"
import { operationalStatusLabel } from "@/lib/operational-status"
import { asRecord } from "@/lib/representation"

type Row = Record<string, unknown>
type EmployeeStatus = "active" | "suspended" | "deactivated"
type EmployeeType = "manager" | "staff"
type Mode = "create" | "edit"
type AssignmentDraft = OwnerEmployeeAssignmentInput & { key: string }
type Settings = Awaited<ReturnType<typeof readPermissionSettings>>
type EmployeeForm = {
  employee_code: string
  display_name: string
  phone: string
  national_id: string
  note: string
  employee_type: EmployeeType
  status: EmployeeStatus
  password: string
  password_confirmation: string
  assignments: AssignmentDraft[]
}

function rows(value: unknown): Row[] { return Array.isArray(value) ? value.map(asRecord) : [] }
function text(value: unknown) { return typeof value === "string" || typeof value === "number" ? String(value) : "—" }
function integer(value: unknown) { return typeof value === "number" && Number.isInteger(value) && value >= 0 ? value : null }
function emptyForm(): EmployeeForm { return { employee_code: "", display_name: "", phone: "", national_id: "", note: "", employee_type: "staff", status: "active", password: "", password_confirmation: "", assignments: [] } }
function typeLabel(type: unknown) { return type === "manager" ? "Quản lý" : "Nhân viên" }
function statusLabel(status: string) { return operationalStatusLabel(status) }

function draftFromEmployee(employee: Row): EmployeeForm {
  const assignments = Array.isArray(employee.assignments) ? employee.assignments.map(asRecord) : []
  return {
    employee_code: text(employee.employee_code) === "—" ? "" : text(employee.employee_code),
    display_name: text(employee.display_name) === "—" ? "" : text(employee.display_name),
    phone: typeof employee.phone === "string" ? employee.phone : "",
    national_id: typeof employee.national_id === "string" ? employee.national_id : "",
    note: typeof employee.note === "string" ? employee.note : "",
    employee_type: employee.employee_type === "manager" ? "manager" : "staff",
    status: employee.status === "suspended" || employee.status === "deactivated" ? employee.status : "active",
    password: "",
    password_confirmation: "",
    assignments: assignments.map((assignment, index) => ({ key: `${text(assignment.branch_id)}-${index}`, branch_id: text(assignment.branch_id), permission_profile_revision_id: text(assignment.permission_profile_revision_id) })),
  }
}

function assignmentLabel(employee: Row) {
  const assignments = Array.isArray(employee.assignments) ? employee.assignments.map(asRecord) : []
  return assignments.length === 0 ? "Chưa phân công" : assignments.map((assignment) => text(assignment.branch_name)).join(", ")
}

function EmployeeFilters({ status, type, branchId, branches, onStatusChange, onTypeChange, onBranchChange }: { status: string; type: string; branchId: string; branches: Row[]; onStatusChange: (value: string) => void; onTypeChange: (value: string) => void; onBranchChange: (value: string) => void }) {
  return <div className="grid gap-4 sm:grid-cols-3 lg:grid-cols-1">
    <div className="space-y-2"><Label htmlFor="employee-status-filter">Trạng thái</Label><select id="employee-status-filter" aria-label="Lọc trạng thái nhân viên" className="min-h-target w-full rounded-md border bg-background px-3 text-sm" value={status} onChange={(event) => onStatusChange(event.target.value)}><option value="all">Tất cả trạng thái</option><option value="active">Đang làm việc</option><option value="suspended">Tạm ngưng</option><option value="deactivated">Vô hiệu hóa</option></select></div>
    <div className="space-y-2"><Label htmlFor="employee-branch-filter">Chi nhánh làm việc</Label><select id="employee-branch-filter" aria-label="Lọc chi nhánh làm việc" className="min-h-target w-full rounded-md border bg-background px-3 text-sm" value={branchId} onChange={(event) => onBranchChange(event.target.value)}><option value="all">Tất cả chi nhánh</option>{branches.map((branch) => <option key={text(branch.id)} value={text(branch.id)}>{text(branch.name)}</option>)}</select></div>
    <div className="space-y-2"><Label htmlFor="employee-type-filter">Loại nhân viên</Label><select id="employee-type-filter" aria-label="Lọc loại nhân viên" className="min-h-target w-full rounded-md border bg-background px-3 text-sm" value={type} onChange={(event) => onTypeChange(event.target.value)}><option value="all">Tất cả loại</option><option value="manager">Quản lý</option><option value="staff">Nhân viên</option></select></div>
  </div>
}

function OwnerEmployeesPage() {
  const [employees, setEmployees] = useState<Row[]>([])
  const [settings, setSettings] = useState<Settings | null>(null)
  const [query, setQuery] = useState("")
  const [statusFilter, setStatusFilter] = useState("all")
  const [typeFilter, setTypeFilter] = useState("all")
  const [branchFilter, setBranchFilter] = useState("all")
  const [filterOpen, setFilterOpen] = useState(false)
  const [dialogOpen, setDialogOpen] = useState(false)
  const [mode, setMode] = useState<Mode>("create")
  const [editingEmployee, setEditingEmployee] = useState<Row | null>(null)
  const [form, setForm] = useState<EmployeeForm>(emptyForm)
  const [pendingStatus, setPendingStatus] = useState<EmployeeStatus | null>(null)
  const [statusConfirmationOpen, setStatusConfirmationOpen] = useState(false)
  const [busy, setBusy] = useState(false)
  const [loading, setLoading] = useState(true)
  const [message, setMessage] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)

  const load = useCallback(async () => {
    setLoading(true); setError(null)
    try {
      const [employeePayload, permissionPayload] = await Promise.all([readOwnerEmployees(), readPermissionSettings()])
      setEmployees(rows(employeePayload.employees)); setSettings(permissionPayload)
    } catch (caught: unknown) { setError(ownerErrorMessage(caught, messages.workforce.errors.employee_management_denied)) }
    finally { setLoading(false) }
  }, [])

  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  const branches = rows(settings?.directory.branches)
  const revisions = rows(settings?.directory.published_revisions)
  const visibleEmployees = useMemo(() => employees.filter((employee) => {
    const haystack = `${text(employee.employee_code)} ${text(employee.display_name)} ${text(employee.phone)}`.toLocaleLowerCase("vi-VN")
    const assigned = Array.isArray(employee.assignments) ? employee.assignments.map(asRecord) : []
    return haystack.includes(query.trim().toLocaleLowerCase("vi-VN")) && (statusFilter === "all" || text(employee.status) === statusFilter) && (typeFilter === "all" || text(employee.employee_type) === typeFilter) && (branchFilter === "all" || assigned.some((assignment) => text(assignment.branch_id) === branchFilter))
  }), [branchFilter, employees, query, statusFilter, typeFilter])

  function updateForm<K extends keyof EmployeeForm>(key: K, value: EmployeeForm[K]) { setForm((current) => ({ ...current, [key]: value })) }
  function openCreate() { setMode("create"); setEditingEmployee(null); setForm(emptyForm()); setError(null); setDialogOpen(true) }
  function openEdit(employee: Row) { setMode("edit"); setEditingEmployee(employee); setForm(draftFromEmployee(employee)); setError(null); setDialogOpen(true) }
  function requestStatus(value: EmployeeStatus) { if (mode === "create" || value === form.status) updateForm("status", value); else { setPendingStatus(value); setStatusConfirmationOpen(true) } }
  function addAssignment() { updateForm("assignments", [...form.assignments, { key: `${Date.now()}-${form.assignments.length}`, branch_id: "", permission_profile_revision_id: "" }]) }
  function updateAssignment(key: string, field: keyof OwnerEmployeeAssignmentInput, value: string) { updateForm("assignments", form.assignments.map((assignment) => assignment.key === key ? { ...assignment, [field]: value } : assignment)) }
  function removeAssignment(key: string) { updateForm("assignments", form.assignments.filter((assignment) => assignment.key !== key)) }

  function validateForm() {
    if (!form.employee_code.trim()) return "Vui lòng nhập mã nhân viên."
    if (!/^[A-Za-z0-9][A-Za-z0-9._-]{2,99}$/.test(form.employee_code.trim())) return "Mã nhân viên phải có từ 3 ký tự, không chứa khoảng trắng."
    if (!form.display_name.trim()) return "Vui lòng nhập tên nhân viên."
    if (mode === "create" && form.password.length < 12) return "Mật khẩu phải có ít nhất 12 ký tự."
    if (mode === "create" && form.password !== form.password_confirmation) return "Mật khẩu xác nhận không khớp."
    if (form.assignments.some((assignment) => !assignment.branch_id || !assignment.permission_profile_revision_id)) return "Vui lòng chọn đủ chi nhánh và Hồ sơ quyền cho mỗi phân công."
    return null
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const validation = validateForm()
    if (validation) { setError(validation); return }
    const payload: OwnerEmployeeInput = { employee_code: form.employee_code.trim(), display_name: form.display_name.trim(), phone: form.phone.trim(), national_id: form.national_id.trim(), note: form.note.trim(), employee_type: form.employee_type, status: form.status, assignments: form.assignments.map(({ key: _key, ...assignment }) => assignment), ...(mode === "create" ? { password: form.password, password_confirmation: form.password_confirmation } : {}) }
    setBusy(true); setError(null); setMessage(null)
    try {
      if (mode === "create") { await createOwnerEmployee(payload); setMessage(messages.workforce.success.employee_created) }
      else { const id = text(editingEmployee?.id); const currentVersion = integer(editingEmployee?.version); if (id === "—" || currentVersion === null) throw new Error(messages.workforce.errors.employee_conflict); await updateOwnerEmployee(id, payload, currentVersion); setMessage(messages.workforce.success.employee_updated) }
      setDialogOpen(false); await load()
    } catch (caught: unknown) { setError(ownerErrorMessage(caught, messages.workforce.errors.employee_management_denied)) }
    finally { setBusy(false) }
  }

  const selectedFilterCount = [statusFilter, branchFilter, typeFilter].filter((value) => value !== "all").length

  return <OwnerPlatformShell pageTitle="Danh sách nhân viên" pageDescription="Quản lý hồ sơ, phân công chi nhánh và trạng thái nhân viên trong thương hiệu." pageActions={<div className="flex flex-wrap gap-2"><Button type="button" variant="outline" className="min-h-target" disabled={busy || loading} onClick={() => { void load() }}><RefreshCw aria-hidden="true" className={loading ? "animate-spin" : undefined} />Làm mới</Button><Button type="button" className="min-h-target" onClick={openCreate}><Plus aria-hidden="true" />Nhân viên</Button></div>}>
    <div className="space-y-6">
      {error && <Alert variant="destructive" role="alert"><CircleAlert aria-hidden="true" /><AlertDescription>{error}</AlertDescription></Alert>}
      {message && <Alert role="status"><AlertDescription>{message}</AlertDescription></Alert>}
      <Card>
        <CardHeader className="pb-4"><div className="flex flex-col gap-4 lg:flex-row lg:items-end lg:justify-between"><div><CardTitle className="flex items-center gap-2"><UsersRound aria-hidden="true" className="size-5" />Nhân viên</CardTitle><CardDescription className="mt-1">Tìm theo mã, tên hoặc số điện thoại; dùng bộ lọc để thu hẹp danh sách.</CardDescription></div><div className="flex w-full flex-col gap-2 sm:flex-row lg:max-w-2xl"><div className="relative min-w-0 flex-1"><Search aria-hidden="true" className="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-muted-foreground" /><Label htmlFor="employee-search" className="sr-only">Tìm theo mã, tên nhân viên hoặc số điện thoại</Label><Input id="employee-search" className="min-h-target pl-9" placeholder="Tìm theo mã, tên nhân viên hoặc số điện thoại" value={query} onChange={(event) => setQuery(event.target.value)} /></div><Button type="button" variant="outline" className="min-h-target lg:hidden" onClick={() => setFilterOpen(true)}><Filter aria-hidden="true" />Bộ lọc{selectedFilterCount > 0 && <Badge variant="secondary">{selectedFilterCount}</Badge>}</Button></div></div></CardHeader>
        <CardContent><div className="grid gap-6 lg:grid-cols-[15rem_minmax(0,1fr)]"><aside className="hidden rounded-lg border bg-muted/20 p-4 lg:block"><p className="mb-4 font-semibold">Bộ lọc</p><EmployeeFilters status={statusFilter} type={typeFilter} branchId={branchFilter} branches={branches} onStatusChange={setStatusFilter} onTypeChange={setTypeFilter} onBranchChange={setBranchFilter} /></aside><div className="min-w-0">
          {loading && <p className="rounded-lg border border-dashed p-8 text-center text-sm text-muted-foreground">Đang tải danh sách nhân viên…</p>}
          {!loading && visibleEmployees.length === 0 && <p className="rounded-lg border border-dashed p-8 text-center text-sm text-muted-foreground">Chưa có nhân viên phù hợp với bộ lọc hiện tại.</p>}
          {!loading && visibleEmployees.length > 0 && <><div className="hidden md:block"><Table><TableHeader><TableRow><TableHead>Mã nhân viên</TableHead><TableHead>Tên nhân viên</TableHead><TableHead>Số điện thoại</TableHead><TableHead>Số CCCD/Căn cước</TableHead><TableHead>Ghi chú</TableHead><TableHead>Loại</TableHead><TableHead>Chi nhánh</TableHead><TableHead>Trạng thái</TableHead><TableHead className="text-right">Cập nhật</TableHead></TableRow></TableHeader><TableBody>{visibleEmployees.map((employee) => <TableRow key={text(employee.id)}><TableCell className="font-mono text-xs">{text(employee.employee_code)}</TableCell><TableCell className="max-w-48 whitespace-normal font-medium">{text(employee.display_name)}</TableCell><TableCell>{text(employee.phone)}</TableCell><TableCell>{text(employee.national_id)}</TableCell><TableCell className="max-w-48 whitespace-normal text-sm">{text(employee.note)}</TableCell><TableCell><Badge variant="outline">{typeLabel(employee.employee_type)}</Badge></TableCell><TableCell className="max-w-48 whitespace-normal text-sm">{assignmentLabel(employee)}</TableCell><TableCell><Badge variant="secondary">{statusLabel(text(employee.status))}</Badge></TableCell><TableCell className="text-right"><Button type="button" variant="outline" size="sm" className="min-h-target" onClick={() => openEdit(employee)}>Cập nhật</Button></TableCell></TableRow>)}</TableBody></Table></div><div className="space-y-3 md:hidden">{visibleEmployees.map((employee) => <Card key={text(employee.id)} className="shadow-xs"><CardContent className="space-y-3 p-4"><div className="flex items-start justify-between gap-3"><div><p className="font-semibold">{text(employee.display_name)}</p><p className="font-mono text-xs text-muted-foreground">{text(employee.employee_code)}</p></div><Badge variant="secondary">{statusLabel(text(employee.status))}</Badge></div><dl className="grid grid-cols-2 gap-x-4 gap-y-2 text-sm"><div><dt className="text-muted-foreground">Điện thoại</dt><dd>{text(employee.phone)}</dd></div><div><dt className="text-muted-foreground">Loại</dt><dd>{typeLabel(employee.employee_type)}</dd></div><div className="col-span-2"><dt className="text-muted-foreground">Chi nhánh</dt><dd>{assignmentLabel(employee)}</dd></div><div className="col-span-2"><dt className="text-muted-foreground">CCCD / ghi chú</dt><dd>{[text(employee.national_id), text(employee.note)].filter((value) => value !== "—").join(" · ") || "—"}</dd></div></dl><Button type="button" variant="outline" className="min-h-target w-full" onClick={() => openEdit(employee)}>Cập nhật</Button></CardContent></Card>)}</div></>}
        </div></div></CardContent>
      </Card>
    </div>

    <Sheet open={filterOpen} onOpenChange={setFilterOpen}><SheetContent side="left" className="w-[min(90vw,22rem)]"><SheetHeader><SheetTitle>Bộ lọc nhân viên</SheetTitle><SheetDescription>Chọn điều kiện lọc danh sách nhân viên.</SheetDescription></SheetHeader><div className="px-4"><EmployeeFilters status={statusFilter} type={typeFilter} branchId={branchFilter} branches={branches} onStatusChange={setStatusFilter} onTypeChange={setTypeFilter} onBranchChange={setBranchFilter} /></div></SheetContent></Sheet>

    <Dialog open={dialogOpen} onOpenChange={setDialogOpen}><DialogContent className="max-h-[92svh] max-w-4xl overflow-y-auto p-0"><DialogHeader className="border-b px-6 py-5"><DialogTitle>{mode === "create" ? "Thêm nhân viên" : "Cập nhật nhân viên"}</DialogTitle><DialogDescription>Thông tin hồ sơ, phân công chi nhánh và trạng thái làm việc.</DialogDescription></DialogHeader><form onSubmit={(event) => { void submit(event) }}><div className="space-y-6 px-6 py-6">
      {error && <Alert variant="destructive" role="alert"><AlertDescription>{error}</AlertDescription></Alert>}
      <section className="space-y-4"><div><h3 className="font-semibold">Thông tin nhân viên</h3><p className="text-sm text-muted-foreground">Các trường có dấu sao là bắt buộc.</p></div><div className="grid gap-4 sm:grid-cols-2"><div className="space-y-2"><Label htmlFor="employee-code">Mã nhân viên <span aria-hidden="true">*</span></Label><Input id="employee-code" className="min-h-target" value={form.employee_code} disabled={mode === "edit"} onChange={(event) => updateForm("employee_code", event.target.value)} /></div><div className="space-y-2"><Label htmlFor="employee-name">Tên nhân viên <span aria-hidden="true">*</span></Label><Input id="employee-name" className="min-h-target" value={form.display_name} onChange={(event) => updateForm("display_name", event.target.value)} /></div><div className="space-y-2"><Label htmlFor="employee-phone">Số điện thoại</Label><Input id="employee-phone" className="min-h-target" inputMode="tel" value={form.phone} onChange={(event) => updateForm("phone", event.target.value)} /></div><div className="space-y-2"><Label htmlFor="employee-national-id">Số CCCD/Căn cước công dân</Label><Input id="employee-national-id" className="min-h-target" value={form.national_id} onChange={(event) => updateForm("national_id", event.target.value)} /></div><div className="space-y-2"><Label htmlFor="employee-type">Loại nhân viên</Label><select id="employee-type" className="min-h-target w-full rounded-md border bg-background px-3 text-sm" value={form.employee_type} onChange={(event) => updateForm("employee_type", event.target.value as EmployeeType)}><option value="manager">Quản lý</option><option value="staff">Nhân viên</option></select></div><div className="space-y-2"><Label htmlFor="employee-status">Trạng thái làm việc</Label><select id="employee-status" className="min-h-target w-full rounded-md border bg-background px-3 text-sm" value={form.status} onChange={(event) => requestStatus(event.target.value as EmployeeStatus)}><option value="active">Đang làm việc</option><option value="suspended">Tạm ngưng</option><option value="deactivated">Vô hiệu hóa</option></select></div></div></section>
      {mode === "create" && <section className="space-y-4 border-t pt-6"><div><h3 className="font-semibold">Thông tin đăng nhập</h3><p className="text-sm text-muted-foreground">Mật khẩu phải có ít nhất 12 ký tự.</p></div><div className="grid gap-4 sm:grid-cols-2"><div className="space-y-2"><Label htmlFor="employee-password">Mật khẩu <span aria-hidden="true">*</span></Label><Input id="employee-password" className="min-h-target" type="password" autoComplete="new-password" value={form.password} onChange={(event) => updateForm("password", event.target.value)} /></div><div className="space-y-2"><Label htmlFor="employee-password-confirmation">Xác nhận mật khẩu <span aria-hidden="true">*</span></Label><Input id="employee-password-confirmation" className="min-h-target" type="password" autoComplete="new-password" value={form.password_confirmation} onChange={(event) => updateForm("password_confirmation", event.target.value)} /></div></div></section>}
      <section className="space-y-4 border-t pt-6"><div className="flex flex-wrap items-start justify-between gap-3"><div><h3 className="font-semibold">Phân công chi nhánh và quyền</h3><p className="text-sm text-muted-foreground">Mỗi chi nhánh cần một Hồ sơ quyền đã xuất bản.</p></div><Button type="button" variant="outline" className="min-h-target" onClick={addAssignment}><Plus aria-hidden="true" />Thêm chi nhánh</Button></div>{form.assignments.length === 0 && <p className="rounded-lg border border-dashed p-4 text-sm text-muted-foreground">Chưa có phân công chi nhánh.</p>}{form.assignments.map((assignment) => <div key={assignment.key} className="grid gap-3 rounded-lg border bg-muted/20 p-4 sm:grid-cols-[1fr_1fr_auto] sm:items-end"><div className="space-y-2"><Label htmlFor={`assignment-branch-${assignment.key}`}>Chi nhánh</Label><select id={`assignment-branch-${assignment.key}`} className="min-h-target w-full rounded-md border bg-background px-3 text-sm" value={assignment.branch_id} onChange={(event) => updateAssignment(assignment.key, "branch_id", event.target.value)}><option value="">Chọn chi nhánh</option>{branches.map((branch) => <option key={text(branch.id)} value={text(branch.id)}>{text(branch.name)}</option>)}</select></div><div className="space-y-2"><Label htmlFor={`assignment-revision-${assignment.key}`}>Hồ sơ quyền đã xuất bản</Label><select id={`assignment-revision-${assignment.key}`} className="min-h-target w-full rounded-md border bg-background px-3 text-sm" value={assignment.permission_profile_revision_id} onChange={(event) => updateAssignment(assignment.key, "permission_profile_revision_id", event.target.value)}><option value="">Chọn Hồ sơ quyền</option>{revisions.map((revision) => <option key={text(revision.id)} value={text(revision.id)}>{text(revision.profile_name)} · phiên bản {text(revision.version)}</option>)}</select></div><Button type="button" variant="outline" size="icon" className="min-h-target" aria-label="Xóa phân công chi nhánh" onClick={() => removeAssignment(assignment.key)}><Trash2 aria-hidden="true" /></Button></div>)}</section>
      <section className="space-y-2 border-t pt-6"><Label htmlFor="employee-note">Ghi chú</Label><textarea id="employee-note" className="min-h-24 w-full resize-y rounded-md border bg-background px-3 py-2 text-sm outline-none focus-visible:ring-2 focus-visible:ring-ring" value={form.note} onChange={(event) => updateForm("note", event.target.value)} /></section>
    </div><DialogFooter><DialogClose asChild><Button type="button" variant="outline" className="min-h-target">Bỏ qua</Button></DialogClose><Button type="submit" className="min-h-target" disabled={busy}>{busy ? "Đang lưu…" : "Lưu"}</Button></DialogFooter></form></DialogContent></Dialog>

    <AlertDialog open={statusConfirmationOpen} onOpenChange={setStatusConfirmationOpen}><AlertDialogContent><AlertDialogHeader><AlertDialogTitle>Xác nhận thay đổi trạng thái</AlertDialogTitle><AlertDialogDescription>{pendingStatus === "active" ? "Nhân viên sẽ được phép đăng nhập và sử dụng các phân công đang hoạt động." : pendingStatus === "suspended" ? "Nhân viên sẽ tạm thời không thể đăng nhập; các phân công sẽ được giữ lại để kích hoạt sau." : "Nhân viên sẽ không thể đăng nhập cho đến khi được kích hoạt lại. Lịch sử phân công vẫn được bảo toàn."}</AlertDialogDescription></AlertDialogHeader><AlertDialogFooter><AlertDialogCancel>Quay lại</AlertDialogCancel><AlertDialogAction onClick={() => { if (pendingStatus) updateForm("status", pendingStatus); setPendingStatus(null); setStatusConfirmationOpen(false) }}>Xác nhận</AlertDialogAction></AlertDialogFooter></AlertDialogContent></AlertDialog>
  </OwnerPlatformShell>
}

export { OwnerEmployeesPage }
