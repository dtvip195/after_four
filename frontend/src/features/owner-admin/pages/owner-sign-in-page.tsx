import { Fingerprint, UsersRound } from "lucide-react"
import { useState } from "react"
import { Navigate, useNavigate } from "react-router"

import { Alert, AlertDescription } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { useOwnerAuth } from "@/features/owner-admin/owner-auth-context"

function OwnerSignInPage() {
  const { session, signIn } = useOwnerAuth()
  const navigate = useNavigate()
  const [email, setEmail] = useState("")
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  if (session) return <Navigate to="/owner/administration" replace />
  async function submit() { setBusy(true); setError(null); try { await signIn(email); navigate("/owner/administration", { replace: true }) } catch (value: unknown) { setError(value instanceof Error ? value.message : "Sign-in failed.") } finally { setBusy(false) } }
  return <main className="grid min-h-svh place-items-center bg-background p-6"><Card className="w-full max-w-md"><CardHeader><div className="mb-3 grid size-11 place-items-center rounded-xl bg-primary/10 text-primary"><UsersRound /></div><CardTitle className="text-2xl">Brand Owner</CardTitle><CardDescription>Equal-owner administration uses its own passkey identity, separate from workforce accounts.</CardDescription></CardHeader><CardContent><form className="space-y-5" onSubmit={(event) => { event.preventDefault(); void submit() }}>{error && <Alert variant="destructive"><AlertDescription>{error}</AlertDescription></Alert>}<div className="space-y-2"><Label htmlFor="owner-email">Email</Label><Input id="owner-email" type="email" autoComplete="username webauthn" value={email} onChange={(event) => setEmail(event.target.value)} /></div><Button className="h-11 w-full" disabled={busy || !email.trim()}><Fingerprint />{busy ? "Waiting for passkey…" : "Continue with passkey"}</Button></form></CardContent></Card></main>
}

export { OwnerSignInPage }
