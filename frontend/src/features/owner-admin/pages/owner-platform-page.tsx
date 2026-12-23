import { Building2, ExternalLink, Plus, RefreshCw, UsersRound } from "lucide-react"
import { useCallback, useEffect, useState } from "react"
import { messages } from "@after-four/contracts"
import { Link } from "react-router"

import { Alert, AlertDescription } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { OwnerPlatformShell } from "@/features/owner-admin/components/owner-platform-shell"
import { ConfirmCommandButton } from "@/features/pos/components/confirm-command-button"
import { operationalStatusLabel } from "@/lib/operational-status"
import {
  createOwnerBrandBranch,
  readOwnerBrandBranches,
  transitionOwnerBrandBranch,
} from "@/features/owner-admin/owner-api"
import { asRecord } from "@/lib/representation"
import { timezoneLabel } from "@/features/owner-admin/lib/owner-dashboard-model"
import { ownerErrorMessage } from "@/features/owner-admin/lib/owner-error"

import type { FieldErrors } from "@/components/ui/form-validation"

type Row = Record<string, unknown>
type BranchField = "name" | "timezone"

const branchFieldIds: Record<BranchField, string> = { name: "branch-name", timezone: "branch-timezone" }

function rows(value: unknown): Row[] {
  return Array.isArray(value) ? value.map(asRecord) : []
}

function text(value: unknown) {
  return typeof value === "string" ? value : "—"
}

function version(value: unknown) {
  return typeof value === "number" && Number.isInteger(value) && value >= 0 ? value : null
}

function OwnerPlatformPage() {
  const [branches, setBranches] = useState<Row[]>([])
  const [branchName, setBranchName] = useState("")
  const [timezoneName, setTimezoneName] = useState("Asia/Ho_Chi_Minh")
  const [busy, setBusy] = useState(false)
  const [message, setMessage] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [branchFieldErrors, setBranchFieldErrors] = useState<FieldErrors<BranchField>>({})

  const load = useCallback(async () => {
    setError(null)
    try {
      const branchPayload = await readOwnerBrandBranches()
      setBranches(rows(branchPayload.branches))
    } catch (caught: unknown) {
      setError(ownerErrorMessage(caught, messages.brand.errors.brand_administration_load_failed))
    }
  }, [])

  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  async function createBranch() {
    const nextErrors: FieldErrors<BranchField> = {}
    const normalizedName = branchName.trim()
    const normalizedTimezone = timezoneName.trim()
    if (!normalizedName) nextErrors.name = messages.branch.errors.branch_name_required
    else if (normalizedName.length > 200) nextErrors.name = messages.branch.errors.branch_name_invalid
    if (!normalizedTimezone) nextErrors.timezone = messages.branch.errors.timezone_required
    else if (normalizedTimezone.length > 100) nextErrors.timezone = messages.branch.errors.timezone_invalid
    setBranchFieldErrors(nextErrors)
    if (Object.keys(nextErrors).length > 0) return
    setBusy(true); setError(null); setMessage(null)
    try {
      await createOwnerBrandBranch(normalizedName, normalizedTimezone)
      setBranchName("")
      setMessage(messages.branch.success.created)
      await load()
    } catch (caught: unknown) {
      setError(ownerErrorMessage(caught, messages.branch.errors.branch_creation_failed))
    } finally { setBusy(false) }
  }


  async function changeBranchStatus(branch: Row, status: "active" | "suspended") {
    const id = text(branch.id)
    const currentVersion = version(branch.version)
    if (id === "—" || currentVersion === null) {
      setError(messages.common.errors.invalid_response)
      return
    }
    setBusy(true); setError(null); setMessage(null)
    try {
      await transitionOwnerBrandBranch(id, status, currentVersion)
      setMessage(status === "active" ? messages.brand.success.branch_activated : messages.brand.success.branch_suspended)
      await load()
    } catch (caught: unknown) {
      setError(ownerErrorMessage(caught, messages.common.errors.request_failed))
    } finally { setBusy(false) }
  }


  function clearBranchError(field: BranchField) {
    setBranchFieldErrors((current) => {
      const next = { ...current }
      delete next[field]
      return next
    })
  }


  return <OwnerPlatformShell
    pageTitle="Thương hiệu"
    pageDescription="Quản lý chi nhánh, tài khoản quản lý và nhân viên trong phạm vi thương hiệu."
    pageActions={<Button variant="outline" disabled={busy} onClick={() => void load()}><RefreshCw aria-hidden="true" className={busy ? "animate-spin" : undefined} />Làm mới</Button>}
  >
    <div className="grid gap-6 lg:grid-cols-2">
      {error && <Alert variant="destructive" className="lg:col-span-2"><AlertDescription>{error}</AlertDescription></Alert>}
      {message && <Alert className="lg:col-span-2"><AlertDescription>{message}</AlertDescription></Alert>}

      <Card id="owner-branches">
        <CardHeader><CardTitle className="flex items-center gap-2"><Building2 className="size-5" />Chi nhánh</CardTitle><CardDescription>Chi nhánh trực thuộc thương hiệu hiện tại. Quản trị nền tảng không thể tạo chi nhánh.</CardDescription></CardHeader>
        <CardContent className="space-y-4">
          {Object.keys(branchFieldErrors).length > 0 && <FormValidationSummary errors={branchFieldErrors} fieldIds={branchFieldIds} />}
          <form className="grid gap-3 sm:grid-cols-2" noValidate onSubmit={(event) => { event.preventDefault(); void createBranch() }}>
            <ValidatedField id={branchFieldIds.name} label="Tên chi nhánh" value={branchName} error={branchFieldErrors.name} onChange={(value) => { setBranchName(value); clearBranchError("name") }} />
            <TimezoneField id={branchFieldIds.timezone} value={timezoneName} error={branchFieldErrors.timezone} onChange={(value) => { setTimezoneName(value); clearBranchError("timezone") }} />
            <Button className="sm:col-span-2" disabled={busy}><Plus />Tạo chi nhánh</Button>
          </form>
          <div className="space-y-2">{branches.map((branch) => <div key={text(branch.id)} className="flex flex-wrap items-center justify-between gap-3 rounded-lg border p-3"><div><p className="font-medium">{text(branch.name)}</p><p className="text-xs text-muted-foreground">{timezoneLabel(text(branch.timezone_name))}</p></div><div className="flex flex-wrap items-center justify-end gap-2"><Badge variant="secondary">{operationalStatusLabel(text(branch.status))}</Badge>{text(branch.status) === "active" && <ConfirmCommandButton confirmLabel="Xác nhận" description="Chi nhánh sẽ tạm ngưng và không thể tiếp tục vận hành cho đến khi được kích hoạt lại." disabled={busy} onConfirm={() => { void changeBranchStatus(branch, "suspended") }} title="Tạm ngưng chi nhánh" variant="destructive">Tạm ngưng chi nhánh</ConfirmCommandButton>}{text(branch.status) === "suspended" && <ConfirmCommandButton confirmLabel="Xác nhận" description="Chi nhánh sẽ được kích hoạt để tiếp tục vận hành trong thương hiệu hiện tại." disabled={busy} onConfirm={() => { void changeBranchStatus(branch, "active") }} title="Kích hoạt chi nhánh">Kích hoạt chi nhánh</ConfirmCommandButton>}</div></div>)}</div>
        </CardContent>
      </Card>

      <Card id="owner-workforce">
        <CardHeader><CardTitle className="flex items-center gap-2"><UsersRound className="size-5" />Nhân viên</CardTitle><CardDescription>Hồ sơ, phân công chi nhánh và trạng thái tài khoản được quản lý tập trung tại màn hình Nhân viên.</CardDescription></CardHeader>
        <CardContent><Button asChild className="min-h-target"><Link to="/owner/employees"><ExternalLink aria-hidden="true" />Mở danh sách nhân viên</Link></Button></CardContent>
      </Card>
    </div>
  </OwnerPlatformShell>
}

function TimezoneField({ id, value, error, onChange }: { id: string; value: string; error?: string; onChange: (value: string) => void }) {
  const options = [
    { value: "Asia/Ho_Chi_Minh", label: "Giờ Việt Nam (UTC+7)" },
    { value: "Asia/Bangkok", label: "Giờ Đông Dương (UTC+7)" },
    { value: "Asia/Singapore", label: "Giờ Singapore (UTC+8)" },
    { value: "Asia/Tokyo", label: "Giờ Nhật Bản (UTC+9)" },
  ]
  const hasCurrentOption = options.some((option) => option.value === value)
  return <div className="space-y-2"><Label htmlFor={id}>Múi giờ</Label><select id={id} className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={value} onChange={(event) => onChange(event.target.value)} aria-invalid={Boolean(error)} aria-describedby={error ? `${id}-error` : undefined}>{!hasCurrentOption && <option value={value}>Múi giờ hiện tại</option>}{options.map((option) => <option key={option.value} value={option.value}>{option.label}</option>)}</select><FieldErrorMessage id={`${id}-error`} error={error} /></div>
}

function ValidatedField({ id, label, error, onChange, ...props }: {
  id: string
  label: string
  error?: string
  onChange: (value: string) => void
} & Omit<React.ComponentProps<typeof Input>, "id" | "onChange">) {
  const errorId = `${id}-error`
  return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><Input {...props} id={id} onChange={(event) => onChange(event.target.value)} aria-invalid={Boolean(error)} aria-describedby={error ? errorId : undefined} /><FieldErrorMessage id={errorId} error={error} /></div>
}

export { OwnerPlatformPage }
