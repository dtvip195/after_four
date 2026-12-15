import { Building2, LogOut, Plus, Settings2, UsersRound } from "lucide-react"
import { useCallback, useEffect, useState } from "react"
import { messages } from "@after-four/contracts"
import { Link, useNavigate } from "react-router"

import { Alert, AlertDescription } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { useOwnerAuth } from "@/features/owner-admin/owner-auth-context"
import {
  createOwnerBrandAccount,
  createOwnerBrandBranch,
  readOwnerBrandAccounts,
  readOwnerBrandBranches,
} from "@/features/owner-admin/owner-api"
import { asRecord } from "@/lib/representation"

type Row = Record<string, unknown>

function rows(value: unknown): Row[] {
  return Array.isArray(value) ? value.map(asRecord) : []
}

function text(value: unknown) {
  return typeof value === "string" ? value : "—"
}

function OwnerPlatformPage() {
  const { session, signOut } = useOwnerAuth()
  const navigate = useNavigate()
  const [branches, setBranches] = useState<Row[]>([])
  const [accounts, setAccounts] = useState<Row[]>([])
  const [branchName, setBranchName] = useState("")
  const [timezoneName, setTimezoneName] = useState("Asia/Ho_Chi_Minh")
  const [accountId, setAccountId] = useState("")
  const [accountName, setAccountName] = useState("")
  const [classification, setClassification] = useState<"manager" | "staff">("staff")
  const [password, setPassword] = useState("")
  const [passwordConfirmation, setPasswordConfirmation] = useState("")
  const [busy, setBusy] = useState(false)
  const [message, setMessage] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)

  const load = useCallback(async () => {
    setError(null)
    try {
      const [branchPayload, accountPayload] = await Promise.all([
        readOwnerBrandBranches(),
        readOwnerBrandAccounts(),
      ])
      setBranches(rows(branchPayload.branches))
      setAccounts(rows(accountPayload.accounts))
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.brand.errors.brand_administration_load_failed)
    }
  }, [])

  useEffect(() => { queueMicrotask(() => { void load() }) }, [load])

  async function createBranch() {
    setBusy(true); setError(null); setMessage(null)
    try {
      await createOwnerBrandBranch(branchName, timezoneName)
      setBranchName("")
      setMessage(messages.branch.success.created)
      await load()
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.branch.errors.branch_creation_failed)
    } finally { setBusy(false) }
  }

  async function createAccount() {
    setBusy(true); setError(null); setMessage(null)
    try {
      await createOwnerBrandAccount({
        accountId, accountName, classification, password, passwordConfirmation,
      })
      setAccountId(""); setAccountName(""); setPassword(""); setPasswordConfirmation("")
      setMessage(messages.workforce.success.account_created)
      await load()
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : messages.workforce.errors.workforce_account_creation_failed)
    } finally { setBusy(false) }
  }

  return <div className="min-h-svh bg-background">
    <header className="sticky top-0 z-20 border-b bg-background/95 backdrop-blur">
      <div className="mx-auto flex min-h-16 max-w-7xl items-center gap-3 px-4 sm:px-6">
        <UsersRound className="size-5 text-primary" />
        <div className="min-w-0 flex-1"><p className="font-semibold">Owner Platform</p><p className="truncate text-xs text-muted-foreground">Brand {session?.brandId}</p></div>
        <Button asChild variant="outline"><Link to="/owner/settings/permissions"><Settings2 />Permission Settings</Link></Button>
        <Button variant="ghost" onClick={() => void signOut().then(() => navigate("/owner/sign-in"))}><LogOut />Sign out</Button>
      </div>
    </header>
    <main className="mx-auto grid max-w-7xl gap-6 p-4 sm:p-6 lg:grid-cols-2">
      {error && <Alert variant="destructive" className="lg:col-span-2"><AlertDescription>{error}</AlertDescription></Alert>}
      {message && <Alert className="lg:col-span-2"><AlertDescription>{message}</AlertDescription></Alert>}

      <Card>
        <CardHeader><CardTitle className="flex items-center gap-2"><Building2 className="size-5" />Branches</CardTitle><CardDescription>Branches belong directly to the current Brand. Platform Root cannot create them.</CardDescription></CardHeader>
        <CardContent className="space-y-4">
          <form className="grid gap-3 sm:grid-cols-2" onSubmit={(event) => { event.preventDefault(); void createBranch() }}>
            <div className="space-y-2"><Label htmlFor="branch-name">Branch name</Label><Input id="branch-name" value={branchName} onChange={(event) => setBranchName(event.target.value)} required /></div>
            <div className="space-y-2"><Label htmlFor="branch-timezone">IANA timezone</Label><Input id="branch-timezone" value={timezoneName} onChange={(event) => setTimezoneName(event.target.value)} required /></div>
            <Button className="sm:col-span-2" disabled={busy || !branchName.trim() || !timezoneName.trim()}><Plus />Create Branch</Button>
          </form>
          <div className="space-y-2">{branches.map((branch) => <div key={text(branch.id)} className="flex items-center justify-between rounded-lg border p-3"><div><p className="font-medium">{text(branch.name)}</p><p className="text-xs text-muted-foreground">{text(branch.timezone_name)}</p></div><Badge variant="secondary">{text(branch.status)}</Badge></div>)}</div>
        </CardContent>
      </Card>

      <Card>
        <CardHeader><CardTitle className="flex items-center gap-2"><UsersRound className="size-5" />Manager & Staff accounts</CardTitle><CardDescription>Both classifications use this shared provisioning flow. Classification never grants authority by itself.</CardDescription></CardHeader>
        <CardContent className="space-y-4">
          <form className="grid gap-3 sm:grid-cols-2" onSubmit={(event) => { event.preventDefault(); void createAccount() }}>
            <div className="space-y-2"><Label htmlFor="account-id">Account ID</Label><Input id="account-id" value={accountId} onChange={(event) => setAccountId(event.target.value)} required /></div>
            <div className="space-y-2"><Label htmlFor="account-name">Account name</Label><Input id="account-name" value={accountName} onChange={(event) => setAccountName(event.target.value)} required /></div>
            <div className="space-y-2"><Label htmlFor="account-classification">Classification</Label><select id="account-classification" className="h-9 w-full rounded-md border bg-background px-3 text-sm" value={classification} onChange={(event) => setClassification(event.target.value as "manager" | "staff")}><option value="manager">Manager</option><option value="staff">Staff</option></select></div>
            <div />
            <div className="space-y-2"><Label htmlFor="account-password">Password</Label><Input id="account-password" type="password" autoComplete="new-password" value={password} onChange={(event) => setPassword(event.target.value)} required /></div>
            <div className="space-y-2"><Label htmlFor="account-password-confirmation">Confirm password</Label><Input id="account-password-confirmation" type="password" autoComplete="new-password" value={passwordConfirmation} onChange={(event) => setPasswordConfirmation(event.target.value)} required /></div>
            <Button className="sm:col-span-2" disabled={busy || password.length < 12 || password !== passwordConfirmation}><Plus />Create account</Button>
          </form>
          <div className="space-y-2">{accounts.map((account) => <div key={text(account.id)} className="flex items-center justify-between rounded-lg border p-3"><div><p className="font-medium">{text(account.account_name)}</p><p className="font-mono text-xs text-muted-foreground">{text(account.account_id)}</p></div><div className="flex gap-2"><Badge variant="outline">{text(account.classification)}</Badge><Badge variant="secondary">{text(account.status)}</Badge></div></div>)}</div>
        </CardContent>
      </Card>
    </main>
  </div>
}

export { OwnerPlatformPage }
