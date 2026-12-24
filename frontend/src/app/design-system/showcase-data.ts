export type ColorToken = {
  name: string
  variable: `--${string}`
  purpose: string
}

export const brandColors: readonly ColorToken[] = [
  { name: "Xanh navy", variable: "--brand-navy", purpose: "Heading, navigation và vùng tin cậy" },
  { name: "Xanh Ocean", variable: "--brand-blue", purpose: "CTA, liên kết và trạng thái đang chọn" },
  { name: "Xanh băng", variable: "--brand-sky", purpose: "Nền phụ và selected surface" },
  { name: "Mực slate", variable: "--brand-ink", purpose: "Màu chữ chính trên nền sáng" },
  { name: "Trắng", variable: "--brand-white", purpose: "Bề mặt và chữ trên nền xanh" },
]

export const semanticColors: readonly ColorToken[] = [
  { name: "Nền", variable: "--background", purpose: "Nền ứng dụng" },
  { name: "Nội dung chính", variable: "--foreground", purpose: "Chữ chính" },
  { name: "Thẻ", variable: "--card", purpose: "Bề mặt độc lập" },
  {
    name: "Nội dung trên thẻ",
    variable: "--card-foreground",
    purpose: "Chữ trên thẻ",
  },
  { name: "Lớp nổi", variable: "--popover", purpose: "Bề mặt phủ nổi" },
  {
    name: "Nội dung lớp nổi",
    variable: "--popover-foreground",
    purpose: "Chữ trên lớp phủ",
  },
  { name: "Chính", variable: "--primary", purpose: "Hành động chính" },
  {
    name: "Nội dung trên màu chính",
    variable: "--primary-foreground",
    purpose: "Chữ trên màu chính",
  },
  { name: "Phụ", variable: "--secondary", purpose: "Hành động phụ" },
  {
    name: "Nội dung trên màu phụ",
    variable: "--secondary-foreground",
    purpose: "Chữ trên màu phụ",
  },
  { name: "Giảm nhấn", variable: "--muted", purpose: "Bề mặt ít nhấn mạnh" },
  {
    name: "Nội dung giảm nhấn",
    variable: "--muted-foreground",
    purpose: "Chữ phụ",
  },
  { name: "Nhấn", variable: "--accent", purpose: "Di chuột và lựa chọn" },
  {
    name: "Nội dung trên màu nhấn",
    variable: "--accent-foreground",
    purpose: "Chữ trên màu nhấn",
  },
  { name: "Đường viền", variable: "--border", purpose: "Đường phân cách nhẹ" },
  { name: "Trường nhập", variable: "--input", purpose: "Ranh giới điều khiển" },
  { name: "Vòng lấy nét", variable: "--ring", purpose: "Lấy nét bàn phím" },
  { name: "Phá hủy", variable: "--destructive", purpose: "Hành động phá hủy" },
  {
    name: "Nội dung trên màu phá hủy",
    variable: "--destructive-foreground",
    purpose: "Chữ trên màu phá hủy",
  },
]

export const statusColors: readonly ColorToken[] = [
  { name: "Bề mặt thành công", variable: "--success", purpose: "Thành công chung" },
  {
    name: "Nội dung thành công",
    variable: "--success-foreground",
    purpose: "Chữ trên màu thành công",
  },
  { name: "Bề mặt cảnh báo", variable: "--warning", purpose: "Thu hút chú ý chung" },
  {
    name: "Nội dung cảnh báo",
    variable: "--warning-foreground",
    purpose: "Chữ trên màu cảnh báo",
  },
  { name: "Bề mặt lỗi", variable: "--error", purpose: "Lỗi chung" },
  {
    name: "Nội dung lỗi",
    variable: "--error-foreground",
    purpose: "Chữ trên màu lỗi",
  },
  {
    name: "Bề mặt thông tin",
    variable: "--information",
    purpose: "Thông tin hệ thống",
  },
  {
    name: "Nội dung thông tin",
    variable: "--information-foreground",
    purpose: "Chữ trên màu thông tin",
  },
]

export const sampleOrders = [
  { id: "#AF-000128", time: "09:42", label: "Mẫu A", amount: "125.000 ₫" },
  { id: "#AF-000129", time: "09:47", label: "Mẫu B", amount: "86.000 ₫" },
  { id: "#AF-000130", time: "09:51", label: "Mẫu C", amount: "214.000 ₫" },
] as const

export const sampleProducts = [
  { name: "Cà phê sữa", note: "Mẫu sản phẩm", price: "45.000 ₫" },
  { name: "Cold brew cam", note: "Mẫu sản phẩm", price: "58.000 ₫" },
  { name: "Matcha latte", note: "Mẫu sản phẩm", price: "62.000 ₫" },
] as const

export const sectionLinks = [
  ["tokens", "Biến thiết kế"],
  ["typography", "Kiểu chữ"],
  ["buttons", "Nút"],
  ["forms", "Biểu mẫu"],
  ["feedback", "Phản hồi"],
  ["primitives", "Thành phần cơ sở"],
  ["preview", "Bản xem trước POS"],
] as const
