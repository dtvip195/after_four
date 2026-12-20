import { AlertTriangle, ShieldX, WifiOff } from "lucide-react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { ApiError, ApiTransportError } from "@/lib/api-client"
import { CommandRetryBlockedError } from "@/features/pos/lib/command-outcome-store"

function OperationFeedback({ error, unknownOutcome = false }: { error: unknown; unknownOutcome?: boolean }) {
  if (!error) return null
  const fieldErrors = error instanceof ApiError ? error.fieldErrors : []
  const retryAfterSeconds = error instanceof ApiError ? error.retryAfterSeconds : null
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
        <p>{error instanceof ApiError || error instanceof ApiTransportError || error instanceof CommandRetryBlockedError ? error.message : "Không thể hoàn tất thao tác. Vui lòng kiểm tra lại."}</p>
        {fieldErrors.length > 0 && (
          <ul className="mt-2 list-disc space-y-1 pl-5">
            {fieldErrors.map((fieldError, index) => (
              <li key={`${fieldError.path ?? "field"}:${fieldError.code ?? "error"}:${index}`}>
                {fieldError.message}
              </li>
            ))}
          </ul>
        )}
        {error instanceof ApiError && error.retryable && (
          <p className="mt-2">
            Có thể thử lại{retryAfterSeconds === null ? " sau khi kiểm tra trạng thái hiện tại." : ` sau khoảng ${retryAfterSeconds} giây.`}
          </p>
        )}
      </AlertDescription>
    </Alert>
  )
}

export { OperationFeedback }
