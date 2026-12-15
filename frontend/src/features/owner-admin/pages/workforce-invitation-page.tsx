import { UserRoundCheck } from "lucide-react"
import { useState } from "react"
import { messages } from "@after-four/contracts"
import { Link } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { acceptWorkforceInvitation } from "@/features/owner-admin/owner-api"
import { useSecretFragment } from "@/lib/secret-fragment"

function WorkforceInvitationPage() {
  const [token, setToken] = useSecretFragment()
  const [password, setPassword] = useState("")
  const [confirmation, setConfirmation] = useState("")
  const [message, setMessage] = useState<string | null>(null)
  const [complete, setComplete] = useState(false)
  const [busy, setBusy] = useState(false)
  async function accept() { setBusy(true); setMessage(null); try { await acceptWorkforceInvitation(token, password, confirmation); setComplete(true) } catch (value: unknown) { setMessage(value instanceof Error ? value.message : messages.workforce.errors.workforce_invitation_acceptance_failed) } finally { setBusy(false) } }
  return <main className="grid min-h-svh place-items-center bg-background p-6"><Card className="w-full max-w-lg"><CardHeader><div className="mb-3 grid size-11 place-items-center rounded-xl bg-primary/10 text-primary"><UserRoundCheck /></div><CardTitle className="text-2xl">Accept workforce access</CardTitle><CardDescription>This creates an organization-scoped Manager or Staff account and Branch assignment.</CardDescription></CardHeader><CardContent className="space-y-4">{complete ? <Alert><AlertTitle>{messages.workforce.success.account_activated}</AlertTitle><AlertDescription><Link className="font-medium underline" to="/sign-in">Continue to workforce sign-in</Link>.</AlertDescription></Alert> : <><div className="space-y-2"><Label htmlFor="workforce-token">Invitation token</Label><Input id="workforce-token" type="password" value={token} onChange={(event) => setToken(event.target.value)} /></div><div className="space-y-2"><Label htmlFor="workforce-password">Password</Label><Input id="workforce-password" type="password" autoComplete="new-password" value={password} onChange={(event) => setPassword(event.target.value)} /></div><div className="space-y-2"><Label htmlFor="workforce-confirmation">Confirm password</Label><Input id="workforce-confirmation" type="password" autoComplete="new-password" value={confirmation} onChange={(event) => setConfirmation(event.target.value)} /></div>{message && <Alert variant="destructive"><AlertDescription>{message}</AlertDescription></Alert>}<Button className="h-11 w-full" disabled={busy || !token || password.length < 12 || password !== confirmation} onClick={() => void accept()}>{busy ? "Activating…" : "Activate account"}</Button></>}</CardContent></Card></main>
}

export { WorkforceInvitationPage }
