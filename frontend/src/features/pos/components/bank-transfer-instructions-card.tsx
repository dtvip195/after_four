import { CircleAlert, Landmark } from "lucide-react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { formatVnd } from "@/features/pos/lib/format-vnd"

import type { BankTransferInstructions } from "@/features/pos/types/operations"

function BankTransferInstructionsCard({
  instructions,
}: {
  instructions: BankTransferInstructions | null
}) {
  if (!instructions) return null

  return <Card data-testid="bank-transfer-instructions-card">
    <CardHeader>
      <CardTitle className="flex items-center gap-2"><Landmark />Chuyển khoản ngân hàng</CardTitle>
      <CardDescription>Hướng dẫn do máy chủ giới hạn theo Chi nhánh và Đơn hàng hiện tại.</CardDescription>
    </CardHeader>
    <CardContent className="space-y-3">
      {instructions.state === "configuration_required" && <Alert variant="destructive">
        <CircleAlert aria-hidden="true" />
        <AlertTitle>Chưa có cấu hình thụ hưởng được phê duyệt</AlertTitle>
        <AlertDescription>Không hiển thị tài khoản hoặc QR thay thế. Chủ sở hữu phải cung cấp cấu hình hợp lệ cho Chi nhánh.</AlertDescription>
      </Alert>}
      {instructions.state === "payment_already_settled" && <Alert>
        <AlertTitle>Thanh toán đã được quyết toán</AlertTitle>
        <AlertDescription>Không tiếp tục hướng dẫn chuyển khoản cho Đơn hàng này.</AlertDescription>
      </Alert>}
      {instructions.state === "order_not_eligible" && <Alert>
        <AlertTitle>Đơn hàng không còn nhận hướng dẫn chuyển khoản mới</AlertTitle>
        <AlertDescription>Giữ nguyên bằng chứng giao dịch đến muộn và xử lý qua đối soát; không hiển thị lại tài khoản như một yêu cầu thanh toán mới.</AlertDescription>
      </Alert>}
      {instructions.state === "ready" && instructions.beneficiary && <>
        <dl className="grid gap-3 text-sm sm:grid-cols-2">
          <Detail label="Ngân hàng" value={instructions.beneficiary.bankName} />
          <Detail label="Chủ tài khoản" value={instructions.beneficiary.accountHolder} />
          <Detail label="Số tài khoản" value={instructions.beneficiary.accountNumber} />
          <Detail label="Số tiền" value={formatVnd(instructions.amount.amount)} />
          <Detail label="Nội dung chuyển khoản" value={instructions.transferReference} />
          <Detail label="Đơn hàng" value={instructions.orderNumber} />
        </dl>
        {instructions.qrPayload && <p className="rounded-md border bg-muted/40 p-3 text-xs text-muted-foreground">Dữ liệu QR đã được phê duyệt và kiểm tra tổng kiểm được lưu, nhưng giao diện này không tạo mã QR có thể quét. Giữ chức năng thu qua QR ở trạng thái tắt cho đến khi có bộ hiển thị được đánh giá riêng và đích nhận được xác minh trong buổi diễn tập ra mắt thực tế.</p>}
        <Alert>
          <CircleAlert aria-hidden="true" />
          <AlertTitle>Chờ xác minh tiền vào</AlertTitle>
          <AlertDescription>Việc hiển thị hướng dẫn hoặc ảnh từ khách không xác nhận rằng tiền đã vào tài khoản. Chỉ ghi nhận ngân hàng đã kiểm tra và phê duyệt mới có thể quyết toán Thanh toán.</AlertDescription>
        </Alert>
      </>}
    </CardContent>
  </Card>
}

function Detail({ label, value }: { label: string; value: string }) {
  return <div><dt className="text-xs text-muted-foreground">{label}</dt><dd className="mt-1 break-all font-medium">{value}</dd></div>
}

export { BankTransferInstructionsCard }
