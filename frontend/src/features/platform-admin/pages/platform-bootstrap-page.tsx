import { CheckCircle2, KeyRound, ShieldAlert, Smartphone } from "lucide-react"
import { useState } from "react"
import { Link } from "react-router"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import {
  confirmPlatformRootBootstrap,
  initializePlatformRoot,
  restartPlatformRootBootstrap,
} from "@/features/platform-admin/platform-api"

type Enrollment = {
  manualEntryKey: string
  provisioningUri: string
  qrCodeDataUrl: string
  pinResetKey: string
  totpRecoveryKey: string
}

function enrollmentFrom(payload: Record<string, unknown>): Enrollment {
  const recovery = typeof payload.recovery_credentials === "object" && payload.recovery_credentials !== null
    ? payload.recovery_credentials as Record<string, unknown>
    : {}
  const values = {
    manualEntryKey: payload.manual_entry_key,
    provisioningUri: payload.provisioning_uri,
    qrCodeDataUrl: payload.qr_code_data_url,
    pinResetKey: recovery.pin_reset_key,
    totpRecoveryKey: recovery.totp_recovery_key,
  }
  if (Object.values(values).some((value) => typeof value !== "string" || value.length === 0)) {
    throw new Error(messages.platform_root.errors.enrollment_incomplete)
  }
  return values as Enrollment
}

function PlatformBootstrapPage() {
  const [token, setToken] = useState("")
  const [accountIdentifier, setAccountIdentifier] = useState("")
  const [pin, setPin] = useState("")
  const [pinConfirmation, setPinConfirmation] = useState("")
  const [totpCode, setTotpCode] = useState("")
  const [acknowledged, setAcknowledged] = useState(false)
  const [enrollment, setEnrollment] = useState<Enrollment | null>(null)
  const [activated, setActivated] = useState(false)
  const [message, setMessage] = useState<string | null>(null)
  const [notice, setNotice] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  async function initialize() {
    if (!token || accountIdentifier.trim().length < 3 || !/^\d{8,32}$/.test(pin) || pin !== pinConfirmation) {
      setMessage(pin !== pinConfirmation ? messages.validation.errors.confirmation : messages.common.errors.invalid_input)
      return
    }
    setBusy(true); setMessage(null); setNotice(null)
    try {
      const payload = await initializePlatformRoot({ token, accountIdentifier, pin, pinConfirmation })
      setEnrollment(enrollmentFrom(payload))
      setPin(""); setPinConfirmation("")
    } catch (reason: unknown) {
      setMessage(reason instanceof Error ? reason.message : messages.platform_root.errors.bootstrap_failed)
    } finally { setBusy(false) }
  }

  async function confirm() {
    setBusy(true); setMessage(null); setNotice(null)
    try {
      await confirmPlatformRootBootstrap({ token, totpCode, recoveryMaterialsAcknowledged: acknowledged })
      setEnrollment(null); setToken(""); setTotpCode(""); setActivated(true)
    } catch (reason: unknown) {
      setMessage(reason instanceof Error ? reason.message : messages.platform_root.errors.enrollment_confirmation_failed)
    } finally { setBusy(false) }
  }

  async function restart() {
    const confirmed = window.confirm("Reset this incomplete Root enrollment? Any previously displayed recovery credentials and authenticator setup key will become invalid.")
    if (!confirmed) return

    setBusy(true); setMessage(null); setNotice(null)
    try {
      await restartPlatformRootBootstrap(token)
      setEnrollment(null); setAccountIdentifier(""); setPin(""); setPinConfirmation("")
      setTotpCode(""); setAcknowledged(false)
      setNotice("Incomplete enrollment reset")
    } catch (reason: unknown) {
      setMessage(reason instanceof Error ? reason.message : messages.platform_root.errors.enrollment_restart_failed)
    } finally { setBusy(false) }
  }

  return <main className="grid min-h-svh place-items-center bg-[#101619] p-6 text-slate-100"><Card className="w-full max-w-2xl border border-white/10 bg-[#172024] text-slate-100 ring-0"><CardHeader><div className="mb-3 flex size-11 items-center justify-center rounded-xl bg-amber-400/10 text-amber-300"><ShieldAlert aria-hidden="true" /></div><CardTitle className="text-2xl">Initialize Platform Root</CardTitle><CardDescription className="text-slate-400">This one-time ceremony establishes the Root Account, numeric PIN, two independent recovery credentials, and Google Authenticator.</CardDescription></CardHeader><CardContent className="space-y-5">
    {activated ? <Alert className="border-emerald-400/30 bg-emerald-400/10 text-emerald-50"><CheckCircle2 /><AlertTitle>{messages.platform_root.success.activated}</AlertTitle><AlertDescription className="space-y-3"><p>{messages.platform_root.success.activation_completed}</p><Button asChild className="bg-emerald-400 text-[#102019] hover:bg-emerald-300"><Link to="/platform/sign-in">Continue to sign in</Link></Button></AlertDescription></Alert> : !enrollment ? <form className="space-y-4" onSubmit={(event) => { event.preventDefault(); void initialize() }}>
      <div className="space-y-2"><Label htmlFor="bootstrap-token">Server-issued bootstrap token</Label><Input id="bootstrap-token" type="password" autoComplete="off" value={token} onChange={(event) => setToken(event.target.value)} required /></div>
      <div className="space-y-2"><Label htmlFor="root-account">Root Account</Label><Input id="root-account" autoComplete="username" minLength={3} maxLength={100} value={accountIdentifier} onChange={(event) => setAccountIdentifier(event.target.value)} required /></div>
      <div className="grid gap-4 sm:grid-cols-2"><div className="space-y-2"><Label htmlFor="root-pin">Root PIN</Label><Input id="root-pin" type="password" inputMode="numeric" autoComplete="new-password" minLength={8} maxLength={32} pattern="[0-9]+" value={pin} onChange={(event) => setPin(event.target.value)} required /></div><div className="space-y-2"><Label htmlFor="root-pin-confirmation">Confirm Root PIN</Label><Input id="root-pin-confirmation" type="password" inputMode="numeric" autoComplete="new-password" minLength={8} maxLength={32} pattern="[0-9]+" value={pinConfirmation} onChange={(event) => setPinConfirmation(event.target.value)} required /></div></div>
      <p className="text-sm text-slate-400">Use at least 8 digits. Sequential, repeated, and common PINs are rejected.</p>
      {notice && <Alert className="border-emerald-400/30 bg-emerald-400/10 text-emerald-50"><CheckCircle2 /><AlertTitle>{notice}</AlertTitle><AlertDescription>The incomplete ceremony was cleared. Enter the Root Account and a new PIN to generate fresh one-time recovery material.</AlertDescription></Alert>}
      {message && <Alert variant="destructive"><AlertTitle>{messages.platform_root.errors.bootstrap_failed_title}</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}
      <Button className="h-11 w-full bg-emerald-400 text-[#102019] hover:bg-emerald-300" disabled={busy}>{busy ? "Establishing Root…" : "Create PIN and recovery credentials"}</Button>
      <div className="space-y-2 border-t border-white/10 pt-4"><p className="text-sm text-slate-400">Lost the one-time response from an earlier incomplete attempt? Reset it before creating fresh material.</p><Button type="button" variant="outline" className="w-full border-amber-300/30 bg-transparent text-amber-100 hover:bg-amber-300/10 hover:text-amber-50" disabled={busy || token.length === 0} onClick={() => void restart()}>Restart incomplete enrollment</Button></div>
    </form> : <div className="space-y-6">
      <Alert className="border-amber-300/35 bg-amber-300/10 text-amber-50"><KeyRound /><AlertTitle>Store both credentials offline now</AlertTitle><AlertDescription>Each key has exactly one purpose, remains reusable after ordinary recovery, and will not be displayed again after activation.</AlertDescription></Alert>
      <div className="grid gap-4 md:grid-cols-2"><div className="rounded-lg border border-amber-200/20 bg-black/20 p-4"><p className="text-sm font-medium text-amber-200">PIN Reset Key</p><p className="mt-1 text-xs text-slate-400">Resets only the Root PIN. It cannot replace the authenticator.</p><code className="mt-3 block break-all font-mono text-sm text-amber-50">{enrollment.pinResetKey}</code></div><div className="rounded-lg border border-sky-200/20 bg-black/20 p-4"><p className="text-sm font-medium text-sky-200">TOTP Recovery Key</p><p className="mt-1 text-xs text-slate-400">Re-enrolls only Google Authenticator. It cannot reset the PIN.</p><code className="mt-3 block break-all font-mono text-sm text-sky-50">{enrollment.totpRecoveryKey}</code></div></div>
      <div className="grid gap-5 rounded-lg border border-white/10 p-4 md:grid-cols-[auto_1fr]"><img className="size-48 rounded bg-white p-2" src={enrollment.qrCodeDataUrl} alt="Google Authenticator enrollment QR code" /><div className="space-y-3"><div className="flex items-center gap-2 text-emerald-300"><Smartphone className="size-5" /><h2 className="font-semibold">Enroll Google Authenticator</h2></div><p className="text-sm text-slate-400">Scan the QR code, or enter this setup key manually:</p><code className="block break-all rounded bg-black/25 p-3 font-mono text-sm">{enrollment.manualEntryKey}</code><p className="text-xs text-slate-500">The provisioning URI is intentionally not copied to logs or browser storage.</p></div></div>
      <label className="flex items-start gap-3 rounded-lg border border-white/10 p-4 text-sm"><input className="mt-1 size-4" type="checkbox" checked={acknowledged} onChange={(event) => setAcknowledged(event.target.checked)} /><span>I saved the PIN Reset Key and TOTP Recovery Key in appropriate offline custody and understand that neither key grants normal Root access.</span></label>
      <div className="space-y-2"><Label htmlFor="bootstrap-totp">Confirm with the current six-digit code</Label><Input id="bootstrap-totp" inputMode="numeric" autoComplete="one-time-code" maxLength={6} pattern="[0-9]{6}" value={totpCode} onChange={(event) => setTotpCode(event.target.value.replace(/\D/g, "").slice(0, 6))} /></div>
      {message && <Alert variant="destructive"><AlertTitle>{messages.platform_root.errors.confirmation_failed_title}</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}
      <Button className="h-11 w-full bg-emerald-400 text-[#102019] hover:bg-emerald-300" disabled={busy || !acknowledged || totpCode.length !== 6} onClick={() => void confirm()}>{busy ? "Confirming…" : "Confirm authenticator and activate Root"}</Button>
    </div>}
  </CardContent></Card></main>
}

export { PlatformBootstrapPage }
