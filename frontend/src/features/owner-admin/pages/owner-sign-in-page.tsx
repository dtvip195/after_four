import { LogIn, UsersRound } from "lucide-react"
import { useState } from "react"
import { messages } from "@after-four/contracts"
import { Navigate, useNavigate } from "react-router"

import { Alert, AlertDescription } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { useFormValidation } from "@/hooks/use-form-validation"
import { PlatformApiError } from "@/lib/representation"
import { useOwnerAuth } from "@/features/owner-admin/owner-auth-context"

import type { FieldErrors } from "@/components/ui/form-validation"

type OwnerSignInField = "brandId" | "ownerId" | "password"
const fieldIds: Record<OwnerSignInField, string> = {
  brandId: "owner-brand-id",
  ownerId: "owner-id",
  password: "owner-password",
}
const brandIdentifierPattern = /^(?:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|[a-z0-9](?:[a-z0-9-]{0,98}[a-z0-9])?)$/i

function serverFieldError(error: PlatformApiError): { field: OwnerSignInField; message: string } | null {
  if (error.code === "brand_not_found" || error.code === "brand_inactive") return { field: "brandId", message: error.message }
  if (error.code === "account_not_found" || error.code === "account_inactive") return { field: "ownerId", message: error.message }
  if (error.code === "invalid_password") return { field: "password", message: error.message }
  return null
}

function OwnerSignInPage() {
  const { session, signIn } = useOwnerAuth()
  const navigate = useNavigate()
  const [brandId, setBrandId] = useState("")
  const [ownerId, setOwnerId] = useState("")
  const [password, setPassword] = useState("")
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const validation = useFormValidation<OwnerSignInField>()
  if (session) return <Navigate to="/owner/dashboard" replace />

  async function submit() {
    setError(null)
    const errors: FieldErrors<OwnerSignInField> = {}
    if (!brandId.trim()) errors.brandId = messages.authentication.errors.sign_in_brand_required
    else if (!brandIdentifierPattern.test(brandId.trim())) errors.brandId = messages.authentication.errors.sign_in_brand_format
    if (!ownerId.trim()) errors.ownerId = messages.authentication.errors.sign_in_account_required
    if (!password) errors.password = messages.authentication.errors.sign_in_password_required
    if (!validation.applyFieldErrors(errors)) return
    setBusy(true)
    try {
      await signIn(brandId, ownerId, password)
      navigate("/owner/dashboard", { replace: true })
    } catch (value: unknown) {
      if (value instanceof PlatformApiError) {
        const fieldError = serverFieldError(value)
        if (fieldError) {
          const fieldErrors: FieldErrors<OwnerSignInField> = {}
          fieldErrors[fieldError.field] = fieldError.message
          validation.applyFieldErrors(fieldErrors)
          setError(null)
        } else {
          setError(value.message)
        }
      } else {
        setError(messages.authentication.errors.sign_in_failed)
      }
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
          {Object.keys(validation.fieldErrors).length > 0 && <FormValidationSummary errors={validation.fieldErrors} fieldIds={fieldIds} />}
          <div className="space-y-2"><Label htmlFor={fieldIds.brandId}>Mã thương hiệu</Label><Input id={fieldIds.brandId} autoComplete="brand" value={brandId} onChange={(event) => { setBrandId(event.target.value); validation.clearFieldError("brandId") }} required aria-invalid={Boolean(validation.fieldErrors.brandId)} aria-describedby={validation.fieldErrors.brandId ? `${fieldIds.brandId}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.brandId}-error`} error={validation.fieldErrors.brandId} /></div>
          <div className="space-y-2"><Label htmlFor={fieldIds.ownerId}>Mã chủ sở hữu</Label><Input id={fieldIds.ownerId} autoComplete="username" value={ownerId} onChange={(event) => { setOwnerId(event.target.value); validation.clearFieldError("ownerId") }} required aria-invalid={Boolean(validation.fieldErrors.ownerId)} aria-describedby={validation.fieldErrors.ownerId ? `${fieldIds.ownerId}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.ownerId}-error`} error={validation.fieldErrors.ownerId} /></div>
          <div className="space-y-2"><Label htmlFor={fieldIds.password}>Mật khẩu</Label><Input id={fieldIds.password} type="password" autoComplete="current-password" value={password} onChange={(event) => { setPassword(event.target.value); validation.clearFieldError("password") }} required aria-invalid={Boolean(validation.fieldErrors.password)} aria-describedby={validation.fieldErrors.password ? `${fieldIds.password}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.password}-error`} error={validation.fieldErrors.password} /></div>
          <Button className="h-11 w-full" disabled={busy}>
            <LogIn />{busy ? "Đang đăng nhập…" : "Đăng nhập"}
          </Button>
        </form>
      </CardContent>
    </Card>
  </main>
}

export { OwnerSignInPage }
