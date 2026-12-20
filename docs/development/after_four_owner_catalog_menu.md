# Owner Catalog/Menu UI

**Document status:** ACTIVE

## Phạm vi

Owner Catalog dùng route `/owner/menu` và `OwnerPlatformShell` dùng chung. UI giữ Brand từ Owner session, Branch từ Branch context do máy chủ trả về, và không cho chọn Brand tùy ý trong trang Catalog.

Luồng dữ liệu là:

`Owner session → Branch context → Catalog Administration snapshot → bảng tìm kiếm/lọc → Catalog application commands`

Các lệnh tạo/cập nhật danh mục, món, phiên bản, modifier, giá nháp và phạm vi bán đi qua API Catalog hiện có với Owner CSRF, `If-Match` và idempotency key theo hợp đồng hiện tại. Không có truy cập Active Record trực tiếp từ frontend và không có dữ liệu kinh doanh giả trong production code.

## UX đã triển khai

- Owner dùng một global header toàn chiều ngang; điều hướng chính nằm ngang trong header trên desktop và chuyển thành drawer trên tablet/mobile. Không có sidebar thương hiệu lặp lại.
- Danh sách món theo hierarchy kiểu vận hành F&B: thanh công cụ, nút `Món mới`, bảng trên desktop và thẻ trên màn hình nhỏ.
- Tìm theo mã/tên món, lọc theo danh mục và vòng đời.
- Dialog `Món mới` chỉ bật các lựa chọn đã có command/domain thật (`Món mới`, `Topping / phụ thêm`); `Dịch vụ đi kèm` và `Combo` hiển thị rõ là chưa hỗ trợ, không giả lập nghiệp vụ.
- Phân trang cục bộ, trạng thái trống, loading skeleton, lỗi tiếng Việt và trạng thái thành công.
- Tóm tắt danh mục, món, phiên bản hoạt động và phiên bản đủ điều kiện bán.
- Cấu hình danh mục/món/phiên bản, modifier/topping, giá nháp và phạm vi bán.
- Loading skeleton, empty state, lỗi tiếng Việt, thông báo thành công và responsive 1440px, tablet, 390px.
- Không render UUID, capability key, mã quyết định nội bộ hoặc exception cho người dùng.

## Ranh giới chính sách

Owner Decision Baseline hiện không ủy quyền lệnh vòng đời sản phẩm và chưa quyết định authority cho công bố exact price. Vì vậy UI không giả lập nút kích hoạt sản phẩm, không tuyên bố giá nháp là giá bán và giữ trạng thái `policy_decision_required` fail-closed từ API. Category/variant/modifier lifecycle, assortment và các thao tác được API hiện tại cho phép vẫn dùng command thật.

Muốn đưa món mới vào POS ở trạng thái bán được cần Owner phê duyệt hai quyết định trên và bổ sung application command/API/spec tương ứng qua Catalog bounded context. Không được giải quyết bằng SQL trực tiếp, fixture production hoặc bypass authorization.

## Kiểm chứng

- `npm run typecheck`
- `npm run lint`
- `npm run build`
- `PLAYWRIGHT_EXTERNAL_BACKEND_URL=... npx playwright test tests/e2e/owner-*.spec.ts`
- Browser disposable: tạo `Nước uống` và `Trà đào cam sả` qua Owner UI, reload và xác nhận món hiển thị trong phạm vi `Playwright Branch`.

KiotViet chỉ được dùng làm tham chiếu UX cho header, điều hướng, danh sách, tìm kiếm/lọc, hierarchy và density; không sao chép source, cookie, token, credential, logo, hình ảnh hoặc dữ liệu riêng tư.
