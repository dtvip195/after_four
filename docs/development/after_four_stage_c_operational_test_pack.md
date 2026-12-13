# AFTER FOUR Stage C First-Branch Operational Test Pack

**Document status:** ACTIVE

**Operational readiness:** READY FOR OWNER-LED NON-PRODUCTION REHEARSAL

**Prepared:** 2026-12-13 (Asia/Tokyo)

This pack separates automated software evidence from browser/printer checks and real staff rehearsal. A browser dialog is not proof that paper printed. Do not record a physical `PASS` without observed paper and retained evidence.

## 1. Safety and environment

Use a non-Production environment and invocation-owned disposable PostgreSQL 18.7 data. Never point rehearsal helpers at `after_four_development` or Production.

From `backend/`, the approved automated isolation wrapper is:

```bash
bundle exec ruby script/run_disposable_tests [SPEC ...]
```

The wrapper creates, labels, verifies, and removes only its own PostgreSQL container/database. If Docker recovery is needed, use the repository's ownership marker procedure; never delete a container or volume by guessed name.

Before browser rehearsal, record:

- branch/commit SHA;
- frontend and backend image IDs;
- exact database name and PostgreSQL version;
- test Branch, test users, and roles;
- browser/OS versions;
- printer make/model, connection, driver, paper width, and firmware;
- start/end time in Asia/Ho_Chi_Minh and evidence collector.

## 2. Required devices and roles

- One cashier laptop/tablet at 390 px, 768 px, and 1440 px viewport checks.
- Chrome or another approved Chromium browser with popups/print UI available.
- Optional test 80 mm receipt printer at the cashier destination.
- Optional test 80 mm printer at the preparation-bar destination.
- Numbered manual fallback slips and a pen.
- One Owner test account, one Branch Manager test account, and one Staff test account with non-Production MFA/passkeys.
- Two staff participants for handoff mismatch rehearsal where available.

Do not use real customer data, bank destinations, passwords, tokens, or Production credentials in screenshots.

## 3. Test data

Create data only through supported Application/UI workflows:

- one dine-in Draft without table reference;
- one dine-in Draft with `Bàn 12`;
- one takeaway Draft;
- a multi-item accepted Order with modifiers and a note;
- one fully paid Order eligible for a customer receipt;
- one Preparation Ticket with partial completion, then full completion;
- one sellable Catalog variant that may be toggled in this disposable Branch.

Record UUIDs privately in the test evidence. Never insert or update business state with SQL.

## 4. Automated software verification

Run and retain exit codes for:

```bash
cd backend
bundle exec ruby script/run_disposable_tests
bin/rubocop
bin/brakeman --no-pager
bundle exec packwerk check
bundle exec packwerk validate

cd ../frontend
npm run typecheck
npm run lint
npm run build
```

Expected: all commands exit 0. These checks do not establish physical printer or real-staff acceptance.

## 5. Handoff rehearsal — hướng dẫn vận hành

1. Mở **Bàn giao & in** tại `/service`.
2. Xác nhận ticket đang pha hiển thị số món hoàn tất nhưng không có nút bàn giao.
3. Hoàn tất toàn bộ món trong **Pha chế**; quay lại `/service` và bấm **Làm mới**.
4. Bấm **Xác nhận đủ món & sẵn sàng**. Kiểm tra mã đơn, món, số lượng, modifier, dine-in/takeaway và bàn trước khi xác nhận.
5. Với takeaway, đọc/khớp mã đơn rồi bấm **Khớp mã đơn & đã nhận**.
6. Với dine-in có bàn, kiểm tra vị trí thật rồi bấm **Đúng bàn & đã nhận**. Nút này phải bị khóa khi không có table reference.
7. Tải lại trang. Trạng thái phải giữ nguyên; không bấm lại để “chắc chắn”.
8. Để một ticket `ready` quá 10 phút; kiểm tra cảnh báo **Chờ nhận >10 phút**.
9. Nếu ghi nhầm hoặc có tranh chấp, nhập lý do vào **Ghi nhận vấn đề**. Không sửa/xóa history cũ.

Evidence: ảnh trước/sau, timestamp, Order/Ticket reference, actor role, response/status code nếu lỗi.

## 6. Receipt and preparation print rehearsal

1. Từ **Đơn hàng**, chọn Order đã thanh toán và bấm **Mở preview biên nhận**.
2. Kiểm tra số đơn, món, số lượng, tổng, trạng thái thanh toán, table reference (nếu có) và fingerprint.
3. Bấm **Tạo preview**, sau đó **Mở hộp thoại in**.
4. Nếu hủy dialog, không bấm “đã in thành công”. Chọn **Không rõ kết quả** hoặc **In thất bại** với lý do phù hợp.
5. Chỉ bấm **Đã kiểm tra giấy in thành công** sau khi nhìn thấy bản giấy đúng và đủ.
6. Với Preparation Ticket, tạo job từ thẻ handoff; kiểm tra modifier, note, kênh phục vụ và bàn.
7. Reprint bắt buộc nhập lý do. So sánh fingerprint và nội dung với job gốc; chúng phải giống tuyệt đối.
8. Ngắt kết nối printer hoặc chọn printer unavailable; kết quả lỗi/unknown phải còn sau reload.
9. Dùng phiếu tay đánh số khi cần và ghi **Dùng phiếu tay có đánh số** cùng lý do.

Physical evidence: ảnh toàn tờ giấy với thước đo khổ, job ID/fingerprint, printer/driver, dialog/result, lỗi kết nối, bản fallback. Che mọi dữ liệu nhạy cảm.

## 7. Optional table-reference rehearsal

1. Tạo dine-in Order không chọn bàn; Order phải hợp lệ.
2. Tạo dine-in Order với `  Bàn   12  `; UI phải hiển thị `Bàn 12` sau reload.
3. Khi Order còn Draft, đổi thành `Sân 2` và nhập lý do; kiểm tra history không bị ghi đè.
4. Thử xóa/thay giá trị đang có mà không nhập lý do; yêu cầu phải bị từ chối.
5. Thử đặt table reference cho takeaway; yêu cầu phải bị từ chối.
6. Xác nhận table reference xuất hiện nhất quán ở POS, Preparation, service và print preview.

## 8. Rapid-stockout rehearsal

1. Staff mở `/availability`: xem được trạng thái nhưng không được thay đổi.
2. Branch Manager/Owner có MFA chọn món, nhập lý do và tùy chọn giờ dự kiến, rồi bấm **Đánh dấu tạm hết**.
3. Mở một tab POS cũ; xác nhận Draft chứa món đó. Khi confirm, backend phải từ chối và giữ Draft để sửa.
4. Gọi trực tiếp API bằng phiên hợp lệ nhưng với version cũ; phải nhận conflict, không ghi đè trạng thái mới.
5. Kiểm tra Order đã accepted trước stockout không thay đổi. Nếu không thể pha, dùng cancellation/remake hiện hữu; không tự Refund.
6. Kiểm tra menu vẫn published và không xuất hiện quantity/inventory giả.
7. Bấm **Khôi phục bán**, tải lại POS và xác nhận món bán lại theo version mới.

## 9. Network, browser, and recovery matrix

| Scenario | Expected outcome |
|---|---|
| Response lost after a command | UI reports unknown; reload authoritative state before retry. |
| Duplicate click | One idempotent fact/job; replay does not duplicate business state. |
| Browser reload | Handoff, availability, Print Job, and table reference restore from backend. |
| Printer disconnected | Job remains failed/unknown; Order/Payment/Preparation unchanged. |
| Print dialog cancelled | Never reported as physical success. |
| Stale availability version | Conflict with reload instruction; latest server state wins. |
| Wrong Branch URL/resource | Empty/concealed/not-found response; no data disclosure. |
| Manual fallback | Numbered slip and attributable `fallback_used` fact. |

## 10. Evidence and defect format

For every scenario record `PASS`, `FAIL`, `NOT_RUN`, or `BLOCKED`, plus:

```text
Scenario:
Environment / SHA:
Actor / Branch:
Started / ended (Asia/Ho_Chi_Minh):
Steps:
Expected:
Observed:
HTTP status and safe error code:
Job / Order / Ticket reference:
Screenshot or video path:
Printer / browser details:
Severity and operational workaround:
```

Do not attach raw cookies, CSRF values, WebAuthn material, database secrets, invitation/bootstrap tokens, or payment secrets.

## 11. Reset and stop procedure

- Finish or intentionally abandon each test through supported UI/Application commands.
- Preserve screenshots and job/event references before cleanup.
- Let `script/run_disposable_tests` remove only its invocation-owned database/container.
- Do not use `docker compose down -v`, broad volume deletion, `db:drop`, `db:reset`, or direct SQL cleanup against shared Development.
- Return printers, browser defaults, cables, and network settings to their recorded pre-test state.

## 12. Acceptance boundary

Automated software verification may be `PASS` while these remain `NOT_RUN`:

- browser-specific print behavior across the selected OS/browser;
- actual 80 mm layout and cutter behavior;
- USB/network disconnect and restore on selected hardware;
- real-staff peak-hour handoff rehearsal.

Only the Owner's later operational review may close those gates.
