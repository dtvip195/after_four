import { useState } from "react"
import { Coffee, Fingerprint, LogIn } from "lucide-react"
import { Navigate, useLocation, useNavigate } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { useAuth } from "@/features/auth/auth-context"
import { ApiError } from "@/lib/api-client"

function SignInPage() {
  const { session, signIn, signInWithPasskey } = useAuth()
  const navigate = useNavigate()
  const location = useLocation()
  const [organizationId, setOrganizationId] = useState("")
  const [username, setUsername] = useState("")
  const [branchId, setBranchId] = useState("")
  const [password, setPassword] = useState("")
  const [submitting, setSubmitting] = useState(false)
  const [error, setError] = useState<string | null>(null)

  if (session) return <Navigate to="/menu" replace />

  const destination = (location.state as { from?: string } | null)?.from ?? "/menu"

  return (
    <main className="grid min-h-svh place-items-center bg-[radial-gradient(circle_at_top_left,var(--brand-beige),transparent_42%)] p-4 sm:p-8">
      <Card className="w-full max-w-md shadow-lg">
        <CardHeader className="space-y-4">
          <div className="flex size-12 items-center justify-center rounded-xl bg-primary text-primary-foreground">
            <Coffee aria-hidden="true" />
          </div>
          <div>
            <p className="text-meta font-bold tracking-label text-brand-clay">AFTER FOUR</p>
            <h1 className="mt-1 font-heading text-page font-medium">Đăng nhập vận hành</h1>
            <CardDescription>Dùng phiên Identity hiện có; ứng dụng không tự suy diễn quyền.</CardDescription>
          </div>
        </CardHeader>
        <CardContent>
          <form
            className="space-y-4"
            onSubmit={(event) => {
              event.preventDefault()
              setSubmitting(true)
              setError(null)
              void signIn({ organizationId, username, password })
                .then(() => navigate(destination, { replace: true }))
                .catch((caught: unknown) => {
                  setError(caught instanceof ApiError ? caught.message : "Không thể đăng nhập.")
                })
                .finally(() => setSubmitting(false))
            }}
          >
            {error && (
              <Alert variant="destructive">
                <AlertTitle>Đăng nhập thất bại</AlertTitle>
                <AlertDescription>{error}</AlertDescription>
              </Alert>
            )}
            <div className="space-y-2">
              <Label htmlFor="organization-id">Organization ID</Label>
              <Input
                id="organization-id"
                value={organizationId}
                onChange={(event) => setOrganizationId(event.target.value)}
                autoComplete="organization"
                required
              />
            </div>
            <div className="space-y-2">
              <Label htmlFor="username">Tên đăng nhập</Label>
              <Input
                id="username"
                value={username}
                onChange={(event) => setUsername(event.target.value)}
                autoComplete="username"
                required
              />
            </div>
            <div className="space-y-2">
              <Label htmlFor="password">Mật khẩu</Label>
              <Input
                id="password"
                type="password"
                value={password}
                onChange={(event) => setPassword(event.target.value)}
                autoComplete="current-password"
                required
              />
            </div>
            <Button className="min-h-target w-full" disabled={submitting}>
              <LogIn aria-hidden="true" />
              {submitting ? "Đang đăng nhập…" : "Đăng nhập"}
            </Button>
            <div className="relative py-1 text-center text-xs text-muted-foreground">
              <span className="bg-card px-2">hoặc dùng WebAuthn</span>
            </div>
            <div className="space-y-2">
              <Label htmlFor="branch-id">Branch ID cho phiên vận hành</Label>
              <Input
                id="branch-id"
                value={branchId}
                onChange={(event) => setBranchId(event.target.value)}
                autoComplete="off"
              />
            </div>
            <Button
              type="button"
              variant="outline"
              className="min-h-target w-full"
              disabled={submitting || !organizationId || !username || !branchId}
              onClick={() => {
                setSubmitting(true)
                setError(null)
                void signInWithPasskey({ organizationId, username, branchId })
                  .then(() => navigate(destination, { replace: true }))
                  .catch((caught: unknown) => {
                    setError(caught instanceof Error ? caught.message : "Không thể xác minh passkey.")
                  })
                  .finally(() => setSubmitting(false))
              }}
            >
              <Fingerprint aria-hidden="true" />
              {submitting ? "Đang chờ trình xác thực…" : "Đăng nhập bằng passkey"}
            </Button>
          </form>
        </CardContent>
      </Card>
    </main>
  )
}

export { SignInPage }
