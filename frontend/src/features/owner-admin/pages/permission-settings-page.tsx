import { ArrowLeft, Check, Plus, RefreshCw, ShieldCheck, Trash2 } from "lucide-react"
import { useCallback, useEffect, useMemo, useState } from "react"
import { Link } from "react-router"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Textarea } from "@/components/ui/textarea"
import {
  assignPermissionProfile,
  createPermissionProfile,
  endPermissionAssignment,
  publishPermissionRevision,
  readPermissionSettings,
} from "@/features/owner-admin/owner-api"
import { asRecord } from "@/lib/representation"
import { useFormValidation } from "@/hooks/use-form-validation"

import type { FieldErrors } from "@/components/ui/form-validation"

type Row = Record<string, unknown>
type CapabilityMetadata = {
  identifier: string
  domain: string
  label: string
  description: string
}
type Settings = Awaited<ReturnType<typeof readPermissionSettings>>
type ProfileField = "name" | "description" | "capabilities"
type AssignmentField = "account" | "branch" | "revision"
const profileFieldIds: Record<ProfileField, string> = { name: "profile-name", description: "profile-description", capabilities: "profile-capabilities" }
const assignmentFieldIds: Record<AssignmentField, string> = { account: "assignment-account", branch: "assignment-branch", revision: "assignment-published-profile" }

function rows(value: unknown): Row[] { return Array.isArray(value) ? value.map(asRecord) : [] }
function text(value: unknown) { return typeof value === "string" ? value : "—" }
function numeric(value: unknown) { return typeof value === "number" ? value : 0 }

function PermissionSettingsPage() {
  const [settings, setSettings] = useState<Settings | null>(null)
  const [name, setName] = useState("")
  const [description, setDescription] = useState("")
  const [selectedCapabilities, setSelectedCapabilities] = useState<Set<string>>(new Set())
  const [reportCategory, setReportCategory] = useState("sales")
  const [periodScope, setPeriodScope] = useState("daily")
  const [branchScope, setBranchScope] = useState("current_branch")
  const [includeReportGrant, setIncludeReportGrant] = useState(false)
  const [userId, setUserId] = useState("")
  const [branchId, setBranchId] = useState("")
  const [revisionId, setRevisionId] = useState("")
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [message, setMessage] = useState<string | null>(null)
  const profileValidation = useFormValidation<ProfileField>()
  const assignmentValidation = useFormValidation<AssignmentField>()

  const load = useCallback(async () => {
    setError(null)
    try { setSettings(await readPermissionSettings()) }
    catch (caught: unknown) { setError(caught instanceof Error ? caught.message : messages.permissions.errors.permission_settings_load_failed) }
  }, [])
  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  const capabilityGroups = useMemo(() => permissionCapabilityGroups(settings?.catalogue.capabilities), [settings])
  const profiles = rows(settings?.profiles.profiles)
  const accounts = rows(settings?.directory.accounts)
  const branches = rows(settings?.directory.branches)
  const revisions = rows(settings?.directory.published_revisions)
  const assignments = rows(settings?.assignments.assignments)

  async function run(action: () => Promise<unknown>, success: string) {
    setBusy(true); setError(null); setMessage(null)
    try { await action(); setMessage(success); await load() }
    catch (caught: unknown) { setError(caught instanceof Error ? caught.message : messages.permissions.errors.permission_settings_update_failed) }
    finally { setBusy(false) }
  }

  function toggleCapability(capability: string) {
    profileValidation.clearFieldError("capabilities")
    setSelectedCapabilities((current) => {
      const next = new Set(current)
      if (next.has(capability)) next.delete(capability)
      else next.add(capability)
      return next
    })
  }

  function createProfile() {
    const errors: FieldErrors<ProfileField> = {}
    if (!name.trim()) errors.name = messages.permissions.errors.profile_name_required
    if (!description.trim()) errors.description = messages.permissions.errors.profile_description_required
    if (selectedCapabilities.size === 0) errors.capabilities = messages.permissions.errors.capability_required
    if (profileValidation.applyFieldErrors(errors)) void run(() => createPermissionProfile({ name: name.trim(), description: description.trim(), capabilityCodes: Array.from(selectedCapabilities), reportGrants: includeReportGrant ? [{ report_category: reportCategory, period_scope: periodScope, branch_scope: branchScope }] : [] }), messages.permissions.success.draft_created)
  }

  function assignProfile() {
    const errors: FieldErrors<AssignmentField> = {}
    if (!userId) errors.account = messages.permissions.errors.assignment_account_required
    if (!branchId) errors.branch = messages.permissions.errors.assignment_branch_required
    if (!revisionId) errors.revision = messages.permissions.errors.assignment_revision_required
    if (assignmentValidation.applyFieldErrors(errors)) void run(() => assignPermissionProfile({ userId, branchId, permissionProfileRevisionId: revisionId }), messages.permissions.success.account_assigned)
  }

  return <div className="min-h-svh bg-background">
    <header className="sticky top-0 z-20 border-b bg-background/95 backdrop-blur">
      <div className="mx-auto flex min-h-16 max-w-7xl items-center gap-3 px-4 sm:px-6">
        <Button asChild variant="ghost" size="icon"><Link to="/owner/dashboard" aria-label="Back to Owner Dashboard"><ArrowLeft /></Link></Button>
        <ShieldCheck className="size-5 text-primary" />
        <div className="flex-1"><p className="font-semibold">Settings → Permissions</p><p className="text-xs text-muted-foreground">Named, revisioned, Branch-scoped profiles. Default deny.</p></div>
        <Button variant="outline" disabled={busy} onClick={() => void load()}><RefreshCw />Refresh</Button>
      </div>
    </header>
    <main className="mx-auto grid max-w-7xl gap-6 p-4 sm:p-6">
      {error && <Alert variant="destructive"><AlertDescription>{error}</AlertDescription></Alert>}
      {message && <Alert><AlertDescription>{message}</AlertDescription></Alert>}

      <Card>
        <CardHeader><CardTitle>Create Permission Profile</CardTitle><CardDescription>A draft revision is immutable after publication. Existing Branch assignments stay pinned to their selected revision.</CardDescription></CardHeader>
        <CardContent className="space-y-5">
          {Object.keys(profileValidation.fieldErrors).length > 0 && <FormValidationSummary errors={profileValidation.fieldErrors} fieldIds={profileFieldIds} />}
          <div className="grid gap-4 md:grid-cols-2"><div className="space-y-2"><Label htmlFor={profileFieldIds.name}>Profile name</Label><Input id={profileFieldIds.name} value={name} onChange={(event) => { setName(event.target.value); profileValidation.clearFieldError("name") }} aria-invalid={Boolean(profileValidation.fieldErrors.name)} aria-describedby={profileValidation.fieldErrors.name ? `${profileFieldIds.name}-error` : undefined} /><FieldErrorMessage id={`${profileFieldIds.name}-error`} error={profileValidation.fieldErrors.name} /></div><div className="space-y-2"><Label htmlFor={profileFieldIds.description}>Description</Label><Textarea id={profileFieldIds.description} value={description} onChange={(event) => { setDescription(event.target.value); profileValidation.clearFieldError("description") }} aria-invalid={Boolean(profileValidation.fieldErrors.description)} aria-describedby={profileValidation.fieldErrors.description ? `${profileFieldIds.description}-error` : undefined} /><FieldErrorMessage id={`${profileFieldIds.description}-error`} error={profileValidation.fieldErrors.description} /></div></div>
          <fieldset id={profileFieldIds.capabilities} className="space-y-4" aria-invalid={Boolean(profileValidation.fieldErrors.capabilities)} aria-describedby={profileValidation.fieldErrors.capabilities ? `${profileFieldIds.capabilities}-error` : undefined}><legend className="text-sm font-medium">Explicit capabilities</legend>{capabilityGroups.length === 0 && <p className="text-sm text-muted-foreground">No permission capabilities are available.</p>}{capabilityGroups.map((group) => <section key={group.domain} className="space-y-2" aria-labelledby={`capability-domain-${group.slug}`}><h3 id={`capability-domain-${group.slug}`} className="text-sm font-semibold">{group.domain}</h3><div className="grid gap-2 sm:grid-cols-2 lg:grid-cols-3">{group.entries.map((capability) => <label key={capability.identifier} className="flex items-start gap-3 rounded-lg border p-3 text-sm"><input type="checkbox" className="mt-1" checked={selectedCapabilities.has(capability.identifier)} onChange={() => toggleCapability(capability.identifier)} /><span><span className="block font-medium">{capability.label}</span><span className="mt-1 block text-xs text-muted-foreground">{capability.description}</span></span></label>)}</div></section>)}<FieldErrorMessage id={`${profileFieldIds.capabilities}-error`} error={profileValidation.fieldErrors.capabilities} /></fieldset>
          <fieldset className="space-y-3 rounded-lg border p-4"><label className="flex items-center gap-2 font-medium"><input type="checkbox" checked={includeReportGrant} onChange={(event) => setIncludeReportGrant(event.target.checked)} />Add report dimension grant</label><div className="grid gap-3 md:grid-cols-3"><SelectField label="Category" value={reportCategory} onChange={setReportCategory} values={stringList(settings?.catalogue.report_categories)} /><SelectField label="Period" value={periodScope} onChange={setPeriodScope} values={stringList(settings?.catalogue.period_scopes)} /><SelectField label="Branch scope" value={branchScope} onChange={setBranchScope} values={stringList(settings?.catalogue.branch_scopes)} /></div><p className="text-xs text-muted-foreground">“All report types” affects category only; it never expands period or Branch scope.</p></fieldset>
          <Button disabled={busy} onClick={createProfile}><Plus />Create draft</Button>
        </CardContent>
      </Card>

      <Card>
        <CardHeader><CardTitle>Profiles and revisions</CardTitle><CardDescription>Publishing a new revision supersedes the previous published revision without silently changing existing assignments.</CardDescription></CardHeader>
        <CardContent className="space-y-3">{profiles.map((profile) => <div key={text(profile.id)} className="rounded-lg border p-4"><div className="flex flex-wrap items-center gap-2"><p className="font-semibold">{text(profile.name)}</p><Badge>{text(profile.status)}</Badge></div><p className="mt-1 text-sm text-muted-foreground">{text(profile.description)}</p><div className="mt-3 space-y-2">{rows(profile.revisions).map((revision) => <div key={text(revision.id)} className="flex flex-wrap items-center gap-2 rounded-md bg-muted/50 p-3 text-sm"><span>Revision {numeric(revision.version)}</span><Badge variant="outline">{text(revision.status)}</Badge><span className="text-xs text-muted-foreground">{rows(revision.report_grants).length} report dimensions</span>{revision.status === "draft" && <Button size="sm" disabled={busy} onClick={() => void run(() => publishPermissionRevision(text(profile.id), text(revision.id)), messages.permissions.success.revision_published)}><Check />Publish</Button>}</div>)}</div></div>)}</CardContent>
      </Card>

      <Card>
        <CardHeader><CardTitle>Assign account at Branch Detail</CardTitle><CardDescription>Select an existing account, Branch, and published Permission Profile revision. The server enforces same-Brand integrity.</CardDescription></CardHeader>
        <CardContent className="space-y-4">{Object.keys(assignmentValidation.fieldErrors).length > 0 && <FormValidationSummary errors={assignmentValidation.fieldErrors} fieldIds={assignmentFieldIds} />}<div className="grid gap-3 md:grid-cols-3"><SelectRows id={assignmentFieldIds.account} label="Account" value={userId} error={assignmentValidation.fieldErrors.account} onChange={(value) => { setUserId(value); assignmentValidation.clearFieldError("account") }} rows={accounts} valueKey="id" labelKey="account_name" /><SelectRows id={assignmentFieldIds.branch} label="Branch" value={branchId} error={assignmentValidation.fieldErrors.branch} onChange={(value) => { setBranchId(value); assignmentValidation.clearFieldError("branch") }} rows={branches} valueKey="id" labelKey="name" /><SelectRows id={assignmentFieldIds.revision} label="Published profile" value={revisionId} error={assignmentValidation.fieldErrors.revision} onChange={(value) => { setRevisionId(value); assignmentValidation.clearFieldError("revision") }} rows={revisions} valueKey="id" labelKey="profile_name" /></div><Button disabled={busy} onClick={assignProfile}><Plus />Assign account</Button><div className="space-y-2">{assignments.map((assignment) => <div key={text(assignment.id)} className="flex flex-wrap items-center gap-2 rounded-lg border p-3"><div className="min-w-0 flex-1"><p className="font-medium">{text(assignment.account_name)} → {text(assignment.branch_name)}</p><p className="text-xs text-muted-foreground">{text(assignment.permission_profile_name)} · revision {numeric(assignment.permission_profile_version)}</p></div><Badge variant="secondary">{text(assignment.status)}</Badge>{assignment.status !== "ended" && <Button variant="destructive" size="sm" disabled={busy} onClick={() => void run(() => endPermissionAssignment(text(assignment.id), "Removed from Permission Settings"), messages.permissions.success.assignment_ended)}><Trash2 />End</Button>}</div>)}</div></CardContent>
      </Card>
    </main>
  </div>
}

function stringList(value: unknown) { return Array.isArray(value) ? value.filter((item): item is string => typeof item === "string") : [] }

function permissionCapabilityGroups(value: unknown) {
  if (typeof value !== "object" || value === null || Array.isArray(value)) return []

  return Object.entries(asRecord(value)).flatMap(([groupName, entries]) => {
    if (!Array.isArray(entries)) return []
    const validEntries = entries.flatMap((entry): CapabilityMetadata[] => {
      if (typeof entry !== "object" || entry === null || Array.isArray(entry)) return []
      const candidate = asRecord(entry)
      const identifier = candidate.identifier
      const domain = candidate.domain
      const label = candidate.label
      const description = candidate.description
      if (typeof identifier !== "string" || typeof domain !== "string" ||
          typeof label !== "string" || typeof description !== "string" ||
          domain !== groupName || [identifier, domain, label, description].some((item) => item.trim() === "")) return []
      return [{ identifier, domain, label, description }]
    })
    if (validEntries.length === 0) return []
    return [{
      domain: groupName,
      slug: groupName.toLowerCase().replaceAll(/[^a-z0-9]+/g, "-"),
      entries: validEntries,
    }]
  })
}

function SelectField({ label, value, onChange, values }: { label: string; value: string; onChange: (value: string) => void; values: string[] }) {
  const id = `permission-${label.toLowerCase().replaceAll(" ", "-")}`
  return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><select id={id} className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={value} onChange={(event) => onChange(event.target.value)}>{values.map((item) => <option key={item} value={item}>{item.replaceAll("_", " ")}</option>)}</select></div>
}

function SelectRows({ id, label, value, error, onChange, rows: options, valueKey, labelKey }: { id: string; label: string; value: string; error?: string; onChange: (value: string) => void; rows: Row[]; valueKey: string; labelKey: string }) {
  return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><select id={id} className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={value} onChange={(event) => onChange(event.target.value)} aria-invalid={Boolean(error)} aria-describedby={error ? `${id}-error` : undefined}><option value="">Select…</option>{options.map((item) => <option key={text(item[valueKey])} value={text(item[valueKey])}>{text(item[labelKey])}</option>)}</select><FieldErrorMessage id={`${id}-error`} error={error} /></div>
}

export { PermissionSettingsPage }
