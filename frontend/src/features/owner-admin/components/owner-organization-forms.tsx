import { Building2, Network, Plus, UserPlus } from "lucide-react"
import { useState } from "react"

import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"

import type { CommandRunner, OwnerAdministrationActions, Row } from "@/features/owner-admin/use-owner-administration-controller"

type OwnerOrganizationFormsProps = {
  brandId: string
  organizations: Row[]
  branches: Row[]
  busy: boolean
  run: CommandRunner
  actions: Pick<OwnerAdministrationActions, "createOrganization" | "createBranch" | "inviteWorkforce">
}

function valueText(value: unknown) {
  return typeof value === "string" || typeof value === "number" ? String(value) : "—"
}

function selectedId(rows: Row[], requestedId: string) {
  if (rows.some((row) => row.id === requestedId)) return requestedId
  return typeof rows[0]?.id === "string" ? rows[0].id : ""
}

function OrganizationCreationCard({ brandId, busy, run, actions }: Pick<OwnerOrganizationFormsProps, "brandId" | "busy" | "run" | "actions">) {
  const [name, setName] = useState("")

  async function submit() {
    await run(
      () => actions.createOrganization({ brandId, name: name.trim() }),
      "Organization created.",
      () => setName(""),
    )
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

function BranchCreationCard({ brandId, organizations, busy, run, actions }: Pick<OwnerOrganizationFormsProps, "brandId" | "organizations" | "busy" | "run" | "actions">) {
  const [requestedOrganizationId, setRequestedOrganizationId] = useState("")
  const [name, setName] = useState("")
  const [timezoneName, setTimezoneName] = useState("Asia/Ho_Chi_Minh")
  const organizationId = selectedId(organizations, requestedOrganizationId)

  async function submit() {
    await run(
      () => actions.createBranch({
        brandId,
        organizationId,
        name: name.trim(),
        timezoneName: timezoneName.trim(),
      }),
      "Branch created in suspended onboarding state.",
      () => {
        setName("")
        setTimezoneName("Asia/Ho_Chi_Minh")
      },
    )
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

function WorkforceInvitationCard({ brandId, branches, busy, run, actions }: Pick<OwnerOrganizationFormsProps, "brandId" | "branches" | "busy" | "run" | "actions">) {
  const [requestedBranchId, setRequestedBranchId] = useState("")
  const [username, setUsername] = useState("")
  const [email, setEmail] = useState("")
  const [roleCode, setRoleCode] = useState("staff")
  const branchId = selectedId(branches, requestedBranchId)
  const branch = branches.find((item) => item.id === branchId)
  const organizationId = typeof branch?.organization_id === "string" ? branch.organization_id : ""
  const staffRequiresActiveBranch = roleCode === "staff" && Boolean(branchId) && branch?.status !== "active"

  async function submit() {
    await run(
      () => actions.inviteWorkforce({
        brandId,
        organizationId,
        branchId,
        username: username.trim(),
        email: email.trim(),
        roleCode,
      }),
      "Workforce invitation created.",
      () => {
        setUsername("")
        setEmail("")
        setRoleCode("staff")
      },
    )
  }

  return <Card>
    <CardHeader><CardTitle className="flex items-center gap-2"><UserPlus className="size-4" />Invite Manager or Staff</CardTitle><CardDescription>A Branch Manager may be invited during authorized onboarding. Staff invitations require an active Branch.</CardDescription></CardHeader>
    <CardContent>
      <form className="space-y-3" onSubmit={(event) => { event.preventDefault(); void submit() }}>
        <div className="space-y-2"><Label htmlFor="workforce-branch">Branch</Label><select id="workforce-branch" className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={branchId} onChange={(event) => setRequestedBranchId(event.target.value)}>{branches.map((item) => <option key={String(item.id)} value={String(item.id)}>{valueText(item.name)}</option>)}</select></div>
        <div className="space-y-2"><Label htmlFor="workforce-username">Username</Label><Input id="workforce-username" value={username} onChange={(event) => setUsername(event.target.value)} /></div>
        <div className="space-y-2"><Label htmlFor="workforce-email">Email</Label><Input id="workforce-email" type="email" value={email} onChange={(event) => setEmail(event.target.value)} /></div>
        <div className="space-y-2"><Label htmlFor="workforce-role">Role</Label><select id="workforce-role" className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={roleCode} onChange={(event) => setRoleCode(event.target.value)}><option value="staff">Staff</option><option value="branch_manager">Branch manager</option></select></div>
        {staffRequiresActiveBranch && <p className="text-sm text-muted-foreground" role="status">Staff invitations require an active Branch. Invite a Branch Manager to complete onboarding, or activate this Branch first.</p>}
        <Button disabled={busy || !brandId || !branchId || !organizationId || !username.trim() || !email.trim() || staffRequiresActiveBranch}><UserPlus />Invite</Button>
      </form>
    </CardContent>
  </Card>
}

function OwnerOrganizationForms(props: OwnerOrganizationFormsProps) {
  return <div className="grid gap-5 xl:grid-cols-3">
    <OrganizationCreationCard brandId={props.brandId} busy={props.busy} run={props.run} actions={props.actions} />
    <BranchCreationCard brandId={props.brandId} organizations={props.organizations} busy={props.busy} run={props.run} actions={props.actions} />
    <WorkforceInvitationCard brandId={props.brandId} branches={props.branches} busy={props.busy} run={props.run} actions={props.actions} />
  </div>
}

export { OwnerOrganizationForms }
