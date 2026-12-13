import { useState } from "react"
import { Fingerprint, KeyRound, ShieldCheck } from "lucide-react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import {
  establishBusinessSessionMfa,
  registerBusinessPasskey,
} from "@/features/auth/business-webauthn-api"
import { useBranchScope } from "@/features/pos/branch-scope-context"

function SecurityPage() {
  const scope = useBranchScope()
  const [nickname, setNickname] = useState("Work passkey")
  const [busy, setBusy] = useState(false)
  const [message, setMessage] = useState<string | null>(null)
  const [error, setError] = useState<string | null>(null)
  const branchId = scope.branch?.id ?? null

  async function run(operation: () => Promise<string>) {
    setBusy(true)
    setError(null)
    setMessage(null)
    try {
      setMessage(await operation())
    } catch (caught: unknown) {
      setError(caught instanceof Error ? caught.message : "Không thể hoàn tất xác minh WebAuthn.")
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="mx-auto grid max-w-3xl gap-6">
      <div>
        <p className="text-meta font-semibold tracking-label text-brand-clay">IDENTITY SECURITY</p>
        <h1 className="mt-1 font-heading text-page">Passkey và Session MFA</h1>
        <p className="mt-2 text-sm text-muted-foreground">
          Owner và Branch Manager cần Session MFA. Mỗi lệnh tài chính nhạy cảm vẫn yêu cầu
          một xác minh WebAuthn riêng, ràng buộc đúng thao tác và chỉ dùng một lần.
        </p>
      </div>

      {error && <Alert variant="destructive"><AlertTitle>Không thể xác minh</AlertTitle><AlertDescription>{error}</AlertDescription></Alert>}
      {message && <Alert><ShieldCheck /><AlertTitle>Đã xác minh</AlertTitle><AlertDescription>{message}</AlertDescription></Alert>}

      <Card>
        <CardHeader>
          <CardTitle className="flex items-center gap-2"><KeyRound className="size-5" />Đăng ký passkey công việc</CardTitle>
          <CardDescription>
            Lần đăng ký đầu chỉ được thực hiện từ phiên mật khẩu mới. Đăng ký bổ sung yêu cầu
            Session MFA còn hiệu lực.
          </CardDescription>
        </CardHeader>
        <CardContent className="space-y-4">
          <div className="space-y-2">
            <Label htmlFor="business-passkey-nickname">Tên thiết bị</Label>
            <Input id="business-passkey-nickname" value={nickname} onChange={(event) => setNickname(event.target.value)} maxLength={120} />
          </div>
          <Button
            disabled={busy || !branchId || !nickname.trim()}
            onClick={() => void run(async () => {
              await registerBusinessPasskey(branchId!, nickname.trim())
              return "Passkey đã được đăng ký và Session MFA cho phiên hiện tại đã được thiết lập."
            })}
          >
            <Fingerprint />{busy ? "Đang chờ trình xác thực…" : "Đăng ký passkey"}
          </Button>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle className="flex items-center gap-2"><ShieldCheck className="size-5" />Làm mới Session MFA</CardTitle>
          <CardDescription>
            Xác minh một passkey đã đăng ký cho Branch đang chọn. Thao tác này không thay thế
            bước xác minh riêng cho Refund, Cash, Bank observation hoặc Daily Closing.
          </CardDescription>
        </CardHeader>
        <CardContent>
          <Button
            variant="outline"
            disabled={busy || !branchId}
            onClick={() => void run(async () => {
              const result = await establishBusinessSessionMfa(branchId!)
              return `Session MFA có hiệu lực đến ${new Date(result.expiresAt).toLocaleString("vi-VN")}.`
            })}
          >
            <Fingerprint />{busy ? "Đang chờ trình xác thực…" : "Xác minh Session MFA"}
          </Button>
        </CardContent>
      </Card>
    </div>
  )
}

export { SecurityPage }
