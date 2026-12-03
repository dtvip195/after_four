import { AlertCircle, CheckCircle2 } from "lucide-react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { ApiError } from "@/lib/api-client"

function CatalogFeedback({ error, success }: { error: ApiError | null; success: string | null }) {
  if (error) {
    const title = error.status === 409 ? "Dữ liệu đã thay đổi" : error.status === 403 ? "Không đủ thẩm quyền" : "Không thể hoàn tất"
    return (
      <Alert variant="destructive">
        <AlertCircle aria-hidden="true" />
        <AlertTitle>{title}</AlertTitle>
        <AlertDescription>{error.message}</AlertDescription>
      </Alert>
    )
  }
  if (success) {
    return (
      <Alert className="border-success-foreground/25 bg-success text-success-foreground">
        <CheckCircle2 aria-hidden="true" />
        <AlertTitle>Đã cập nhật</AlertTitle>
        <AlertDescription>{success}</AlertDescription>
      </Alert>
    )
  }
  return null
}

export { CatalogFeedback }
