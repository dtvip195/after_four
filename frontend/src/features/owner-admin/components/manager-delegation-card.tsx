import { Plus } from "lucide-react"
import { useState } from "react"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"

import type { CommandRunner, OwnerAdministrationActions, Row } from "@/features/owner-admin/use-owner-administration-controller"

type ManagerDelegationCardProps = {
  brandId: string
  branches: Row[]
  managers: Row[]
  busy: boolean
  run: CommandRunner
  actions: Pick<OwnerAdministrationActions, "createWorkforceDelegation">
}

function text(value: unknown) {
  return typeof value === "string" || typeof value === "number" ? String(value) : "—"
}

function ManagerDelegationCard({ brandId, branches, managers, busy, run, actions }: ManagerDelegationCardProps) {
  const [managerUserId, setManagerUserId] = useState("")
  const [requestedBranchId, setRequestedBranchId] = useState("")
  const [durationHours, setDurationHours] = useState("720")
  const branchId = branches.some((branch) => branch.id === requestedBranchId)
    ? requestedBranchId
    : typeof branches[0]?.id === "string" ? branches[0].id : ""
  const branch = branches.find((item) => item.id === branchId)
  const organizationId = typeof branch?.organization_id === "string" ? branch.organization_id : ""

  async function submit() {
    await run(
      () => actions.createWorkforceDelegation({
        brandId,
        organizationId,
        branchId,
        managerUserId,
        durationHours: Number(durationHours),
      }),
      "Manager delegation created; provide its ID to the Manager.",
      () => {
        setManagerUserId("")
        setDurationHours("720")
      },
    )
  }

  return <Card>
    <CardHeader><CardTitle>Delegate Staff invitations to a Branch Manager</CardTitle><CardDescription>The grant is bound to one active Manager and Branch. It never permits inviting another Manager.</CardDescription></CardHeader>
    <CardContent>
      <form className="grid gap-3 md:grid-cols-4" onSubmit={(event) => { event.preventDefault(); void submit() }}>
        <div className="space-y-2"><Label htmlFor="delegation-manager">Manager</Label><select id="delegation-manager" className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={managerUserId} onChange={(event) => setManagerUserId(event.target.value)}><option value="">Select a Manager</option>{managers.map((item) => <option key={String(item.id)} value={String(item.id)}>{text(item.username)}</option>)}</select></div>
        <div className="space-y-2"><Label htmlFor="delegation-branch">Branch</Label><select id="delegation-branch" className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={branchId} onChange={(event) => setRequestedBranchId(event.target.value)}>{branches.map((item) => <option key={String(item.id)} value={String(item.id)}>{text(item.name)}</option>)}</select></div>
        <div className="space-y-2"><Label htmlFor="delegation-hours">Duration in hours</Label><Input id="delegation-hours" type="number" min="1" max="2160" value={durationHours} onChange={(event) => setDurationHours(event.target.value)} /></div>
        <div className="flex items-end"><Button disabled={busy || !brandId || !managerUserId || !branchId || !organizationId || !Number.isInteger(Number(durationHours))}><Plus />Create delegation</Button></div>
      </form>
    </CardContent>
  </Card>
}

export { ManagerDelegationCard }
