import { Building2, CheckCircle2, Plus, RefreshCw, ShieldAlert, UserPlus, UsersRound } from "lucide-react"
import { useCallback, useEffect, useState } from "react"
import { Navigate, useParams } from "react-router"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { asRecord, commandAdministration, readAdministration } from "@/features/platform-admin/platform-api"
import { platformNavigation } from "@/features/platform-admin/platform-navigation"

import type { FormEvent } from "react"
import type { PlatformSection } from "@/features/platform-admin/platform-navigation"

type Row = Record<string, unknown>
function rows(value: unknown): Row[] { return Array.isArray(value) ? value.map(asRecord) : [] }
function text(value: unknown) { return typeof value === "string" || typeof value === "number" ? String(value) : "—" }

const endpoint: Record<PlatformSection, string> = {
  overview: "overview",
  brands: "brands",
  owners: "owners",
  security: "security",
  notifications: "overview",
  audit: "audit-events",
  support: "support-access",
  settings: "settings",
  operations: "operations",
}

function PlatformAdministrationPage() {
  const params = useParams<{ section: string }>()
  const section = platformNavigation.some((item) => item.id === params.section) ? params.section as PlatformSection : null
  const [data, setData] = useState<Row>({})
  const [brandDetail, setBrandDetail] = useState<Row | null>(null)
  const [selectedBrandId, setSelectedBrandId] = useState("")
  const [name, setName] = useState("")
  const [slug, setSlug] = useState("")
  const [ownerId, setOwnerId] = useState("")
  const [password, setPassword] = useState("")
  const [passwordConfirmation, setPasswordConfirmation] = useState("")
  const [selectedOwnerIdentityId, setSelectedOwnerIdentityId] = useState("")
  const [busy, setBusy] = useState(false)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [message, setMessage] = useState<string | null>(null)

  const load = useCallback(async (preferredBrandId?: string) => {
    if (!section) return
    setLoading(true); setError(null)
    try {
      const payload = await readAdministration(endpoint[section])
      setData(payload)
      if (section === "brands") {
        const brandRows = rows(payload.brands)
        const brandId = preferredBrandId || selectedBrandId || text(brandRows[0]?.id)
        if (brandId !== "—") {
          setSelectedBrandId(brandId)
          setBrandDetail(await readAdministration(`brands/${brandId}`))
        } else setBrandDetail(null)
      }
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.platform_root.errors.platform_administration_load_failed)
    } finally { setLoading(false) }
  }, [section, selectedBrandId])

  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  async function run(
    action: () => Promise<Row>,
    success: string,
    preferredBrandId?: (result: Row) => string | undefined,
  ) {
    setBusy(true); setError(null); setMessage(null)
    try {
      const result = await action()
      const brandId = preferredBrandId?.(result)
      if (brandId) setSelectedBrandId(brandId)
      setMessage(success); setName(""); setSlug(""); setOwnerId(""); setPassword(""); setPasswordConfirmation(""); setSelectedOwnerIdentityId("")
      await load(brandId)
    } catch (caught: unknown) { setError(caught instanceof Error ? caught.message : messages.platform_root.errors.platform_administration_command_failed) }
    finally { setBusy(false) }
  }

  async function createBrand(event: FormEvent) {
    event.preventDefault()
    await run(
      () => commandAdministration("brands", "platform.brand.create", { name, slug }),
      messages.brand.success.created,
      (result) => {
        const id = asRecord(result.brand).id
        return typeof id === "string" ? id : undefined
      },
    )
  }

  async function createOwner(event: FormEvent) {
    event.preventDefault()
    await run(() => commandAdministration("owners", "platform.owner.create", { owner_id: ownerId, owner_name: name, password, password_confirmation: passwordConfirmation }), messages.owner.success.created)
  }

  async function selectBrand(brandId: string) {
    setSelectedBrandId(brandId); setSelectedOwnerIdentityId(""); setLoading(true)
    try { setBrandDetail(await readAdministration(`brands/${brandId}`)) }
    catch (caught: unknown) { setError(caught instanceof Error ? caught.message : messages.platform_root.errors.brand_detail_load_failed) }
    finally { setLoading(false) }
  }

  if (!section) return <Navigate to="/platform/administration/overview" replace />
  const brandRows = rows(data.brands)
  const ownerRows = rows(data.owners)
  const assignments = rows(brandDetail?.owner_assignments)
  const availableOwners = rows(brandDetail?.available_owners)

  return <div className="mx-auto max-w-[1400px] space-y-6 p-4 sm:p-6 lg:p-8">
    <div className="flex flex-col items-start justify-between gap-4 border-b border-white/8 pb-6 sm:flex-row sm:items-end"><div><p className="font-mono text-xs tracking-[0.18em] text-emerald-400 uppercase">Platform Root control plane</p><h1 className="mt-2 text-3xl font-semibold capitalize">{section.replaceAll("_", " ")}</h1><p className="mt-2 max-w-3xl text-sm text-slate-400">Root creates Owners and Brands independently, then assigns an existing Owner from Brand Detail. Branch and workforce creation are intentionally absent.</p></div><Button variant="outline" className="min-h-target" onClick={() => void load()} disabled={loading}><RefreshCw className={loading ? "animate-spin" : ""} />Refresh</Button></div>
    {error && <Alert variant="destructive"><ShieldAlert /><AlertTitle>{messages.common.errors.request_failed_title}</AlertTitle><AlertDescription>{error}</AlertDescription></Alert>}
    {message && <Alert className="border-emerald-400/25 bg-emerald-400/8 text-emerald-100"><CheckCircle2 /><AlertDescription>{message}</AlertDescription></Alert>}

    {section === "overview" && <MetricGrid counts={asRecord(data.counts ?? {})} />}

    {section === "brands" && <div className="grid gap-6 lg:grid-cols-[minmax(0,1fr)_minmax(24rem,1fr)]">
      <div className="space-y-6"><Card className="border-white/8 bg-[#151e22] text-slate-100"><CardHeader><CardTitle className="flex items-center gap-2"><Building2 className="size-5" />Create Brand</CardTitle><CardDescription className="text-slate-400">A Brand is created without an Organization, Owner, or Branch.</CardDescription></CardHeader><CardContent><form className="grid gap-4" onSubmit={(event) => void createBrand(event)}><Field label="Brand name" value={name} onChange={setName} /><Field label="Brand ID / slug" value={slug} onChange={setSlug} /><Button className="min-h-target" disabled={busy || !name.trim() || !slug.trim()}><Plus />Create Brand with TOTP step-up</Button></form></CardContent></Card><Card className="border-white/8 bg-[#151e22] text-slate-100"><CardHeader><CardTitle>Brands</CardTitle></CardHeader><CardContent className="space-y-2">{brandRows.map((brand) => <button key={text(brand.id)} type="button" onClick={() => void selectBrand(text(brand.id))} className="flex min-h-target w-full items-center justify-between rounded-lg border border-white/10 p-3 text-left hover:bg-white/5 focus-visible:outline-none focus-visible:ring-3 focus-visible:ring-emerald-400/50"><span><span className="block font-medium">{text(brand.name)}</span><span className="font-mono text-xs text-slate-400">{text(brand.slug)}</span></span><Badge>{text(brand.status)}</Badge></button>)}</CardContent></Card></div>
      <Card className="border-white/8 bg-[#151e22] text-slate-100"><CardHeader><CardTitle>Brand Detail → Owner assignment</CardTitle><CardDescription className="text-slate-400">Only existing unassigned Owners are eligible. The database prevents one Owner from belonging to two Brands.</CardDescription></CardHeader><CardContent className="space-y-4">{brandDetail ? <><div><p className="text-lg font-semibold">{text(asRecord(brandDetail.brand).name)}</p><p className="font-mono text-xs text-slate-400">{selectedBrandId}</p></div><div className="space-y-2">{assignments.map((assignment) => { const owner = asRecord(assignment.owner); return <div key={text(assignment.id)} className="rounded-lg border border-white/10 p-3"><p className="font-medium">{text(owner.display_name)}</p><p className="font-mono text-xs text-slate-400">{text(owner.owner_id)}</p></div> })}</div><div className="space-y-2"><Label htmlFor="available-owner">Existing unassigned Owner</Label><select id="available-owner" className="min-h-control w-full rounded-md border border-white/10 bg-[#151e22] px-3 text-sm" value={selectedOwnerIdentityId} onChange={(event) => setSelectedOwnerIdentityId(event.target.value)}><option value="">Select Owner…</option>{availableOwners.map((owner) => <option key={text(owner.id)} value={text(owner.id)}>{text(owner.display_name)} · {text(owner.owner_id)}</option>)}</select></div><Button className="min-h-target" disabled={busy || !selectedOwnerIdentityId} onClick={() => void run(() => commandAdministration(`brands/${selectedBrandId}/owners`, "platform.owner.brand_assignment.create", { owner_identity_id: selectedOwnerIdentityId }, { targetId: selectedBrandId }), messages.owner.success.assigned_to_brand)}><UserPlus />Assign existing Owner</Button></> : <p className="text-sm text-slate-400">Select a Brand.</p>}</CardContent></Card>
    </div>}

    {section === "owners" && <div className="grid gap-6 lg:grid-cols-2"><Card className="border-white/8 bg-[#151e22] text-slate-100"><CardHeader><CardTitle className="flex items-center gap-2"><UsersRound className="size-5" />Create Owner account</CardTitle><CardDescription className="text-slate-400">Creation is independent from Brand assignment. Owner MFA is not required.</CardDescription></CardHeader><CardContent><form className="grid gap-4" onSubmit={(event) => void createOwner(event)}><Field label="Owner ID" value={ownerId} onChange={setOwnerId} /><Field label="Owner name" value={name} onChange={setName} /><Field label="Initial password" type="password" value={password} onChange={setPassword} /><Field label="Confirm password" type="password" value={passwordConfirmation} onChange={setPasswordConfirmation} /><Button className="min-h-target" disabled={busy || password.length < 12 || password !== passwordConfirmation}><Plus />Create Owner with TOTP step-up</Button></form></CardContent></Card><Card className="border-white/8 bg-[#151e22] text-slate-100"><CardHeader><CardTitle>Owner directory</CardTitle></CardHeader><CardContent className="space-y-2">{ownerRows.map((owner) => <div key={text(owner.id)} className="flex items-center justify-between rounded-lg border border-white/10 p-3"><div><p className="font-medium">{text(owner.display_name)}</p><p className="font-mono text-xs text-slate-400">{text(owner.owner_id)}</p></div><div className="flex gap-2"><Badge>{text(owner.status)}</Badge><Badge variant="outline">{owner.assignment ? "assigned" : "unassigned"}</Badge></div></div>)}</CardContent></Card></div>}

    {!["overview", "brands", "owners"].includes(section) && <Card className="border-white/8 bg-[#151e22] text-slate-100"><CardHeader><CardTitle>Platform evidence</CardTitle><CardDescription>This view remains read-only in the reduced Root control plane.</CardDescription></CardHeader><CardContent><pre className="max-h-[60vh] overflow-auto whitespace-pre-wrap text-xs text-slate-400">{JSON.stringify(data, null, 2)}</pre></CardContent></Card>}
  </div>
}

function Field({ label, value, onChange, type = "text" }: { label: string; value: string; onChange: (value: string) => void; type?: string }) { const id = `field-${label.toLowerCase().replaceAll(" ", "-")}`; return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><Input id={id} className="min-h-control" type={type} value={value} onChange={(event) => onChange(event.target.value)} required /></div> }
function MetricGrid({ counts }: { counts: Row }) { return <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">{Object.entries(counts).map(([key, value]) => <Card key={key} className="border-white/8 bg-[#151e22] text-slate-100"><CardContent><p className="text-xs uppercase tracking-wide text-slate-500">{key.replaceAll("_", " ")}</p><p className="mt-3 text-3xl font-semibold">{text(value)}</p></CardContent></Card>)}</div> }

export { PlatformAdministrationPage }
