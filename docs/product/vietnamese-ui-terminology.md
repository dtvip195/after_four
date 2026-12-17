# AFTER FOUR Vietnamese UI terminology

**Document status:** ACTIVE

Vietnamese (`vi-VN`) is the required language for user-facing web, mobile, and backend-generated messages. Technical identifiers and machine-readable contracts remain unchanged.

| Technical concept | Vietnamese UI label |
|---|---|
| Brand | Thương hiệu |
| Branch | Chi nhánh |
| Platform Root | Quản trị nền tảng |
| Owner | Chủ sở hữu |
| Manager | Quản lý |
| Staff | Nhân viên |
| Permission | Quyền |
| Permission Profile | Hồ sơ quyền |
| Capability | Quyền thao tác |
| Order | Đơn hàng |
| Preparation | Pha chế |
| Payment | Thanh toán |
| Customer Profile | Hồ sơ khách hàng |
| Loyalty | Khách hàng thân thiết |
| Active | Đang hoạt động |
| Suspended | Tạm ngưng |
| Archived | Đã lưu trữ |
| Pending | Đang chờ |
| Failed | Thất bại |

Use labels in context rather than mechanically replacing words. Proper names, user-entered text, URLs, email addresses, and established abbreviations such as AFTER FOUR, POS, QR, PIN, TOTP, UUID, VND, and Passkey may remain unchanged. Raw permission keys, enum values, translation keys, exception names, and internal error codes must never be the primary visible label.

The scoped CI guard is `ruby script/verify_vietnamese_ui.rb`. Add an allowlist entry only for an established proper name or technical abbreviation. A new business term belongs in this terminology table and in a finite presentation mapping when it represents a machine code or enum; it must not be allowlisted merely to make CI pass.
