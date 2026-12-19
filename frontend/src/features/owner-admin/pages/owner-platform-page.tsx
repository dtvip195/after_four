import { Building2, Plus, RefreshCw, UsersRound } from "lucide-react"
import { useCallback, useEffect, useState } from "react"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { OwnerPlatformShell } from "@/features/owner-admin/components/owner-platform-shell"
import { operationalStatusLabel } from "@/lib/operational-status"
import {
  createOwnerBrandAccount,
  createOwnerBrandBranch,
  readOwnerBrandAccounts,
  readOwnerBrandBranches,
} from "@/features/owner-admin/owner-api"
import { asRecord } from "@/lib/representation"
import { timezoneLabel } from "@/features/owner-admin/lib/owner-dashboard-model"
import { ownerErrorMessage } from "@/features/owner-admin/lib/owner-error"

import type { FieldErrors } from "@/components/ui/form-validation"

type Row = Record<string, unknown>
type BranchField = "name" | "timezone"
type AccountField = "accountId" | "accountName" | "password" | "passwordConfirmation"

const branchFieldIds: Record<BranchField, string> = { name: "branch-name", timezone: "branch-timezone" }
const accountFieldIds: Record<AccountField, string> = {
  accountId: "account-id",
  accountName: "account-name",
  password: "account-password",
  passwordConfirmation: "account-password-confirmation",
}

function rows(value: unknown): Row[] {
  return Array.isArray(value) ? value.map(asRecord) : []
}

function text(value: unknown) {
  return typeof value === "string" ? value : "—"
}

function OwnerPlatformPage() {
  const [branches, setBranches] = useState<Row[]>([])
  const [accounts, setAccounts] = useState<Row[]>([])
  const [branchName, setBranchName] = useState("")
  const [timezoneName, setTimezoneName] = useState("Asia/Ho_Chi_Minh")
  const [accountId, setAccountId] = useState("")
  const [accountName, setAccountName] = useState("")
  const [classification, setClassification] = useState<"manager" | "staff">("staff")
  const [password, setPassword] = useState("")
  const [passwordConfirmation, setPasswordConfirmation] = useState("")
  const [busy, setBusy] = useState(false)
  const [message, setMessage] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [branchFieldErrors, setBranchFieldErrors] = useState<FieldErrors<BranchField>>({})
  const [accountFieldErrors, setAccountFieldErrors] = useState<FieldErrors<AccountField>>({})

  const load = useCallback(async () => {
    setError(null)
    try {
      const [branchPayload, accountPayload] = await Promise.all([
        readOwnerBrandBranches(),
        readOwnerBrandAccounts(),
      ])
      setBranches(rows(branchPayload.branches))
      setAccounts(rows(accountPayload.accounts))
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

  async function createAccount() {
    const nextErrors: FieldErrors<AccountField> = {}
    const normalizedAccountId = accountId.trim()
    const normalizedAccountName = accountName.trim()
    if (!normalizedAccountId) nextErrors.accountId = messages.workforce.errors.account_id_required
    else if (!/^[A-Za-z0-9][A-Za-z0-9._-]{2,99}$/.test(normalizedAccountId)) nextErrors.accountId = messages.workforce.errors.account_id_invalid
    if (!normalizedAccountName) nextErrors.accountName = messages.workforce.errors.account_name_required
    else if (normalizedAccountName.length > 120) nextErrors.accountName = messages.workforce.errors.account_name_invalid
    if (!password) nextErrors.password = messages.workforce.errors.password_required
    else if (password.length < 12 || password.length > 128) nextErrors.password = messages.workforce.errors.password_invalid
    if (!passwordConfirmation) nextErrors.passwordConfirmation = messages.workforce.errors.password_confirmation_required
    else if (password !== passwordConfirmation) nextErrors.passwordConfirmation = messages.workforce.errors.password_confirmation_mismatch
    setAccountFieldErrors(nextErrors)
    if (Object.keys(nextErrors).length > 0) return
    setBusy(true); setError(null); setMessage(null)
    try {
      await createOwnerBrandAccount({
        accountId: normalizedAccountId, accountName: normalizedAccountName, classification, password, passwordConfirmation,
      })
      setAccountId(""); setAccountName(""); setPassword(""); setPasswordConfirmation("")
      setMessage(messages.workforce.success.account_created)
      await load()
    } catch (caught: unknown) {
      setError(ownerErrorMessage(caught, messages.workforce.errors.workforce_account_creation_failed))
    } finally { setBusy(false) }
  }

  function clearBranchError(field: BranchField) {
    setBranchFieldErrors((current) => {
      const next = { ...current }
      delete next[field]
      return next
    })
  }

  function clearAccountError(field: AccountField) {
    setAccountFieldErrors((current) => {
      const next = { ...current }
      delete next[field]
      return next
    })
  }

  return <OwnerPlatformShell
    pageTitle="Quản trị thương hiệu"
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
          <div className="space-y-2">{branches.map((branch) => <div key={text(branch.id)} className="flex items-center justify-between rounded-lg border p-3"><div><p className="font-medium">{text(branch.name)}</p><p className="text-xs text-muted-foreground">{timezoneLabel(text(branch.timezone_name))}</p></div><Badge variant="secondary">{operationalStatusLabel(text(branch.status))}</Badge></div>)}</div>
        </CardContent>
      </Card>

      <Card id="owner-workforce">
        <CardHeader><CardTitle className="flex items-center gap-2"><UsersRound className="size-5" />Tài khoản quản lý và nhân viên</CardTitle><CardDescription>Cả hai loại tài khoản dùng chung quy trình cấp tài khoản này. Phân loại không tự cấp quyền.</CardDescription></CardHeader>
        <CardContent className="space-y-4">
          {Object.keys(accountFieldErrors).length > 0 && <FormValidationSummary errors={accountFieldErrors} fieldIds={accountFieldIds} />}
          <form className="grid gap-3 sm:grid-cols-2" noValidate onSubmit={(event) => { event.preventDefault(); void createAccount() }}>
            <ValidatedField id={accountFieldIds.accountId} label="Mã tài khoản" value={accountId} error={accountFieldErrors.accountId} onChange={(value) => { setAccountId(value); clearAccountError("accountId") }} />
            <ValidatedField id={accountFieldIds.accountName} label="Tên tài khoản" value={accountName} error={accountFieldErrors.accountName} onChange={(value) => { setAccountName(value); clearAccountError("accountName") }} />
            <div className="space-y-2"><Label htmlFor="account-classification">Phân loại</Label><select id="account-classification" className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={classification} onChange={(event) => setClassification(event.target.value as "manager" | "staff")}><option value="manager">Quản lý</option><option value="staff">Nhân viên</option></select></div>
            <div />
            <ValidatedField id={accountFieldIds.password} label="Mật khẩu" type="password" autoComplete="new-password" value={password} error={accountFieldErrors.password} onChange={(value) => { setPassword(value); clearAccountError("password") }} />
            <ValidatedField id={accountFieldIds.passwordConfirmation} label="Xác nhận mật khẩu" type="password" autoComplete="new-password" value={passwordConfirmation} error={accountFieldErrors.passwordConfirmation} onChange={(value) => { setPasswordConfirmation(value); clearAccountError("passwordConfirmation") }} />
            <Button className="sm:col-span-2" disabled={busy}><Plus />Tạo tài khoản</Button>
          </form>
          <div className="space-y-2">{accounts.map((account) => <div key={text(account.id)} className="flex items-center justify-between rounded-lg border p-3"><div><p className="font-medium">{text(account.account_name)}</p><p className="font-mono text-xs text-muted-foreground">{text(account.account_id)}</p></div><div className="flex gap-2"><Badge variant="outline">{text(account.classification) === "manager" ? "Quản lý" : "Nhân viên"}</Badge><Badge variant="secondary">{operationalStatusLabel(text(account.status))}</Badge></div></div>)}</div>
        </CardContent>
      </Card>
    </div>
  </OwnerPlatformShell>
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

export { OwnerPlatformPage }
