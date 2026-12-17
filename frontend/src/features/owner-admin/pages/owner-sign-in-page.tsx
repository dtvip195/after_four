import { LogIn, UsersRound } from "lucide-react"
import { useState } from "react"
import { messages } from "@after-four/contracts"
import { Navigate, useNavigate } from "react-router"

import { Alert, AlertDescription } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { useOwnerAuth } from "@/features/owner-admin/owner-auth-context"

function OwnerSignInPage() {
  const { session, signIn } = useOwnerAuth()
  const navigate = useNavigate()
  const [brandId, setBrandId] = useState("")
  const [ownerId, setOwnerId] = useState("")
  const [password, setPassword] = useState("")
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  if (session) return <Navigate to="/owner/dashboard" replace />

  async function submit() {
    if (!brandId.trim() || !ownerId.trim() || !password) {
      setError(messages.authentication.errors.credentials_required)
      return
    }
    setBusy(true)
    setError(null)
    try {
      await signIn(brandId, ownerId, password)
      navigate("/owner/dashboard", { replace: true })
    } catch (value: unknown) {
      setError(value instanceof Error ? value.message : messages.authentication.errors.sign_in_failed)
    } finally {
      setBusy(false)
    }
  }

  return <main className="grid min-h-svh place-items-center bg-background p-6">
    <Card className="w-full max-w-md">
      <CardHeader>
        <div className="mb-3 grid size-11 place-items-center rounded-xl bg-primary/10 text-primary"><UsersRound /></div>
        <CardTitle className="text-2xl">Chủ sở hữu thương hiệu</CardTitle>
        <CardDescription>Đăng nhập bằng mã thương hiệu và mã chủ sở hữu do Quản trị nền tảng tạo. Tài khoản chủ sở hữu không yêu cầu MFA.</CardDescription>
      </CardHeader>
      <CardContent>
        <form className="space-y-5" onSubmit={(event) => { event.preventDefault(); void submit() }}>
          {error && <Alert variant="destructive"><AlertDescription>{error}</AlertDescription></Alert>}
          <div className="space-y-2"><Label htmlFor="owner-brand-id">Mã thương hiệu</Label><Input id="owner-brand-id" autoComplete="brand" value={brandId} onChange={(event) => setBrandId(event.target.value)} required /></div>
          <div className="space-y-2"><Label htmlFor="owner-id">Mã chủ sở hữu</Label><Input id="owner-id" autoComplete="username" value={ownerId} onChange={(event) => setOwnerId(event.target.value)} required /></div>
          <div className="space-y-2"><Label htmlFor="owner-password">Mật khẩu</Label><Input id="owner-password" type="password" autoComplete="current-password" value={password} onChange={(event) => setPassword(event.target.value)} required /></div>
          <Button className="h-11 w-full" disabled={busy}>
            <LogIn />{busy ? "Đang đăng nhập…" : "Đăng nhập"}
          </Button>
        </form>
      </CardContent>
    </Card>
  </main>
}

export { OwnerSignInPage }
