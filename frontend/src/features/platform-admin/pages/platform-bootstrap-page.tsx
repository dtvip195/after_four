import { KeyRound, ShieldAlert } from "lucide-react"
import { useState } from "react"
import { useSearchParams } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { registerRootBootstrapFactor } from "@/features/platform-admin/platform-api"

function PlatformBootstrapPage() {
  const [search] = useSearchParams()
  const [token, setToken] = useState(search.get("token") ?? "")
  const [nickname, setNickname] = useState("Primary security key")
  const [factorCount, setFactorCount] = useState(0)
  const [recoveryMaterials, setRecoveryMaterials] = useState<{ custodianLabel: string; recoveryCode: string }[]>([])
  const [message, setMessage] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  async function register() {
    setBusy(true); setMessage(null)
    try {
      const result = await registerRootBootstrapFactor(token, nickname)
      const count = typeof result.factor_count === "number" ? result.factor_count : factorCount + 1
      setFactorCount(count)
      if (Array.isArray(result.recovery_materials)) {
        const materials = result.recovery_materials.flatMap((value) => {
          if (typeof value !== "object" || value === null || Array.isArray(value)) return []
          const item = value as Record<string, unknown>
          return typeof item.custodian_label === "string" && typeof item.recovery_code === "string"
            ? [{ custodianLabel: item.custodian_label, recoveryCode: item.recovery_code }]
            : []
        })
        if (materials.length === 2) setRecoveryMaterials(materials)
        else setMessage("Root activated, but the recovery material response was incomplete. Stop and contact the platform security operator.")
      } else { setMessage("Factor registered. Register a distinct non-backup cross-platform credential to activate Root."); setNickname("Roaming recovery credential") }
    } catch (reason: unknown) { setMessage(reason instanceof Error ? reason.message : "Registration failed.") }
    finally { setBusy(false) }
  }

  return <main className="grid min-h-svh place-items-center bg-[#101619] p-6 text-slate-100"><Card className="w-full max-w-xl border border-white/10 bg-[#172024] text-slate-100 ring-0"><CardHeader><div className="mb-3 flex size-11 items-center justify-center rounded-xl bg-amber-400/10 text-amber-300"><ShieldAlert /></div><CardTitle className="text-2xl">Root bootstrap ceremony</CardTitle><CardDescription className="text-slate-400">Register two distinct factors. At least one must be a non-backup-eligible cross-platform credential.</CardDescription></CardHeader><CardContent className="space-y-5">
    {recoveryMaterials.length === 2 ? <Alert className="border-emerald-400/30 bg-emerald-400/10 text-emerald-50"><KeyRound /><AlertTitle>Root activated — separate these codes now</AlertTitle><AlertDescription><p className="mt-2">Give each code to a different custodian and store it offline. Both codes are required for total-factor-loss recovery and neither will be shown again.</p><div className="mt-4 space-y-3">{recoveryMaterials.map((material) => <div key={material.custodianLabel} className="rounded bg-black/30 p-3"><p className="mb-2 font-mono text-xs tracking-wide text-emerald-300 uppercase">{material.custodianLabel}</p><code className="block break-all font-mono text-emerald-100">{material.recoveryCode}</code></div>)}</div></AlertDescription></Alert> : <>
      <div className="space-y-2"><Label htmlFor="bootstrap-token">One-time bootstrap token</Label><Input id="bootstrap-token" type="password" autoComplete="off" value={token} onChange={(event) => setToken(event.target.value)} /></div>
      <div className="space-y-2"><Label htmlFor="factor-name">Factor label</Label><Input id="factor-name" value={nickname} onChange={(event) => setNickname(event.target.value)} /></div>
      {message && <Alert><AlertTitle>Factor {factorCount || "registration"}</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}
      <Button className="h-11 w-full bg-emerald-400 text-[#102019] hover:bg-emerald-300" disabled={busy || !token || !nickname} onClick={() => void register()}>{busy ? "Waiting for authenticator…" : `Register factor ${factorCount + 1}`}</Button>
    </>}
  </CardContent></Card></main>
}

export { PlatformBootstrapPage }
