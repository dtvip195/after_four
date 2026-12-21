# Vận hành an toàn cho POS và pha chế

**Document status:** ACTIVE

## Phạm vi và trạng thái

Tài liệu này ghi nhận các biện pháp đã triển khai từ review vận hành ngày 21/12/2026 và các điều kiện còn phụ thuộc hạ tầng bên ngoài. Mọi truy vấn và sự kiện đều bị giới hạn theo Brand/Branch ở lớp ứng dụng; không dùng dữ liệu hoặc tài khoản production trong kiểm thử.

## Đã triển khai

- Thanh toán thành công enqueue tiếp nhận phiếu pha chế sau khi transaction commit. Cron mỗi phút vẫn là đường phục hồi; kết quả replay không enqueue lần thứ hai.
- Endpoint SSE `operational-stream` được xác thực và cấp quyền theo Branch, chỉ phát tín hiệu thay đổi an toàn. Client tải lại resource bằng API hiện hành, khử sự kiện cũ/trùng và dùng polling 60 giây làm fallback.
- KDS giữ phiếu đang mở khi danh sách thay đổi; không tự làm mất phiếu Barista đang thao tác.
- Login rate limit khóa chính theo Brand + tài khoản; IP là ngưỡng phụ cao hơn để không khóa cả quán dùng chung NAT. Response có `Retry-After` backoff giới hạn.
- CSRF token không được đưa vào `localStorage`. Server cấp cookie SameSite không HttpOnly cho verifier token cùng với session; client vẫn giữ cache trong `sessionStorage` và tab mới có thể phục hồi verifier từ cookie. Cookie không thay thế kiểm tra digest phía server.
- Workspace POS chỉ lưu danh sách khóa order không nhạy cảm theo Brand/actor/Branch trong `localStorage`; nội dung đơn không được lưu trong browser storage.
- GET có retry giới hạn với backoff; mutation không tự động retry.
- Payment timestamp được so sánh bằng epoch milliseconds thay vì so sánh chuỗi.
- Các index bounded cho liệt kê Orders và lịch sử Inventory được tạo bằng migration concurrent, idempotent.
- Dashboard vận hành có endpoint báo cáo bounded theo Chi nhánh cho yêu cầu hủy, in lại, đơn nháp hết hạn và chênh lệch tiền mặt; kết quả chỉ trả nhãn tiếng Việt và tên hiển thị an toàn.
- POS cảnh báo trước một phút và đăng xuất phiên sau 15 phút không hoạt động. Đây là lớp tự khóa phía client dùng flow đăng xuất thật; thời hạn phiên server vẫn là nguồn quyết định cuối cùng và workspace index không chứa nội dung đơn.

## Partitioning, retention và RLS

Các bảng `audit_events`, `brand_audit_events`, `inventory_movements`, `order_operation_receipts`, `outbox_events`, `orders` và `solid_queue_*` hiện **chưa được partition**. Không thực hiện partition nóng trong migration này vì các bảng có khóa ngoại, khóa duy nhất, audit bất biến và worker đang chạy cần kế hoạch cut-over riêng. PostgreSQL RLS cũng chưa bật: runtime hiện dùng role ứng dụng chung và chưa có trusted transaction setting để truyền Brand/Branch context; bật RLS khi chưa có cơ chế này có thể làm hỏng fail-closed hoặc tạo cảm giác an toàn giả.

Trước khi bật partition/RLS phải có:

1. kế hoạch archive/retention được Owner phê duyệt, mốc thời gian, restore và rollback;
2. migration shadow/cut-over cho khóa ngoại, unique index và worker queue;
3. role PostgreSQL runtime riêng cùng policy kiểm chứng bằng cross-Brand/cross-Branch integration tests;
4. benchmark query plan và chạy verifier trong disposable PostgreSQL trước khi rollout.

Verifier hiện tại kiểm tra các index bounded và cố ý thất bại nếu schema bắt đầu tuyên bố partition/RLS mà chưa cập nhật runbook/contract. Đây là checkpoint rõ ràng, không phải tuyên bố hệ thống đã partition.

## QR và thanh toán chia nhỏ

Backend đã kiểm tra payload VietQR/EMVCo CRC16 và trả payload đã được policy phê duyệt. UI không tự dựng ảnh QR từ chuỗi payload, không báo trạng thái thiết bị giả. Muốn hiển thị QR phải chọn renderer/provider được Owner phê duyệt, có adapter provider-neutral, kiểm tra chữ ký/cấu hình và disposable double.

Thanh toán hiện giữ invariant một số dư cần quyết toán chính xác, idempotency và reconciliation. Split tender chỉ được bật sau khi có aggregate payment cho phép nhiều khoản cộng dồn, ledger/audit từng khoản và request specs amount-mismatch; không ghép nhiều lệnh vào UI để giả lập tính năng.

## In ấn, offline và tự khóa

Trạng thái in `submitted_to_browser`, `failed`, `unknown` là bằng chứng nghiệp vụ, không phải xác nhận phần cứng. Nút `In lại`/`Dùng phiếu tay` phải yêu cầu lý do và đi qua command hiện có. Offline chỉ hiển thị cảnh báo và cho phép đọc lại sau backoff; không tự gửi lại tạo đơn, thanh toán hoặc hủy đơn. Auto-lock dùng flow đăng xuất phiên thật sau thời gian không hoạt động; người dùng phải đăng nhập lại, không có cờ frontend nào tự cấp quyền.

## Điều chỉnh món và giới hạn bất biến

Order đã xác nhận tạo ra bằng chứng bán hàng bất biến; API hiện tại chỉ cho sửa số lượng, xóa món, ghi chú và báo giá lại khi Order còn ở trạng thái Draft. Khi phiếu đã vào pha chế, các API chỉnh sửa trả lỗi fail-closed và luồng remake/cancellation fence hiện có là đường xử lý có lý do, audit và đối soát. Không mở khóa âm thầm việc sửa Order đã thanh toán vì điều đó sẽ phá invariant Payment/Preparation. Việc mở rộng thành amendment trước khi Barista bắt đầu cần một aggregate accounting riêng, không được giả lập bằng cập nhật `orders`/`order_items` trực tiếp.

## Kiểm tra

Chạy `ruby script/verify_operational_data_boundaries.rb` trong backend cùng bộ request/domain/browser tests của CI. Mọi lần thay đổi schema hoặc provider phải cập nhật tài liệu này và test disposition tương ứng.
