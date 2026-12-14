import { Building2, Network, Plus, UserPlus } from "lucide-react"
import { useState } from "react"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { commandOwnerAdministration } from "@/features/owner-admin/owner-api"

import type { Row } from "@/features/owner-admin/use-owner-administration-controller"

type CommandRunner = (command: () => Promise<Row>, success: string) => Promise<void>

type OwnerOrganizationFormsProps = {
  brandId: string
  organizations: Row[]
  branches: Row[]
  busy: boolean
  run: CommandRunner
}

function valueText(value: unknown) {
  return typeof value === "string" || typeof value === "number" ? String(value) : "—"
}

function selectedId(rows: Row[], requestedId: string) {
  if (rows.some((row) => row.id === requestedId)) return requestedId
  return typeof rows[0]?.id === "string" ? rows[0].id : ""
}

function OrganizationCreationCard({ brandId, busy, run }: Pick<OwnerOrganizationFormsProps, "brandId" | "busy" | "run">) {
  const [name, setName] = useState("")

  async function submit() {
    await run(async () => {
      const result = await commandOwnerAdministration("organizations", { brand_id: brandId, name: name.trim() })
      setName("")
      return result
    }, "Organization created.")
  }

  return <Card>
    <CardHeader><CardTitle className="flex items-center gap-2"><Building2 className="size-4" />Create Organization</CardTitle></CardHeader>
    <CardContent>
      <form className="space-y-3" onSubmit={(event) => { event.preventDefault(); void submit() }}>
        <div className="space-y-2"><Label htmlFor="organization-name">Organization name</Label><Input id="organization-name" value={name} onChange={(event) => setName(event.target.value)} /></div>
        <Button disabled={busy || !brandId || !name.trim()}><Plus />Create</Button>
      </form>
    </CardContent>
  </Card>
}

function BranchCreationCard({ brandId, organizations, busy, run }: Pick<OwnerOrganizationFormsProps, "brandId" | "organizations" | "busy" | "run">) {
  const [requestedOrganizationId, setRequestedOrganizationId] = useState("")
  const [name, setName] = useState("")
  const [timezoneName, setTimezoneName] = useState("Asia/Ho_Chi_Minh")
  const organizationId = selectedId(organizations, requestedOrganizationId)

  async function submit() {
    await run(async () => {
      const result = await commandOwnerAdministration("branches", {
        brand_id: brandId,
        organization_id: organizationId,
        name: name.trim(),
        timezone_name: timezoneName.trim(),
      })
      setName("")
      setTimezoneName("Asia/Ho_Chi_Minh")
      return result
    }, "Branch created in suspended onboarding state.")
  }

  return <Card>
    <CardHeader><CardTitle className="flex items-center gap-2"><Network className="size-4" />Create Branch</CardTitle><CardDescription>Owner-created Branch starts suspended. Complete the Growth onboarding checklist before activation.</CardDescription></CardHeader>
    <CardContent>
      <form className="space-y-3" onSubmit={(event) => { event.preventDefault(); void submit() }}>
        <div className="space-y-2"><Label htmlFor="branch-organization">Organization</Label><select id="branch-organization" className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={organizationId} onChange={(event) => setRequestedOrganizationId(event.target.value)}>{organizations.map((item) => <option key={String(item.id)} value={String(item.id)}>{valueText(item.name)}</option>)}</select></div>
        <div className="space-y-2"><Label htmlFor="branch-name">Branch name</Label><Input id="branch-name" value={name} onChange={(event) => setName(event.target.value)} /></div>
        <div className="space-y-2"><Label htmlFor="branch-timezone">IANA timezone</Label><Input id="branch-timezone" value={timezoneName} onChange={(event) => setTimezoneName(event.target.value)} /></div>
        <Button disabled={busy || !brandId || !organizationId || !name.trim() || !timezoneName.trim()}><Plus />Create suspended Branch</Button>
      </form>
    </CardContent>
  </Card>
}

function WorkforceInvitationCard({ brandId, branches, busy, run }: Pick<OwnerOrganizationFormsProps, "brandId" | "branches" | "busy" | "run">) {
  const [requestedBranchId, setRequestedBranchId] = useState("")
  const [username, setUsername] = useState("")
  const [email, setEmail] = useState("")
  const [roleCode, setRoleCode] = useState("staff")
  const branchId = selectedId(branches, requestedBranchId)
  const branch = branches.find((item) => item.id === branchId)

  async function submit() {
    await run(async () => {
      const result = await commandOwnerAdministration("workforce-invitations", {
        brand_id: brandId,
        organization_id: branch?.organization_id,
        branch_id: branchId,
        username: username.trim(),
        email: email.trim(),
        role_code: roleCode,
      })
      setUsername("")
      setEmail("")
      setRoleCode("staff")
      return result
    }, "Workforce invitation created.")
  }

  return <Card>
    <CardHeader><CardTitle className="flex items-center gap-2"><UserPlus className="size-4" />Invite Manager or Staff</CardTitle></CardHeader>
    <CardContent>
      <form className="space-y-3" onSubmit={(event) => { event.preventDefault(); void submit() }}>
        <div className="space-y-2"><Label htmlFor="workforce-branch">Branch</Label><select id="workforce-branch" className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={branchId} onChange={(event) => setRequestedBranchId(event.target.value)}>{branches.map((item) => <option key={String(item.id)} value={String(item.id)}>{valueText(item.name)}</option>)}</select></div>
        <div className="space-y-2"><Label htmlFor="workforce-username">Username</Label><Input id="workforce-username" value={username} onChange={(event) => setUsername(event.target.value)} /></div>
        <div className="space-y-2"><Label htmlFor="workforce-email">Email</Label><Input id="workforce-email" type="email" value={email} onChange={(event) => setEmail(event.target.value)} /></div>
        <div className="space-y-2"><Label htmlFor="workforce-role">Role</Label><select id="workforce-role" className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={roleCode} onChange={(event) => setRoleCode(event.target.value)}><option value="staff">Staff</option><option value="branch_manager">Branch manager</option></select></div>
        <Button disabled={busy || !brandId || !branchId || !username.trim() || !email.trim()}><UserPlus />Invite</Button>
      </form>
    </CardContent>
  </Card>
}

function OwnerOrganizationForms(props: OwnerOrganizationFormsProps) {
  return <div className="grid gap-5 xl:grid-cols-3">
    <OrganizationCreationCard brandId={props.brandId} busy={props.busy} run={props.run} />
    <BranchCreationCard brandId={props.brandId} organizations={props.organizations} busy={props.busy} run={props.run} />
    <WorkforceInvitationCard brandId={props.brandId} branches={props.branches} busy={props.busy} run={props.run} />
  </div>
}

export { OwnerOrganizationForms }
