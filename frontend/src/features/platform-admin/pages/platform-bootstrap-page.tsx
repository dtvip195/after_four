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
    const confirmed = window.confirm("Đặt lại lượt đăng ký Gốc chưa hoàn tất? Mọi thông tin khôi phục và khóa thiết lập ứng dụng xác thực đã hiển thị sẽ mất hiệu lực.")
    if (!confirmed) return

    setBusy(true); setMessage(null); setNotice(null)
    try {
      await restartPlatformRootBootstrap(token)
      setEnrollment(null); setAccountIdentifier(""); setPin(""); setPinConfirmation("")
      setTotpCode(""); setAcknowledged(false)
      setNotice("Đã đặt lại lượt đăng ký chưa hoàn tất")
    } catch (reason: unknown) {
      setMessage(reason instanceof Error ? reason.message : messages.platform_root.errors.enrollment_restart_failed)
    } finally { setBusy(false) }
  }

  return <main className="grid min-h-svh place-items-center bg-[#101619] p-6 text-slate-100"><Card className="w-full max-w-2xl border border-white/10 bg-[#172024] text-slate-100 ring-0"><CardHeader><div className="mb-3 flex size-11 items-center justify-center rounded-xl bg-amber-400/10 text-amber-300"><ShieldAlert aria-hidden="true" /></div><CardTitle className="text-2xl">Khởi tạo Gốc Nền tảng</CardTitle><CardDescription className="text-slate-400">Quy trình một lần này thiết lập Tài khoản Gốc, mã PIN dạng số, hai thông tin khôi phục độc lập và Google Authenticator.</CardDescription></CardHeader><CardContent className="space-y-5">
    {activated ? <Alert className="border-emerald-400/30 bg-emerald-400/10 text-emerald-50"><CheckCircle2 /><AlertTitle>{messages.platform_root.success.activated}</AlertTitle><AlertDescription className="space-y-3"><p>{messages.platform_root.success.activation_completed}</p><Button asChild className="bg-emerald-400 text-[#102019] hover:bg-emerald-300"><Link to="/platform/sign-in">Tiếp tục đăng nhập</Link></Button></AlertDescription></Alert> : !enrollment ? <form className="space-y-4" onSubmit={(event) => { event.preventDefault(); void initialize() }}>
      <div className="space-y-2"><Label htmlFor="bootstrap-token">Mã khởi tạo do máy chủ cấp</Label><Input id="bootstrap-token" type="password" autoComplete="off" value={token} onChange={(event) => setToken(event.target.value)} required /></div>
      <div className="space-y-2"><Label htmlFor="root-account">Tài khoản Gốc</Label><Input id="root-account" autoComplete="username" minLength={3} maxLength={100} value={accountIdentifier} onChange={(event) => setAccountIdentifier(event.target.value)} required /></div>
      <div className="grid gap-4 sm:grid-cols-2"><div className="space-y-2"><Label htmlFor="root-pin">Mã PIN Gốc</Label><Input id="root-pin" type="password" inputMode="numeric" autoComplete="new-password" minLength={8} maxLength={32} pattern="[0-9]+" value={pin} onChange={(event) => setPin(event.target.value)} required /></div><div className="space-y-2"><Label htmlFor="root-pin-confirmation">Xác nhận mã PIN Gốc</Label><Input id="root-pin-confirmation" type="password" inputMode="numeric" autoComplete="new-password" minLength={8} maxLength={32} pattern="[0-9]+" value={pinConfirmation} onChange={(event) => setPinConfirmation(event.target.value)} required /></div></div>
      <p className="text-sm text-slate-400">Dùng ít nhất 8 chữ số. Hệ thống từ chối mã PIN tuần tự, lặp lại hoặc quá phổ biến.</p>
      {notice && <Alert className="border-emerald-400/30 bg-emerald-400/10 text-emerald-50"><CheckCircle2 /><AlertTitle>{notice}</AlertTitle><AlertDescription>Quy trình chưa hoàn tất đã được xóa. Nhập Tài khoản Gốc và mã PIN mới để tạo thông tin khôi phục dùng một lần mới.</AlertDescription></Alert>}
      {message && <Alert variant="destructive"><AlertTitle>{messages.platform_root.errors.bootstrap_failed_title}</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}
      <Button className="h-11 w-full bg-emerald-400 text-[#102019] hover:bg-emerald-300" disabled={busy}>{busy ? "Đang thiết lập Gốc…" : "Tạo mã PIN và thông tin khôi phục"}</Button>
      <div className="space-y-2 border-t border-white/10 pt-4"><p className="text-sm text-slate-400">Nếu đã mất phản hồi dùng một lần của lượt đăng ký chưa hoàn tất trước đó, hãy đặt lại trước khi tạo thông tin mới.</p><Button type="button" variant="outline" className="w-full border-amber-300/30 bg-transparent text-amber-100 hover:bg-amber-300/10 hover:text-amber-50" disabled={busy || token.length === 0} onClick={() => void restart()}>Đặt lại lượt đăng ký chưa hoàn tất</Button></div>
    </form> : <div className="space-y-6">
      <Alert className="border-amber-300/35 bg-amber-300/10 text-amber-50"><KeyRound /><AlertTitle>Lưu cả hai thông tin xác thực ngoại tuyến ngay</AlertTitle><AlertDescription>Mỗi khóa chỉ có đúng một mục đích, vẫn tái sử dụng được sau khôi phục thông thường và sẽ không hiển thị lại sau khi kích hoạt.</AlertDescription></Alert>
      <div className="grid gap-4 md:grid-cols-2"><div className="rounded-lg border border-amber-200/20 bg-black/20 p-4"><p className="text-sm font-medium text-amber-200">Khóa Đặt lại PIN</p><p className="mt-1 text-xs text-slate-400">Chỉ đặt lại mã PIN Gốc và không thể thay thế ứng dụng xác thực.</p><code className="mt-3 block break-all font-mono text-sm text-amber-50">{enrollment.pinResetKey}</code></div><div className="rounded-lg border border-sky-200/20 bg-black/20 p-4"><p className="text-sm font-medium text-sky-200">Khóa Khôi phục TOTP</p><p className="mt-1 text-xs text-slate-400">Chỉ đăng ký lại Google Authenticator và không thể đặt lại mã PIN.</p><code className="mt-3 block break-all font-mono text-sm text-sky-50">{enrollment.totpRecoveryKey}</code></div></div>
      <div className="grid gap-5 rounded-lg border border-white/10 p-4 md:grid-cols-[auto_1fr]"><img className="size-48 rounded bg-white p-2" src={enrollment.qrCodeDataUrl} alt="Mã QR đăng ký Google Authenticator" /><div className="space-y-3"><div className="flex items-center gap-2 text-emerald-300"><Smartphone className="size-5" /><h2 className="font-semibold">Đăng ký Google Authenticator</h2></div><p className="text-sm text-slate-400">Quét mã QR hoặc nhập khóa thiết lập này theo cách thủ công:</p><code className="block break-all rounded bg-black/25 p-3 font-mono text-sm">{enrollment.manualEntryKey}</code><p className="text-xs text-slate-500">URI cấp phép được chủ ý không sao chép vào nhật ký hoặc bộ nhớ trình duyệt.</p></div></div>
      <label className="flex items-start gap-3 rounded-lg border border-white/10 p-4 text-sm"><input className="mt-1 size-4" type="checkbox" checked={acknowledged} onChange={(event) => setAcknowledged(event.target.checked)} /><span>Tôi đã lưu Khóa Đặt lại PIN và Khóa Khôi phục TOTP ngoại tuyến phù hợp, đồng thời hiểu rằng cả hai khóa đều không cấp quyền truy cập Gốc thông thường.</span></label>
      <div className="space-y-2"><Label htmlFor="bootstrap-totp">Xác nhận bằng mã sáu chữ số hiện tại</Label><Input id="bootstrap-totp" inputMode="numeric" autoComplete="one-time-code" maxLength={6} pattern="[0-9]{6}" value={totpCode} onChange={(event) => setTotpCode(event.target.value.replace(/\D/g, "").slice(0, 6))} /></div>
      {message && <Alert variant="destructive"><AlertTitle>{messages.platform_root.errors.confirmation_failed_title}</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}
      <Button className="h-11 w-full bg-emerald-400 text-[#102019] hover:bg-emerald-300" disabled={busy || !acknowledged || totpCode.length !== 6} onClick={() => void confirm()}>{busy ? "Đang xác nhận…" : "Xác nhận ứng dụng xác thực và kích hoạt Gốc"}</Button>
    </div>}
  </CardContent></Card></main>
}

export { PlatformBootstrapPage }
