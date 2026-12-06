import { Fingerprint, KeyRound, ShieldCheck } from "lucide-react"
import { useState } from "react"
import { Navigate, useLocation, useNavigate } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { usePlatformAuth } from "@/features/platform-admin/platform-auth-context"

function PlatformSignInPage() {
  const { session, signIn } = usePlatformAuth()
  const [error, setError] = useState<string | null>(null)
  const [submitting, setSubmitting] = useState(false)
  const location = useLocation()
  const navigate = useNavigate()
  if (session) return <Navigate to="/platform/administration/overview" replace />

  const returnPath = typeof (location.state as { from?: unknown } | null)?.from === "string"
    ? (location.state as { from: string }).from
    : "/platform/administration/overview"

  async function authenticate() {
    setSubmitting(true); setError(null)
    try { await signIn(); navigate(returnPath, { replace: true }) }
    catch (reason: unknown) { setError(reason instanceof Error ? reason.message : "Authentication failed.") }
    finally { setSubmitting(false) }
  }

  return <main className="relative grid min-h-svh place-items-center overflow-hidden bg-[#101619] p-6 text-slate-100">
    <div aria-hidden="true" className="absolute inset-0 bg-[radial-gradient(circle_at_15%_10%,rgba(16,185,129,0.16),transparent_32%),radial-gradient(circle_at_90%_85%,rgba(56,189,248,0.10),transparent_28%)]" />
    <Card className="relative w-full max-w-md border border-white/10 bg-[#172024] text-slate-100 shadow-2xl ring-0">
      <CardHeader className="gap-4">
        <div className="flex size-11 items-center justify-center rounded-xl bg-emerald-400/10 text-emerald-300"><ShieldCheck className="size-6" /></div>
        <div><p className="mb-2 font-mono text-xs tracking-[0.2em] text-emerald-300 uppercase">AFTER FOUR / Control plane</p><CardTitle className="text-2xl font-semibold">Platform Root</CardTitle></div>
        <CardDescription className="text-slate-400">This isolated console never grants automatic access to Brand business data.</CardDescription>
      </CardHeader>
      <CardContent className="space-y-5">
        {error && <Alert variant="destructive"><KeyRound /><AlertTitle>Verification failed</AlertTitle><AlertDescription>{error}</AlertDescription></Alert>}
        <div className="rounded-lg border border-white/10 bg-black/10 p-4 text-sm text-slate-300"><div className="flex gap-3"><Fingerprint className="mt-0.5 size-5 shrink-0 text-emerald-300" /><p>Use an enrolled passkey or hardware security key. Sensitive changes require a fresh verification.</p></div></div>
        <Button size="lg" className="h-11 w-full bg-emerald-400 text-[#102019] hover:bg-emerald-300" disabled={submitting} onClick={() => void authenticate()}>{submitting ? "Waiting for security key…" : "Verify and continue"}</Button>
      </CardContent>
    </Card>
  </main>
}

export { PlatformSignInPage }
