import { KeyRound } from "lucide-react"
import { useState } from "react"
import { messages } from "@after-four/contracts"
import { Link } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { acceptOwnerInvitation } from "@/features/owner-admin/owner-api"
import { useSecretFragment } from "@/lib/secret-fragment"

function OwnerInvitationPage() {
  const [token, setToken] = useSecretFragment()
  const [nickname, setNickname] = useState("My passkey")
  const [complete, setComplete] = useState(false)
  const [message, setMessage] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  async function accept() { setBusy(true); setMessage(null); try { await acceptOwnerInvitation(token, nickname); setComplete(true) } catch (value: unknown) { setMessage(value instanceof Error ? value.message : messages.owner.errors.owner_invitation_acceptance_failed) } finally { setBusy(false) } }
  return <main className="grid min-h-svh place-items-center bg-background p-6"><Card className="w-full max-w-lg"><CardHeader><div className="mb-3 grid size-11 place-items-center rounded-xl bg-primary/10 text-primary"><KeyRound /></div><CardTitle className="text-2xl">Accept equal-Owner appointment</CardTitle><CardDescription>This creates a Platform Owner identity. It does not create a workforce User.</CardDescription></CardHeader><CardContent className="space-y-5">{complete ? <Alert><AlertTitle>{messages.owner.success.passkey_enrolled}</AlertTitle><AlertDescription>{messages.owner.success.appointment_activated} <Link className="font-medium underline" to="/owner/sign-in">Sign in to Brand Administration</Link>.</AlertDescription></Alert> : <><div className="space-y-2"><Label htmlFor="invitation-token">Invitation token</Label><Input id="invitation-token" type="password" value={token} onChange={(event) => setToken(event.target.value)} /></div><div className="space-y-2"><Label htmlFor="owner-passkey-name">Passkey label</Label><Input id="owner-passkey-name" value={nickname} onChange={(event) => setNickname(event.target.value)} /></div>{message && <Alert variant="destructive"><AlertDescription>{message}</AlertDescription></Alert>}<Button className="h-11 w-full" disabled={busy || !token || !nickname} onClick={() => void accept()}>{busy ? "Waiting for passkey…" : "Enroll passkey and accept"}</Button></>}</CardContent></Card></main>
}

export { OwnerInvitationPage }
