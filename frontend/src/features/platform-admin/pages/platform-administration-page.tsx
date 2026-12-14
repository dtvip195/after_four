import { AlertTriangle, ArrowUpRight, CheckCircle2, Copy, KeyRound, LoaderCircle, Plus, RefreshCw, ShieldAlert } from "lucide-react"
import { useEffect, useState } from "react"
import { Navigate, useParams } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle, AlertDialogTrigger } from "@/components/ui/alert-dialog"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Textarea } from "@/components/ui/textarea"
import { createNotificationClient } from "@/features/notifications/notification-api"
import { NotificationCenter } from "@/features/notifications/notification-center"
import { asRecord, commandAdministration, platformRequest, registerRootFactor, revokeRootFactor, rotateRootRecoveryMaterials } from "@/features/platform-admin/platform-api"
import { platformNavigation } from "@/features/platform-admin/platform-navigation"
import { usePlatformAdministrationData } from "@/features/platform-admin/use-platform-administration-data"

import type { FormEvent, ReactNode } from "react"
import type { PlatformSection } from "@/features/platform-admin/platform-navigation"

type Row = Record<string, unknown>
const platformNotificationClient = createNotificationClient("/api/v1/platform/notifications", platformRequest)
type RecoveryMaterial = { custodianLabel: string; recoveryCode: string }
type ReissuedInvitationToken = { token: string; email: string; brandName: string; expiresAt: string }

function parseRecoveryMaterials(value: unknown): RecoveryMaterial[] {
  if (!Array.isArray(value)) return []
  return value.flatMap((entry) => {
    if (typeof entry !== "object" || entry === null || Array.isArray(entry)) return []
    const item = entry as Row
    return typeof item.custodian_label === "string" && typeof item.recovery_code === "string"
      ? [{ custodianLabel: item.custodian_label, recoveryCode: item.recovery_code }]
      : []
  })
}

const sectionCopy: Record<PlatformSection, { eyebrow: string; title: string; description: string }> = {
  overview: { eyebrow: "Control plane", title: "Platform overview", description: "Directory health, privileged sessions, invitations, and recent administrative evidence." },
  brands: { eyebrow: "Directory", title: "Brand management", description: "Create and govern top-level Brand tenants without entering their business data." },
  owners: { eyebrow: "Governance", title: "Equal Owners", description: "Initial appointment, historical memberships, proposals, decisions, and Root countersigns." },
  organizations: { eyebrow: "Structure", title: "Organizations & Branches", description: "Canonical Brand → Organization → Branch directory and operating status." },
  accounts: { eyebrow: "Identity", title: "Account directory", description: "Separated Owner identities and organization-scoped workforce accounts." },
  security: { eyebrow: "Security", title: "Security center", description: "Root factors, live sessions, expiry, and revocation controls." },
  notifications: { eyebrow: "Detection", title: "Root notifications", description: "Security and administrative events routed only to the Platform Root identity." },
  audit: { eyebrow: "Evidence", title: "Global audit log", description: "Append-only administrative evidence with actor, target, outcome, and policy version." },
  support: { eyebrow: "Controlled access", title: "Support access", description: "Owner-approved, time-bounded, read-only support requests. No standing business-data access." },
  settings: { eyebrow: "Policy", title: "Platform settings", description: "Effective governance and privileged authentication policy values." },
  operations: { eyebrow: "Operations", title: "Support & operations", description: "Runtime role, database clock, and reconciliation indicators." },
}

function text(value: unknown) {
  if (value === null || value === undefined) return "—"
  if (typeof value === "boolean") return value ? "Yes" : "No"
  if (typeof value === "string" || typeof value === "number") return String(value)
  if (Array.isArray(value)) return `${value.length} item${value.length === 1 ? "" : "s"}`
  if (typeof value === "object") {
    const record = value as Row
    const label = record.name ?? record.display_name ?? record.email ?? record.id
    return typeof label === "string" ? label : "Structured value"
  }
  return "—"
}

function dateOrText(value: unknown) {
  if (typeof value !== "string") return text(value)
  const parsed = Date.parse(value)
  return Number.isFinite(parsed) && value.includes("T") ? new Intl.DateTimeFormat(undefined, { dateStyle: "medium", timeStyle: "short" }).format(parsed) : value
}

function statusBadge(value: unknown) {
  const status = typeof value === "string" ? value : "unknown"
  const variant = ["active", "approved", "succeeded"].includes(status) ? "default" : ["revoked", "closed", "failed", "denied"].includes(status) ? "destructive" : "secondary"
  return <Badge variant={variant}>{status.replaceAll("_", " ")}</Badge>
}

function DataTable({ title, description, rows, columns, actions }: {
  title: string
  description?: string
  rows: Row[]
  columns: { key: string; label: string; render?: (row: Row) => ReactNode }[]
  actions?: (row: Row) => ReactNode
}) {
  return <Card className="border-white/8 bg-[#151e22] text-slate-100 ring-0"><CardHeader><CardTitle>{title}</CardTitle>{description && <CardDescription className="text-slate-400">{description}</CardDescription>}</CardHeader><CardContent className="overflow-x-auto px-0"><table className="w-full min-w-[680px] border-collapse text-left text-sm"><thead><tr className="border-y border-white/8 text-xs tracking-wide text-slate-500 uppercase">{columns.map((column) => <th key={column.key} className="px-4 py-3 font-medium">{column.label}</th>)}{actions && <th className="px-4 py-3 font-medium">Actions</th>}</tr></thead><tbody>{rows.length === 0 ? <tr><td colSpan={columns.length + (actions ? 1 : 0)} className="px-4 py-10 text-center text-slate-500">No records in this scope.</td></tr> : rows.map((row, index) => <tr key={typeof row.id === "string" ? row.id : index} className="border-b border-white/6 align-top hover:bg-white/[0.02]">{columns.map((column) => <td key={column.key} className="max-w-xs px-4 py-3 text-slate-300">{column.render ? column.render(row) : dateOrText(row[column.key])}</td>)}{actions && <td className="px-4 py-3">{actions(row)}</td>}</tr>)}</tbody></table></CardContent></Card>
}

function MetricGrid({ counts }: { counts: Row }) {
  return <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">{Object.entries(counts).map(([key, value]) => <Card key={key} className="border-white/8 bg-[#151e22] text-slate-100 ring-0"><CardContent className="pt-1"><p className="text-xs tracking-wide text-slate-500 uppercase">{key.replaceAll("_", " ")}</p><p className="numeric-data mt-3 text-3xl font-semibold text-slate-50">{text(value)}</p></CardContent></Card>)}</div>
}

function Field({ label, name, value, onChange, type = "text", required = true }: { label: string; name: string; value: string; onChange: (value: string) => void; type?: string; required?: boolean }) {
  return <div className="space-y-2"><Label htmlFor={name}>{label}</Label><Input id={name} name={name} type={type} value={value} required={required} onChange={(event) => onChange(event.target.value)} /></div>
}

function FactorRevokeAction({ factorId, factorName, busy, onRevoke }: {
  factorId: string
  factorName: string
  busy: boolean
  onRevoke: (factorId: string, reason: string) => void
}) {
  const [reason, setReason] = useState("")
  return <AlertDialog><AlertDialogTrigger asChild><Button size="xs" variant="destructive" disabled={busy}>Revoke</Button></AlertDialogTrigger><AlertDialogContent><AlertDialogHeader><AlertDialogTitle>Revoke {factorName}?</AlertDialogTitle><AlertDialogDescription>This preserves the factor history, invalidates every Root session, and requires a remaining policy-compliant factor set. This action cannot reactivate the credential.</AlertDialogDescription></AlertDialogHeader><div className="space-y-2"><Label htmlFor={`factor-revocation-${factorId}`}>Revocation reason</Label><Input id={`factor-revocation-${factorId}`} value={reason} onChange={(event) => setReason(event.target.value)} /></div><AlertDialogFooter><AlertDialogCancel>Cancel</AlertDialogCancel><AlertDialogAction disabled={!reason.trim()} onClick={() => onRevoke(factorId, reason)}>Revoke factor</AlertDialogAction></AlertDialogFooter></AlertDialogContent></AlertDialog>
}

function GovernanceDecisionActions({ proposal, busy, onDecision }: {
  proposal: Row
  busy: boolean
  onDecision: (id: string, decision: "approve" | "reject", reason: string) => void
}) {
  const proposalId = String(proposal.id)
  const [approvalReason, setApprovalReason] = useState("")
  const [rejectionReason, setRejectionReason] = useState("")
  return <div className="flex flex-wrap gap-2"><AlertDialog><AlertDialogTrigger asChild><Button size="xs" disabled={busy}>Review & countersign</Button></AlertDialogTrigger><AlertDialogContent><AlertDialogHeader><AlertDialogTitle>Countersign this governance action?</AlertDialogTitle><AlertDialogDescription>Root confirms only the defined security or permanence boundary after the Owner threshold. Root does not vote as an Owner, break a business tie, or gain Brand business-data access.</AlertDialogDescription></AlertDialogHeader><div className="space-y-2"><Label htmlFor={`governance-approval-${proposalId}`}>Independent review reason</Label><Textarea id={`governance-approval-${proposalId}`} value={approvalReason} onChange={(event) => setApprovalReason(event.target.value)} /></div><AlertDialogFooter><AlertDialogCancel>Cancel</AlertDialogCancel><AlertDialogAction disabled={!approvalReason.trim()} onClick={() => onDecision(proposalId, "approve", approvalReason)}>Verify & countersign</AlertDialogAction></AlertDialogFooter></AlertDialogContent></AlertDialog><AlertDialog><AlertDialogTrigger asChild><Button size="xs" variant="destructive" disabled={busy}>Reject countersign</Button></AlertDialogTrigger><AlertDialogContent><AlertDialogHeader><AlertDialogTitle>Reject the Root countersign?</AlertDialogTitle><AlertDialogDescription>This permanently rejects this proposal without changing the membership. Owner decisions and the Root rejection remain immutable evidence.</AlertDialogDescription></AlertDialogHeader><div className="space-y-2"><Label htmlFor={`governance-rejection-${proposalId}`}>Rejection reason</Label><Textarea id={`governance-rejection-${proposalId}`} value={rejectionReason} onChange={(event) => setRejectionReason(event.target.value)} /></div><AlertDialogFooter><AlertDialogCancel>Cancel</AlertDialogCancel><AlertDialogAction disabled={!rejectionReason.trim()} onClick={() => onDecision(proposalId, "reject", rejectionReason)}>Verify & reject</AlertDialogAction></AlertDialogFooter></AlertDialogContent></AlertDialog></div>
}

function GovernancePolicyCard({ policy }: { policy: Row }) {
  return <Card className="border-emerald-400/15 bg-[#151e22] text-slate-100 ring-0"><CardHeader><div className="flex flex-wrap items-center justify-between gap-2"><CardTitle>Equal Owner governance</CardTitle><Badge>{text(policy.version)}</Badge></div><CardDescription className="text-slate-400">All active Owners have identical authority. Root is a scoped countersign and identity-security actor, never a Brand Owner or default business-data reader.</CardDescription></CardHeader><CardContent><dl className="grid gap-3 text-sm sm:grid-cols-2"><div><dt className="text-slate-500">Add Owner</dt><dd>Two-thirds · 48-hour notice</dd></div><div><dt className="text-slate-500">Voluntary departure</dt><dd>Signed self-request · 72-hour cooling-off</dd></div><div><dt className="text-slate-500">Routine suspension</dt><dd>Non-target majority · 24-hour notice</dd></div><div><dt className="text-slate-500">Emergency suspension</dt><dd>One Owner + Root · majority review in 72 hours</dd></div><div><dt className="text-slate-500">Permanent removal</dt><dd>Non-target two-thirds + Root · 72-hour notice</dd></div><div><dt className="text-slate-500">Restore suspension</dt><dd>Non-target majority · Root only if Root suspended</dd></div><div><dt className="text-slate-500">Silence</dt><dd>Abstention; never consent</dd></div><div><dt className="text-slate-500">Final active Owner</dt><dd>Departure, suspension, and removal denied</dd></div></dl></CardContent></Card>
}

function OwnerIdentityActions({ owner, busy, onUpdate, onRecovery }: {
  owner: Row
  busy: boolean
  onUpdate: (id: string, displayName: string, status: string) => void
  onRecovery: (id: string, reason: string) => void
}) {
  const id = String(owner.id)
  const [displayName, setDisplayName] = useState(String(owner.display_name ?? ""))
  const [status, setStatus] = useState(String(owner.status ?? "active"))
  const [recoveryReason, setRecoveryReason] = useState("")
  return <div className="flex flex-wrap gap-2"><AlertDialog><AlertDialogTrigger asChild><Button size="xs" variant="outline" disabled={busy}>Manage</Button></AlertDialogTrigger><AlertDialogContent><AlertDialogHeader><AlertDialogTitle>Manage Owner identity</AlertDialogTitle><AlertDialogDescription>Identity suspension and revocation invalidate all Owner sessions. Brand membership history is preserved and governed separately.</AlertDialogDescription></AlertDialogHeader><div className="space-y-4"><div className="space-y-2"><Label htmlFor={`owner-name-${id}`}>Display name</Label><Input id={`owner-name-${id}`} value={displayName} onChange={(event) => setDisplayName(event.target.value)} /></div><div className="space-y-2"><Label htmlFor={`owner-status-${id}`}>Identity status</Label><select id={`owner-status-${id}`} className="h-9 w-full rounded-md border border-input bg-background px-3 text-sm" value={status} onChange={(event) => setStatus(event.target.value)}><option value="active">Active</option><option value="suspended">Suspended</option><option value="revoked">Revoked</option></select></div></div><AlertDialogFooter><AlertDialogCancel>Cancel</AlertDialogCancel><AlertDialogAction disabled={!displayName.trim()} onClick={() => onUpdate(id, displayName, status)}>Verify & update</AlertDialogAction></AlertDialogFooter></AlertDialogContent></AlertDialog><AlertDialog><AlertDialogTrigger asChild><Button size="xs" variant="outline" disabled={busy || owner.status !== "active"}>Issue recovery</Button></AlertDialogTrigger><AlertDialogContent><AlertDialogHeader><AlertDialogTitle>Issue Owner recovery?</AlertDialogTitle><AlertDialogDescription>This immediately invalidates every Owner session. The short-lived token is shown once and replaces all existing factors when redeemed.</AlertDialogDescription></AlertDialogHeader><div className="space-y-2"><Label htmlFor={`owner-recovery-${id}`}>Security reason</Label><Textarea id={`owner-recovery-${id}`} value={recoveryReason} onChange={(event) => setRecoveryReason(event.target.value)} /></div><AlertDialogFooter><AlertDialogCancel>Cancel</AlertDialogCancel><AlertDialogAction disabled={!recoveryReason.trim()} onClick={() => onRecovery(id, recoveryReason)}>Verify & issue</AlertDialogAction></AlertDialogFooter></AlertDialogContent></AlertDialog></div>
}

function InvitationReissueAction({ membership, brandName, busy, onReissue }: {
  membership: Row
  brandName: string
  busy: boolean
  onReissue: (input: { invitationId: string; brandId: string; ownerIdentityId: string; reason: string }) => void
}) {
  const invitation = typeof membership.invitation === "object" && membership.invitation !== null ? membership.invitation as Row : null
  const owner = typeof membership.owner_identity === "object" && membership.owner_identity !== null ? membership.owner_identity as Row : null
  const [reason, setReason] = useState("")
  if (membership.status !== "invited" || invitation?.status !== "pending" || invitation.reissue_eligible !== true || typeof invitation.id !== "string" || typeof invitation.expires_at !== "string" || typeof membership.brand_id !== "string" || typeof owner?.id !== "string") return null

  const email = typeof invitation.email === "string" ? invitation.email : "this Owner"
  return <AlertDialog><AlertDialogTrigger asChild><Button size="xs" variant="outline" disabled={busy}>Reissue token</Button></AlertDialogTrigger><AlertDialogContent><AlertDialogHeader><AlertDialogTitle>Reissue this invitation token?</AlertDialogTitle><AlertDialogDescription>The previous token stops working immediately. The invitation, membership generation, and original expiry stay unchanged. The replacement is shown once and email delivery stays disabled.</AlertDialogDescription></AlertDialogHeader><dl className="grid gap-2 rounded-md border p-3 text-sm"><div><dt className="text-muted-foreground">Owner email</dt><dd className="font-medium">{email}</dd></div><div><dt className="text-muted-foreground">Brand</dt><dd className="font-medium">{brandName}</dd></div><div><dt className="text-muted-foreground">Original expiry</dt><dd className="font-medium">{dateOrText(invitation.expires_at)}</dd></div></dl><div className="space-y-2"><Label htmlFor={`invitation-reissue-${invitation.id}`}>Reason</Label><Textarea id={`invitation-reissue-${invitation.id}`} value={reason} onChange={(event) => setReason(event.target.value)} placeholder="Why the original one-time token is unavailable" /></div><AlertDialogFooter><AlertDialogCancel>Cancel</AlertDialogCancel><AlertDialogAction disabled={busy || !reason.trim()} onClick={() => onReissue({ invitationId: invitation.id as string, brandId: membership.brand_id as string, ownerIdentityId: owner.id as string, reason })}>{busy ? "Verifying…" : "Verify & reissue"}</AlertDialogAction></AlertDialogFooter></AlertDialogContent></AlertDialog>
}

function PlatformAdministrationPage() {
  const params = useParams<{ section: string }>()
  const section = platformNavigation.some((item) => item.id === params.section) ? params.section as PlatformSection : null
  const [busy, setBusy] = useState(false)
  const [commandError, setCommandError] = useState<string | null>(null)
  const [notice, setNotice] = useState<string | null>(null)
  const [name, setName] = useState("")
  const [slug, setSlug] = useState("")
  const [email, setEmail] = useState("")
  const [secondary, setSecondary] = useState("")
  const [reason, setReason] = useState("")
  const [factorNickname, setFactorNickname] = useState("Backup Root credential")
  const [recoveryMaterialReason, setRecoveryMaterialReason] = useState("")
  const [recoveryMaterials, setRecoveryMaterials] = useState<RecoveryMaterial[]>([])
  const [reissuedInvitationToken, setReissuedInvitationToken] = useState<ReissuedInvitationToken | null>(null)
  const [tokenCopied, setTokenCopied] = useState(false)
  const {
    data, brands, organizations, loading, loadError, brandId, setBrandId,
    organizationId, setOrganizationId, load,
  } = usePlatformAdministrationData(section)
  const error = commandError ?? loadError

  useEffect(() => {
    // oxlint-disable-next-line react/set-state-in-effect -- clear one-time secret on scope navigation
    setReissuedInvitationToken(null)
  }, [section, brandId])

  async function run(command: () => Promise<Row>, successMessage: string) {
    const commandSection = section
    setBusy(true); setCommandError(null); setNotice(null)
    try {
      const result = await command()
      const token = result.delivery_token
      setNotice(typeof token === "string" ? `${successMessage} Delivery token (shown once): ${token}` : successMessage)
      setName(""); setSlug(""); setEmail(""); setSecondary(""); setReason("")
      await load(commandSection)
    } catch (reasonValue: unknown) { setCommandError(reasonValue instanceof Error ? reasonValue.message : "Command failed.") }
    finally { setBusy(false) }
  }

  async function submitPrimary(event: FormEvent) {
    event.preventDefault()
    if (section === "brands") await run(() => commandAdministration("brands", "platform.brand.create", { name, slug, organization_name: secondary }), "Brand created." )
    if (section === "owners") await run(() => commandAdministration(`brands/${brandId}/initial-owner-invitations`, "platform.owner.invite", { email, display_name: name }, { targetId: brandId }), "Initial Owner invited." )
    if (section === "organizations") await run(() => commandAdministration("organizations", "platform.organization.create", { brand_id: brandId, name }, { targetId: brandId }), "Organization created." )
    if (section === "support") await run(() => commandAdministration("support-access", "platform.support.request", { brand_id: brandId, business_justification: reason, duration_minutes: 60, scope: {} }, { targetId: brandId }), "Support access requested. An active Owner must approve it." )
  }

  async function reissueInvitation(input: { invitationId: string; brandId: string; ownerIdentityId: string; reason: string }) {
    setBusy(true); setCommandError(null); setNotice(null); setReissuedInvitationToken(null); setTokenCopied(false)
    try {
      const result = await commandAdministration(`owner-invitations/${input.invitationId}/token-reissue`, "platform.owner.invitation.reissue", { brand_id: input.brandId, owner_identity_id: input.ownerIdentityId, reason: input.reason }, { targetId: input.invitationId })
      const invitation = asRecord(result.invitation)
      if (typeof result.delivery_token !== "string" || typeof invitation.email !== "string" || typeof invitation.expires_at !== "string") throw new Error("The server returned an invalid one-time token response.")
      const brand = brands.find((item) => item.id === input.brandId)
      setReissuedInvitationToken({ token: result.delivery_token, email: invitation.email, brandName: String(brand?.name ?? input.brandId), expiresAt: invitation.expires_at })
      await load(section)
    } catch (reasonValue: unknown) { setCommandError(reasonValue instanceof Error ? reasonValue.message : "Invitation token reissue failed.") }
    finally { setBusy(false) }
  }

  async function copyReissuedToken() {
    if (!reissuedInvitationToken) return
    await navigator.clipboard.writeText(reissuedInvitationToken.token)
    setTokenCopied(true)
  }

  async function createBranch(event: FormEvent) {
    event.preventDefault()
    await run(() => commandAdministration("branches", "platform.branch.create", { brand_id: brandId, organization_id: organizationId, name, timezone_name: secondary || "Asia/Tokyo" }, { targetId: brandId }), "Branch created.")
  }

  async function rotateRecoveryMaterials() {
    const commandSection = section
    setBusy(true); setCommandError(null); setNotice(null); setRecoveryMaterials([])
    try {
      const result = await rotateRootRecoveryMaterials(recoveryMaterialReason)
      const materials = parseRecoveryMaterials(result.recovery_materials)
      if (materials.length !== 2) throw new Error("Recovery material rotation completed without two displayable custody codes. Stop and contact the platform security operator.")
      setRecoveryMaterials(materials)
      setRecoveryMaterialReason("")
      setNotice("Offline recovery material rotated. Separate the two one-time codes before leaving this page.")
      await load(commandSection)
    } catch (reasonValue: unknown) {
      setCommandError(reasonValue instanceof Error ? reasonValue.message : "Recovery material rotation failed.")
    } finally {
      setBusy(false)
    }
  }

  const content = (() => {
    const arrayRows = (key: string) => Array.isArray(data[key]) ? (data[key] as unknown[]).map(asRecord) : []
    if (section === "overview") return <><MetricGrid counts={asRecord(data.counts ?? {})} /><DataTable title="Recent evidence" rows={arrayRows("recent_events")} columns={[{ key: "occurred_at", label: "Time" }, { key: "action", label: "Event" }, { key: "actor_type", label: "Actor" }, { key: "outcome", label: "Outcome", render: (row) => statusBadge(row.outcome) }]} /></>
    if (section === "brands") return <DataTable title="Brand directory" rows={arrayRows("brands")} columns={[{ key: "name", label: "Brand" }, { key: "slug", label: "Slug" }, { key: "status", label: "Status", render: (row) => statusBadge(row.status) }, { key: "organization_count", label: "Organizations" }, { key: "branch_count", label: "Branches" }]} actions={(row) => <div className="flex gap-2">{row.status !== "suspended" && <Button size="xs" variant="outline" disabled={busy} onClick={() => void run(() => commandAdministration(`brands/${String(row.id)}/status`, "platform.brand.status", { status: "suspended" }, { targetId: String(row.id) }), "Brand suspended.")}>Suspend</Button>}{row.status === "suspended" && <Button size="xs" variant="outline" disabled={busy} onClick={() => void run(() => commandAdministration(`brands/${String(row.id)}/status`, "platform.brand.status", { status: "active" }, { targetId: String(row.id) }), "Brand activated.")}>Activate</Button>}</div>} />
    if (section === "owners") return <div className="space-y-5"><Alert className="border-emerald-400/20 bg-emerald-400/8 text-emerald-50"><ShieldAlert /><AlertTitle>Root boundary</AlertTitle><AlertDescription>Initial appointment is available only for a Brand with no current Owner. Every later membership change belongs to equal-Owner governance; Root appears here only when the approved policy requires an independent countersign.</AlertDescription></Alert><DataTable title="Membership history" rows={arrayRows("owners")} columns={[{ key: "owner_identity", label: "Owner" }, { key: "brand_id", label: "Brand" }, { key: "status", label: "Membership", render: (row) => statusBadge(row.status) }, { key: "governance_policy_version", label: "Policy" }, { key: "effective_from", label: "Effective" }]} /><DataTable title="Governance proposals" description="Root can act only in the awaiting-root state. Owner thresholds and voter eligibility are computed and preserved by the proposal's policy snapshot." rows={arrayRows("proposals")} columns={[{ key: "action", label: "Action", render: (row) => text(row.action).replaceAll("_", " ") }, { key: "policy_version", label: "Policy" }, { key: "status", label: "Status", render: (row) => statusBadge(row.status) }, { key: "approval_threshold", label: "Owner threshold" }, { key: "notice_ends_at", label: "Notice ends" }, { key: "review_expires_at", label: "Review ends" }, { key: "expires_at", label: "Expires" }]} actions={(row) => row.status === "awaiting_root" && row.root_countersign_required === true ? <GovernanceDecisionActions proposal={row} busy={busy} onDecision={(id, decision, decisionReason) => void run(() => commandAdministration(`owner-governance-proposals/${id}/decision`, "platform.owner.governance.countersign", { decision, reason: decisionReason }, { targetId: id }), decision === "approve" ? "Proposal countersigned." : "Countersign rejected.")} /> : null} /></div>
    if (section === "organizations") return <div className="space-y-5"><DataTable title="Organizations" rows={arrayRows("organizations")} columns={[{ key: "name", label: "Organization" }, { key: "brand_id", label: "Brand" }, { key: "status", label: "Status", render: (row) => statusBadge(row.status) }, { key: "branch_count", label: "Branches" }]} /><DataTable title="Branches" rows={arrayRows("branches")} columns={[{ key: "name", label: "Branch" }, { key: "organization_id", label: "Organization" }, { key: "timezone_name", label: "Timezone" }, { key: "status", label: "Status", render: (row) => statusBadge(row.status) }]} /></div>
    if (section === "accounts") return <div className="space-y-5"><DataTable title="Owner identities" description="Root may manage global identity status and issue credential recovery. Brand membership authority remains in equal-Owner governance." rows={arrayRows("owner_identities")} columns={[{ key: "display_name", label: "Name" }, { key: "email", label: "Email" }, { key: "status", label: "Status", render: (row) => statusBadge(row.status) }, { key: "activated_at", label: "Activated" }]} actions={(row) => <OwnerIdentityActions owner={row} busy={busy} onUpdate={(id, displayName, status) => void run(() => commandAdministration(`owners/${id}`, "platform.owner.identity.manage", { display_name: displayName, status }, { method: "PATCH", targetId: id }), "Owner identity updated; affected sessions were invalidated.")} onRecovery={(id, recoveryReason) => void run(() => commandAdministration(`owners/${id}/recovery`, "platform.owner.recovery.issue", { reason: recoveryReason }, { targetId: id }), "Owner recovery issued. Open /owner/recovery to redeem it.")} />} /><DataTable title="Workforce identities" rows={arrayRows("workforce_identities")} columns={[{ key: "username", label: "Username" }, { key: "email", label: "Email" }, { key: "organization_id", label: "Organization" }, { key: "status", label: "Status", render: (row) => statusBadge(row.status) }, { key: "roles", label: "Roles" }]} /></div>
    if (section === "security") return <div className="space-y-5">
      {recoveryMaterials.length === 2 && <Alert className="border-amber-300/35 bg-amber-300/10 text-amber-50"><KeyRound /><AlertTitle>New recovery codes — shown only in this browser state</AlertTitle><AlertDescription><p className="mt-2">Give each labelled code to a different approved custodian over separate channels. Do not store both codes together.</p><div className="mt-4 grid gap-3 md:grid-cols-2">{recoveryMaterials.map((material) => <div key={material.custodianLabel} className="rounded-md border border-amber-200/15 bg-black/25 p-3"><p className="mb-2 font-mono text-xs tracking-wide text-amber-200 uppercase">{material.custodianLabel}</p><code className="block break-all font-mono text-amber-50">{material.recoveryCode}</code></div>)}</div><Button type="button" className="mt-4" variant="outline" onClick={() => setRecoveryMaterials([])}>I stored the codes separately</Button></AlertDescription></Alert>}
      <div className="grid gap-5 lg:grid-cols-2">
        <Card className="border-emerald-400/15 bg-[#151e22] text-slate-100 ring-0"><CardHeader><CardTitle>Add Root factor</CardTitle><CardDescription className="text-slate-400">Fresh Root verification is required before the browser can register another credential.</CardDescription></CardHeader><CardContent className="flex flex-col gap-3 sm:flex-row sm:items-end"><div className="flex-1 space-y-2"><Label htmlFor="root-factor-nickname">Factor label</Label><Input id="root-factor-nickname" value={factorNickname} onChange={(event) => setFactorNickname(event.target.value)} /></div><Button disabled={busy || !factorNickname.trim()} onClick={() => void run(() => registerRootFactor(factorNickname), "Root factor added.")}><Plus />Verify & add factor</Button></CardContent></Card>
        <Card className="border-amber-300/15 bg-[#151e22] text-slate-100 ring-0"><CardHeader><CardTitle>Rotate offline recovery codes</CardTitle><CardDescription className="text-slate-400">Use for a custodian handover or suspected code exposure while Root factors remain healthy. Existing codes stop working immediately.</CardDescription></CardHeader><CardContent><AlertDialog><AlertDialogTrigger asChild><Button variant="outline" disabled={busy}><KeyRound />Begin verified rotation</Button></AlertDialogTrigger><AlertDialogContent><AlertDialogHeader><AlertDialogTitle>Rotate both recovery codes?</AlertDialogTitle><AlertDialogDescription>This invalidates both existing offline codes. A fresh security-key verification is required, and the two replacement codes are shown once.</AlertDialogDescription></AlertDialogHeader><div className="space-y-2"><Label htmlFor="recovery-material-reason">Security reason</Label><Textarea id="recovery-material-reason" value={recoveryMaterialReason} onChange={(event) => setRecoveryMaterialReason(event.target.value)} placeholder="Custodian handover, suspected exposure, or scheduled custody rotation" /></div><AlertDialogFooter><AlertDialogCancel>Cancel</AlertDialogCancel><AlertDialogAction disabled={!recoveryMaterialReason.trim()} onClick={() => void rotateRecoveryMaterials()}>Verify & rotate</AlertDialogAction></AlertDialogFooter></AlertDialogContent></AlertDialog></CardContent></Card>
      </div>
      <DataTable title="Enrolled factors" rows={arrayRows("credentials")} columns={[{ key: "nickname", label: "Factor" }, { key: "authenticator_attachment", label: "Attachment" }, { key: "backup_eligible", label: "Backup eligible" }, { key: "last_used_at", label: "Last used" }, { key: "revoked_at", label: "Revoked" }]} actions={(row) => !row.revoked_at ? <FactorRevokeAction factorId={String(row.id)} factorName={String(row.nickname ?? "this factor")} busy={busy} onRevoke={(factorId, revocationReason) => void run(() => revokeRootFactor(factorId, revocationReason), "Factor revoked; all Root sessions were invalidated.")} /> : null} />
      <DataTable title="Root sessions" rows={arrayRows("sessions")} columns={[{ key: "client_label", label: "Client" }, { key: "current", label: "Current" }, { key: "last_seen_at", label: "Last seen" }, { key: "absolute_expires_at", label: "Expires" }, { key: "revoked_at", label: "Revoked" }]} actions={(row) => !row.revoked_at ? <Button size="xs" variant="destructive" disabled={busy} onClick={() => void run(() => commandAdministration(`security/sessions/${String(row.id)}`, "platform.root.session.revoke", { reason: "Revoked from Security Center" }, { method: "DELETE", targetId: String(row.id) }), "Session revoked.")}>Revoke</Button> : null} />
    </div>
    if (section === "notifications") return <NotificationCenter client={platformNotificationClient} dark />
    if (section === "audit") return <DataTable title="Administrative evidence" rows={arrayRows("events")} columns={[{ key: "occurred_at", label: "Time" }, { key: "action", label: "Action" }, { key: "actor_type", label: "Actor" }, { key: "target_type", label: "Target" }, { key: "outcome", label: "Outcome", render: (row) => statusBadge(row.outcome) }, { key: "correlation_id", label: "Correlation" }]} />
    if (section === "support") return <DataTable title="Support grants" rows={arrayRows("grants")} columns={[{ key: "business_justification", label: "Justification" }, { key: "brand_id", label: "Brand" }, { key: "status", label: "Status", render: (row) => statusBadge(row.status) }, { key: "read_only", label: "Read only" }, { key: "expires_at", label: "Expires" }]} actions={(row) => row.status === "approved" ? <Button size="xs" disabled={busy} onClick={() => void run(() => commandAdministration(`support-access/${String(row.id)}/activation`, "platform.support.activate", {}, { targetId: String(row.id) }), "Support access activated until its recorded expiry.")}>Activate</Button> : null} />
    if (section === "settings") return <div className="space-y-5"><GovernancePolicyCard policy={asRecord(data.governance_policy ?? {})} /><MetricGrid counts={asRecord(data.authentication ?? {})} /></div>
    if (section === "operations") return <MetricGrid counts={data} />
    return null
  })()

  if (!section) return <Navigate to="/platform/administration/overview" replace />
  const copy = sectionCopy[section]
  return <div className="mx-auto max-w-[1500px] space-y-6 p-4 sm:p-6 lg:p-8">
    <div className="flex flex-col gap-4 border-b border-white/8 pb-6 sm:flex-row sm:items-end sm:justify-between"><div><p className="mb-2 font-mono text-xs tracking-[0.18em] text-emerald-400 uppercase">{copy.eyebrow}</p><h1 className="text-2xl font-semibold tracking-tight sm:text-3xl">{copy.title}</h1><p className="mt-2 max-w-3xl text-sm leading-6 text-slate-400">{copy.description}</p></div><Button variant="outline" className="border-white/10 bg-transparent text-slate-200 hover:bg-white/5" onClick={() => void load()} disabled={loading}><RefreshCw className={loading ? "animate-spin" : ""} />Refresh</Button></div>
    {error && <Alert variant="destructive"><AlertTriangle /><AlertTitle>Request failed</AlertTitle><AlertDescription>{error}</AlertDescription></Alert>}
    {notice && <Alert className="border-emerald-400/25 bg-emerald-400/8 text-emerald-100"><CheckCircle2 /><AlertTitle>Command completed</AlertTitle><AlertDescription className="break-all">{notice}</AlertDescription></Alert>}
    {reissuedInvitationToken && <Alert className="border-amber-300/30 bg-amber-300/10 text-amber-50"><KeyRound /><AlertTitle>Replacement invitation token — shown once</AlertTitle><AlertDescription className="space-y-3"><p>Save this token now. It is for <strong>{reissuedInvitationToken.email}</strong> at <strong>{reissuedInvitationToken.brandName}</strong> and retains the original expiry {dateOrText(reissuedInvitationToken.expiresAt)}. It is not stored in browser storage and disappears when you leave this scope.</p><code className="block overflow-wrap-anywhere rounded-md border border-amber-200/20 bg-black/25 p-3 font-mono text-sm">{reissuedInvitationToken.token}</code><Button type="button" variant="outline" onClick={() => void copyReissuedToken()}><Copy />{tokenCopied ? "Copied" : "Copy token"}</Button></AlertDescription></Alert>}
    {(["brands", "owners", "organizations", "support"] as string[]).includes(section) && <Card className="border-emerald-400/15 bg-[#151e22] text-slate-100 ring-0"><CardHeader><CardTitle className="flex items-center gap-2"><Plus className="size-4 text-emerald-300" />{section === "brands" ? "Create Brand" : section === "owners" ? "Appoint initial Owner" : section === "organizations" ? "Create Organization" : "Request controlled support"}</CardTitle><CardDescription className="text-slate-400">A security-key verification is required immediately before this command.</CardDescription></CardHeader><CardContent><form className="grid gap-4 md:grid-cols-2 xl:grid-cols-4" onSubmit={(event) => void submitPrimary(event)}>
      {section !== "brands" && <div className="space-y-2"><Label htmlFor="brand-select">Brand</Label><select id="brand-select" className="h-9 w-full rounded-md border border-input bg-transparent px-3 text-sm" value={brandId} onChange={(event) => setBrandId(event.target.value)}>{brands.map((brand) => <option className="bg-[#151e22]" key={String(brand.id)} value={String(brand.id)}>{text(brand.name)}</option>)}</select></div>}
      {section === "brands" && <><Field label="Brand name" name="brand-name" value={name} onChange={setName} /><Field label="URL slug" name="brand-slug" value={slug} onChange={setSlug} /><Field label="First Organization" name="brand-organization" value={secondary} onChange={setSecondary} /></>}
      {section === "owners" && <><Field label="Owner name" name="owner-name" value={name} onChange={setName} /><Field label="Owner email" name="owner-email" type="email" value={email} onChange={setEmail} /></>}
      {section === "organizations" && <Field label="Organization name" name="organization-name" value={name} onChange={setName} />}
      {section === "support" && <div className="space-y-2 md:col-span-2"><Label htmlFor="support-reason">Business justification</Label><Textarea id="support-reason" required value={reason} onChange={(event) => setReason(event.target.value)} /></div>}
      <div className="flex items-end"><Button className="w-full bg-emerald-400 text-[#102019] hover:bg-emerald-300" disabled={busy || (section !== "brands" && !brandId)}>{busy ? <LoaderCircle className="animate-spin" /> : <ShieldAlert />}{busy ? "Verifying…" : "Verify & submit"}</Button></div>
    </form></CardContent></Card>}
    {section === "organizations" && <Card className="border-white/8 bg-[#151e22] text-slate-100 ring-0"><CardHeader><CardTitle>Create Branch</CardTitle></CardHeader><CardContent><form className="grid gap-4 md:grid-cols-2 xl:grid-cols-5" onSubmit={(event) => void createBranch(event)}><div className="space-y-2"><Label htmlFor="branch-brand">Brand</Label><select id="branch-brand" className="h-9 w-full rounded-md border border-input bg-transparent px-3 text-sm" value={brandId} onChange={(event) => setBrandId(event.target.value)}>{brands.map((brand) => <option className="bg-[#151e22]" key={String(brand.id)} value={String(brand.id)}>{text(brand.name)}</option>)}</select></div><div className="space-y-2"><Label htmlFor="branch-organization">Organization</Label><select id="branch-organization" className="h-9 w-full rounded-md border border-input bg-transparent px-3 text-sm" value={organizationId} onChange={(event) => setOrganizationId(event.target.value)}>{organizations.filter((item) => item.brand_id === brandId).map((item) => <option className="bg-[#151e22]" key={String(item.id)} value={String(item.id)}>{text(item.name)}</option>)}</select></div><Field label="Branch name" name="branch-name" value={name} onChange={setName} /><Field label="IANA timezone" name="branch-timezone" value={secondary} onChange={setSecondary} /><div className="flex items-end"><Button className="w-full" disabled={busy || !brandId || !organizationId}><ArrowUpRight />Create Branch</Button></div></form></CardContent></Card>}
    {!loading && section === "owners" && <DataTable title="Pending invitation token controls" description="Only pending, unexpired invited memberships can be reissued. Reissue preserves the invitation and membership while invalidating the previous token." rows={Array.isArray(data.owners) ? data.owners.map(asRecord).filter((row) => row.status === "invited") : []} columns={[{ key: "owner_identity", label: "Owner" }, { key: "brand_id", label: "Brand" }, { key: "invitation", label: "Invitation" }]} actions={(row) => <InvitationReissueAction membership={row} brandName={String(brands.find((brand) => brand.id === row.brand_id)?.name ?? row.brand_id)} busy={busy} onReissue={(input) => void reissueInvitation(input)} />} />}
    {loading ? <div role="status" className="grid min-h-72 place-items-center text-slate-400"><div className="flex items-center gap-3"><LoaderCircle className="size-5 animate-spin text-emerald-400" />Loading privileged data…</div></div> : content}
  </div>
}

export { PlatformAdministrationPage }
