import { AlertTriangle, ShieldX, WifiOff } from "lucide-react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { ApiError, ApiTransportError } from "@/lib/api-client"

function OperationFeedback({ error, unknownOutcome = false }: { error: unknown; unknownOutcome?: boolean }) {
  if (!error) return null
  const requestId = error instanceof ApiError ? error.requestId : null
  const title = unknownOutcome || error instanceof ApiTransportError
    ? "Chưa xác định kết quả"
    : error instanceof ApiError && error.status === 403
      ? "Máy chủ từ chối quyền"
      : "Không thể hoàn tất"
  const Icon = unknownOutcome || error instanceof ApiTransportError ? WifiOff : error instanceof ApiError && error.status === 403 ? ShieldX : AlertTriangle
  return (
    <Alert variant="destructive">
      <Icon aria-hidden="true" />
      <AlertTitle>{title}</AlertTitle>
      <AlertDescription>
        <p>{error instanceof Error ? error.message : "Đã xảy ra lỗi không xác định."}</p>
        {requestId && <p className="mt-1 font-mono text-xs">Request ID: {requestId}</p>}
      </AlertDescription>
    </Alert>
  )
}

export { OperationFeedback }
