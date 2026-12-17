import { UserRoundCheck } from "lucide-react"
import { useState } from "react"
import { messages } from "@after-four/contracts"
import { Link } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { acceptOwnerInvitation } from "@/features/owner-admin/owner-api"
import { useFormValidation } from "@/hooks/use-form-validation"
import { useSecretFragment } from "@/lib/secret-fragment"

import type { FieldErrors } from "@/components/ui/form-validation"

type InvitationField = "token" | "ownerId" | "password" | "confirmation"
const fieldIds: Record<InvitationField, string> = {
  token: "owner-token",
  ownerId: "owner-id",
  password: "owner-password",
  confirmation: "owner-confirmation",
}

function OwnerInvitationPage() {
  const [token, setToken] = useSecretFragment()
  const [ownerId, setOwnerId] = useState("")
  const [password, setPassword] = useState("")
  const [confirmation, setConfirmation] = useState("")
  const [complete, setComplete] = useState(false)
  const [message, setMessage] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const { applyFieldErrors, clearFieldError, fieldErrors } = useFormValidation<InvitationField>()

  async function accept() {
    const errors: FieldErrors<InvitationField> = {}
    if (!token.trim()) errors.token = messages.owner.errors.owner_invitation_token_required
    if (!ownerId.trim()) errors.ownerId = messages.owner.errors.id_required
    if (!password) errors.password = messages.owner.errors.password_required
    else if (password.length < 12 || password.length > 128) errors.password = messages.owner.errors.password_invalid
    if (!confirmation) errors.confirmation = messages.owner.errors.password_confirmation_required
    else if (password !== confirmation) errors.confirmation = messages.owner.errors.password_confirmation_mismatch
    if (!applyFieldErrors(errors)) return
    setBusy(true); setMessage(null)
    try {
      await acceptOwnerInvitation(token.trim(), ownerId.trim(), password)
      setToken(""); setPassword(""); setConfirmation(""); setComplete(true)
    } catch (value: unknown) {
      setMessage(value instanceof Error ? value.message : messages.owner.errors.owner_invitation_acceptance_failed)
    } finally { setBusy(false) }
  }

  return <main className="grid min-h-svh place-items-center bg-background p-6"><Card className="w-full max-w-lg"><CardHeader><div className="mb-3 grid size-11 place-items-center rounded-xl bg-primary/10 text-primary"><UserRoundCheck /></div><CardTitle className="text-2xl">Chấp nhận bổ nhiệm chủ sở hữu</CardTitle><CardDescription>Lời mời có hiệu lực 72 giờ chỉ tạo quyền chủ sở hữu trong phạm vi thương hiệu sau khi xác minh mã tài khoản và mật khẩu.</CardDescription></CardHeader><CardContent className="space-y-4">{complete ? <Alert><AlertTitle>{messages.owner.success.appointment_activated}</AlertTitle><AlertDescription><Link className="font-medium underline" to="/owner/sign-in">Tiếp tục đến trang đăng nhập chủ sở hữu</Link>.</AlertDescription></Alert> : <>{Object.keys(fieldErrors).length > 0 && <FormValidationSummary errors={fieldErrors} fieldIds={fieldIds} />}<ValidatedInput id={fieldIds.token} label="Mã lời mời" type="password" value={token} error={fieldErrors.token} onChange={(value) => { setToken(value); clearFieldError("token") }} /><ValidatedInput id={fieldIds.ownerId} label="Mã chủ sở hữu" autoComplete="username" value={ownerId} error={fieldErrors.ownerId} onChange={(value) => { setOwnerId(value); clearFieldError("ownerId") }} /><ValidatedInput id={fieldIds.password} label="Mật khẩu" type="password" autoComplete="current-password" value={password} error={fieldErrors.password} onChange={(value) => { setPassword(value); clearFieldError("password") }} /><ValidatedInput id={fieldIds.confirmation} label="Xác nhận mật khẩu" type="password" autoComplete="current-password" value={confirmation} error={fieldErrors.confirmation} onChange={(value) => { setConfirmation(value); clearFieldError("confirmation") }} />{message && <Alert variant="destructive"><AlertTitle>{messages.common.errors.request_failed_title}</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}<Button className="h-11 w-full" disabled={busy} onClick={() => void accept()}>{busy ? "Đang chấp nhận…" : "Chấp nhận bổ nhiệm"}</Button></>}</CardContent></Card></main>
}

function ValidatedInput({ id, label, error, onChange, ...props }: { id: string; label: string; error?: string; onChange: (value: string) => void } & Omit<React.ComponentProps<typeof Input>, "id" | "onChange">) {
  const errorId = `${id}-error`
  return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><Input {...props} id={id} onChange={(event) => onChange(event.target.value)} aria-invalid={Boolean(error)} aria-describedby={error ? errorId : undefined} /><FieldErrorMessage id={errorId} error={error} /></div>
}

export { OwnerInvitationPage }
