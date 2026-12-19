# UI plan: Owner Platform Dashboard

**Document status:** ACTIVE

## Mục tiêu

Thiết kế lại `/owner/dashboard` thành một màn hình quản trị thương hiệu có mật độ thông tin cao, hierarchy rõ ràng và responsive từ mobile đến desktop, sử dụng design tokens và Lucide hiện có của AFTER FOUR.

## Phạm vi dữ liệu

- Giữ nguyên `GET /api/v1/owner/dashboard` và các API Owner branch context hiện có.
- Chỉ hiển thị số liệu đã có từ Brand, Branch, workforce và permission summaries.
- Do API chưa cung cấp doanh thu, đơn hàng, đơn hủy, khách hàng hoặc audit activity, các khu vực đó dùng empty state tiếng Việt, không dùng số liệu giả.

## Bố cục dự kiến

1. Global header phủ toàn viewport với tên AFTER FOUR, không gian chủ sở hữu, Brand hiện tại, Branch đang chọn, trạng thái phiên, refresh, thông báo, tài khoản Owner và Đăng xuất.
2. Sidebar Owner nằm dưới global header, chỉ chứa navigation; tablet/mobile chuyển thành Sheet drawer.
3. Hero dashboard với tiêu đề, trạng thái Brand và nút làm mới.
4. KPI cards cho chi nhánh, nhân sự hoạt động, hồ sơ quyền và mục cần xử lý.
5. Khu vực quản trị quyền/nhân sự, trạng thái chi nhánh và khu vực chỉ số bán hàng chưa khả dụng.
6. Quick actions và hoạt động gần đây với empty state an toàn.

## Trạng thái và kiểm tra

- Loading: skeleton giữ nguyên khung layout.
- Empty: thông điệp hướng dẫn, không để vùng trắng không giải thích.
- Error: thông báo tiếng Việt, `role="alert"` và nút thử lại.
- Responsive: 1440×900, 1280×800, 768px và 390px; không overflow ngang.
- Accessibility: semantic landmarks, focus-visible, icon-only controls có aria-label, target tối thiểu cho thao tác và text không chứa ID/capability key kỹ thuật.

## Đã triển khai

- Global header phủ toàn viewport với Brand hiện tại, Branch context, trạng thái thương hiệu, refresh, thông báo, tài khoản chủ sở hữu và logout.
- Sidebar desktop bắt đầu dưới header, chỉ chứa navigation; tablet/mobile dùng Sheet drawer và không lặp branding.
- Hero, KPI quản trị, tiến độ chi nhánh, nhân sự/quyền, danh sách chi nhánh, hoạt động gần đây và quick actions.
- Skeleton loading, error state có thử lại, empty state và empty state chỉ số bán hàng.
- Branch selection dùng `readOwnerBranchContext`/`selectOwnerBranch` hiện có; không thêm endpoint hoặc thay đổi authorization.
- Cho phép chọn Branch ngay từ phiên mới có `version: 0`; đây là version hợp lệ của API, không phải trạng thái loading.
- Không hiển thị Brand ID, Branch ID, capability key, exception hoặc timezone kỹ thuật.

## Evidence và test ledger

- Branch: `feat/owner-dashboard-redesign-20261219`; HEAD tại lúc kiểm tra: `82dddaf8`.
- Reference tab: Chrome đang mở tab `KiotViet - Tổng quan` tại URL được yêu cầu. Chrome Apple Events cho phép xác nhận tab/title/URL nhưng macOS chặn JavaScript DOM access và screen capture từ agent; không đọc cookie, token hoặc credential.
- AFTER FOUR headed browser evidence: `/private/tmp/after-four-owner-dashboard-evidence/after-four-owner-dashboard-desktop-1440x900.png` và `/private/tmp/after-four-owner-dashboard-evidence/after-four-owner-dashboard-mobile-390x844.png`.
- Browser check: desktop `1440px` và mobile `390px` có `scrollWidth === clientWidth`; không có `consoleErrors` hoặc `pageErrors` trong headed smoke run.
- Disposable browser check: `1440px`, `768px`, `390px` đều không overflow; Owner login thành công; năm Owner route cùng dùng một shell; header rộng đúng viewport; sidebar desktop bắt đầu dưới header; tablet/mobile dùng drawer; không duplicate AFTER FOUR/logout/Back; page errors sau login bằng `0`. Các `401` console ban đầu chỉ là probe session chưa xác thực của Owner/workforce/Root trước Owner login.
- Disposable evidence: `/private/tmp/after-four-owner-dashboard-evidence/disposable-owner-dashboard-desktop-1440x900.png`, `/private/tmp/after-four-owner-dashboard-evidence/disposable-owner-dashboard-mobile-390x844.png`, `/private/tmp/after-four-owner-dashboard-evidence/disposable-owner-dashboard-browser.json`.
- Disposable runtime: Compose project `after-four-owner-dashboard-20261219`; frontend `http://127.0.0.1:5180/owner/dashboard`; backend `http://127.0.0.1:3010`; fixture identifier `owner-dashboard-disposable` / Brand slug `af-owner-dashboard-disposable`. PostgreSQL dùng database disposable và `tmpfs`; dependency volume frontend là volume riêng của project để cleanup sau khi Owner xem xong.
- `PLAYWRIGHT_EXTERNAL_BACKEND_URL=1 npx playwright test tests/e2e/owner-dashboard.spec.ts --retries=0` — 5 passed.
- `npm run typecheck` — pass.
- `npm run lint` — pass.
- `npm run build` — pass.
- `PLAYWRIGHT_EXTERNAL_BACKEND_URL=1 npx playwright test tests/e2e/owner-dashboard.spec.ts --retries=0` — 5 passed.
- `RBENV_VERSION=3.4.13 rbenv exec ruby script/run_disposable_tests --command -- bundle exec rspec spec/requests/owner_brand_management_and_permissions_spec.rb spec/requests/platform_administration_authentication_spec.rb` — 44 examples, 0 failures.
- `git diff --check` — pass.

## Hạn chế còn lại

API Owner Dashboard hiện chưa trả doanh thu, đơn hàng, đơn hủy, khách hàng, trend time-series hoặc audit activity. UI vì vậy hiển thị empty state có giải thích, không dựng số liệu giả và không thêm chart giả.

## Chuẩn hóa toàn bộ Owner Platform — checkpoint 2026-12-19

### Route inventory

Các route nằm dưới `OwnerProtectedRoute` hiện gồm:

- `/owner/dashboard` — Tổng quan;
- `/owner/administration` — Quản trị thương hiệu, gồm các neo Chi nhánh và Quản lý/nhân viên;
- `/owner/settings/permissions` — Cài đặt quyền;
- `/owner/growth` — Tăng trưởng và mức độ hoàn thiện nền tảng;
- `/owner/notifications` — Trung tâm thông báo Owner, dùng API `/api/v1/owner/notifications` hiện có.

`/menu`, `/notifications` và các màn hình POS khác vẫn thuộc `BrandOperationalProtectedRoute`/`AppShell`. Không đưa chúng vào Owner shell vì việc chuyển guard sẽ thay đổi authorization boundary. Các màn hình invitation/sign-in vẫn là public Owner authentication flow.

### Đã triển khai

- Tạo `OwnerPlatformShell` dùng chung cho năm route Owner; shell quản lý header, sidebar, Brand/Branch context, trạng thái, retry context, logout và responsive navigation.
- Refactor shell thành cấu trúc `global header → sidebar/content`; global header nằm ngoài layout hàng dưới và phủ toàn viewport.
- Sidebar desktop bắt đầu dưới header ở breakpoint `lg`, chỉ chứa navigation; từ tablet trở xuống navigation dùng drawer và không lặp tên AFTER FOUR hoặc nút logout.
- Tạo `OwnerPageHeader` dùng cho route con với breadcrumb/context, tiêu đề, mô tả và action; không render nút Back hoặc nút “Về Dashboard” trùng với điều hướng sidebar/header.
- Dùng tên Brand thân thiện từ dashboard payload; không render Brand UUID, Branch UUID, capability key hoặc exception.
- Bổ sung neo điều hướng Chi nhánh và Quản lý/nhân viên trong Quản trị thương hiệu; không tạo route giả hoặc thay đổi API.
- Bổ sung trang Thông báo Owner từ notification client hiện có, có empty/error/loading state và thao tác đánh dấu đã đọc.
- Chuẩn hóa timezone thành nhãn tiếng Việt và giữ dữ liệu command/authorization nguyên trạng.
- Nút làm mới trên header dùng refresh handler của trang hiện tại; Dashboard refresh lại widget data thật, các trang khác refresh context hoặc dữ liệu trang của chúng.
- Loại bỏ toàn bộ nút Back/“Về Dashboard” khỏi Owner UI; giữ breadcrumb ngữ cảnh, sidebar/header và browser history làm cơ chế điều hướng.
- Chỉ giữ một nút Đăng xuất trong global header trên mọi Owner route.

### Test ledger bổ sung

- `PLAYWRIGHT_EXTERNAL_BACKEND_URL=1 npx playwright test tests/e2e/owner-platform-shell.spec.ts --retries=0` — 4 passed.
- `PLAYWRIGHT_EXTERNAL_BACKEND_URL=1 npx playwright test tests/e2e/owner-dashboard.spec.ts tests/e2e/owner-platform-shell.spec.ts tests/e2e/owner-administration-brand-switch.spec.ts tests/e2e/owner-permission-settings.spec.ts tests/e2e/owner-pos-branch-switch.spec.ts tests/e2e/platform-owner-provisioning.spec.ts tests/e2e/stage-e-growth-ui.spec.ts --retries=0` — 27 passed sau khi loại bỏ Back; fixture Root session trả 401 đúng contract nên không tạo console error giả.
- `PLAYWRIGHT_EXTERNAL_BACKEND_URL=1 npx playwright test tests/e2e/owner-dashboard.spec.ts tests/e2e/owner-platform-shell.spec.ts --retries=0` — 9 passed.
- `PLAYWRIGHT_EXTERNAL_BACKEND_URL=1 npx playwright test tests/e2e/owner-administration-brand-switch.spec.ts tests/e2e/owner-permission-settings.spec.ts tests/e2e/stage-e-growth-ui.spec.ts --retries=0` — 12 passed.
- Browser shell acceptance disposable — 5 Owner route, 1440×900/768×1024/390×844, global header width, sidebar/drawer breakpoint, duplicate branding/logout/Back, overflow — pass; page errors sau đăng nhập: `0`.
- `npm run typecheck` — pass.
- `npm run lint` — pass (sau khi thêm chú thích lint cho export hook dùng chung Fast Refresh).
- `npm run build` — pass.

### Evidence sau chuẩn hóa shell

- Desktop Dashboard: `/private/tmp/after-four-owner-platform-evidence/owner-platform-dashboard-1440x900.png`.
- Mobile Dashboard: `/private/tmp/after-four-owner-platform-evidence/owner-platform-dashboard-mobile-390x844.png`.
- Desktop Quản trị thương hiệu: `/private/tmp/after-four-owner-platform-evidence/owner-platform-administration-1440x900.png`.
- Desktop Cài đặt quyền: `/private/tmp/after-four-owner-platform-evidence/owner-platform-permissions-1440x900.png`.
- Desktop Tăng trưởng: `/private/tmp/after-four-owner-platform-evidence/owner-platform-growth-1440x900.png`.
- Desktop Thông báo: `/private/tmp/after-four-owner-platform-evidence/owner-platform-notifications-1440x900.png`.
- Global shell desktop: `/private/tmp/after-four-owner-platform-shell-20261220/owner-shell-desktop.png`.
- Global shell tablet: `/private/tmp/after-four-owner-platform-shell-20261220/owner-shell-tablet.png`.
- Global shell mobile: `/private/tmp/after-four-owner-platform-shell-20261220/owner-shell-mobile.png`.
- Headed review đang giữ tab `/owner/dashboard` mở trên frontend `5180`; desktop route checks đều có `scrollWidth === clientWidth`, mobile Dashboard cũng có `scrollWidth === clientWidth`.
- Browser review có `pageErrorCount: 0`. Hai `401` probe `/api/v1/auth/session` và `/api/v1/platform/root/session` là các provider session ẩn danh dùng chung, không phải lỗi Owner UI; chúng không bị biến thành thông báo kỹ thuật trên màn hình.
