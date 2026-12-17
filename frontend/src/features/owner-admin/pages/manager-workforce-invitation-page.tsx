import { UserPlus } from "lucide-react"
import { useState } from "react"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { useFormValidation } from "@/hooks/use-form-validation"
import { apiRequest } from "@/lib/api-client"
import { asRecord } from "@/lib/representation"

import type { FieldErrors } from "@/components/ui/form-validation"

type InvitationField = "delegationId" | "username" | "email"
const fieldIds: Record<InvitationField, string> = { delegationId: "manager-delegation-id", username: "manager-staff-username", email: "manager-staff-email" }
const accountIdPattern = /^[A-Za-z0-9][A-Za-z0-9._-]{2,99}$/
const emailPattern = /^[^\s@]+@[^\s@]+\.[^\s@]+$/

function ManagerWorkforceInvitationPage() {
  const [delegationId, setDelegationId] = useState("")
  const [username, setUsername] = useState("")
  const [email, setEmail] = useState("")
  const [message, setMessage] = useState<string | null>(null)
  const [token, setToken] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const { applyFieldErrors, clearFieldError, fieldErrors } = useFormValidation<InvitationField>()

  async function invite() {
    const normalizedDelegationId = delegationId.trim()
    const normalizedUsername = username.trim()
    const normalizedEmail = email.trim()
    const errors: FieldErrors<InvitationField> = {}
    if (!normalizedDelegationId) errors.delegationId = messages.workforce.errors.delegation_id_required
    if (!normalizedUsername) errors.username = messages.workforce.errors.username_required
    else if (!accountIdPattern.test(normalizedUsername)) errors.username = messages.workforce.errors.username_invalid
    if (!normalizedEmail) errors.email = messages.workforce.errors.email_required
    else if (!emailPattern.test(normalizedEmail)) errors.email = messages.workforce.errors.email_invalid
    if (!applyFieldErrors(errors)) return

    setBusy(true); setMessage(null); setToken(null)
    try {
      const envelope = asRecord(await apiRequest("/api/v1/manager/workforce-invitations", {
        method: "POST", csrf: true, body: { delegation_id: normalizedDelegationId, username: normalizedUsername, email: normalizedEmail },
      }))
      const result = asRecord(envelope.data)
      setToken(typeof result.delivery_token === "string" ? result.delivery_token : null)
      setMessage(messages.workforce.success.invitation_created)
      setUsername(""); setEmail("")
    } catch (value: unknown) {
      setMessage(value instanceof Error ? value.message : messages.workforce.errors.workforce_invitation_creation_failed)
    } finally { setBusy(false) }
  }

  return <main className="mx-auto min-h-svh max-w-3xl space-y-6 p-4 sm:p-8"><div><p className="text-xs tracking-[0.16em] text-primary uppercase">ỦY QUYỀN QUẢN LÝ</p><h1 className="mt-2 text-3xl font-semibold tracking-tight">Mời nhân viên</h1><p className="mt-2 text-sm text-muted-foreground">Chủ sở hữu thương hiệu phải cấp trước một ủy quyền đang hoạt động, gắn với bạn và một chi nhánh. Quản lý không thể mời quản lý khác.</p></div>{message && <Alert variant={token ? "default" : "destructive"}><AlertTitle>{token ? messages.workforce.success.invitation_created_title : messages.common.errors.request_failed_title}</AlertTitle><AlertDescription className="break-all">{message}{token && <> Mã gửi một lần: {token}</>}</AlertDescription></Alert>}<Card><CardHeader><CardTitle className="flex items-center gap-2"><UserPlus className="size-4" />Lời mời nhân viên được ủy quyền</CardTitle><CardDescription>Nhập mã ủy quyền do chủ sở hữu cung cấp. Máy chủ sẽ kiểm tra lại vai trò quản lý hiện tại và đúng phạm vi của bạn.</CardDescription></CardHeader><CardContent className="space-y-4">{Object.keys(fieldErrors).length > 0 && <FormValidationSummary errors={fieldErrors} fieldIds={fieldIds} />}<InvitationInput id={fieldIds.delegationId} label="Mã ủy quyền" value={delegationId} error={fieldErrors.delegationId} onChange={(value) => { setDelegationId(value); clearFieldError("delegationId") }} /><InvitationInput id={fieldIds.username} label="Tên đăng nhập nhân viên" value={username} error={fieldErrors.username} onChange={(value) => { setUsername(value); clearFieldError("username") }} /><InvitationInput id={fieldIds.email} label="Email nhân viên" type="email" value={email} error={fieldErrors.email} onChange={(value) => { setEmail(value); clearFieldError("email") }} /><Button disabled={busy} onClick={() => void invite()}>{busy ? "Đang tạo lời mời…" : "Mời nhân viên"}</Button></CardContent></Card></main>
}

function InvitationInput({ id, label, error, onChange, ...props }: { id: string; label: string; error?: string; onChange: (value: string) => void } & Omit<React.ComponentProps<typeof Input>, "id" | "onChange">) {
  const errorId = `${id}-error`
  return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><Input {...props} id={id} onChange={(event) => onChange(event.target.value)} aria-invalid={Boolean(error)} aria-describedby={error ? errorId : undefined} /><FieldErrorMessage id={errorId} error={error} /></div>
}

export { ManagerWorkforceInvitationPage }
