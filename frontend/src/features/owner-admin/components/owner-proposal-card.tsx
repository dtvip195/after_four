import { GitPullRequest } from "lucide-react"
import { useState } from "react"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Textarea } from "@/components/ui/textarea"
import { commandOwnerAdministration } from "@/features/owner-admin/owner-api"

import type { Row } from "@/features/owner-admin/use-owner-administration-controller"

type OwnerProposalCardProps = {
  brandId: string
  busy: boolean
  run: (command: () => Promise<Row>, success: string) => Promise<void>
}

function OwnerProposalCard({ brandId, busy, run }: OwnerProposalCardProps) {
  const [email, setEmail] = useState("")
  const [displayName, setDisplayName] = useState("")
  const [reason, setReason] = useState("")

  async function submit() {
    await run(async () => {
      const result = await commandOwnerAdministration("governance-proposals", {
        brand_id: brandId,
        action_code: "add",
        target_email: email.trim(),
        target_display_name: displayName.trim(),
        reason: reason.trim(),
      })
      setEmail("")
      setDisplayName("")
      setReason("")
      return result
    }, "Owner proposal recorded.")
  }

  return <Card>
    <CardHeader><CardTitle className="flex items-center gap-2"><GitPullRequest className="size-4" />Propose an equal Owner</CardTitle><CardDescription>Additions require two-thirds of active Owners and a 48-hour notice. A sole Owner may appoint the second Owner.</CardDescription></CardHeader>
    <CardContent>
      <form className="grid gap-3 md:grid-cols-4" onSubmit={(event) => { event.preventDefault(); void submit() }}>
        <div className="space-y-2"><Label htmlFor="new-owner-email">New Owner email</Label><Input id="new-owner-email" type="email" value={email} onChange={(event) => setEmail(event.target.value)} /></div>
        <div className="space-y-2"><Label htmlFor="new-owner-name">Display name</Label><Input id="new-owner-name" value={displayName} onChange={(event) => setDisplayName(event.target.value)} /></div>
        <div className="space-y-2"><Label htmlFor="new-owner-reason">Governance reason</Label><Textarea id="new-owner-reason" value={reason} onChange={(event) => setReason(event.target.value)} /></div>
        <div className="flex items-end"><Button className="w-full" disabled={busy || !brandId || !email.trim() || !displayName.trim() || !reason.trim()}><GitPullRequest />Propose</Button></div>
      </form>
    </CardContent>
  </Card>
}

export { OwnerProposalCard }
