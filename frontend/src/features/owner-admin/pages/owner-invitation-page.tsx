import { KeyRound } from "lucide-react"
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
import { useSecretFragment } from "@/lib/secret-fragment"

import type { FieldErrors } from "@/components/ui/form-validation"

type InvitationField = "token" | "nickname"
const fieldIds: Record<InvitationField, string> = { token: "invitation-token", nickname: "owner-passkey-name" }

function OwnerInvitationPage() {
  const [token, setToken] = useSecretFragment()
  const [nickname, setNickname] = useState("My passkey")
  const [complete, setComplete] = useState(false)
  const [message, setMessage] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const [fieldErrors, setFieldErrors] = useState<FieldErrors<InvitationField>>({})
  async function accept() {
    const nextErrors: FieldErrors<InvitationField> = {}
    if (!token.trim()) nextErrors.token = messages.owner.errors.owner_invitation_token_required
    if (!nickname.trim()) nextErrors.nickname = messages.owner.errors.passkey_label_required
    setFieldErrors(nextErrors)
    if (Object.keys(nextErrors).length > 0) return
    setBusy(true); setMessage(null)
    try { await acceptOwnerInvitation(token.trim(), nickname.trim()); setComplete(true) }
    catch (value: unknown) { setMessage(value instanceof Error ? value.message : messages.owner.errors.owner_invitation_acceptance_failed) }
    finally { setBusy(false) }
  }

  function clear(field: InvitationField) { setFieldErrors((current) => { const next = { ...current }; delete next[field]; return next }) }

  return <main className="grid min-h-svh place-items-center bg-background p-6"><Card className="w-full max-w-lg"><CardHeader><div className="mb-3 grid size-11 place-items-center rounded-xl bg-primary/10 text-primary"><KeyRound /></div><CardTitle className="text-2xl">Accept equal-Owner appointment</CardTitle><CardDescription>This creates a Platform Owner identity. It does not create a workforce User.</CardDescription></CardHeader><CardContent className="space-y-5">{complete ? <Alert><AlertTitle>{messages.owner.success.passkey_enrolled}</AlertTitle><AlertDescription>{messages.owner.success.appointment_activated} <Link className="font-medium underline" to="/owner/sign-in">Sign in to Brand Administration</Link>.</AlertDescription></Alert> : <>{Object.keys(fieldErrors).length > 0 && <FormValidationSummary errors={fieldErrors} fieldIds={fieldIds} />}<div className="space-y-2"><Label htmlFor={fieldIds.token}>Invitation token</Label><Input id={fieldIds.token} type="password" value={token} onChange={(event) => { setToken(event.target.value); clear("token") }} aria-invalid={Boolean(fieldErrors.token)} aria-describedby={fieldErrors.token ? `${fieldIds.token}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.token}-error`} error={fieldErrors.token} /></div><div className="space-y-2"><Label htmlFor={fieldIds.nickname}>Passkey label</Label><Input id={fieldIds.nickname} value={nickname} onChange={(event) => { setNickname(event.target.value); clear("nickname") }} aria-invalid={Boolean(fieldErrors.nickname)} aria-describedby={fieldErrors.nickname ? `${fieldIds.nickname}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.nickname}-error`} error={fieldErrors.nickname} /></div>{message && <Alert variant="destructive"><AlertDescription>{message}</AlertDescription></Alert>}<Button className="h-11 w-full" disabled={busy} onClick={() => void accept()}>{busy ? "Waiting for passkey…" : "Enroll passkey and accept"}</Button></>}</CardContent></Card></main>
}

export { OwnerInvitationPage }
