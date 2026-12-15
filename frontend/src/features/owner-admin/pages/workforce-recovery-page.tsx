import { LockKeyhole } from "lucide-react"
import { useState } from "react"
import { messages } from "@after-four/contracts"
import { Link } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { recoverWorkforceAccount } from "@/features/owner-admin/owner-api"
import { useSecretFragment } from "@/lib/secret-fragment"

function WorkforceRecoveryPage() {
  const [token, setToken] = useSecretFragment()
  const [password, setPassword] = useState("")
  const [confirmation, setConfirmation] = useState("")
  const [complete, setComplete] = useState(false)
  const [message, setMessage] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  async function recover() {
    if (password !== confirmation) { setMessage(messages.validation.errors.confirmation); return }
    setBusy(true); setMessage(null)
    try { await recoverWorkforceAccount(token, password, confirmation); setComplete(true); setToken("") }
    catch (value: unknown) { setMessage(value instanceof Error ? value.message : messages.workforce.errors.workforce_recovery_failed) }
    finally { setBusy(false) }
  }

  return <main className="grid min-h-svh place-items-center bg-background p-6"><Card className="w-full max-w-lg"><CardHeader><div className="mb-3 grid size-11 place-items-center rounded-xl bg-primary/10 text-primary"><LockKeyhole /></div><CardTitle className="text-2xl">Recover workforce account</CardTitle><CardDescription>This one-time token was issued by an active Brand Owner. Issuance revoked every previous session.</CardDescription></CardHeader><CardContent className="space-y-4">{complete ? <Alert><AlertTitle>{messages.workforce.success.password_replaced}</AlertTitle><AlertDescription>{messages.workforce.success.recovery_token_consumed} <Link className="font-medium underline" to="/sign-in">Sign in with the new password</Link>.</AlertDescription></Alert> : <><div className="space-y-2"><Label htmlFor="workforce-recovery-token">Recovery token</Label><Input id="workforce-recovery-token" type="password" autoComplete="off" value={token} onChange={(event) => setToken(event.target.value)} /></div><div className="space-y-2"><Label htmlFor="workforce-recovery-password">New password</Label><Input id="workforce-recovery-password" type="password" autoComplete="new-password" value={password} onChange={(event) => setPassword(event.target.value)} /></div><div className="space-y-2"><Label htmlFor="workforce-recovery-confirmation">Confirm new password</Label><Input id="workforce-recovery-confirmation" type="password" autoComplete="new-password" value={confirmation} onChange={(event) => setConfirmation(event.target.value)} /></div>{message && <Alert variant="destructive"><AlertTitle>{messages.workforce.errors.recovery_failed_title}</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}<Button className="h-11 w-full" disabled={busy || !token || !password || !confirmation} onClick={() => void recover()}>{busy ? "Updating account…" : "Replace password"}</Button></>}</CardContent></Card></main>
}

export { WorkforceRecoveryPage }
