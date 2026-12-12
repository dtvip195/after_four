const statusPresentation: Record<string, { label: string; className: string }> = {
  approved: { label: "Đã phê duyệt", className: "border-success-foreground/20 bg-success text-success-foreground" },
  cancelled: { label: "Đã hủy", className: "border-error-foreground/20 bg-error text-error-foreground" },
  closed: { label: "Đã đóng", className: "border-success-foreground/20 bg-success text-success-foreground" },
  completed: { label: "Hoàn tất", className: "border-success-foreground/20 bg-success text-success-foreground" },
  confirmed: { label: "Đã xác nhận", className: "border-information-foreground/20 bg-information text-information-foreground" },
  draft: { label: "Nháp", className: "border-border bg-muted text-muted-foreground" },
  dispatched: { label: "Đã chuyển pha chế", className: "border-information-foreground/20 bg-information text-information-foreground" },
  expired: { label: "Hết hạn", className: "border-error-foreground/20 bg-error text-error-foreground" },
  execution_pending: { label: "Chờ thực thi", className: "border-warning-foreground/20 bg-warning text-warning-foreground" },
  failed: { label: "Thất bại", className: "border-error-foreground/20 bg-error text-error-foreground" },
  fully_paid: { label: "Đã thanh toán", className: "border-success-foreground/20 bg-success text-success-foreground" },
  fully_refunded: { label: "Đã hoàn tiền", className: "border-information-foreground/20 bg-information text-information-foreground" },
  held: { label: "Tạm giữ", className: "border-warning-foreground/20 bg-warning text-warning-foreground" },
  in_progress: { label: "Đang thực hiện", className: "border-information-foreground/20 bg-information text-information-foreground" },
  open: { label: "Đang mở", className: "border-warning-foreground/20 bg-warning text-warning-foreground" },
  partially_refunded: { label: "Hoàn một phần", className: "border-warning-foreground/20 bg-warning text-warning-foreground" },
  pending: { label: "Đang chờ", className: "border-warning-foreground/20 bg-warning text-warning-foreground" },
  queued: { label: "Đang chờ", className: "border-warning-foreground/20 bg-warning text-warning-foreground" },
  rejected: { label: "Đã từ chối", className: "border-error-foreground/20 bg-error text-error-foreground" },
  requested: { label: "Đã yêu cầu", className: "border-warning-foreground/20 bg-warning text-warning-foreground" },
  succeeded: { label: "Thành công", className: "border-success-foreground/20 bg-success text-success-foreground" },
  unpaid: { label: "Chưa thanh toán", className: "border-warning-foreground/20 bg-warning text-warning-foreground" },
}

function operationalStatusLabel(status: string) {
  return statusPresentation[status]?.label ?? status.replaceAll("_", " ")
}

export { operationalStatusLabel, statusPresentation }
