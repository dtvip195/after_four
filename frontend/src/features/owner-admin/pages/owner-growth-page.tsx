import { useCallback, useEffect, useState } from "react"
import { ArrowLeft, Building2, Cable, CheckCircle2, CircleAlert, RefreshCw, ShieldCheck } from "lucide-react"
import { useNavigate } from "react-router"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table"
import { useOwnerAuth } from "@/features/owner-admin/owner-auth-context"
import {
  commandOwnerAdministrationWithStepUp,
  readOwnerBrandBranches,
  readOwnerAdministration,
} from "@/features/owner-admin/owner-api"
import { asRecord } from "@/lib/representation"
import { formatVnd } from "@/features/pos/lib/format-vnd"

type Row = Record<string, unknown>
function rows(value: unknown) { return Array.isArray(value) ? value.map(asRecord) : [] }
function text(value: unknown) { return typeof value === "string" || typeof value === "number" ? String(value) : "—" }
function number(value: unknown) { return typeof value === "number" ? value : 0 }

function OwnerGrowthPage() {
  const navigate = useNavigate()
  const { commandReady } = useOwnerAuth()
  const [brandId, setBrandId] = useState("")
  const [branches, setBranches] = useState<Row[]>([])
  const [onboarding, setOnboarding] = useState<Row[]>([])
  const [integrations, setIntegrations] = useState<Row[]>([])
  const [overview, setOverview] = useState<Row>({})
  const [loading, setLoading] = useState(true)
  const [busy, setBusy] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)
  const [message, setMessage] = useState<string | null>(null)

  const load = useCallback(async () => {
    setLoading(true); setError(null)
    try {
      const dashboard = await readOwnerAdministration("dashboard")
      const membership = rows(dashboard.memberships)[0]
      const brand = membership ? asRecord(membership.brand) : {}
      const id = typeof brand.id === "string" ? brand.id : ""
      if (!id) throw new Error(messages.brand.errors.active_membership_missing)
      setBrandId(id)
      const [branchPayload, onboardingPayload, integrationPayload, overviewPayload] = await Promise.all([
        readOwnerBrandBranches(),
        readOwnerAdministration(`branch-onboarding?brand_id=${encodeURIComponent(id)}`),
        readOwnerAdministration(`integrations?brand_id=${encodeURIComponent(id)}`),
        readOwnerAdministration(`growth-overview?brand_id=${encodeURIComponent(id)}`),
      ])
      setBranches(rows(branchPayload.branches))
      setOnboarding(rows(onboardingPayload.onboarding))
      setIntegrations(rows(integrationPayload.integrations))
      setOverview(overviewPayload)
    } catch (caught: unknown) { setError(caught instanceof Error ? caught.message : messages.brand.errors.growth_control_plane_load_failed) }
    finally { setLoading(false) }
  }, [])

  // Load the Owner-scoped control plane after authentication establishes the route.
  // oxlint-disable-next-line react/set-state-in-effect
  useEffect(() => { void load() }, [load])

  async function run(slot: string, command: () => Promise<unknown>, success: string) {
    setBusy(slot); setError(null); setMessage(null)
    try { await command(); setMessage(success); await load() }
    catch (caught: unknown) { setError(caught instanceof Error ? caught.message : messages.common.errors.request_failed) }
    finally { setBusy(null) }
  }

  const growthRows = rows(overview.branches)
  const totals = asRecord(overview.totals ?? {})

  return <div className="min-h-svh bg-background"><header className="sticky top-0 z-20 border-b bg-background/95 backdrop-blur"><div className="mx-auto flex h-16 max-w-[1500px] items-center gap-3 px-4 sm:px-6"><Button size="icon" variant="ghost" aria-label="Trở về Brand Administration" onClick={() => navigate("/owner/administration")}><ArrowLeft /></Button><span className="grid size-9 place-items-center rounded-lg bg-primary/10 text-primary"><Building2 /></span><div><p className="font-semibold">Growth & Platform Maturity</p><p className="text-xs text-muted-foreground">Branch onboarding · Integrations · comparison</p></div><Badge variant={commandReady ? "default" : "secondary"} className="ml-auto">{commandReady ? "Commands ready" : "Read only"}</Badge></div></header>
    <main className="mx-auto max-w-[1500px] space-y-6 p-4 sm:p-6 lg:p-8">
      <div className="flex items-end justify-between gap-3"><div><p className="text-xs tracking-[0.16em] text-primary uppercase">Stage E Owner control plane</p><h1 className="mt-2 text-3xl font-semibold tracking-tight">Scale safely across Branches</h1><p className="mt-2 max-w-3xl text-sm text-muted-foreground">Owner-created Branches fail closed in suspended onboarding. Provider configuration and delivery-ledger state are visible without exposing secrets; worker readiness requires independent health evidence.</p></div><Button variant="outline" disabled={loading} onClick={() => void load()}><RefreshCw className={loading ? "animate-spin" : ""} />Refresh</Button></div>
      {error && <Alert variant="destructive"><CircleAlert /><AlertTitle>{messages.common.errors.operation_failed_title}</AlertTitle><AlertDescription>{error}</AlertDescription></Alert>}
      {message && <Alert><CheckCircle2 /><AlertTitle>Đã ghi nhận</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}
      <div className="grid gap-3 sm:grid-cols-3"><Metric title="Active customers" value={text(totals.active_customers)} /><Metric title="Open privacy cases" value={text(totals.open_privacy_cases)} /><Metric title="Outstanding points" value={text(totals.outstanding_loyalty_points)} /></div>
      <section className="space-y-3"><div><h2 className="text-xl font-semibold">Branch onboarding</h2><p className="text-sm text-muted-foreground">Operating settings alone are insufficient: Manager assignment, published menu và local assortment đều phải tồn tại thật.</p></div>{onboarding.length === 0 ? <Alert><AlertTitle>Không có hồ sơ onboarding mới</AlertTitle><AlertDescription>Existing Branches là legacy operational state; hệ thống không bịa lại checklist lịch sử. Branch mới do Owner tạo sẽ xuất hiện ở đây.</AlertDescription></Alert> : <div className="grid gap-4 xl:grid-cols-2">{onboarding.map((profile) => <BranchOnboardingCard key={String(profile.id)} brandId={brandId} profile={profile} branch={branches.find((branch) => branch.id === profile.branch_id) ?? {}} commandReady={commandReady} busy={busy} run={run} />)}</div>}</section>
      <Card><CardHeader><CardTitle>Branch performance comparison</CardTitle><CardDescription>Authoritative operational facts only; no invented targets or benchmark claims.</CardDescription></CardHeader><CardContent><Table><TableHeader><TableRow><TableHead>Branch</TableHead><TableHead className="text-right">Customers created</TableHead><TableHead className="text-right">Orders</TableHead><TableHead className="text-right">Gross sales</TableHead><TableHead className="text-right">Loyalty</TableHead><TableHead className="text-right">Paid</TableHead><TableHead className="text-right">Refunded</TableHead></TableRow></TableHeader><TableBody>{growthRows.map((row) => { const branch = asRecord(row.branch); return <TableRow key={String(branch.id)}><TableCell><span className="font-medium">{text(branch.name)}</span><Badge variant="outline" className="ml-2">{text(branch.status)}</Badge></TableCell><TableCell className="text-right">{text(row.customer_profiles_created)}</TableCell><TableCell className="text-right">{text(row.orders)}</TableCell><TableCell className="text-right">{formatVnd(String(number(row.gross_sales_vnd)))}</TableCell><TableCell className="text-right">{formatVnd(String(number(row.loyalty_redemption_vnd)))}</TableCell><TableCell className="text-right">{formatVnd(String(number(row.successful_payment_vnd)))}</TableCell><TableCell className="text-right">{formatVnd(String(number(row.refunded_vnd)))}</TableCell></TableRow> })}</TableBody></Table>{growthRows.length === 0 && <p className="py-6 text-center text-sm text-muted-foreground">Chưa có Branch trong Brand.</p>}</CardContent></Card>
      <section className="space-y-3"><div><h2 className="text-xl font-semibold">Named integrations</h2><p className="text-sm text-muted-foreground">Chỉ Resend email đã có adapter, webhook, retry và delivery ledger. Các capability chưa có named provider vẫn bị gate.</p></div><div className="grid gap-4 lg:grid-cols-2">{integrations.map((integration) => <IntegrationCard key={String(integration.code)} integration={integration} />)}</div></section>
    </main>
  </div>
}

function BranchOnboardingCard({ brandId, profile, branch, commandReady, busy, run }: {
  brandId: string; profile: Row; branch: Row; commandReady: boolean; busy: string | null
  run: (slot: string, command: () => Promise<unknown>, success: string) => Promise<void>
}) {
  const current = asRecord(profile.operational_settings ?? {})
  const prerequisites = asRecord(profile.prerequisites ?? {})
  const [serviceMode, setServiceMode] = useState(typeof current.service_mode === "string" ? current.service_mode : "counter_service")
  const [openingTime, setOpeningTime] = useState(typeof current.opening_time === "string" ? current.opening_time : "07:00")
  const [closingTime, setClosingTime] = useState(typeof current.closing_time === "string" ? current.closing_time : "22:00")
  const id = String(profile.branch_id)
  const version = number(profile.version)
  const settings = { service_mode: serviceMode, opening_time: openingTime, closing_time: closingTime }
  const configureInput = { brand_id: brandId, id, settings, expected_version: version }
  const transitionInput = { brand_id: brandId, id, expected_version: version }
  const ready = profile.ready === true
  return <Card><CardHeader><div className="flex items-start justify-between gap-3"><div><CardTitle>{text(branch.name)}</CardTitle><CardDescription>{text(branch.timezone_name)} · Branch {text(branch.status)}</CardDescription></div><Badge variant={profile.onboarding_status === "active" ? "default" : "secondary"}>{text(profile.onboarding_status)}</Badge></div></CardHeader><CardContent className="space-y-4"><div className="grid gap-2 sm:grid-cols-2">{Object.entries(prerequisites).map(([key, value]) => <div key={key} className="flex items-center gap-2 text-sm">{value === true ? <CheckCircle2 className="size-4 text-emerald-600" /> : <CircleAlert className="size-4 text-amber-600" />}<span>{key.replaceAll("_", " ")}</span></div>)}</div><div className="grid gap-3 sm:grid-cols-3"><Field label="Service mode" value={serviceMode} onChange={setServiceMode} /><Field label="Opening" value={openingTime} onChange={setOpeningTime} type="time" /><Field label="Closing" value={closingTime} onChange={setClosingTime} type="time" /></div><div className="flex flex-wrap gap-2"><Button variant="outline" disabled={!commandReady || busy !== null} onClick={() => void run(`configure:${id}`, () => commandOwnerAdministrationWithStepUp(`branches/${id}/onboarding`, configureInput, "platform.owner.branch.configure", id, { resource_type: "branch_onboarding", resource_reference: id, approval_decision: "configure", attributes: configureInput }, "PATCH", version), messages.brand.success.branch_settings_verified)}><ShieldCheck />Verify & save</Button>{profile.onboarding_status !== "active" && <Button disabled={!commandReady || busy !== null || !ready} onClick={() => void run(`activate:${id}`, () => commandOwnerAdministrationWithStepUp(`branches/${id}/activation`, transitionInput, "platform.owner.branch.activate", id, { resource_type: "branch_onboarding", resource_reference: id, approval_decision: "activate", attributes: transitionInput }, "POST", version), messages.brand.success.branch_activated)}>Activate</Button>}{profile.onboarding_status === "active" && <Button variant="destructive" disabled={!commandReady || busy !== null} onClick={() => void run(`suspend:${id}`, () => commandOwnerAdministrationWithStepUp(`branches/${id}/suspension`, transitionInput, "platform.owner.branch.suspend", id, { resource_type: "branch_onboarding", resource_reference: id, approval_decision: "suspend", attributes: transitionInput }, "POST", version), messages.brand.success.branch_suspended)}>Suspend</Button>}</div></CardContent></Card>
}

function IntegrationCard({ integration }: { integration: Row }) {
  const configuration = asRecord(integration.configuration ?? {})
  const operations = integration.operations ? asRecord(integration.operations) : null
  return <Card><CardHeader><div className="flex items-start justify-between gap-3"><div><CardTitle className="flex items-center gap-2"><Cable className="size-4" />{text(integration.code)}</CardTitle><CardDescription>Provider: {text(integration.provider)}</CardDescription></div><Badge variant={integration.status === "enabled" ? "default" : "secondary"}>{text(integration.status)}</Badge></div></CardHeader><CardContent className="space-y-3">{integration.reason ? <p className="text-sm text-muted-foreground">{text(integration.reason)}</p> : <><div className="grid grid-cols-2 gap-2 text-sm">{Object.entries(configuration).map(([key, value]) => <div key={key} className="rounded-md border p-2"><span className="text-xs text-muted-foreground">{key.replaceAll("_", " ")}</span><p>{text(value)}</p></div>)}</div>{operations && <p className="text-xs text-muted-foreground">Overdue {text(operations.overdue_delivery_count)} · stale leases {text(operations.stale_lease_count)} · orphaned events {text(operations.orphaned_provider_event_count)} · suppressions {text(operations.active_suppression_count)}</p>}</>}</CardContent></Card>
}

function Field({ label, value, onChange, type = "text" }: { label: string; value: string; onChange: (value: string) => void; type?: string }) { const id = `branch-${label.toLowerCase().replaceAll(" ", "-")}`; return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><Input id={id} type={type} value={value} onChange={(event) => onChange(event.target.value)} /></div> }
function Metric({ title, value }: { title: string; value: string }) { return <Card><CardHeader className="pb-2"><CardDescription>{title}</CardDescription><CardTitle className="numeric-data text-3xl">{value}</CardTitle></CardHeader></Card> }

export { OwnerGrowthPage }
