import { Banknote, Building2, Clock3, GitPullRequest, KeyRound, LogOut, Network, Plus, RefreshCw, ShieldCheck, TrendingUp, UserPlus, UsersRound } from "lucide-react"
import { useId, useState } from "react"
import { useNavigate } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle, AlertDialogTrigger } from "@/components/ui/alert-dialog"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Textarea } from "@/components/ui/textarea"
import { NotificationCenter } from "@/features/notifications/notification-center"
import { useOwnerAuth } from "@/features/owner-admin/owner-auth-context"
import { commandOwnerAdministration, commandOwnerAdministrationWithStepUp, registerOwnerFactor, revokeOwnerFactor } from "@/features/owner-admin/owner-api"
import { asRecord } from "@/features/platform-admin/platform-api"
import { useOwnerAdministrationController } from "@/features/owner-admin/use-owner-administration-controller"

import type { ReactNode } from "react"
import type { Row } from "@/features/owner-admin/use-owner-administration-controller"

function rows(value: unknown) { return Array.isArray(value) ? value.map(asRecord) : [] }
function valueText(value: unknown) {
  if (value === null || value === undefined) return "—"
  if (typeof value === "string" || typeof value === "number") return String(value)
  if (typeof value === "boolean") return value ? "Yes" : "No"
  if (typeof value === "object") { const record = value as Row; return String(record.name ?? record.display_name ?? record.id ?? "Record") }
  return "—"
}

function dateText(value: unknown) {
  if (typeof value !== "string") return valueText(value)
  const parsed = Date.parse(value)
  return Number.isFinite(parsed)
    ? new Intl.DateTimeFormat(undefined, { dateStyle: "medium", timeStyle: "short" }).format(parsed)
    : value
}

function RecordList({ title, icon, items, render, empty = "No records." }: { title: string; icon: ReactNode; items: Row[]; render: (item: Row) => ReactNode; empty?: string }) {
  return <Card><CardHeader><CardTitle className="flex items-center gap-2">{icon}{title}</CardTitle></CardHeader><CardContent className="space-y-2">{items.length === 0 ? <p className="py-6 text-center text-sm text-muted-foreground">{empty}</p> : items.map((item, index) => <div key={typeof item.id === "string" ? item.id : index} className="rounded-lg border bg-background p-3">{render(item)}</div>)}</CardContent></Card>
}

function ReasonAction({ trigger, title, description, busy, destructive = false, onConfirm }: { trigger: string; title: string; description: string; busy: boolean; destructive?: boolean; onConfirm: (reason: string) => void }) {
  const [reason, setReason] = useState("")
  const inputId = useId()
  return <AlertDialog><AlertDialogTrigger asChild><Button size="xs" variant={destructive ? "destructive" : "outline"} disabled={busy}>{trigger}</Button></AlertDialogTrigger><AlertDialogContent><AlertDialogHeader><AlertDialogTitle>{title}</AlertDialogTitle><AlertDialogDescription>{description}</AlertDialogDescription></AlertDialogHeader><div className="space-y-2"><Label htmlFor={inputId}>Reason</Label><Textarea id={inputId} value={reason} onChange={(event) => setReason(event.target.value)} /></div><AlertDialogFooter><AlertDialogCancel>Cancel</AlertDialogCancel><AlertDialogAction disabled={!reason.trim()} onClick={() => onConfirm(reason)}>Confirm</AlertDialogAction></AlertDialogFooter></AlertDialogContent></AlertDialog>
}

function hasManagerRole(item: Row) {
  return rows(item.roles).some((role) => role.role_code === "branch_manager")
}

function StageBAccessAndBankConfiguration({
  brandId, branchId, setBranchId, branches, configurations, busy, run,
}: {
  brandId: string
  branchId: string
  setBranchId: (value: string) => void
  branches: Row[]
  configurations: Row[]
  busy: boolean
  run: (command: () => Promise<Row>, success: string) => Promise<void>
}) {
  const [ownerUsername, setOwnerUsername] = useState("")
  const [bankName, setBankName] = useState("")
  const [accountHolder, setAccountHolder] = useState("")
  const [accountNumber, setAccountNumber] = useState("")
  const [qrPayload, setQrPayload] = useState("")
  const selectedBranch = branches.find((item) => item.id === branchId)
  const organizationId = typeof selectedBranch?.organization_id === "string"
    ? selectedBranch.organization_id
    : ""

  return <section aria-labelledby="stage-b-access-heading" className="space-y-5">
    <div>
      <h2 id="stage-b-access-heading" className="text-xl font-semibold">Stage B access and bank controls</h2>
      <p className="mt-1 text-sm text-muted-foreground">Privileged changes require a fresh Owner passkey assertion. Account and QR values are encrypted; read views expose only masked identifiers and digests.</p>
    </div>
    <div className="grid gap-5 xl:grid-cols-2">
      <Card>
        <CardHeader><CardTitle className="flex items-center gap-2"><UserPlus className="size-4" />Activate my business access</CardTitle><CardDescription>This provisions the signed-in Brand Owner as a business User assigned to one Branch. It never creates another Owner identity.</CardDescription></CardHeader>
        <CardContent className="space-y-4">
          <div className="space-y-2"><Label htmlFor="owner-business-branch">Initial Branch</Label><select id="owner-business-branch" className="h-10 w-full rounded-md border bg-background px-3 text-sm" value={branchId} onChange={(event) => setBranchId(event.target.value)}>{branches.map((item) => <option key={String(item.id)} value={String(item.id)}>{valueText(item.name)}</option>)}</select></div>
          <div className="space-y-2"><Label htmlFor="owner-business-username">Business username</Label><Input id="owner-business-username" value={ownerUsername} onChange={(event) => setOwnerUsername(event.target.value)} autoComplete="off" /></div>
          <Button disabled={busy || !brandId || !organizationId || !branchId || !ownerUsername.trim()} onClick={() => void run(async () => {
            const input = {
              brand_id: brandId,
              organization_id: organizationId,
              branch_id: branchId,
              username: ownerUsername,
            }
            const result = await commandOwnerAdministrationWithStepUp(
              "owner-business-access-invitations",
              input,
              "platform.owner.business_access.invite",
              brandId,
              {
                resource_type: "owner_business_access_invitation",
                resource_reference: brandId,
                approval_decision: "invite",
                attributes: input,
              },
            )
            setOwnerUsername("")
            return result
          }, "Owner business-access invitation created. The delivery token is shown once below and sent through the configured delivery channel.")}><ShieldCheck />Verify & create access invitation</Button>
        </CardContent>
      </Card>
      <Card>
        <CardHeader><CardTitle className="flex items-center gap-2"><Banknote className="size-4" />Activate bank beneficiary configuration</CardTitle><CardDescription>A replacement creates a new immutable version and revokes the previous active version. Leave QR blank until an approved, scan-tested EMVCo payload is available.</CardDescription></CardHeader>
        <CardContent className="space-y-4">
          <div className="space-y-2"><Label htmlFor="bank-beneficiary-branch">Branch</Label><select id="bank-beneficiary-branch" className="h-10 w-full rounded-md border bg-background px-3 text-sm" value={branchId} onChange={(event) => setBranchId(event.target.value)}>{branches.map((item) => <option key={String(item.id)} value={String(item.id)}>{valueText(item.name)}</option>)}</select></div>
          <div className="grid gap-4 sm:grid-cols-2"><div className="space-y-2"><Label htmlFor="bank-name">Bank name</Label><Input id="bank-name" value={bankName} onChange={(event) => setBankName(event.target.value)} /></div><div className="space-y-2"><Label htmlFor="account-holder">Account holder</Label><Input id="account-holder" value={accountHolder} onChange={(event) => setAccountHolder(event.target.value)} /></div></div>
          <div className="space-y-2"><Label htmlFor="account-number">Account identifier</Label><Input id="account-number" value={accountNumber} onChange={(event) => setAccountNumber(event.target.value)} autoComplete="off" aria-describedby="account-number-description" /><p id="account-number-description" className="text-xs text-muted-foreground">Never paste passwords, online-banking credentials, API keys, or OTPs here.</p></div>
          <div className="space-y-2"><Label htmlFor="bank-qr-payload">Approved EMVCo QR payload (optional)</Label><Textarea id="bank-qr-payload" value={qrPayload} onChange={(event) => setQrPayload(event.target.value)} className="font-mono text-xs" aria-describedby="bank-qr-description" /><p id="bank-qr-description" className="text-xs text-muted-foreground">The server validates TLV structure and CRC. A physical scan-and-destination rehearsal remains required before launch.</p></div>
          <Button disabled={busy || !brandId || !organizationId || !branchId || !bankName.trim() || !accountHolder.trim() || !accountNumber.trim()} onClick={() => void run(async () => {
            const input = {
              brand_id: brandId,
              organization_id: organizationId,
              branch_id: branchId,
              bank_name: bankName,
              account_holder: accountHolder,
              account_number: accountNumber,
              qr_payload: qrPayload.trim() || null,
            }
            const result = await commandOwnerAdministrationWithStepUp(
              "bank-beneficiary-configurations",
              input,
              "platform.owner.bank_beneficiary.configure",
              branchId,
              {
                resource_type: "bank_beneficiary_configuration",
                resource_reference: branchId,
                approval_decision: "configure",
                attributes: input,
              },
            )
            setAccountNumber("")
            setQrPayload("")
            return result
          }, "Bank beneficiary configuration activated.")}><ShieldCheck />Verify & activate configuration</Button>
        </CardContent>
      </Card>
    </div>
    <RecordList title="Bank beneficiary configuration history" icon={<Banknote className="size-4" />} items={configurations} empty="No persisted beneficiary configuration. Bank transfer remains fail closed unless the legacy authorized environment source is supplied." render={(item) => <div className="flex flex-col gap-3 sm:flex-row sm:items-center"><div className="min-w-0 flex-1"><p className="font-medium">{valueText(item.bank_name)} · {valueText(item.masked_account_number)}</p><p className="break-all text-xs text-muted-foreground">Branch {valueText(item.branch_id)} · version {valueText(item.version)} · digest {valueText(item.configuration_digest)}</p></div><Badge variant={item.status === "active" ? "default" : "secondary"}>{valueText(item.status)}</Badge>{item.status === "active" && <ReasonAction trigger="Revoke" title="Revoke this bank beneficiary?" description="Bank transfer instructions will fail closed until a replacement is activated. Historical versions remain immutable." busy={busy} destructive onConfirm={(revokeReason) => {
      const itemId = String(item.id)
      const input = { brand_id: brandId, reason: revokeReason }
      const intent = {
        resource_type: "bank_beneficiary_configuration",
        resource_reference: itemId,
        approval_decision: "revoke",
        attributes: input,
      }
      void run(
        () => commandOwnerAdministrationWithStepUp(
          `bank-beneficiary-configurations/${itemId}`,
          input,
          "platform.owner.bank_beneficiary.revoke",
          itemId,
          intent,
          "DELETE",
        ),
        "Bank beneficiary configuration revoked.",
      )
    }} />}</div>} />
  </section>
}

function OwnerAdministrationPage() {
  const { commandReady, signOut } = useOwnerAuth()
  const navigate = useNavigate()
  const [name, setName] = useState("")
  const [secondary, setSecondary] = useState("")
  const [email, setEmail] = useState("")
  const [reason, setReason] = useState("")
  const [factorNickname, setFactorNickname] = useState("Backup Owner passkey")
  const [managerUserId, setManagerUserId] = useState("")
  const [delegationHours, setDelegationHours] = useState("720")
  const {
    dashboard, brandId, organizations, branches, workforce, proposals, support,
    bankBeneficiaryConfigurations,
    organizationId, setOrganizationId, branchId, setBranchId,
    busy, message, error, loadBrand, run, changeBrand,
  } = useOwnerAdministrationController(() => {
    setName(""); setSecondary(""); setEmail(""); setReason("")
  })

  const memberships = rows(dashboard.memberships)
  const owner = asRecord(dashboard.owner ?? {})
  const ownerMemberships = rows(dashboard.owner_memberships).filter((item) => item.brand_id === brandId)
  const credentials = rows(dashboard.credentials)
  const workforceUsers = rows(workforce.identities)
  const workforceInvites = rows(workforce.invitations)
  const workforceDelegations = rows(workforce.delegations)
  const managers = workforceUsers.filter((item) => item.status === "active" && hasManagerRole(item))
  const activeCredentialCount = credentials.filter((item) => !item.revoked_at).length
  const activeOwnerCount = ownerMemberships.filter((item) => item.status === "active").length
  const currentMembership = ownerMemberships.find((item) => item.owner_identity_id === owner.id && item.status === "active")
  const currentMembershipId = typeof currentMembership?.id === "string" ? currentMembership.id : ""

  function canDecideProposal(item: Row) {
    if (!["pending", "awaiting_root", "under_review"].includes(String(item.status))) return false
    if (!Array.isArray(item.eligible_membership_ids) || !item.eligible_membership_ids.includes(currentMembershipId)) return false
    return !rows(item.decisions).some((decision) => decision.decider_membership_id === currentMembershipId)
  }

  function canCancelProposal(item: Row) {
    if (item.action !== "depart") return false
    if (!["pending", "awaiting_root", "scheduled"].includes(String(item.status))) return false
    if (item.proposed_by_id !== owner.id) return false
    const decisions = rows(item.decisions)
    return !decisions.some((decision) => decision.decider_type === "platform_root" ||
      (decision.decider_type === "brand_owner" && decision.decider_membership_id !== currentMembershipId))
  }

  return <div className="min-h-svh bg-background"><header className="sticky top-0 z-20 border-b bg-background/95 backdrop-blur"><div className="mx-auto flex h-16 max-w-[1500px] items-center gap-3 px-4 sm:px-6"><span className="grid size-9 place-items-center rounded-lg bg-primary/10 text-primary"><UsersRound /></span><div><p className="font-semibold">Brand Administration</p><p className="text-xs text-muted-foreground">Equal Owner control plane</p></div><Button className="ml-auto" variant="outline" onClick={() => navigate("/owner/growth")}><TrendingUp />Growth & Branches</Button><Badge variant={commandReady ? "default" : "secondary"}>{commandReady ? "Commands ready" : "Sign in again for commands"}</Badge><Button variant="ghost" onClick={() => void signOut().then(() => navigate("/owner/sign-in"))}><LogOut />Sign out</Button></div></header>
    <main className="mx-auto max-w-[1500px] space-y-6 p-4 sm:p-6 lg:p-8"><div className="flex flex-col gap-4 sm:flex-row sm:items-end sm:justify-between"><div><p className="text-xs tracking-[0.16em] text-primary uppercase">Owner workspace</p><h1 className="mt-2 text-3xl font-semibold tracking-tight">Organizations, people, and governance</h1><p className="mt-2 max-w-3xl text-sm text-muted-foreground">Every active Owner has the same Brand-level permissions. Membership changes leave durable proposal and decision evidence.</p></div><Button variant="outline" onClick={() => void loadBrand()}><RefreshCw />Refresh</Button></div>
      {error && <Alert variant="destructive"><AlertTitle>Request failed</AlertTitle><AlertDescription>{error}</AlertDescription></Alert>}{message && <Alert><KeyRound /><AlertTitle>Command completed</AlertTitle><AlertDescription className="break-all">{message}</AlertDescription></Alert>}
      <NotificationCenter boundary="owner" />
      <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-5">{Object.entries(asRecord(dashboard.counts ?? {})).map(([key, value]) => <Card key={key}><CardContent><p className="text-xs text-muted-foreground uppercase">{key.replaceAll("_", " ")}</p><p className="numeric-data mt-2 text-3xl font-semibold">{valueText(value)}</p></CardContent></Card>)}</div>
      <Card><CardHeader><CardTitle>Brand scope</CardTitle><CardDescription>Commands and reads below are restricted by active membership.</CardDescription></CardHeader><CardContent><select className="h-10 w-full max-w-lg rounded-md border bg-background px-3 text-sm" value={brandId} onChange={(event) => changeBrand(event.target.value)}>{memberships.map((membership) => { const brand = asRecord(membership.brand); return <option key={String(brand.id)} value={String(brand.id)}>{valueText(brand.name)}</option> })}</select></CardContent></Card>
      <Card><CardHeader><CardTitle className="flex items-center gap-2"><ShieldCheck className="size-4" />Owner security factors</CardTitle><CardDescription>Adding or revoking a factor requires fresh WebAuthn verification. Revocation invalidates every Owner session.</CardDescription></CardHeader><CardContent className="space-y-4"><div className="flex flex-col gap-3 sm:flex-row sm:items-end"><div className="flex-1 space-y-2"><Label htmlFor="owner-factor-nickname">New factor label</Label><Input id="owner-factor-nickname" value={factorNickname} onChange={(event) => setFactorNickname(event.target.value)} /></div><Button disabled={busy || !factorNickname.trim()} onClick={() => void run(() => registerOwnerFactor(factorNickname), "Owner factor added.")}><Plus />Verify & add factor</Button></div><div className="grid gap-2 md:grid-cols-2">{credentials.map((credential) => <div key={String(credential.id)} className="flex items-center gap-3 rounded-lg border p-3"><div className="min-w-0 flex-1"><p className="font-medium">{valueText(credential.nickname)}</p><p className="text-xs text-muted-foreground">{valueText(credential.authenticator_attachment)} · backup eligible {valueText(credential.backup_eligible)}</p></div><Badge variant={credential.revoked_at ? "destructive" : "secondary"}>{credential.revoked_at ? "revoked" : "active"}</Badge>{!credential.revoked_at && <ReasonAction trigger="Revoke factor" title="Revoke Owner factor?" description={activeCredentialCount <= 1 ? "The server will refuse this action because at least one active factor must remain." : "This permanently revokes the factor and invalidates every Owner session."} busy={busy} destructive onConfirm={(factorReason) => void run(() => revokeOwnerFactor(String(credential.id), factorReason), "Owner factor revoked; sign in again with a remaining factor.")} />}</div>)}</div></CardContent></Card>
      <div className="grid gap-5 xl:grid-cols-3"><Card><CardHeader><CardTitle className="flex items-center gap-2"><Building2 className="size-4" />Create Organization</CardTitle></CardHeader><CardContent className="space-y-3"><div className="space-y-2"><Label htmlFor="organization-name">Name</Label><Input id="organization-name" value={name} onChange={(event) => setName(event.target.value)} /></div><Button disabled={busy || !brandId || !name} onClick={() => void run(() => commandOwnerAdministration("organizations", { brand_id: brandId, name }), "Organization created." )}><Plus />Create</Button></CardContent></Card>
        <Card><CardHeader><CardTitle className="flex items-center gap-2"><Network className="size-4" />Create Branch</CardTitle><CardDescription>Owner-created Branch starts suspended. Complete the Growth onboarding checklist before activation.</CardDescription></CardHeader><CardContent className="space-y-3"><select className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={organizationId} onChange={(event) => setOrganizationId(event.target.value)}>{organizations.map((item) => <option key={String(item.id)} value={String(item.id)}>{valueText(item.name)}</option>)}</select><Input placeholder="Branch name" value={name} onChange={(event) => setName(event.target.value)} /><Input placeholder="Asia/Ho_Chi_Minh" value={secondary} onChange={(event) => setSecondary(event.target.value)} /><Button disabled={busy || !organizationId || !name} onClick={() => void run(() => commandOwnerAdministration("branches", { brand_id: brandId, organization_id: organizationId, name, timezone_name: secondary || "Asia/Ho_Chi_Minh" }), "Branch created in suspended onboarding state." )}><Plus />Create suspended Branch</Button></CardContent></Card>
        <Card><CardHeader><CardTitle className="flex items-center gap-2"><UserPlus className="size-4" />Invite Manager or Staff</CardTitle></CardHeader><CardContent className="space-y-3"><select className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={branchId} onChange={(event) => setBranchId(event.target.value)}>{branches.map((item) => <option key={String(item.id)} value={String(item.id)}>{valueText(item.name)}</option>)}</select><Input placeholder="Username" value={name} onChange={(event) => setName(event.target.value)} /><Input type="email" placeholder="Email" value={email} onChange={(event) => setEmail(event.target.value)} /><select className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={secondary || "staff"} onChange={(event) => setSecondary(event.target.value)}><option value="staff">Staff</option><option value="branch_manager">Branch manager</option></select><Button disabled={busy || !branchId || !name || !email} onClick={() => { const branch = branches.find((item) => item.id === branchId); void run(() => commandOwnerAdministration("workforce-invitations", { brand_id: brandId, organization_id: branch?.organization_id, branch_id: branchId, username: name, email, role_code: secondary || "staff" }), "Workforce invitation created." ) }}><UserPlus />Invite</Button></CardContent></Card></div>
      <div className="grid gap-5 lg:grid-cols-2"><RecordList title="Organizations" icon={<Building2 className="size-4" />} items={organizations} render={(item) => <div className="flex items-center justify-between"><div><p className="font-medium">{valueText(item.name)}</p><p className="text-xs text-muted-foreground">{valueText(item.id)}</p></div><Badge variant="outline">{valueText(item.status)}</Badge></div>} /><RecordList title="Branches" icon={<Network className="size-4" />} items={branches} render={(item) => <div className="flex items-center justify-between"><div><p className="font-medium">{valueText(item.name)}</p><p className="text-xs text-muted-foreground">{valueText(item.timezone_name)}</p></div><Badge variant="outline">{valueText(item.status)}</Badge></div>} /></div>
      <RecordList title="Workforce accounts" icon={<UsersRound className="size-4" />} items={workforceUsers} render={(item) => <div className="flex flex-col gap-3 sm:flex-row sm:items-center"><div className="min-w-0 flex-1"><p className="font-medium">{valueText(item.username)}</p><p className="text-xs text-muted-foreground">{valueText(item.email)} · {valueText(item.organization_id)}</p></div><Badge>{valueText(item.status)}</Badge>{item.status === "active" && <div className="flex flex-wrap gap-2"><ReasonAction trigger="Recover account" title="Issue workforce recovery?" description="A fresh Owner passkey assertion is required. Issuance immediately revokes every active session and authenticator, then returns a one-time recovery token." busy={busy} onConfirm={(workforceReason) => { const userId = String(item.id); const input = { brand_id: brandId, user_id: userId, reason: workforceReason }; void run(() => commandOwnerAdministrationWithStepUp(`workforce/${userId}/recovery`, input, "platform.owner.workforce.recovery.issue", userId, { resource_type: "workforce_account_recovery", resource_reference: userId, approval_decision: "issue", attributes: input }), "Recovery issued. Open /workforce/recovery to redeem it." ) }} /><ReasonAction trigger="Suspend account" title="Suspend workforce access?" description="Every effective role, employee link, Branch assignment, and session will be terminated or revoked." busy={busy} onConfirm={(workforceReason) => void run(() => commandOwnerAdministration(`workforce/${String(item.id)}/status`, { brand_id: brandId, status: "suspended", reason: workforceReason }), "Workforce account suspended.")} /><ReasonAction trigger="Deactivate account" title="Deactivate workforce account?" description="This terminal workflow transition revokes all effective access and sessions." busy={busy} destructive onConfirm={(workforceReason) => void run(() => commandOwnerAdministration(`workforce/${String(item.id)}/status`, { brand_id: brandId, status: "deactivated", reason: workforceReason }), "Workforce account deactivated.")} /></div>}</div>} />
      <RecordList title="Workforce invitations" icon={<UserPlus className="size-4" />} items={workforceInvites} render={(item) => <div className="flex flex-col gap-3 sm:flex-row sm:items-center"><div className="min-w-0 flex-1"><p className="font-medium">{valueText(item.email)}</p><p className="text-xs text-muted-foreground">{valueText(item.role_code)} · expires {valueText(item.expires_at)}</p></div><Badge variant="secondary">{valueText(item.status)}</Badge>{item.status === "pending" && <ReasonAction trigger="Cancel invitation" title="Cancel workforce invitation?" description="The token becomes unusable while durable invitation history remains." busy={busy} destructive onConfirm={(cancelReason) => void run(() => commandOwnerAdministration(`workforce-invitations/${String(item.id)}`, { brand_id: brandId, reason: cancelReason }, "DELETE"), "Workforce invitation cancelled.")} />}</div>} />
      <StageBAccessAndBankConfiguration brandId={brandId} branchId={branchId} setBranchId={setBranchId} branches={branches} configurations={bankBeneficiaryConfigurations} busy={busy} run={run} />
      <Card><CardHeader><CardTitle>Delegate Staff invitations to a Branch Manager</CardTitle><CardDescription>The grant is bound to one active Manager and Branch. It never permits inviting another Manager.</CardDescription></CardHeader><CardContent className="grid gap-3 md:grid-cols-4"><div className="space-y-2"><Label htmlFor="delegation-manager">Manager</Label><select id="delegation-manager" className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={managerUserId} onChange={(event) => setManagerUserId(event.target.value)}><option value="">Select a Manager</option>{managers.map((item) => <option key={String(item.id)} value={String(item.id)}>{valueText(item.username)}</option>)}</select></div><div className="space-y-2"><Label htmlFor="delegation-branch">Branch</Label><select id="delegation-branch" className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={branchId} onChange={(event) => setBranchId(event.target.value)}>{branches.map((item) => <option key={String(item.id)} value={String(item.id)}>{valueText(item.name)}</option>)}</select></div><div className="space-y-2"><Label htmlFor="delegation-hours">Duration in hours</Label><Input id="delegation-hours" type="number" min="1" max="2160" value={delegationHours} onChange={(event) => setDelegationHours(event.target.value)} /></div><div className="flex items-end"><Button disabled={busy || !managerUserId || !branchId} onClick={() => { const branch = branches.find((item) => item.id === branchId); void run(() => commandOwnerAdministration("workforce-delegations", { brand_id: brandId, organization_id: branch?.organization_id, branch_id: branchId, manager_user_id: managerUserId, duration_hours: Number(delegationHours) }), "Manager delegation created; provide its ID to the Manager.") }}><Plus />Create delegation</Button></div></CardContent></Card>
      <RecordList title="Manager invitation delegations" icon={<ShieldCheck className="size-4" />} items={workforceDelegations} render={(item) => <div className="flex flex-col gap-3 sm:flex-row sm:items-center"><div className="min-w-0 flex-1"><p className="break-all font-mono text-xs">{valueText(item.id)}</p><p className="text-xs text-muted-foreground">Manager {valueText(item.manager_user_id)} · Branch {valueText(item.branch_id)} · expires {valueText(item.expires_at)}</p></div><Badge variant="secondary">{valueText(item.status)}</Badge>{item.status === "active" && <ReasonAction trigger="Revoke delegation" title="Revoke Manager delegation?" description="Delegated invitation authority ends immediately. Existing invitation history remains." busy={busy} destructive onConfirm={(delegationReason) => void run(() => commandOwnerAdministration(`workforce-delegations/${String(item.id)}`, { brand_id: brandId, reason: delegationReason }, "DELETE"), "Manager delegation revoked.")} />}</div>} />
      <Alert><ShieldCheck /><AlertTitle>Qualified-majority governance is active</AlertTitle><AlertDescription>`qualified-majority-v2` keeps every active Owner equal. Silence is an abstention, affected Owners cannot vote on themselves, and Platform Root is only an independent security/permanence countersign—not a Brand Owner or business tie-break.</AlertDescription></Alert>
      <Card><CardHeader><CardTitle className="flex items-center gap-2"><GitPullRequest className="size-4" />Propose an equal Owner</CardTitle><CardDescription>Additions require two-thirds of active Owners and a 48-hour notice. A sole Owner may appoint the second Owner.</CardDescription></CardHeader><CardContent className="grid gap-3 md:grid-cols-4"><div className="space-y-2"><Label htmlFor="new-owner-email">New Owner email</Label><Input id="new-owner-email" type="email" value={email} onChange={(event) => setEmail(event.target.value)} /></div><div className="space-y-2"><Label htmlFor="new-owner-name">Display name</Label><Input id="new-owner-name" value={name} onChange={(event) => setName(event.target.value)} /></div><div className="space-y-2"><Label htmlFor="new-owner-reason">Governance reason</Label><Textarea id="new-owner-reason" value={reason} onChange={(event) => setReason(event.target.value)} /></div><div className="flex items-end"><Button className="w-full" disabled={busy || !email || !name || !reason} onClick={() => void run(() => commandOwnerAdministration("governance-proposals", { brand_id: brandId, action_code: "add", target_email: email, target_display_name: name, reason }), "Owner proposal recorded." )}><GitPullRequest />Propose</Button></div></CardContent></Card>
      <RecordList title="Equal Owner memberships" icon={<UsersRound className="size-4" />} items={ownerMemberships} render={(item) => <div className="flex flex-col gap-3 sm:flex-row sm:items-center"><div className="min-w-0 flex-1"><p className="font-medium">{valueText(item.display_name)}</p><p className="text-xs text-muted-foreground">{valueText(item.email)}</p></div><Badge variant="secondary">{valueText(item.status)}</Badge>{item.status === "active" && item.owner_identity_id === owner.id && activeOwnerCount > 1 && <ReasonAction trigger="Request departure" title="Request voluntary departure?" description="Your signed request enters a 72-hour cooling-off period. You may cancel before execution, and no other Owner or Root can veto it." busy={busy} destructive onConfirm={(governanceReason) => void run(() => commandOwnerAdministration("governance-proposals", { brand_id: brandId, action_code: "depart", target_membership_id: item.id, reason: governanceReason }), "Departure request recorded.")} />}{item.status === "active" && item.owner_identity_id === owner.id && activeOwnerCount === 1 && <Badge variant="outline" title="Appoint and activate another equal Owner before requesting departure.">Final active Owner · departure unavailable</Badge>}{item.status === "active" && item.owner_identity_id !== owner.id && <div className="flex flex-wrap gap-2"><ReasonAction trigger="Routine suspension" title="Propose routine Owner suspension?" description="A majority of active non-target Owners is required, followed by a 24-hour notice. The target cannot vote." busy={busy} onConfirm={(governanceReason) => void run(() => commandOwnerAdministration("governance-proposals", { brand_id: brandId, action_code: "suspend", target_membership_id: item.id, reason: governanceReason }), "Routine suspension proposal recorded.")} /><ReasonAction trigger="Emergency suspension" title="Request emergency Owner suspension?" description="One non-target Owner may request containment, but Root must countersign before it takes effect. A non-target majority must ratify within 72 hours or the membership restores automatically." busy={busy} destructive onConfirm={(governanceReason) => void run(() => commandOwnerAdministration("governance-proposals", { brand_id: brandId, action_code: "emergency_suspend", target_membership_id: item.id, reason: governanceReason }), "Emergency suspension request recorded.")} /><ReasonAction trigger="Permanent removal" title="Propose permanent Owner removal?" description="Two-thirds of active non-target Owners, Root countersign, and a 72-hour notice are all required." busy={busy} destructive onConfirm={(governanceReason) => void run(() => commandOwnerAdministration("governance-proposals", { brand_id: brandId, action_code: "remove", target_membership_id: item.id, reason: governanceReason }), "Removal proposal recorded.")} /></div>}{item.status === "suspended" && item.owner_identity_id !== owner.id && <div className="flex flex-wrap gap-2"><ReasonAction trigger="Restore membership" title="Propose Owner restoration?" description="A majority of active non-target Owners is required. Root also countersigns when Root countersigned the suspension." busy={busy} onConfirm={(governanceReason) => void run(() => commandOwnerAdministration("governance-proposals", { brand_id: brandId, action_code: "restore", target_membership_id: item.id, reason: governanceReason }), "Restoration proposal recorded.")} /><ReasonAction trigger="Permanent removal" title="Propose permanent removal of this suspended Owner?" description="Two-thirds of active non-target Owners, Root countersign, and a 72-hour notice are required." busy={busy} destructive onConfirm={(governanceReason) => void run(() => commandOwnerAdministration("governance-proposals", { brand_id: brandId, action_code: "remove", target_membership_id: item.id, reason: governanceReason }), "Removal proposal recorded.")} /></div>}</div>} />
      <RecordList title="Owner governance proposals" icon={<GitPullRequest className="size-4" />} items={proposals} render={(item) => { const decisions = rows(item.decisions); const approvals = decisions.filter((decision) => decision.decider_type === "brand_owner" && decision.decision === "approve").length; const timing = item.status === "under_review" ? item.review_expires_at : item.execution_due_at ?? item.notice_ends_at ?? item.expires_at; return <div className="flex flex-col gap-3 lg:flex-row lg:items-center"><div className="min-w-0 flex-1"><div className="flex flex-wrap items-center gap-2"><p className="font-medium capitalize">{valueText(item.action).replaceAll("_", " ")} Owner membership</p><Badge variant="outline">{valueText(item.policy_version)}</Badge></div><p className="mt-1 text-xs text-muted-foreground">{valueText(item.reason)}</p><p className="mt-2 flex items-center gap-1 text-xs text-muted-foreground"><Clock3 className="size-3" />{approvals}/{valueText(item.approval_threshold)} Owner approvals · {item.root_countersign_required ? "Root countersign required" : "no Root vote"} · next deadline {dateText(timing)}</p></div><Badge variant="secondary">{valueText(item.status).replaceAll("_", " ")}</Badge>{canDecideProposal(item) && <div className="flex gap-2"><ReasonAction trigger="Approve" title="Approve this governance proposal?" description="This records your membership-bound affirmative vote. It cannot be edited or deleted." busy={busy} onConfirm={(decisionReason) => void run(() => commandOwnerAdministration(`governance-proposals/${String(item.id)}/decisions`, { brand_id: brandId, decision: "approve", reason: decisionReason }), "Decision recorded." )} /><ReasonAction trigger="Reject" title="Reject this governance proposal?" description="This records your membership-bound negative vote. Silence remains an abstention." busy={busy} destructive onConfirm={(decisionReason) => void run(() => commandOwnerAdministration(`governance-proposals/${String(item.id)}/decisions`, { brand_id: brandId, decision: "reject", reason: decisionReason }), "Decision recorded." )} /></div>}{canCancelProposal(item) && <ReasonAction trigger="Cancel proposal" title="Cancel your proposal?" description="Cancellation is allowed only before another Owner decision or Root countersign. All existing evidence remains." busy={busy} destructive onConfirm={(cancellationReason) => void run(() => commandOwnerAdministration(`governance-proposals/${String(item.id)}/cancellation`, { brand_id: brandId, reason: cancellationReason }), "Proposal cancelled." )} />}</div> }} />
      <RecordList title="Controlled support requests" icon={<KeyRound className="size-4" />} items={support} render={(item) => <div className="flex flex-col gap-3 sm:flex-row sm:items-center"><div className="flex-1"><p className="font-medium">{valueText(item.business_justification)}</p><p className="text-xs text-muted-foreground">Expires {valueText(item.expires_at)} · read-only {valueText(item.read_only)}</p></div><Badge variant="secondary">{valueText(item.status)}</Badge>{item.status === "requested" && <Button size="xs" disabled={busy} onClick={() => void run(() => commandOwnerAdministration(`support-access/${String(item.id)}/approval`, { brand_id: brandId }), "Support request approved. Root must activate it." )}>Approve</Button>}</div>} />
    </main>
  </div>
}

export { OwnerAdministrationPage }
