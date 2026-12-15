import { KeyRound, ShieldCheck } from "lucide-react"
import { useState } from "react"
import { messages } from "@after-four/contracts"
import { Link } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { recoverOwnerIdentity } from "@/features/owner-admin/owner-api"
import { useSecretFragment } from "@/lib/secret-fragment"

function OwnerRecoveryPage() {
  const [token, setToken] = useSecretFragment()
  const [nickname, setNickname] = useState("Recovered Owner passkey")
  const [complete, setComplete] = useState(false)
  const [message, setMessage] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  async function recover() {
    setBusy(true); setMessage(null)
    try { await recoverOwnerIdentity(token, nickname); setComplete(true); setToken("") }
    catch (value: unknown) { setMessage(value instanceof Error ? value.message : messages.owner.errors.owner_recovery_failed) }
    finally { setBusy(false) }
  }

  return <main className="grid min-h-svh place-items-center bg-background p-6"><Card className="w-full max-w-lg"><CardHeader><div className="mb-3 grid size-11 place-items-center rounded-xl bg-primary/10 text-primary"><ShieldCheck /></div><CardTitle className="text-2xl">Recover Owner access</CardTitle><CardDescription>Use the short-lived token issued by Platform Root. Successful recovery replaces every old Owner factor and keeps Brand memberships unchanged.</CardDescription></CardHeader><CardContent className="space-y-5">{complete ? <Alert><KeyRound /><AlertTitle>{messages.owner.success.recovery_completed}</AlertTitle><AlertDescription>{messages.owner.success.old_security_factors_revoked} <Link className="font-medium underline" to="/owner/sign-in">Sign in with the replacement passkey</Link>.</AlertDescription></Alert> : <><div className="space-y-2"><Label htmlFor="owner-recovery-token">Recovery token</Label><Input id="owner-recovery-token" type="password" autoComplete="off" value={token} onChange={(event) => setToken(event.target.value)} /></div><div className="space-y-2"><Label htmlFor="owner-recovery-factor">Replacement factor label</Label><Input id="owner-recovery-factor" value={nickname} onChange={(event) => setNickname(event.target.value)} /></div>{message && <Alert variant="destructive"><AlertTitle>{messages.owner.errors.owner_recovery_failed_title}</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}<Button className="h-11 w-full" disabled={busy || !token || !nickname.trim()} onClick={() => void recover()}>{busy ? "Waiting for passkey…" : "Replace factor and recover"}</Button></>}</CardContent></Card></main>
}

export { OwnerRecoveryPage }
