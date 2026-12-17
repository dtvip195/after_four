const operationalStatusLabels: Readonly<Record<string, string>> = {
  active: "Đang hoạt động", approved: "Đã phê duyệt", archived: "Đã lưu trữ",
  cancelled: "Đã hủy", closed: "Đã đóng", completed: "Đã hoàn tất", confirmed: "Đã xác nhận",
  counting: "Đang kiểm đếm", discrepancy_review: "Đang rà soát chênh lệch", draft: "Bản nháp",
  failed: "Thất bại", handed_off: "Đã bàn giao", held: "Đang tạm giữ", linked: "Đã liên kết",
  open: "Đang mở", operator_confirmed: "Nhân viên đã xác nhận", paid: "Đã thanh toán",
  partially_settled: "Đã quyết toán một phần", pending: "Đang chờ", preparing: "Đang pha chế",
  queued: "Đang xếp hàng", ready: "Sẵn sàng", requested: "Đã yêu cầu", settled: "Đã quyết toán",
  submitted: "Đã gửi", submitted_to_browser: "Đã gửi đến hộp thoại hệ thống",
  suspended: "Đã tạm ngưng", unknown: "Chưa xác định", unlinked: "Chưa liên kết",
}

function operationalStatusLabel(status: string | null | undefined) {
  return status ? operationalStatusLabels[status] ?? "Trạng thái không xác định" : "Chưa có trạng thái"
}

export { operationalStatusLabel }
