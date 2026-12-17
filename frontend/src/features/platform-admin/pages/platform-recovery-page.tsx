import { CheckCircle2, KeyRound, ShieldCheck, Smartphone } from "lucide-react"
import { useState } from "react"
import { Link, useSearchParams } from "react-router"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import {
  completeRootPinReset,
  confirmRootTotpRecovery,
  startRootPinReset,
  startRootTotpRecovery,
} from "@/features/platform-admin/platform-api"

type Ceremony = { id: string; token: string }
type TotpEnrollment = Ceremony & { manualEntryKey: string; qrCodeDataUrl: string }

function ceremonyFrom(payload: Record<string, unknown>): Ceremony {
  if (typeof payload.ceremony_id !== "string" || typeof payload.ceremony_token !== "string") {
    throw new Error(messages.platform_root.errors.recovery_ceremony_invalid)
  }
  return { id: payload.ceremony_id, token: payload.ceremony_token }
}

function PlatformRecoveryPage() {
  const [searchParams, setSearchParams] = useSearchParams()
  const mode = searchParams.get("mode") === "totp" ? "totp" : "pin"
  const [accountIdentifier, setAccountIdentifier] = useState("")
  const [recoveryKey, setRecoveryKey] = useState("")
  const [ceremony, setCeremony] = useState<Ceremony | TotpEnrollment | null>(null)
  const [newPin, setNewPin] = useState("")
  const [newPinConfirmation, setNewPinConfirmation] = useState("")
  const [totpCode, setTotpCode] = useState("")
  const [complete, setComplete] = useState(false)
  const [message, setMessage] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  function selectMode(nextMode: "pin" | "totp") {
    setSearchParams({ mode: nextMode }); setCeremony(null); setComplete(false); setMessage(null); setRecoveryKey("")
  }

  async function start() {
    if (accountIdentifier.trim().length < 3 || recoveryKey.length < 20) {
      setMessage(messages.common.errors.invalid_input)
      return
    }
    setBusy(true); setMessage(null)
    try {
      const payload = mode === "pin"
        ? await startRootPinReset(accountIdentifier, recoveryKey)
        : await startRootTotpRecovery(accountIdentifier, recoveryKey)
      const base = ceremonyFrom(payload)
      if (mode === "pin") {
        setCeremony(base)
      } else {
        if (typeof payload.manual_entry_key !== "string" || typeof payload.qr_code_data_url !== "string") {
          throw new Error(messages.platform_root.errors.recovery_enrollment_incomplete)
        }
        setCeremony({ ...base, manualEntryKey: payload.manual_entry_key, qrCodeDataUrl: payload.qr_code_data_url })
      }
      setRecoveryKey("")
    } catch (reason: unknown) {
      setMessage(reason instanceof Error ? reason.message : messages.platform_root.errors.recovery_start_failed)
    } finally { setBusy(false) }
  }

  async function finish() {
    if (!ceremony) return
    if (mode === "pin" && (!/^\d{8,32}$/.test(newPin) || newPin !== newPinConfirmation)) {
      setMessage(newPin !== newPinConfirmation ? messages.validation.errors.confirmation : messages.common.errors.invalid_input)
      return
    }
    if (mode === "totp" && !/^\d{6}$/.test(totpCode)) {
      setMessage(messages.platform_root.errors.totp_required)
      return
    }
    setBusy(true); setMessage(null)
    try {
      if (mode === "pin") {
        await completeRootPinReset({
          ceremonyId: ceremony.id,
          ceremonyToken: ceremony.token,
          newPin,
          newPinConfirmation,
        })
      } else {
        await confirmRootTotpRecovery({ ceremonyId: ceremony.id, ceremonyToken: ceremony.token, totpCode })
      }
      setCeremony(null); setNewPin(""); setNewPinConfirmation(""); setTotpCode(""); setComplete(true)
    } catch (reason: unknown) {
      setMessage(reason instanceof Error ? reason.message : messages.platform_root.errors.recovery_confirmation_failed)
    } finally { setBusy(false) }
  }

  const totpEnrollment = mode === "totp" && ceremony && "manualEntryKey" in ceremony ? ceremony : null
  return <main className="grid min-h-svh place-items-center bg-[#101619] p-6 text-slate-100"><Card className="w-full max-w-xl border border-white/10 bg-[#172024] text-slate-100 ring-0"><CardHeader><div className="mb-3 flex size-11 items-center justify-center rounded-xl bg-emerald-400/10 text-emerald-300"><ShieldCheck /></div><CardTitle className="text-2xl">Khôi phục Gốc Nền tảng</CardTitle><CardDescription className="text-slate-400">Chỉ dùng thông tin khôi phục đúng với mục đích đã chọn. Khôi phục không bao giờ tạo phiên Gốc.</CardDescription></CardHeader><CardContent className="space-y-5">
    <div className="grid grid-cols-2 rounded-lg border border-white/10 p-1"><Button type="button" variant={mode === "pin" ? "default" : "ghost"} onClick={() => selectMode("pin")}>Đặt lại mã PIN Gốc</Button><Button type="button" variant={mode === "totp" ? "default" : "ghost"} onClick={() => selectMode("totp")}>Khôi phục ứng dụng xác thực</Button></div>
    {complete ? <Alert className="border-emerald-400/30 bg-emerald-400/10 text-emerald-50"><CheckCircle2 /><AlertTitle>{mode === "pin" ? messages.platform_root.success.pin_reset : messages.platform_root.success.totp_recovered}</AlertTitle><AlertDescription className="space-y-3"><p>{messages.platform_root.success.recovery_completed}</p><Button asChild><Link to="/platform/sign-in">Quay lại đăng nhập</Link></Button></AlertDescription></Alert> : !ceremony ? <form className="space-y-4" onSubmit={(event) => { event.preventDefault(); void start() }}>
      <Alert><KeyRound /><AlertTitle>{mode === "pin" ? "Chỉ dùng Khóa Đặt lại PIN" : "Chỉ dùng Khóa Khôi phục TOTP"}</AlertTitle><AlertDescription>{mode === "pin" ? "Quy trình này chỉ đổi mã PIN và giữ nguyên ứng dụng xác thực hiện tại." : "Quy trình này chỉ thay thế khóa bí mật của ứng dụng xác thực và giữ nguyên mã PIN hiện tại."}</AlertDescription></Alert>
      <div className="space-y-2"><Label htmlFor="recovery-account">Tài khoản Gốc</Label><Input id="recovery-account" autoComplete="username" value={accountIdentifier} onChange={(event) => setAccountIdentifier(event.target.value)} required /></div>
      <div className="space-y-2"><Label htmlFor="recovery-key">{mode === "pin" ? "Khóa Đặt lại PIN" : "Khóa Khôi phục TOTP"}</Label><Input id="recovery-key" type="password" autoComplete="off" value={recoveryKey} onChange={(event) => setRecoveryKey(event.target.value)} required /></div>
      {message && <Alert variant="destructive"><AlertTitle>{messages.platform_root.errors.root_recovery_failed_title}</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}
      <Button className="h-11 w-full bg-emerald-400 text-[#102019] hover:bg-emerald-300" disabled={busy}>{busy ? "Đang xác thực thông tin khôi phục…" : mode === "pin" ? "Tiếp tục đặt lại mã PIN" : "Tiếp tục đăng ký ứng dụng xác thực"}</Button>
    </form> : mode === "pin" ? <div className="space-y-4">
      <div className="space-y-2"><Label htmlFor="new-root-pin">Mã PIN Gốc mới</Label><Input id="new-root-pin" type="password" inputMode="numeric" autoComplete="new-password" minLength={8} maxLength={32} pattern="[0-9]+" value={newPin} onChange={(event) => setNewPin(event.target.value)} /></div>
      <div className="space-y-2"><Label htmlFor="new-root-pin-confirmation">Xác nhận mã PIN Gốc mới</Label><Input id="new-root-pin-confirmation" type="password" inputMode="numeric" autoComplete="new-password" minLength={8} maxLength={32} pattern="[0-9]+" value={newPinConfirmation} onChange={(event) => setNewPinConfirmation(event.target.value)} /></div>
      {message && <Alert variant="destructive"><AlertTitle>{messages.platform_root.errors.pin_reset_failed_title}</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}
      <Button className="h-11 w-full" disabled={busy} onClick={() => void finish()}>{busy ? "Đang đặt lại mã PIN…" : "Đặt lại mã PIN và thu hồi các phiên Gốc"}</Button>
    </div> : totpEnrollment ? <div className="space-y-5">
      <div className="grid gap-5 rounded-lg border border-white/10 p-4 md:grid-cols-[auto_1fr]"><img className="size-48 rounded bg-white p-2" src={totpEnrollment.qrCodeDataUrl} alt="Mã QR đăng ký Google Authenticator thay thế" /><div className="space-y-3"><div className="flex items-center gap-2 text-emerald-300"><Smartphone className="size-5" /><h2 className="font-semibold">Đăng ký ứng dụng xác thực thay thế</h2></div><p className="text-sm text-slate-400">Quét mã QR hoặc dùng khóa thiết lập thủ công này:</p><code className="block break-all rounded bg-black/25 p-3 font-mono text-sm">{totpEnrollment.manualEntryKey}</code></div></div>
      <div className="space-y-2"><Label htmlFor="recovery-totp">Xác nhận ứng dụng thay thế bằng mã hiện tại</Label><Input id="recovery-totp" inputMode="numeric" autoComplete="one-time-code" maxLength={6} pattern="[0-9]{6}" value={totpCode} onChange={(event) => setTotpCode(event.target.value.replace(/\D/g, "").slice(0, 6))} /></div>
      {message && <Alert variant="destructive"><AlertTitle>{messages.platform_root.errors.totp_recovery_failed_title}</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}
      <Button className="h-11 w-full" disabled={busy} onClick={() => void finish()}>{busy ? "Đang xác nhận ứng dụng xác thực…" : "Thay ứng dụng xác thực và thu hồi các phiên Gốc"}</Button>
    </div> : null}
  </CardContent></Card></main>
}

export { PlatformRecoveryPage }
