import { KeyRound, ShieldAlert } from "lucide-react"
import { useState } from "react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import {
  readRootBootstrapStatus,
  registerRootBootstrapFactor,
  verifyExistingRootBootstrapCredential,
} from "@/features/platform-admin/platform-api"

type RecoveryMaterial = { custodianLabel: string; recoveryCode: string }

function parseRecoveryMaterials(value: unknown): RecoveryMaterial[] {
  if (!Array.isArray(value)) return []
  return value.flatMap((entry) => {
    if (typeof entry !== "object" || entry === null || Array.isArray(entry)) return []
    const item = entry as Record<string, unknown>
    return typeof item.custodian_label === "string" && typeof item.recovery_code === "string"
      ? [{ custodianLabel: item.custodian_label, recoveryCode: item.recovery_code }]
      : []
  })
}

function PlatformBootstrapPage() {
  const [token, setToken] = useState("")
  const [nickname, setNickname] = useState("Primary security key")
  const [factorCount, setFactorCount] = useState<number | null>(null)
  const [existingCredentialAssertionAvailable, setExistingCredentialAssertionAvailable] = useState(false)
  const [recoveryMaterials, setRecoveryMaterials] = useState<RecoveryMaterial[]>([])
  const [message, setMessage] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  async function validateToken(value = token) {
    setBusy(true); setMessage(null); setFactorCount(null); setExistingCredentialAssertionAvailable(false)
    try {
      const status = await readRootBootstrapStatus(value)
      setFactorCount(status.factorCount)
      setExistingCredentialAssertionAvailable(status.existingCredentialAssertionAvailable)
    } catch (reason: unknown) {
      setMessage(reason instanceof Error ? reason.message : "Bootstrap authorization could not be verified.")
    } finally { setBusy(false) }
  }

  async function register() {
    setBusy(true); setMessage(null)
    try {
      const result = await registerRootBootstrapFactor(token, nickname)
      if (typeof result.factor_count !== "number" || !Number.isInteger(result.factor_count)) {
        throw new Error("The server returned an invalid Root factor count.")
      }
      const count = result.factor_count
      setFactorCount(count)
      if (Array.isArray(result.recovery_materials)) {
        const materials = parseRecoveryMaterials(result.recovery_materials)
        if (materials.length === 2) setRecoveryMaterials(materials)
        else setMessage("Root activated, but the recovery material response was incomplete. Stop and contact the platform security operator.")
      } else { setMessage("Factor registered. Register a distinct non-backup cross-platform credential to activate Root."); setNickname("Roaming recovery credential") }
    } catch (reason: unknown) { setMessage(reason instanceof Error ? reason.message : "Registration failed."); setFactorCount(null) }
    finally { setBusy(false) }
  }

  async function verifyExistingCredential() {
    setBusy(true); setMessage(null)
    try {
      const result = await verifyExistingRootBootstrapCredential(token)
      const materials = parseRecoveryMaterials(result.recovery_materials)
      if (result.activated !== true || materials.length !== 2) {
        throw new Error("Root activation did not return the complete dual-custodian recovery material.")
      }
      setRecoveryMaterials(materials)
    } catch (reason: unknown) {
      setMessage(reason instanceof Error ? reason.message : "Existing authenticator verification failed.")
    } finally { setBusy(false) }
  }

  return <main className="grid min-h-svh place-items-center bg-[#101619] p-6 text-slate-100"><Card className="w-full max-w-xl border border-white/10 bg-[#172024] text-slate-100 ring-0"><CardHeader><div className="mb-3 flex size-11 items-center justify-center rounded-xl bg-amber-400/10 text-amber-300"><ShieldAlert aria-hidden="true" /></div><CardTitle className="text-2xl">Root bootstrap ceremony</CardTitle><CardDescription className="text-slate-400">Continue the server-authorized enrollment. Root activates only after the approved WebAuthn factor policy is satisfied.</CardDescription></CardHeader><CardContent className="space-y-5">
    {recoveryMaterials.length === 2 ? <Alert className="border-emerald-400/30 bg-emerald-400/10 text-emerald-50"><KeyRound /><AlertTitle>Root activated — separate these codes now</AlertTitle><AlertDescription><p className="mt-2">Give each code to a different custodian and store it offline. Both codes are required for total-factor-loss recovery and neither will be shown again.</p><div className="mt-4 space-y-3">{recoveryMaterials.map((material) => <div key={material.custodianLabel} className="rounded bg-black/30 p-3"><p className="mb-2 font-mono text-xs tracking-wide text-emerald-300 uppercase">{material.custodianLabel}</p><code className="block break-all font-mono text-emerald-100">{material.recoveryCode}</code></div>)}</div></AlertDescription></Alert> : <>
      <div className="space-y-2"><Label htmlFor="bootstrap-token">One-time bootstrap token</Label><Input id="bootstrap-token" type="password" autoComplete="off" value={token} onChange={(event) => { setToken(event.target.value); setFactorCount(null); setExistingCredentialAssertionAvailable(false); setMessage(null) }} /></div>
      <Button type="button" variant="outline" className="h-11 w-full" disabled={busy || !token} onClick={() => void validateToken()}>{busy ? "Validating authorization…" : "Validate bootstrap token"}</Button>
      {factorCount !== null && <p role="status" aria-atomic="true" className="rounded-md border border-emerald-400/20 bg-emerald-400/10 p-3 text-sm text-emerald-100">{existingCredentialAssertionAvailable ? `${factorCount} existing authenticators are available. Verify one to complete this Development-only bootstrap.` : `${factorCount} factors already registered. Next registration: Factor ${factorCount + 1}.`}</p>}
      {!existingCredentialAssertionAvailable && <div className="space-y-2"><Label htmlFor="factor-name">Factor label</Label><Input id="factor-name" value={nickname} onChange={(event) => setNickname(event.target.value)} /></div>}
      {message && <Alert role="alert"><AlertTitle>{factorCount === null ? "Bootstrap authorization" : "Authenticator verification"}</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}
      {existingCredentialAssertionAvailable
        ? <Button className="h-11 w-full bg-emerald-400 text-[#102019] hover:bg-emerald-300" disabled={busy || factorCount === null || !token} onClick={() => void verifyExistingCredential()}>{busy ? "Waiting for authenticator…" : "Verify an existing authenticator"}</Button>
        : <Button className="h-11 w-full bg-emerald-400 text-[#102019] hover:bg-emerald-300" disabled={busy || factorCount === null || !token || !nickname} onClick={() => void register()}>{busy ? "Waiting for authenticator…" : `Register factor ${factorCount === null ? "—" : factorCount + 1}`}</Button>}
    </>}
  </CardContent></Card></main>
}

export { PlatformBootstrapPage }
