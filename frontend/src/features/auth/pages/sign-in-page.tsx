import { useState } from "react"
import { messages } from "@after-four/contracts"
import { Coffee, LogIn } from "lucide-react"
import { Navigate, useLocation, useNavigate } from "react-router"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader } from "@/components/ui/card"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { useAuth } from "@/features/auth/auth-context"
import { ApiError } from "@/lib/api-client"
import { useFormValidation } from "@/hooks/use-form-validation"

import type { FieldErrors } from "@/components/ui/form-validation"

type SignInField = "brandId" | "username" | "password"
const fieldIds: Record<SignInField, string> = { brandId: "brand-id", username: "username", password: "password" }
const brandIdentifierPattern = /^(?:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|[a-z0-9](?:[a-z0-9-]{0,98}[a-z0-9])?)$/i

function serverFieldError(error: ApiError): { field: SignInField; message: string } | null {
  if (error.code === "brand_not_found" || error.code === "brand_inactive") {
    return { field: "brandId", message: error.message }
  }
  if (error.code === "account_not_found" || error.code === "account_inactive") {
    return { field: "username", message: error.message }
  }
  if (error.code === "invalid_password") {
    return { field: "password", message: error.message }
  }
  return null
}

function signInErrorMessage(error: ApiError): string {
  if (error.code === "rate_limited" && error.retryAfterSeconds !== null) {
    return `${error.message} Thời gian chờ khoảng ${error.retryAfterSeconds} giây.`
  }
  return error.message
}

function SignInPage() {
  const { session, signIn } = useAuth()
  const navigate = useNavigate()
  const location = useLocation()
  const [brandId, setBrandId] = useState("")
  const [username, setUsername] = useState("")
  const [password, setPassword] = useState("")
  const [submitting, setSubmitting] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const validation = useFormValidation<SignInField>()
  const requestedDestination = (location.state as { from?: string } | null)?.from

  if (session) return <Navigate to={requestedDestination ?? "/start"} replace />

  return (
    <main className="grid min-h-svh place-items-center bg-[radial-gradient(circle_at_top_left,var(--brand-sky),transparent_42%)] p-4 sm:p-8">
      <Card className="w-full max-w-md shadow-lg">
        <CardHeader className="space-y-4">
          <div className="flex size-12 items-center justify-center rounded-xl bg-primary text-primary-foreground">
            <Coffee aria-hidden="true" />
          </div>
          <div>
            <p className="text-meta font-bold tracking-label text-primary">AFTER FOUR</p>
            <h1 className="mt-1 font-heading text-page font-medium">Đăng nhập vận hành</h1>
            <CardDescription>Dùng phiên danh tính hiện có; ứng dụng không tự suy diễn quyền.</CardDescription>
          </div>
        </CardHeader>
        <CardContent>
          <form
            className="space-y-4"
            noValidate
            onSubmit={(event) => {
              event.preventDefault()
              setError(null)
              const errors: FieldErrors<SignInField> = {}
              if (!brandId.trim()) errors.brandId = messages.authentication.errors.sign_in_brand_required
              else if (!brandIdentifierPattern.test(brandId.trim())) errors.brandId = messages.authentication.errors.sign_in_brand_format
              if (!username.trim()) errors.username = messages.authentication.errors.sign_in_account_required
              if (!password) errors.password = messages.authentication.errors.sign_in_password_required
              if (!validation.applyFieldErrors(errors)) return
              setSubmitting(true)
              setError(null)
              void signIn({ brandId, username, password })
                .then(() => navigate(requestedDestination ?? "/start", { replace: true }))
                .catch((caught: unknown) => {
                  if (caught instanceof ApiError) {
                    const fieldError = serverFieldError(caught)
                    if (fieldError) {
                      validation.applyFieldErrors({ [fieldError.field]: fieldError.message } as FieldErrors<SignInField>)
                      setError(null)
                    } else {
                      setError(signInErrorMessage(caught))
                    }
                  } else {
                    setError(messages.authentication.errors.sign_in_failed)
                  }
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
            {Object.keys(validation.fieldErrors).length > 0 && <FormValidationSummary errors={validation.fieldErrors} fieldIds={fieldIds} />}
            <div className="space-y-2">
              <Label htmlFor="brand-id">Mã thương hiệu</Label>
              <Input
                id={fieldIds.brandId}
                value={brandId}
                onChange={(event) => { setBrandId(event.target.value); validation.clearFieldError("brandId") }}
                autoComplete="brand"
                required
                aria-invalid={Boolean(validation.fieldErrors.brandId)}
                aria-describedby={validation.fieldErrors.brandId ? `${fieldIds.brandId}-error` : undefined}
              />
              <FieldErrorMessage id={`${fieldIds.brandId}-error`} error={validation.fieldErrors.brandId} />
            </div>
            <div className="space-y-2">
              <Label htmlFor="username">Tên đăng nhập</Label>
              <Input
                id={fieldIds.username}
                value={username}
                onChange={(event) => { setUsername(event.target.value); validation.clearFieldError("username") }}
                autoComplete="username"
                required
                aria-invalid={Boolean(validation.fieldErrors.username)}
                aria-describedby={validation.fieldErrors.username ? `${fieldIds.username}-error` : undefined}
              />
              <FieldErrorMessage id={`${fieldIds.username}-error`} error={validation.fieldErrors.username} />
            </div>
            <div className="space-y-2">
              <Label htmlFor="password">Mật khẩu</Label>
              <Input
                id={fieldIds.password}
                type="password"
                value={password}
                onChange={(event) => { setPassword(event.target.value); validation.clearFieldError("password") }}
                autoComplete="current-password"
                required
                aria-invalid={Boolean(validation.fieldErrors.password)}
                aria-describedby={validation.fieldErrors.password ? `${fieldIds.password}-error` : undefined}
              />
              <FieldErrorMessage id={`${fieldIds.password}-error`} error={validation.fieldErrors.password} />
            </div>
            <Button className="min-h-target w-full" disabled={submitting}>
              <LogIn aria-hidden="true" />
              {submitting ? "Đang đăng nhập…" : "Đăng nhập"}
            </Button>
            <p className="text-xs text-muted-foreground">Sau khi đăng nhập, hệ thống chỉ hiển thị các chi nhánh đã được chủ sở hữu gán cùng Hồ sơ quyền.</p>
          </form>
        </CardContent>
      </Card>
    </main>
  )
}

export { SignInPage }
