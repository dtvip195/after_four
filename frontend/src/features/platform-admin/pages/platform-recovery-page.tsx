import { KeyRound, ShieldCheck } from "lucide-react"
import { useState } from "react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { registerRootRecoveryFactor } from "@/features/platform-admin/platform-api"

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

function PlatformRecoveryPage() {
  const [token, setToken] = useState("")
  const [nickname, setNickname] = useState("Recovered primary credential")
  const [factorCount, setFactorCount] = useState(0)
  const [materials, setMaterials] = useState<RecoveryMaterial[]>([])
  const [message, setMessage] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  async function register() {
    setBusy(true)
    setMessage(null)
    try {
      const result = await registerRootRecoveryFactor(token, nickname)
      const count = typeof result.factor_count === "number" ? result.factor_count : factorCount + 1
      setFactorCount(count)
      if (result.activated === true) {
        const nextMaterials = parseRecoveryMaterials(result.recovery_materials)
        setMaterials(nextMaterials)
        setToken("")
        if (nextMaterials.length !== 2) {
          setMessage("Recovery completed, but the replacement recovery material response was incomplete. Stop and contact the platform security operator.")
        }
      } else {
        setNickname("Recovered cross-platform credential")
        setMessage("First replacement registered. Register a distinct non-backup-eligible cross-platform credential to complete recovery.")
      }
    } catch (reason: unknown) {
      setMessage(reason instanceof Error ? reason.message : "Recovery registration failed.")
    } finally {
      setBusy(false)
    }
  }

  return <main className="grid min-h-svh place-items-center bg-[#101619] p-6 text-slate-100"><Card className="w-full max-w-xl border border-white/10 bg-[#172024] text-slate-100 ring-0"><CardHeader><div className="mb-3 flex size-11 items-center justify-center rounded-xl bg-emerald-400/10 text-emerald-300"><ShieldCheck /></div><CardTitle className="text-2xl">Root recovery enrollment</CardTitle><CardDescription className="text-slate-400">This page accepts only a short-lived token issued by the delayed, dual-custodian control-plane ceremony. It never creates a Root session.</CardDescription></CardHeader><CardContent className="space-y-5">
    {materials.length === 2 ? <Alert className="border-emerald-400/30 bg-emerald-400/10 text-emerald-50"><KeyRound /><AlertTitle>Recovery complete — rotate offline custody</AlertTitle><AlertDescription><p className="mt-2">Give each replacement code to a different custodian. The old recovery codes and every pre-recovery session are invalid.</p><div className="mt-4 space-y-3">{materials.map((material) => <div key={material.custodianLabel} className="rounded bg-black/30 p-3"><p className="mb-2 font-mono text-xs tracking-wide text-emerald-300 uppercase">{material.custodianLabel}</p><code className="block break-all font-mono text-emerald-100">{material.recoveryCode}</code></div>)}</div></AlertDescription></Alert> : <>
      <div className="space-y-2"><Label htmlFor="recovery-token">Short-lived recovery enrollment token</Label><Input id="recovery-token" type="password" autoComplete="off" value={token} onChange={(event) => setToken(event.target.value)} /></div>
      <div className="space-y-2"><Label htmlFor="recovery-factor-name">Replacement factor label</Label><Input id="recovery-factor-name" value={nickname} onChange={(event) => setNickname(event.target.value)} /></div>
      {message && <Alert role="status" aria-live="polite"><AlertTitle>Recovery enrollment</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}
      <Button type="button" className="h-11 w-full bg-emerald-400 text-[#102019] hover:bg-emerald-300" disabled={busy || !token || !nickname} onClick={() => void register()}>{busy ? "Waiting for authenticator…" : `Register replacement ${factorCount + 1}`}</Button>
    </>}
  </CardContent></Card></main>
}

export { PlatformRecoveryPage }
