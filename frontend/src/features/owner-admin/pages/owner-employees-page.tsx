import {
  ChevronLeft,
  ChevronRight,
  CircleAlert,
  Filter,
  Plus,
  RefreshCw,
  Search,
  Trash2,
  UsersRound,
} from "lucide-react"
import { useCallback, useEffect, useMemo, useState, type FormEvent, type KeyboardEvent } from "react"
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
type Gender = "male" | "female" | "other"
type Mode = "create" | "edit"
type AssignmentDraft = OwnerEmployeeAssignmentInput & { key: string }
type Settings = Awaited<ReturnType<typeof readPermissionSettings>>
type EmployeeForm = {
  employee_code: string
  display_name: string
  phone: string
  national_id: string
  date_of_birth: string
  gender: Gender | ""
  address: string
  province_city: string
  district: string
  ward: string
  note: string
  employee_type: EmployeeType
  status: EmployeeStatus
  password: string
  password_confirmation: string
  assignments: AssignmentDraft[]
}

const PAGE_SIZE = 10

function rows(value: unknown): Row[] {
  return Array.isArray(value) ? value.map(asRecord) : []
}

function text(value: unknown): string {
  return typeof value === "string" || typeof value === "number" ? String(value) : ""
}

function integer(value: unknown) {
  return typeof value === "number" && Number.isInteger(value) && value >= 0 ? value : null
}

function emptyForm(): EmployeeForm {
  return {
    employee_code: "",
    display_name: "",
    phone: "",
    national_id: "",
    date_of_birth: "",
    gender: "",
    address: "",
    province_city: "",
    district: "",
    ward: "",
    note: "",
    employee_type: "staff",
    status: "active",
    password: "",
    password_confirmation: "",
    assignments: [],
  }
}

function typeLabel(type: unknown): string {
  return type === "manager" ? "Quản lý" : type === "staff" ? "Nhân viên" : ""
}

function statusLabel(status: unknown): string {
  const value = text(status)
  return value ? operationalStatusLabel(value) : ""
}

function formatDate(value: unknown): string {
  const raw = text(value)
  if (!raw) return ""
  const date = new Date(`${raw}T00:00:00`)
  return Number.isNaN(date.getTime()) ? raw : new Intl.DateTimeFormat("vi-VN").format(date)
}

function draftFromEmployee(employee: Row): EmployeeForm {
  const assignments = Array.isArray(employee.assignments) ? employee.assignments.map(asRecord) : []
  const gender = employee.gender === "male" || employee.gender === "female" || employee.gender === "other" ? employee.gender : ""
  return {
    employee_code: text(employee.employee_code),
    display_name: text(employee.display_name),
    phone: text(employee.phone),
    national_id: text(employee.national_id),
    date_of_birth: text(employee.date_of_birth),
    gender,
    address: text(employee.address),
    province_city: text(employee.province_city),
    district: text(employee.district),
    ward: text(employee.ward),
    note: text(employee.note),
    employee_type: employee.employee_type === "manager" ? "manager" : "staff",
    status: employee.status === "suspended" || employee.status === "deactivated" ? employee.status : "active",
    password: "",
    password_confirmation: "",
    assignments: assignments.map((assignment, index) => ({
      key: `${text(assignment.branch_id)}-${index}`,
      branch_id: text(assignment.branch_id),
      permission_profile_revision_id: text(assignment.permission_profile_revision_id),
    })),
  }
}

function assignmentLabel(employee: Row): string {
  const assignments = Array.isArray(employee.assignments) ? employee.assignments.map(asRecord) : []
  return assignments.map((assignment) => text(assignment.branch_name)).filter(Boolean).join(", ")
}

function EmptyDetailValue() {
  return <span aria-label="Chưa có dữ liệu">&nbsp;</span>
}

function DetailField({ label, value }: { label: string; value: string }) {
  return <div className="min-w-0 border-b border-border/70 pb-3"><dt className="text-sm text-muted-foreground">{label}</dt><dd className="mt-1 min-h-6 break-words text-sm font-medium">{value || <EmptyDetailValue />}</dd></div>
}

function EmployeeFilters({ status, type, branchId, branches, onStatusChange, onTypeChange, onBranchChange }: { status: string; type: string; branchId: string; branches: Row[]; onStatusChange: (value: string) => void; onTypeChange: (value: string) => void; onBranchChange: (value: string) => void }) {
  return <div className="grid gap-4 sm:grid-cols-3 lg:grid-cols-1">
    <div className="space-y-2"><Label htmlFor="employee-status-filter">Trạng thái</Label><select id="employee-status-filter" aria-label="Lọc trạng thái nhân viên" className="min-h-target w-full rounded-lg border border-input bg-card px-3 text-base sm:text-sm" value={status} onChange={(event) => onStatusChange(event.target.value)}><option value="all">Tất cả trạng thái</option><option value="active">Đang làm việc</option><option value="suspended">Tạm ngưng</option><option value="deactivated">Vô hiệu hóa</option></select></div>
    <div className="space-y-2"><Label htmlFor="employee-branch-filter">Chi nhánh làm việc</Label><select id="employee-branch-filter" aria-label="Lọc chi nhánh làm việc" className="min-h-target w-full rounded-lg border border-input bg-card px-3 text-base sm:text-sm" value={branchId} onChange={(event) => onBranchChange(event.target.value)}><option value="all">Tất cả chi nhánh</option>{branches.map((branch) => <option key={text(branch.id)} value={text(branch.id)}>{text(branch.name)}</option>)}</select></div>
    <div className="space-y-2"><Label htmlFor="employee-type-filter">Chức danh</Label><select id="employee-type-filter" aria-label="Lọc chức danh nhân viên" className="min-h-target w-full rounded-lg border border-input bg-card px-3 text-base sm:text-sm" value={type} onChange={(event) => onTypeChange(event.target.value)}><option value="all">Tất cả chức danh</option><option value="manager">Quản lý</option><option value="staff">Nhân viên</option></select></div>
  </div>
}

function OwnerEmployeesPage() {
  const [employees, setEmployees] = useState<Row[]>([])
  const [settings, setSettings] = useState<Settings | null>(null)
  const [query, setQuery] = useState("")
  const [statusFilter, setStatusFilter] = useState("all")
  const [typeFilter, setTypeFilter] = useState("all")
  const [branchFilter, setBranchFilter] = useState("all")
  const [page, setPage] = useState(1)
  const [filterOpen, setFilterOpen] = useState(false)
  const [selectedEmployeeId, setSelectedEmployeeId] = useState<string | null>(null)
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
    setLoading(true)
    setError(null)
    try {
      const [employeePayload, permissionPayload] = await Promise.all([readOwnerEmployees(), readPermissionSettings()])
      const nextEmployees = rows(employeePayload.employees)
      setEmployees(nextEmployees)
      setSettings(permissionPayload)
      setSelectedEmployeeId((current) => current && nextEmployees.some((employee) => text(employee.id) === current) ? current : null)
      return nextEmployees
    } catch (caught: unknown) {
      setError(ownerErrorMessage(caught, messages.workforce.errors.employee_management_denied))
      return []
    } finally {
      setLoading(false)
    }
  }, [])

  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  function changeQuery(value: string) {
    setQuery(value)
    setPage(1)
  }

  function changeStatusFilter(value: string) {
    setStatusFilter(value)
    setPage(1)
  }

  function changeTypeFilter(value: string) {
    setTypeFilter(value)
    setPage(1)
  }

  function changeBranchFilter(value: string) {
    setBranchFilter(value)
    setPage(1)
  }

  const branches = rows(settings?.directory.branches)
  const revisions = rows(settings?.directory.published_revisions)
  const visibleEmployees = useMemo(() => employees.filter((employee) => {
    const haystack = `${text(employee.employee_code)} ${text(employee.display_name)} ${text(employee.phone)}`.toLocaleLowerCase("vi-VN")
    const assigned = Array.isArray(employee.assignments) ? employee.assignments.map(asRecord) : []
    return haystack.includes(query.trim().toLocaleLowerCase("vi-VN")) &&
      (statusFilter === "all" || text(employee.status) === statusFilter) &&
      (typeFilter === "all" || text(employee.employee_type) === typeFilter) &&
      (branchFilter === "all" || assigned.some((assignment) => text(assignment.branch_id) === branchFilter))
  }), [branchFilter, employees, query, statusFilter, typeFilter])
  const pageCount = Math.max(1, Math.ceil(visibleEmployees.length / PAGE_SIZE))
  const currentPage = Math.min(page, pageCount)
  const pagedEmployees = visibleEmployees.slice((currentPage - 1) * PAGE_SIZE, currentPage * PAGE_SIZE)
  const selectedEmployee = employees.find((employee) => text(employee.id) === selectedEmployeeId) ?? null

  function updateForm<K extends keyof EmployeeForm>(key: K, value: EmployeeForm[K]) {
    setForm((current) => ({ ...current, [key]: value }))
  }

  function openCreate() {
    setMode("create")
    setEditingEmployee(null)
    setForm(emptyForm())
    setError(null)
    setDialogOpen(true)
  }

  function openEdit(employee: Row) {
    setSelectedEmployeeId(text(employee.id))
    setMode("edit")
    setEditingEmployee(employee)
    setForm(draftFromEmployee(employee))
    setError(null)
    setDialogOpen(true)
  }

  function selectEmployee(employee: Row) {
    setSelectedEmployeeId(text(employee.id))
  }

  function handleRowKeyDown(event: KeyboardEvent<HTMLElement>, employee: Row) {
    if (event.key === "Enter" || event.key === " ") {
      event.preventDefault()
      selectEmployee(employee)
    }
  }

  function requestStatus(value: EmployeeStatus) {
    if (mode === "create" || value === form.status) updateForm("status", value)
    else {
      setPendingStatus(value)
      setStatusConfirmationOpen(true)
    }
  }

  function addAssignment() {
    updateForm("assignments", [...form.assignments, { key: `${Date.now()}-${form.assignments.length}`, branch_id: "", permission_profile_revision_id: "" }])
  }

  function updateAssignment(key: string, field: keyof OwnerEmployeeAssignmentInput, value: string) {
    updateForm("assignments", form.assignments.map((assignment) => assignment.key === key ? { ...assignment, [field]: value } : assignment))
  }

  function removeAssignment(key: string) {
    updateForm("assignments", form.assignments.filter((assignment) => assignment.key !== key))
  }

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
    if (validation) {
      setError(validation)
      return
    }
    const payload: OwnerEmployeeInput = {
      employee_code: form.employee_code.trim(),
      display_name: form.display_name.trim(),
      phone: form.phone.trim(),
      national_id: form.national_id.trim(),
      date_of_birth: form.date_of_birth,
      gender: form.gender,
      address: form.address.trim(),
      province_city: form.province_city.trim(),
      district: form.district.trim(),
      ward: form.ward.trim(),
      note: form.note.trim(),
      employee_type: form.employee_type,
      status: form.status,
      assignments: form.assignments.map(({ key: _key, ...assignment }) => assignment),
      ...(mode === "create" ? { password: form.password, password_confirmation: form.password_confirmation } : {}),
    }
    setBusy(true)
    setError(null)
    setMessage(null)
    try {
      const result = mode === "create"
        ? await createOwnerEmployee(payload)
        : await (async () => {
          const id = text(editingEmployee?.id)
          const currentVersion = integer(editingEmployee?.version)
          if (!id || currentVersion === null) throw new Error(messages.workforce.errors.employee_conflict)
          return updateOwnerEmployee(id, payload, currentVersion)
        })()
      setMessage(mode === "create" ? messages.workforce.success.employee_created : messages.workforce.success.employee_updated)
      setDialogOpen(false)
      const refreshed = await load()
      const nextId = text(result.id) || text(editingEmployee?.id)
      if (nextId && refreshed.some((employee) => text(employee.id) === nextId)) setSelectedEmployeeId(nextId)
    } catch (caught: unknown) {
      setError(ownerErrorMessage(caught, messages.workforce.errors.employee_management_denied))
    } finally {
      setBusy(false)
    }
  }

  const selectedFilterCount = [statusFilter, branchFilter, typeFilter].filter((value) => value !== "all").length
  const firstItem = visibleEmployees.length === 0 ? 0 : (currentPage - 1) * PAGE_SIZE + 1
  const lastItem = Math.min(currentPage * PAGE_SIZE, visibleEmployees.length)

  return <OwnerPlatformShell pageTitle="Danh sách nhân viên" pageDescription="Quản lý hồ sơ, phân công chi nhánh và trạng thái nhân viên trong thương hiệu." pageActions={<div className="flex flex-wrap gap-2"><Button type="button" variant="outline" className="min-h-target" disabled={busy || loading} onClick={() => { void load() }}><RefreshCw aria-hidden="true" className={loading ? "animate-spin" : undefined} />Làm mới</Button><Button type="button" className="min-h-target" onClick={openCreate}><Plus aria-hidden="true" />Nhân viên</Button></div>}>
    <div className="space-y-6">
      {error && <Alert variant="destructive" role="alert"><CircleAlert aria-hidden="true" /><AlertDescription>{error}</AlertDescription></Alert>}
      {message && <Alert role="status"><AlertDescription>{message}</AlertDescription></Alert>}
      <Card>
        <CardHeader className="pb-4"><div className="flex flex-col gap-4 lg:flex-row lg:items-end lg:justify-between"><div><CardTitle className="flex items-center gap-2"><UsersRound aria-hidden="true" className="size-5" />Nhân viên</CardTitle><CardDescription className="mt-1">Tìm theo mã, tên hoặc số điện thoại; dùng bộ lọc để thu hẹp danh sách.</CardDescription></div><div className="flex w-full flex-col gap-2 sm:flex-row lg:max-w-2xl"><div className="relative min-w-0 flex-1"><Search aria-hidden="true" className="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-muted-foreground" /><Label htmlFor="employee-search" className="sr-only">Tìm theo mã, tên nhân viên hoặc số điện thoại</Label><Input id="employee-search" className="min-h-target pl-9" placeholder="Tìm theo mã, tên nhân viên hoặc số điện thoại" value={query} onChange={(event) => changeQuery(event.target.value)} /></div><Button type="button" variant="outline" className="min-h-target lg:hidden" onClick={() => setFilterOpen(true)}><Filter aria-hidden="true" />Bộ lọc{selectedFilterCount > 0 && <Badge variant="secondary">{selectedFilterCount}</Badge>}</Button></div></div></CardHeader>
        <CardContent><div className="grid gap-4 lg:grid-cols-[13rem_minmax(0,1fr)]"><aside className="hidden rounded-xl border border-border/70 bg-muted/20 p-3 lg:block"><p className="mb-3 font-semibold">Bộ lọc</p><EmployeeFilters status={statusFilter} type={typeFilter} branchId={branchFilter} branches={branches} onStatusChange={changeStatusFilter} onTypeChange={changeTypeFilter} onBranchChange={changeBranchFilter} /></aside><div className="min-w-0">
          {loading && <p className="rounded-xl border border-dashed border-border p-8 text-center text-sm text-muted-foreground">Đang tải danh sách nhân viên…</p>}
          {!loading && visibleEmployees.length === 0 && <p className="rounded-xl border border-dashed border-border p-8 text-center text-sm text-muted-foreground">Chưa có nhân viên phù hợp với bộ lọc hiện tại.</p>}
          {!loading && visibleEmployees.length > 0 && <>
            <div className="hidden md:block"><Table className="table-fixed"><TableHeader><TableRow><TableHead className="w-[22%]">Mã nhân viên</TableHead><TableHead className="w-[24%]">Tên nhân viên</TableHead><TableHead className="w-[16%]">Chức danh</TableHead><TableHead className="w-[23%]">Chi nhánh</TableHead><TableHead className="w-[15%]">Trạng thái</TableHead></TableRow></TableHeader><TableBody>{pagedEmployees.map((employee) => { const selected = text(employee.id) === selectedEmployeeId; return <TableRow key={text(employee.id)} data-state={selected ? "selected" : undefined} role="button" tabIndex={0} aria-selected={selected} className={`cursor-pointer focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring ${selected ? "bg-primary/5" : ""}`} onClick={() => selectEmployee(employee)} onKeyDown={(event) => handleRowKeyDown(event, employee)}><TableCell className="break-words font-mono text-xs">{text(employee.employee_code)}</TableCell><TableCell className="break-words font-medium">{text(employee.display_name)}</TableCell><TableCell><Badge variant="outline">{typeLabel(employee.employee_type)}</Badge></TableCell><TableCell className="break-words text-sm">{assignmentLabel(employee) || <EmptyDetailValue />}</TableCell><TableCell><Badge variant="secondary">{statusLabel(employee.status)}</Badge></TableCell></TableRow> })}</TableBody></Table></div>
            <div className="space-y-3 md:hidden">{pagedEmployees.map((employee) => { const selected = text(employee.id) === selectedEmployeeId; return <button type="button" key={text(employee.id)} aria-pressed={selected} className={`w-full rounded-lg border p-4 text-left transition-colors hover:bg-muted/50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring ${selected ? "border-primary bg-primary/5" : ""}`} onClick={() => selectEmployee(employee)}><div className="flex items-start justify-between gap-3"><div className="min-w-0"><p className="break-words font-semibold">{text(employee.display_name)}</p><p className="break-all font-mono text-xs text-muted-foreground">{text(employee.employee_code)}</p></div><Badge variant="secondary">{statusLabel(employee.status)}</Badge></div><dl className="mt-3 grid grid-cols-2 gap-x-4 gap-y-3 text-sm"><div><dt className="text-muted-foreground">Chức danh</dt><dd className="mt-1 font-medium">{typeLabel(employee.employee_type)}</dd></div><div><dt className="text-muted-foreground">Chi nhánh</dt><dd className="mt-1 font-medium">{assignmentLabel(employee) || <EmptyDetailValue />}</dd></div></dl></button> })}</div>
            <div className="mt-4 flex flex-wrap items-center justify-between gap-3 border-t border-border/70 pt-4"><p className="text-sm text-muted-foreground">Hiển thị {firstItem}–{lastItem} trên {visibleEmployees.length} nhân viên</p><div className="flex items-center gap-2"><Button type="button" variant="outline" size="icon" className="min-h-target min-w-target" aria-label="Trang trước" disabled={currentPage <= 1} onClick={() => setPage((current) => Math.max(1, Math.min(current, pageCount) - 1))}><ChevronLeft aria-hidden="true" /></Button><span className="min-w-20 text-center text-sm font-medium">Trang {currentPage} / {pageCount}</span><Button type="button" variant="outline" size="icon" className="min-h-target min-w-target" aria-label="Trang sau" disabled={currentPage >= pageCount} onClick={() => setPage((current) => Math.min(pageCount, Math.min(current, pageCount) + 1))}><ChevronRight aria-hidden="true" /></Button></div></div>
          </>}
        </div></div></CardContent>
      </Card>

      {selectedEmployee && <Card id="employee-detail" className="border-primary/20"><CardHeader className="border-b bg-muted/20"><div className="flex flex-col gap-4 sm:flex-row sm:items-start sm:justify-between"><div className="min-w-0"><p className="text-sm font-semibold text-primary">Hồ sơ nhân viên</p><CardTitle className="mt-1 break-words text-xl">{text(selectedEmployee.display_name)}</CardTitle><CardDescription className="mt-1 font-mono">{text(selectedEmployee.employee_code)}</CardDescription></div><div className="flex flex-wrap items-center gap-2"><Badge variant="secondary">{statusLabel(selectedEmployee.status)}</Badge><Button type="button" className="min-h-target" onClick={() => openEdit(selectedEmployee)}>Cập nhật</Button></div></div></CardHeader><CardContent className="space-y-8 p-5 sm:p-6">
        <section className="space-y-4"><div><h3 className="text-base font-semibold">Thông tin khởi tạo</h3><p className="text-sm text-muted-foreground">Thông tin nhận diện và phân công hiện tại.</p></div><dl className="grid gap-x-6 gap-y-4 sm:grid-cols-2 xl:grid-cols-3"><DetailField label="Tên nhân viên" value={text(selectedEmployee.display_name)} /><DetailField label="Mã nhân viên" value={text(selectedEmployee.employee_code)} /><DetailField label="Chi nhánh được phân công" value={assignmentLabel(selectedEmployee)} /><DetailField label="Số điện thoại" value={text(selectedEmployee.phone)} /><DetailField label="Chức danh" value={typeLabel(selectedEmployee.employee_type)} /></dl></section>
        <section className="space-y-4 border-t pt-8"><div><h3 className="text-base font-semibold">Thông tin cá nhân</h3><p className="text-sm text-muted-foreground">Thông tin bổ sung được lưu theo hồ sơ nhân viên.</p></div><dl className="grid gap-x-6 gap-y-4 sm:grid-cols-2 xl:grid-cols-3"><DetailField label="Số CCCD/Căn cước công dân" value={text(selectedEmployee.national_id)} /><DetailField label="Ngày sinh" value={formatDate(selectedEmployee.date_of_birth)} /><DetailField label="Giới tính" value={selectedEmployee.gender === "male" ? "Nam" : selectedEmployee.gender === "female" ? "Nữ" : selectedEmployee.gender === "other" ? "Khác" : ""} /><DetailField label="Địa chỉ" value={text(selectedEmployee.address)} /><DetailField label="Tỉnh/Thành phố" value={text(selectedEmployee.province_city)} /><DetailField label="Quận/Huyện" value={text(selectedEmployee.district)} /><DetailField label="Phường/Xã/Đặc khu" value={text(selectedEmployee.ward)} /><DetailField label="Ghi chú" value={text(selectedEmployee.note)} /></dl></section>
      </CardContent></Card>}
    </div>

    <Sheet open={filterOpen} onOpenChange={setFilterOpen}><SheetContent side="left" className="w-[min(90vw,22rem)]"><SheetHeader><SheetTitle>Bộ lọc nhân viên</SheetTitle><SheetDescription>Chọn điều kiện lọc danh sách nhân viên.</SheetDescription></SheetHeader><div className="px-4"><EmployeeFilters status={statusFilter} type={typeFilter} branchId={branchFilter} branches={branches} onStatusChange={changeStatusFilter} onTypeChange={changeTypeFilter} onBranchChange={changeBranchFilter} /></div></SheetContent></Sheet>

    <Dialog open={dialogOpen} onOpenChange={setDialogOpen}><DialogContent className="flex max-h-[94svh] w-[min(94vw,72rem)] max-w-none flex-col gap-0 overflow-hidden p-0 sm:max-w-none"><DialogHeader className="shrink-0 border-b px-5 py-5 sm:px-8"><DialogTitle>{mode === "create" ? "Thêm nhân viên" : "Cập nhật nhân viên"}</DialogTitle><DialogDescription>Thông tin hồ sơ, phân công chi nhánh và trạng thái làm việc.</DialogDescription></DialogHeader><form className="flex min-h-0 flex-1 flex-col" onSubmit={(event) => { void submit(event) }}><div className="min-h-0 flex-1 overflow-y-auto px-5 py-6 sm:px-8 sm:py-7">
      {error && <Alert variant="destructive" role="alert" className="mb-6"><AlertDescription>{error}</AlertDescription></Alert>}
      <div className="grid gap-8 lg:grid-cols-[minmax(0,1.1fr)_minmax(20rem,0.9fr)]">
        <div className="space-y-8"><section className="space-y-4"><div><h3 className="font-semibold">Thông tin khởi tạo</h3><p className="text-sm text-muted-foreground">Các trường có dấu sao là bắt buộc.</p></div><div className="grid gap-4 sm:grid-cols-2"><div className="space-y-2"><Label htmlFor="employee-code">Mã nhân viên <span aria-hidden="true">*</span></Label><Input id="employee-code" className="min-h-target" value={form.employee_code} disabled={mode === "edit"} onChange={(event) => updateForm("employee_code", event.target.value)} /></div><div className="space-y-2"><Label htmlFor="employee-name">Tên nhân viên <span aria-hidden="true">*</span></Label><Input id="employee-name" className="min-h-target" value={form.display_name} onChange={(event) => updateForm("display_name", event.target.value)} /></div><div className="space-y-2"><Label htmlFor="employee-phone">Số điện thoại</Label><Input id="employee-phone" className="min-h-target" inputMode="tel" value={form.phone} onChange={(event) => updateForm("phone", event.target.value)} /></div><div className="space-y-2"><Label htmlFor="employee-national-id">Số CCCD/Căn cước công dân</Label><Input id="employee-national-id" className="min-h-target" value={form.national_id} onChange={(event) => updateForm("national_id", event.target.value)} /></div><div className="space-y-2"><Label htmlFor="employee-type">Chức danh</Label><select id="employee-type" className="min-h-target w-full rounded-md border bg-background px-3 text-base sm:text-sm" value={form.employee_type} onChange={(event) => updateForm("employee_type", event.target.value as EmployeeType)}><option value="manager">Quản lý</option><option value="staff">Nhân viên</option></select></div><div className="space-y-2"><Label htmlFor="employee-status">Trạng thái làm việc</Label><select id="employee-status" className="min-h-target w-full rounded-md border bg-background px-3 text-base sm:text-sm" value={form.status} onChange={(event) => requestStatus(event.target.value as EmployeeStatus)}><option value="active">Đang làm việc</option><option value="suspended">Tạm ngưng</option><option value="deactivated">Vô hiệu hóa</option></select></div></div></section>
          <section className="space-y-4 border-t pt-8"><div><h3 className="font-semibold">Thông tin cá nhân</h3><p className="text-sm text-muted-foreground">Có thể bổ sung sau nếu chưa có dữ liệu.</p></div><div className="grid gap-4 sm:grid-cols-2"><div className="space-y-2"><Label htmlFor="employee-date-of-birth">Ngày sinh</Label><Input id="employee-date-of-birth" className="min-h-target" type="date" value={form.date_of_birth} onChange={(event) => updateForm("date_of_birth", event.target.value)} /></div><div className="space-y-2"><Label htmlFor="employee-gender">Giới tính</Label><select id="employee-gender" className="min-h-target w-full rounded-md border bg-background px-3 text-base sm:text-sm" value={form.gender} onChange={(event) => updateForm("gender", event.target.value as Gender | "")}><option value="">Chọn giới tính</option><option value="male">Nam</option><option value="female">Nữ</option><option value="other">Khác</option></select></div><div className="space-y-2 sm:col-span-2"><Label htmlFor="employee-address">Địa chỉ</Label><Input id="employee-address" className="min-h-target" value={form.address} onChange={(event) => updateForm("address", event.target.value)} /></div><div className="space-y-2"><Label htmlFor="employee-province-city">Tỉnh/Thành phố</Label><Input id="employee-province-city" className="min-h-target" value={form.province_city} onChange={(event) => updateForm("province_city", event.target.value)} /></div><div className="space-y-2"><Label htmlFor="employee-district">Quận/Huyện</Label><Input id="employee-district" className="min-h-target" value={form.district} onChange={(event) => updateForm("district", event.target.value)} /></div><div className="space-y-2"><Label htmlFor="employee-ward">Phường/Xã/Đặc khu</Label><Input id="employee-ward" className="min-h-target" value={form.ward} onChange={(event) => updateForm("ward", event.target.value)} /></div><div className="space-y-2 sm:col-span-2"><Label htmlFor="employee-note">Ghi chú</Label><textarea id="employee-note" className="min-h-24 w-full resize-y rounded-md border bg-background px-3 py-2 text-base outline-none focus-visible:ring-2 focus-visible:ring-ring sm:text-sm" value={form.note} onChange={(event) => updateForm("note", event.target.value)} /></div></div></section></div>
        <div className="space-y-8"><section className="space-y-4 rounded-lg border bg-muted/20 p-4"><div><h3 className="font-semibold">Phân công chi nhánh và quyền</h3><p className="text-sm text-muted-foreground">Mỗi chi nhánh cần một Hồ sơ quyền đã xuất bản.</p></div><Button type="button" variant="outline" className="min-h-target" onClick={addAssignment}><Plus aria-hidden="true" />Thêm chi nhánh</Button>{form.assignments.length === 0 && <p className="rounded-lg border border-dashed bg-background p-4 text-sm text-muted-foreground">Chưa có phân công chi nhánh.</p>}{form.assignments.map((assignment) => <div key={assignment.key} className="space-y-4 rounded-lg border bg-background p-4"><div className="space-y-2"><Label htmlFor={`assignment-branch-${assignment.key}`}>Chi nhánh</Label><select id={`assignment-branch-${assignment.key}`} className="min-h-target w-full rounded-md border bg-background px-3 text-base sm:text-sm" value={assignment.branch_id} onChange={(event) => updateAssignment(assignment.key, "branch_id", event.target.value)}><option value="">Chọn chi nhánh</option>{branches.map((branch) => <option key={text(branch.id)} value={text(branch.id)}>{text(branch.name)}</option>)}</select></div><div className="space-y-2"><Label htmlFor={`assignment-revision-${assignment.key}`}>Hồ sơ quyền đã xuất bản</Label><select id={`assignment-revision-${assignment.key}`} className="min-h-target w-full rounded-md border bg-background px-3 text-base sm:text-sm" value={assignment.permission_profile_revision_id} onChange={(event) => updateAssignment(assignment.key, "permission_profile_revision_id", event.target.value)}><option value="">Chọn Hồ sơ quyền</option>{revisions.map((revision) => <option key={text(revision.id)} value={text(revision.id)}>{text(revision.profile_name)} · phiên bản {text(revision.version)}</option>)}</select></div><Button type="button" variant="outline" className="min-h-target w-full" aria-label="Xóa phân công chi nhánh" onClick={() => removeAssignment(assignment.key)}><Trash2 aria-hidden="true" />Xóa phân công</Button></div>)}</section>{mode === "create" && <section className="space-y-4 rounded-lg border bg-muted/20 p-4"><div><h3 className="font-semibold">Thông tin đăng nhập</h3><p className="text-sm text-muted-foreground">Mật khẩu phải có ít nhất 12 ký tự.</p></div><div className="space-y-4"><div className="space-y-2"><Label htmlFor="employee-password">Mật khẩu <span aria-hidden="true">*</span></Label><Input id="employee-password" className="min-h-target" type="password" autoComplete="new-password" value={form.password} onChange={(event) => updateForm("password", event.target.value)} /></div><div className="space-y-2"><Label htmlFor="employee-password-confirmation">Xác nhận mật khẩu <span aria-hidden="true">*</span></Label><Input id="employee-password-confirmation" className="min-h-target" type="password" autoComplete="new-password" value={form.password_confirmation} onChange={(event) => updateForm("password_confirmation", event.target.value)} /></div></div></section>}</div>
      </div>
    </div><DialogFooter className="shrink-0 bg-background px-5 py-4 sm:px-8"><DialogClose asChild><Button type="button" variant="outline" className="min-h-target">Bỏ qua</Button></DialogClose><Button type="submit" className="min-h-target" disabled={busy}>{busy ? "Đang lưu…" : "Lưu"}</Button></DialogFooter></form></DialogContent></Dialog>

    <AlertDialog open={statusConfirmationOpen} onOpenChange={setStatusConfirmationOpen}><AlertDialogContent><AlertDialogHeader><AlertDialogTitle>Xác nhận thay đổi trạng thái</AlertDialogTitle><AlertDialogDescription>{pendingStatus === "active" ? "Nhân viên sẽ được phép đăng nhập và sử dụng các phân công đang hoạt động." : pendingStatus === "suspended" ? "Nhân viên sẽ tạm thời không thể đăng nhập; các phân công sẽ được giữ lại để kích hoạt sau." : "Nhân viên sẽ không thể đăng nhập cho đến khi được kích hoạt lại. Lịch sử phân công vẫn được bảo toàn."}</AlertDialogDescription></AlertDialogHeader><AlertDialogFooter><AlertDialogCancel>Quay lại</AlertDialogCancel><AlertDialogAction onClick={() => { if (pendingStatus) updateForm("status", pendingStatus); setPendingStatus(null); setStatusConfirmationOpen(false) }}>Xác nhận</AlertDialogAction></AlertDialogFooter></AlertDialogContent></AlertDialog>
  </OwnerPlatformShell>
}

export { OwnerEmployeesPage }
