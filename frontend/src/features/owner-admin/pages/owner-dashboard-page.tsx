import {
  ArrowRight,
  Building2,
  ChartNoAxesCombined,
  CircleAlert,
  KeyRound,
  LayoutDashboard,
  RefreshCw,
  Settings2,
  UsersRound,
} from "lucide-react"
import { useCallback, useEffect, useState } from "react"
import { messages } from "@after-four/contracts"
import { Link } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { readOwnerDashboard } from "@/features/owner-admin/owner-api"
import { asRecord } from "@/lib/representation"

type Row = Record<string, unknown>

function rows(value: unknown) { return Array.isArray(value) ? value.map(asRecord) : [] }
function text(value: unknown) { return typeof value === "string" ? value : "—" }
function count(value: unknown) { return typeof value === "number" ? value : 0 }

function OwnerDashboardPage() {
  const [dashboard, setDashboard] = useState<Row | null>(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [message, setMessage] = useState<string | null>(null)

  const load = useCallback(async (announce = false) => {
    setLoading(true)
    setError(null)
    setMessage(null)
    try {
      setDashboard(await readOwnerDashboard())
      if (announce) setMessage(messages.owner_dashboard.success.refreshed)
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.owner_dashboard.errors.load_failed)
    } finally {
      setLoading(false)
    }
  }, [])

  // Load the authenticated Owner's server-resolved Brand summary after route admission.
  // oxlint-disable-next-line react/set-state-in-effect
  useEffect(() => { void load() }, [load])

  const brand = asRecord(dashboard?.brand ?? {})
  const branches = asRecord(dashboard?.branches ?? {})
  const workforce = asRecord(dashboard?.workforce ?? {})
  const permissions = asRecord(dashboard?.permissions ?? {})
  const attention = count(branches.suspended) + count(permissions.unassigned_accounts)

  return <div className="min-h-svh bg-background">
    <header className="sticky top-0 z-20 border-b bg-background/95 backdrop-blur">
      <div className="mx-auto flex min-h-16 max-w-7xl items-center gap-3 px-4 sm:px-6">
        <span className="grid size-10 place-items-center rounded-xl bg-primary/10 text-primary"><LayoutDashboard className="size-5" /></span>
        <div className="min-w-0 flex-1"><p className="font-semibold">Owner Dashboard</p><p className="truncate text-xs text-muted-foreground">{text(brand.name)}</p></div>
        <Button variant="outline" disabled={loading} onClick={() => void load(true)}><RefreshCw className={loading ? "animate-spin" : ""} /><span className="hidden sm:inline">Refresh</span></Button>
      </div>
    </header>

    <main className="mx-auto max-w-7xl space-y-6 p-4 sm:p-6 lg:p-8">
      {error && <Alert variant="destructive"><CircleAlert /><AlertTitle>{messages.common.errors.operation_failed_title}</AlertTitle><AlertDescription>{error}</AlertDescription></Alert>}
      {message && <Alert><AlertDescription>{message}</AlertDescription></Alert>}

      <section className="flex flex-col gap-4 rounded-2xl border bg-card p-5 sm:flex-row sm:items-end sm:justify-between sm:p-6">
        <div><p className="text-xs font-medium tracking-[0.16em] text-primary uppercase">Brand control plane</p><h1 className="mt-2 text-3xl font-semibold tracking-tight">{text(brand.name)}</h1><p className="mt-2 font-mono text-xs text-muted-foreground">{text(brand.id)}</p></div>
        <Badge variant={brand.status === "active" ? "default" : "secondary"} className="w-fit">{text(brand.status)}</Badge>
      </section>

      <section aria-label="Brand summary" className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">
        <Metric label="Branches" value={count(branches.total)} detail={`${count(branches.active)} active`} />
        <Metric label="Manager accounts" value={count(workforce.managers)} detail={`${count(workforce.active)} active accounts`} />
        <Metric label="Staff accounts" value={count(workforce.staff)} detail={`${count(workforce.total)} workforce total`} />
        <Metric label="Needs attention" value={attention} detail="Suspended Branches + unassigned accounts" attention={attention > 0} />
      </section>

      <section className="space-y-3">
        <div><h2 className="text-xl font-semibold">Management areas</h2><p className="text-sm text-muted-foreground">Configuration, access governance, and Brand-wide monitoring remain separate workflows.</p></div>
        <div className="grid gap-4 md:grid-cols-3">
          <AreaCard icon={Settings2} title="Brand administration" description="Create Branches and Manager/Staff accounts." href="/owner/administration" action="Open administration" />
          <AreaCard icon={KeyRound} title="Permission governance" description={`${count(permissions.profiles)} profiles · ${count(permissions.assigned_memberships)} active assignments`} href="/owner/settings/permissions" action="Open permission settings" />
          <AreaCard icon={ChartNoAxesCombined} title="Growth & maturity" description="Read authoritative Branch comparison, Customer/Loyalty totals, onboarding and named integration state." href="/owner/growth" action="Open growth" badge="Monitoring" />
        </div>
      </section>

      <section className="space-y-3">
        <div className="flex items-end justify-between gap-3"><div><h2 className="text-xl font-semibold">Branches</h2><p className="text-sm text-muted-foreground">Direct Brand children; operational execution stays with authorized workforce memberships.</p></div><Button asChild variant="outline" size="sm"><Link to="/owner/administration">Manage <ArrowRight /></Link></Button></div>
        <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
          {rows(branches.items).map((branch) => <Card key={text(branch.id)}><CardHeader className="pb-3"><div className="flex items-start justify-between gap-3"><span className="grid size-9 place-items-center rounded-lg bg-muted"><Building2 className="size-4" /></span><Badge variant={branch.status === "active" ? "secondary" : "outline"}>{text(branch.status)}</Badge></div><CardTitle className="pt-2 text-base">{text(branch.name)}</CardTitle><CardDescription>{text(branch.timezone_name)}</CardDescription></CardHeader></Card>)}
          {!loading && rows(branches.items).length === 0 && <Card className="sm:col-span-2 xl:col-span-3"><CardContent className="flex items-center gap-3 py-6 text-sm text-muted-foreground"><Building2 className="size-5" />No Branch has been created for this Brand.</CardContent></Card>}
        </div>
      </section>

      <Alert><UsersRound /><AlertTitle>Execution boundary</AlertTitle><AlertDescription>Owner governs Brand structure and delegation. POS, cash, preparation, orders, customers, and daily closing are executed through separately authenticated workforce accounts and explicit Branch Permission Profiles.</AlertDescription></Alert>
    </main>
  </div>
}

function Metric({ label, value, detail, attention = false }: { label: string; value: number; detail: string; attention?: boolean }) {
  return <Card><CardHeader className="pb-2"><CardDescription>{label}</CardDescription><CardTitle className={attention ? "text-3xl text-destructive" : "text-3xl"}>{value}</CardTitle></CardHeader><CardContent><p className="text-xs text-muted-foreground">{detail}</p></CardContent></Card>
}

function AreaCard({ icon: Icon, title, description, href, action, badge }: { icon: typeof Building2; title: string; description: string; href: string; action: string; badge?: string }) {
  return <Card className="flex flex-col"><CardHeader><div className="flex items-start justify-between gap-3"><span className="grid size-10 place-items-center rounded-xl bg-primary/10 text-primary"><Icon className="size-5" /></span>{badge && <Badge variant="outline">{badge}</Badge>}</div><CardTitle className="pt-2 text-lg">{title}</CardTitle><CardDescription>{description}</CardDescription></CardHeader><CardContent className="mt-auto"><Button asChild variant="outline" className="w-full justify-between"><Link to={href}>{action}<ArrowRight /></Link></Button></CardContent></Card>
}

export { OwnerDashboardPage }
