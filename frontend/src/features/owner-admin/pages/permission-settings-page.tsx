import { ArrowLeft, Check, Plus, RefreshCw, ShieldCheck, Trash2 } from "lucide-react"
import { useCallback, useEffect, useMemo, useState } from "react"
import { Link } from "react-router"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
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

type Row = Record<string, unknown>
type Settings = Awaited<ReturnType<typeof readPermissionSettings>>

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

  const load = useCallback(async () => {
    setError(null)
    try { setSettings(await readPermissionSettings()) }
    catch (caught: unknown) { setError(caught instanceof Error ? caught.message : messages.permissions.errors.permission_settings_load_failed) }
  }, [])
  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  const capabilities = useMemo(() => {
    if (!settings) return []
    const grouped = asRecord(settings.catalogue.capabilities)
    return Object.values(grouped).flatMap((value) => Array.isArray(value) ? value.filter((item): item is string => typeof item === "string") : [])
  }, [settings])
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
    setSelectedCapabilities((current) => {
      const next = new Set(current)
      if (next.has(capability)) next.delete(capability)
      else next.add(capability)
      return next
    })
  }

  return <div className="min-h-svh bg-background">
    <header className="sticky top-0 z-20 border-b bg-background/95 backdrop-blur">
      <div className="mx-auto flex min-h-16 max-w-7xl items-center gap-3 px-4 sm:px-6">
        <Button asChild variant="ghost" size="icon"><Link to="/owner/administration" aria-label="Back to Owner Platform"><ArrowLeft /></Link></Button>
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
          <div className="grid gap-4 md:grid-cols-2"><div className="space-y-2"><Label htmlFor="profile-name">Profile name</Label><Input id="profile-name" value={name} onChange={(event) => setName(event.target.value)} /></div><div className="space-y-2"><Label htmlFor="profile-description">Description</Label><Textarea id="profile-description" value={description} onChange={(event) => setDescription(event.target.value)} /></div></div>
          <fieldset className="space-y-3"><legend className="text-sm font-medium">Explicit capabilities</legend><div className="grid gap-2 sm:grid-cols-2 lg:grid-cols-3">{capabilities.map((capability) => <label key={capability} className="flex items-start gap-2 rounded-lg border p-3 text-sm"><input type="checkbox" className="mt-1" checked={selectedCapabilities.has(capability)} onChange={() => toggleCapability(capability)} /><span className="break-all font-mono text-xs">{capability}</span></label>)}</div></fieldset>
          <fieldset className="space-y-3 rounded-lg border p-4"><label className="flex items-center gap-2 font-medium"><input type="checkbox" checked={includeReportGrant} onChange={(event) => setIncludeReportGrant(event.target.checked)} />Add report dimension grant</label><div className="grid gap-3 md:grid-cols-3"><SelectField label="Category" value={reportCategory} onChange={setReportCategory} values={stringList(settings?.catalogue.report_categories)} /><SelectField label="Period" value={periodScope} onChange={setPeriodScope} values={stringList(settings?.catalogue.period_scopes)} /><SelectField label="Branch scope" value={branchScope} onChange={setBranchScope} values={stringList(settings?.catalogue.branch_scopes)} /></div><p className="text-xs text-muted-foreground">“All report types” affects category only; it never expands period or Branch scope.</p></fieldset>
          <Button disabled={busy || !name.trim() || !description.trim() || selectedCapabilities.size === 0} onClick={() => void run(() => createPermissionProfile({ name, description, capabilityCodes: Array.from(selectedCapabilities), reportGrants: includeReportGrant ? [{ report_category: reportCategory, period_scope: periodScope, branch_scope: branchScope }] : [] }), messages.permissions.success.draft_created)}><Plus />Create draft</Button>
        </CardContent>
      </Card>

      <Card>
        <CardHeader><CardTitle>Profiles and revisions</CardTitle><CardDescription>Publishing a new revision supersedes the previous published revision without silently changing existing assignments.</CardDescription></CardHeader>
        <CardContent className="space-y-3">{profiles.map((profile) => <div key={text(profile.id)} className="rounded-lg border p-4"><div className="flex flex-wrap items-center gap-2"><p className="font-semibold">{text(profile.name)}</p><Badge>{text(profile.status)}</Badge></div><p className="mt-1 text-sm text-muted-foreground">{text(profile.description)}</p><div className="mt-3 space-y-2">{rows(profile.revisions).map((revision) => <div key={text(revision.id)} className="flex flex-wrap items-center gap-2 rounded-md bg-muted/50 p-3 text-sm"><span>Revision {numeric(revision.version)}</span><Badge variant="outline">{text(revision.status)}</Badge><span className="text-xs text-muted-foreground">{rows(revision.report_grants).length} report dimensions</span>{revision.status === "draft" && <Button size="sm" disabled={busy} onClick={() => void run(() => publishPermissionRevision(text(profile.id), text(revision.id)), messages.permissions.success.revision_published)}><Check />Publish</Button>}</div>)}</div></div>)}</CardContent>
      </Card>

      <Card>
        <CardHeader><CardTitle>Assign account at Branch Detail</CardTitle><CardDescription>Select an existing account, Branch, and published Permission Profile revision. The server enforces same-Brand integrity.</CardDescription></CardHeader>
        <CardContent className="space-y-4"><div className="grid gap-3 md:grid-cols-3"><SelectRows label="Account" value={userId} onChange={setUserId} rows={accounts} valueKey="id" labelKey="account_name" /><SelectRows label="Branch" value={branchId} onChange={setBranchId} rows={branches} valueKey="id" labelKey="name" /><SelectRows label="Published profile" value={revisionId} onChange={setRevisionId} rows={revisions} valueKey="id" labelKey="profile_name" /></div><Button disabled={busy || !userId || !branchId || !revisionId} onClick={() => void run(() => assignPermissionProfile({ userId, branchId, permissionProfileRevisionId: revisionId }), messages.permissions.success.account_assigned)}><Plus />Assign account</Button><div className="space-y-2">{assignments.map((assignment) => <div key={text(assignment.id)} className="flex flex-wrap items-center gap-2 rounded-lg border p-3"><div className="min-w-0 flex-1"><p className="font-medium">{text(assignment.account_name)} → {text(assignment.branch_name)}</p><p className="text-xs text-muted-foreground">{text(assignment.permission_profile_name)} · revision {numeric(assignment.permission_profile_version)}</p></div><Badge variant="secondary">{text(assignment.status)}</Badge>{assignment.status !== "ended" && <Button variant="destructive" size="sm" disabled={busy} onClick={() => void run(() => endPermissionAssignment(text(assignment.id), "Removed from Permission Settings"), messages.permissions.success.assignment_ended)}><Trash2 />End</Button>}</div>)}</div></CardContent>
      </Card>
    </main>
  </div>
}

function stringList(value: unknown) { return Array.isArray(value) ? value.filter((item): item is string => typeof item === "string") : [] }

function SelectField({ label, value, onChange, values }: { label: string; value: string; onChange: (value: string) => void; values: string[] }) {
  const id = `permission-${label.toLowerCase().replaceAll(" ", "-")}`
  return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><select id={id} className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={value} onChange={(event) => onChange(event.target.value)}>{values.map((item) => <option key={item} value={item}>{item.replaceAll("_", " ")}</option>)}</select></div>
}

function SelectRows({ label, value, onChange, rows: options, valueKey, labelKey }: { label: string; value: string; onChange: (value: string) => void; rows: Row[]; valueKey: string; labelKey: string }) {
  const id = `assignment-${label.toLowerCase().replaceAll(" ", "-")}`
  return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><select id={id} className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={value} onChange={(event) => onChange(event.target.value)}><option value="">Select…</option>{options.map((item) => <option key={text(item[valueKey])} value={text(item[valueKey])}>{text(item[labelKey])}</option>)}</select></div>
}

export { PermissionSettingsPage }
