import { KeyRound, ShieldCheck } from "lucide-react"
import { useState } from "react"
import { messages } from "@after-four/contracts"
import { Link } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { recoverOwnerIdentity } from "@/features/owner-admin/owner-api"
import { useFormValidation } from "@/hooks/use-form-validation"
import { useSecretFragment } from "@/lib/secret-fragment"

import type { FieldErrors } from "@/components/ui/form-validation"

type RecoveryField = "token" | "nickname"
const fieldIds: Record<RecoveryField, string> = { token: "owner-recovery-token", nickname: "owner-recovery-factor" }

function OwnerRecoveryPage() {
  const [token, setToken] = useSecretFragment()
  const [nickname, setNickname] = useState("Recovered Owner passkey")
  const [complete, setComplete] = useState(false)
  const [message, setMessage] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const { applyFieldErrors, clearFieldError, fieldErrors } = useFormValidation<RecoveryField>()

  async function recover() {
    const errors: FieldErrors<RecoveryField> = {}
    if (!token.trim()) errors.token = messages.owner.errors.owner_recovery_token_required
    if (!nickname.trim()) errors.nickname = messages.owner.errors.passkey_label_required
    if (!applyFieldErrors(errors)) return
    setBusy(true); setMessage(null)
    try { await recoverOwnerIdentity(token.trim(), nickname.trim()); setComplete(true); setToken("") }
    catch (value: unknown) { setMessage(value instanceof Error ? value.message : messages.owner.errors.owner_recovery_failed) }
    finally { setBusy(false) }
  }

  return <main className="grid min-h-svh place-items-center bg-background p-6"><Card className="w-full max-w-lg"><CardHeader><div className="mb-3 grid size-11 place-items-center rounded-xl bg-primary/10 text-primary"><ShieldCheck /></div><CardTitle className="text-2xl">Recover Owner access</CardTitle><CardDescription>Use the short-lived token issued by Platform Root. Successful recovery replaces every old Owner factor and keeps Brand memberships unchanged.</CardDescription></CardHeader><CardContent className="space-y-5">{complete ? <Alert><KeyRound /><AlertTitle>{messages.owner.success.recovery_completed}</AlertTitle><AlertDescription>{messages.owner.success.old_security_factors_revoked} <Link className="font-medium underline" to="/owner/sign-in">Sign in with the replacement passkey</Link>.</AlertDescription></Alert> : <>{Object.keys(fieldErrors).length > 0 && <FormValidationSummary errors={fieldErrors} fieldIds={fieldIds} />}<ValidatedInput id={fieldIds.token} label="Recovery token" type="password" autoComplete="off" value={token} error={fieldErrors.token} onChange={(value) => { setToken(value); clearFieldError("token") }} /><ValidatedInput id={fieldIds.nickname} label="Replacement factor label" value={nickname} error={fieldErrors.nickname} onChange={(value) => { setNickname(value); clearFieldError("nickname") }} />{message && <Alert variant="destructive"><AlertTitle>{messages.owner.errors.owner_recovery_failed_title}</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}<Button className="h-11 w-full" disabled={busy} onClick={() => void recover()}>{busy ? "Waiting for passkey…" : "Replace factor and recover"}</Button></>}</CardContent></Card></main>
}

function ValidatedInput({ id, label, error, onChange, ...props }: { id: string; label: string; error?: string; onChange: (value: string) => void } & Omit<React.ComponentProps<typeof Input>, "id" | "onChange">) {
  const errorId = `${id}-error`
  return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><Input {...props} id={id} onChange={(event) => onChange(event.target.value)} aria-invalid={Boolean(error)} aria-describedby={error ? errorId : undefined} /><FieldErrorMessage id={errorId} error={error} /></div>
}

export { OwnerRecoveryPage }
