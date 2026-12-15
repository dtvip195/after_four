import { UserPlus } from "lucide-react"
import { useState } from "react"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { asRecord } from "@/lib/representation"
import { apiRequest } from "@/lib/api-client"

function ManagerWorkforceInvitationPage() {
  const [delegationId, setDelegationId] = useState("")
  const [username, setUsername] = useState("")
  const [email, setEmail] = useState("")
  const [message, setMessage] = useState<string | null>(null)
  const [token, setToken] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  async function invite() {
    setBusy(true); setMessage(null); setToken(null)
    try {
      const envelope = asRecord(await apiRequest("/api/v1/manager/workforce-invitations", {
        method: "POST", csrf: true, body: { delegation_id: delegationId, username, email },
      }))
      const result = asRecord(envelope.data)
      setToken(typeof result.delivery_token === "string" ? result.delivery_token : null)
      setMessage(messages.workforce.success.invitation_created)
      setUsername(""); setEmail("")
    } catch (value: unknown) {
      setMessage(value instanceof Error ? value.message : messages.workforce.errors.workforce_invitation_creation_failed)
    } finally { setBusy(false) }
  }

  return <main className="mx-auto min-h-svh max-w-3xl space-y-6 p-4 sm:p-8"><div><p className="text-xs tracking-[0.16em] text-primary uppercase">Manager delegation</p><h1 className="mt-2 text-3xl font-semibold tracking-tight">Invite Staff</h1><p className="mt-2 text-sm text-muted-foreground">A Brand Owner must first issue an active delegation bound to you and one Branch. Managers cannot invite other Managers.</p></div>{message && <Alert variant={token ? "default" : "destructive"}><AlertTitle>{token ? messages.workforce.success.invitation_created_title : messages.common.errors.request_failed_title}</AlertTitle><AlertDescription className="break-all">{message}{token && <> Delivery token (shown once): {token}</>}</AlertDescription></Alert>}<Card><CardHeader><CardTitle className="flex items-center gap-2"><UserPlus className="size-4" />Delegated Staff invitation</CardTitle><CardDescription>Enter the delegation identifier supplied by an Owner. The server revalidates your live Manager role and exact scope.</CardDescription></CardHeader><CardContent className="space-y-4"><div className="space-y-2"><Label htmlFor="manager-delegation-id">Delegation ID</Label><Input id="manager-delegation-id" value={delegationId} onChange={(event) => setDelegationId(event.target.value)} /></div><div className="space-y-2"><Label htmlFor="manager-staff-username">Staff username</Label><Input id="manager-staff-username" value={username} onChange={(event) => setUsername(event.target.value)} /></div><div className="space-y-2"><Label htmlFor="manager-staff-email">Staff email</Label><Input id="manager-staff-email" type="email" value={email} onChange={(event) => setEmail(event.target.value)} /></div><Button disabled={busy || !delegationId.trim() || !username.trim() || !email.trim()} onClick={() => void invite()}>{busy ? "Creating invitation…" : "Invite Staff"}</Button></CardContent></Card></main>
}

export { ManagerWorkforceInvitationPage }
