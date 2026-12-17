import { LockKeyhole } from "lucide-react"
import { useState } from "react"
import { messages } from "@after-four/contracts"
import { Link } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { recoverWorkforceAccount } from "@/features/owner-admin/owner-api"
import { useFormValidation } from "@/hooks/use-form-validation"
import { useSecretFragment } from "@/lib/secret-fragment"

import type { FieldErrors } from "@/components/ui/form-validation"

type RecoveryField = "token" | "password" | "confirmation"
const fieldIds: Record<RecoveryField, string> = { token: "workforce-recovery-token", password: "workforce-recovery-password", confirmation: "workforce-recovery-confirmation" }

function WorkforceRecoveryPage() {
  const [token, setToken] = useSecretFragment()
  const [password, setPassword] = useState("")
  const [confirmation, setConfirmation] = useState("")
  const [complete, setComplete] = useState(false)
  const [message, setMessage] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const { applyFieldErrors, clearFieldError, fieldErrors } = useFormValidation<RecoveryField>()

  async function recover() {
    const errors: FieldErrors<RecoveryField> = {}
    if (!token.trim()) errors.token = messages.workforce.errors.workforce_recovery_token_required
    if (!password) errors.password = messages.workforce.errors.password_required
    else if (password.length < 12 || password.length > 128) errors.password = messages.workforce.errors.password_invalid
    if (!confirmation) errors.confirmation = messages.workforce.errors.password_confirmation_required
    else if (password !== confirmation) errors.confirmation = messages.workforce.errors.password_confirmation_mismatch
    if (!applyFieldErrors(errors)) return
    setBusy(true); setMessage(null)
    try { await recoverWorkforceAccount(token.trim(), password, confirmation); setComplete(true); setToken("") }
    catch (value: unknown) { setMessage(value instanceof Error ? value.message : messages.workforce.errors.workforce_recovery_failed) }
    finally { setBusy(false) }
  }

  return <main className="grid min-h-svh place-items-center bg-background p-6"><Card className="w-full max-w-lg"><CardHeader><div className="mb-3 grid size-11 place-items-center rounded-xl bg-primary/10 text-primary"><LockKeyhole /></div><CardTitle className="text-2xl">Khôi phục tài khoản nhân sự</CardTitle><CardDescription>Mã dùng một lần này do chủ sở hữu thương hiệu đang hoạt động cấp. Khi cấp mã, mọi phiên trước đó đã bị thu hồi.</CardDescription></CardHeader><CardContent className="space-y-4">{complete ? <Alert><AlertTitle>{messages.workforce.success.password_replaced}</AlertTitle><AlertDescription>{messages.workforce.success.recovery_token_consumed} <Link className="font-medium underline" to="/sign-in">Đăng nhập bằng mật khẩu mới</Link>.</AlertDescription></Alert> : <>{Object.keys(fieldErrors).length > 0 && <FormValidationSummary errors={fieldErrors} fieldIds={fieldIds} />}<ValidatedInput id={fieldIds.token} label="Mã khôi phục" type="password" autoComplete="off" value={token} error={fieldErrors.token} onChange={(value) => { setToken(value); clearFieldError("token") }} /><ValidatedInput id={fieldIds.password} label="Mật khẩu mới" type="password" autoComplete="new-password" value={password} error={fieldErrors.password} onChange={(value) => { setPassword(value); clearFieldError("password") }} /><ValidatedInput id={fieldIds.confirmation} label="Xác nhận mật khẩu mới" type="password" autoComplete="new-password" value={confirmation} error={fieldErrors.confirmation} onChange={(value) => { setConfirmation(value); clearFieldError("confirmation") }} />{message && <Alert variant="destructive"><AlertTitle>{messages.workforce.errors.recovery_failed_title}</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}<Button className="h-11 w-full" disabled={busy} onClick={() => void recover()}>{busy ? "Đang cập nhật tài khoản…" : "Thay mật khẩu"}</Button></>}</CardContent></Card></main>
}

function ValidatedInput({ id, label, error, onChange, ...props }: { id: string; label: string; error?: string; onChange: (value: string) => void } & Omit<React.ComponentProps<typeof Input>, "id" | "onChange">) {
  const errorId = `${id}-error`
  return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><Input {...props} id={id} onChange={(event) => onChange(event.target.value)} aria-invalid={Boolean(error)} aria-describedby={error ? errorId : undefined} /><FieldErrorMessage id={errorId} error={error} /></div>
}

export { WorkforceRecoveryPage }
