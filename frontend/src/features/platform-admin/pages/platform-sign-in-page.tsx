import { KeyRound, ShieldCheck, Smartphone } from "lucide-react"
import { useState } from "react"
import { Link, Navigate, useLocation, useNavigate } from "react-router"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { usePlatformAuth } from "@/features/platform-admin/platform-auth-context"

function PlatformSignInPage() {
  const { session, signIn } = usePlatformAuth()
  const [error, setError] = useState<string | null>(null)
  const [submitting, setSubmitting] = useState(false)
  const [accountIdentifier, setAccountIdentifier] = useState("")
  const [pin, setPin] = useState("")
  const [totpCode, setTotpCode] = useState("")
  const location = useLocation()
  const navigate = useNavigate()
  if (session) return <Navigate to="/platform/administration/overview" replace />

  const returnPath = typeof (location.state as { from?: unknown } | null)?.from === "string"
    ? (location.state as { from: string }).from
    : "/platform/administration/overview"

  async function authenticate() {
    if (accountIdentifier.trim().length < 3 || !/^\d{8,32}$/.test(pin) || !/^\d{6}$/.test(totpCode)) {
      setError(messages.common.errors.invalid_input)
      return
    }
    setSubmitting(true); setError(null)
    try { await signIn({ accountIdentifier, pin, totpCode }); navigate(returnPath, { replace: true }) }
    catch (reason: unknown) { setError(reason instanceof Error ? reason.message : messages.authentication.errors.sign_in_failed) }
    finally { setSubmitting(false) }
  }

  return <main className="platform-root relative grid min-h-svh place-items-center overflow-hidden bg-platform-background p-6 text-platform-ink">
    <div aria-hidden="true" className="absolute inset-0 bg-primary-soft/50" />
    <Card className="relative w-full max-w-md border-platform-border bg-platform-surface text-foreground shadow-lg">
      <CardHeader className="gap-4">
        <div className="flex size-11 items-center justify-center rounded-xl bg-secondary text-primary"><ShieldCheck aria-hidden="true" className="size-6" /></div>
        <div><p className="mb-2 font-mono text-xs tracking-[0.2em] text-primary uppercase">AFTER FOUR / QUẢN TRỊ NỀN TẢNG</p><CardTitle className="text-2xl font-semibold">Quản trị nền tảng</CardTitle></div>
        <CardDescription className="text-muted-foreground">Đăng nhập bằng tài khoản quản trị duy nhất, PIN quản trị và mã Google Authenticator hiện tại.</CardDescription>
      </CardHeader>
      <CardContent className="space-y-5">
        {error && <Alert variant="destructive"><KeyRound /><AlertTitle>{messages.authentication.errors.verification_failed_title}</AlertTitle><AlertDescription>{error}</AlertDescription></Alert>}
        <form className="space-y-4" onSubmit={(event) => { event.preventDefault(); void authenticate() }}>
          <div className="space-y-2"><Label htmlFor="root-account">Tài khoản quản trị</Label><Input id="root-account" autoComplete="username" value={accountIdentifier} onChange={(event) => setAccountIdentifier(event.target.value)} required /></div>
          <div className="space-y-2"><Label htmlFor="root-pin">PIN quản trị</Label><Input id="root-pin" type="password" inputMode="numeric" autoComplete="current-password" minLength={8} maxLength={32} pattern="[0-9]+" value={pin} onChange={(event) => setPin(event.target.value)} required /></div>
          <div className="space-y-2"><Label htmlFor="root-totp">Mã Google Authenticator</Label><Input id="root-totp" inputMode="numeric" autoComplete="one-time-code" maxLength={6} pattern="[0-9]{6}" value={totpCode} onChange={(event) => setTotpCode(event.target.value.replace(/\D/g, "").slice(0, 6))} required /></div>
          <div className="rounded-lg border border-border bg-muted p-4 text-sm text-muted-foreground"><div className="flex gap-3"><Smartphone aria-hidden="true" className="mt-0.5 size-5 shrink-0 text-primary" /><p>Mỗi mã xác thực chỉ dùng một lần. Thay đổi nhạy cảm sẽ yêu cầu mã mới.</p></div></div>
          <Button size="lg" className="w-full" disabled={submitting}>{submitting ? "Đang xác minh…" : "Đăng nhập quản trị nền tảng"}</Button>
        </form>
        <div className="flex flex-wrap justify-between gap-3 text-sm"><Link className="text-primary underline-offset-4 hover:underline" to="/platform/recovery?mode=pin">Quên PIN quản trị?</Link><Link className="text-muted-foreground underline-offset-4 hover:text-foreground hover:underline" to="/platform/recovery?mode=totp">Mất Google Authenticator?</Link></div>
      </CardContent>
    </Card>
  </main>
}

export { PlatformSignInPage }
