# AFTER FOUR UI/UX Design System

**Document status:** ACTIVE

**Phiên bản:** `v0.2` — quy chuẩn đã được Owner uỷ quyền triển khai trên branch UI.

**Phạm vi:** Frontend React/Vite/Tailwind của AFTER FOUR, gồm Owner Platform, POS & Operations, xác thực và Platform Root. Tài liệu này là cơ sở để duyệt trước khi triển khai thay đổi UI.

## 1. Định hướng sản phẩm

AFTER FOUR là hệ thống POS và quản trị chuỗi quán cà phê theo mô hình Brand → Branch → POS & Operations. Sản phẩm có hai nhóm nhu cầu khác nhau nhưng dùng chung ngôn ngữ thị giác:

- **Owner:** quản trị thương hiệu, chi nhánh, nhân sự, quyền, thực đơn, kho, khách hàng và báo cáo.
- **Manager/Staff:** thao tác vận hành tần suất cao tại chi nhánh: POS, đơn hàng, bếp, phục vụ, tồn kho, ca tiền và chốt ngày.
- **Platform Root:** quản trị nền tảng ở một vùng quyền hạn biệt lập, không được kế thừa quyền Owner/Manager/Staff.

Đối tượng chính cần giao diện nhanh, rõ trạng thái và ít gây nhầm lẫn khi làm việc liên tục. Vì vậy hướng thiết kế được chọn là **Clean & Crisp Operational Dashboard**: nền trắng và xanh băng để tạo không gian thở, xanh nước biển cho điều hướng và hành động chính, bố cục giàu dữ liệu nhưng không chật chội.

### Nguyên tắc cốt lõi

1. Mỗi màn hình chỉ có một hành động chính dễ nhận biết; hành động phụ có thứ bậc rõ ràng.
2. Trạng thái, phạm vi Brand/Branch và quyền hiện tại phải được nhìn thấy trước khi người dùng thao tác.
3. Màu xanh là tín hiệu điều hướng/hành động, không phải màu phủ toàn bộ màn hình.
4. Dữ liệu quan trọng không được truyền đạt bằng màu sắc đơn độc; luôn có nhãn, biểu tượng hoặc văn bản trạng thái.
5. Mọi giao diện mới phải ưu tiên Vietnamese `vi-VN`, đúng dấu, đúng định dạng số/ngày/tiền.
6. Không dùng gradient tím-xanh, nền tối xanh phủ diện rộng, emoji làm icon hoặc hiệu ứng trang trí không phục vụ thao tác.

## 2. Cơ sở từ UI UX Pro Max

Đã kích hoạt skill **UI UX Pro Max** và chạy các truy vấn cho dashboard SaaS nội bộ, POS vận hành đa vai trò, bảng dữ liệu, modal/form và icon navigation.

- Kết quả phù hợp nhất là **Data-Dense Dashboard** kết hợp **Enterprise Gateway**: ưu tiên bảng dữ liệu, KPI, bộ lọc và đường dẫn tác vụ ngắn.
- Kết quả “Bakery/Cafe” thiên về màu nâu ấm và bố cục marketing không phù hợp với hệ thống vận hành nội bộ, nên không được chọn.
- UI UX Pro Max đề xuất Be Vietnam Pro + Noto Sans cho sản phẩm tiếng Việt. Repository đã có Be Vietnam Pro self-hosted đầy đủ trọng số; quy chuẩn này giữ font hiện có để tránh thêm dependency và bảo toàn hiển thị tiếng Việt.
- Truy vấn icon không cho kết quả riêng biệt; repository đã dùng `lucide-react` và `AGENTS.md` quy định Lucide là icon family duy nhất. Vì vậy Lucide tiếp tục là chuẩn chính thức.

## 3. Hiện trạng đã quét

### Stack và điểm đặt token

- Frontend: React 19, TypeScript, Vite, Tailwind CSS v4, `@tailwindcss/vite`, shadcn/ui và Radix.
- Không có `tailwind.config.*` ở frontend; Tailwind v4 dùng CSS-first trong `frontend/src/styles/globals.css`.
- `frontend/components.json` đang dùng style `radix-nova`, CSS variables và Lucide.
- `frontend/src/styles/fonts.css` đã self-host Be Vietnam Pro 400/500/600/700 và Geist Mono Variable.
- `frontend/src/styles/globals.css` là nguồn token hiện tại, đồng thời chứa token shadcn, `.public-theme`, `.pos-workspace` và `.operational-workspace`.
- App composition nằm ở `frontend/src/main.tsx`, `frontend/src/App.tsx` và routing chính ở `frontend/src/app/public-app.tsx` / `platform-root-app.tsx`.

### Cấu trúc đã kiểm kê

- 32 page files.
- 23 UI primitives trong `frontend/src/components/ui/`.
- 34 feature components.
- 17 feature API files.
- Ba shell lớn: Owner Platform, Operations/POS và Platform Root.

### Điểm mạnh cần giữ

- Đã có semantic CSS variables, theme xanh/trắng cho product plane, font Be Vietnam Pro và font mono cho mã kỹ thuật.
- Đã có skip link, focus-visible, mobile navigation, branch scope selector và các workspace riêng cho POS/Operations.
- Một số màn hình Owner gần đây đã có xử lý responsive theo card/table và trạng thái rõ ràng.

### Khoảng cách cần xử lý

- `:root` vẫn còn bộ token nâu/kem cũ, trong khi `.public-theme`, `.pos-workspace` và `.operational-workspace` lặp lại nhiều token xanh tương tự nhưng khác tên/giá trị.
- Platform Root đang dùng theme tối và màu emerald được hard-code ở shell/page. Đây là vùng quyền hạn biệt lập theo kiến trúc, cần được xử lý như secure-plane variant, không gộp cơ học vào product plane.
- Một số notification shell và Platform pages còn màu hex trực tiếp, chưa dùng hoàn toàn semantic token.
- Chưa có một bảng token canonical duy nhất cho màu, shadow, focus ring và trạng thái dùng xuyên suốt các shell.
- Một số nhãn trong design-system playground còn tiếng Anh, trong khi UI sản phẩm yêu cầu `vi-VN`.

## 4. Bảng màu chuẩn

### Token canonical đề xuất

| Vai trò | Token đề xuất | Hex | Cách dùng |
|---|---|---:|---|
| Canvas chính | `--af-color-canvas` | `#F8FAFC` | Nền trang, khu vực thở |
| Surface | `--af-color-surface` | `#FFFFFF` | Card, panel, table, modal |
| Ice surface | `--af-color-surface-tint` | `#F0F7FF` | Khu vực phụ, selected nhẹ |
| Primary | `--af-color-primary` | `#0066CC` | CTA chính, link, active navigation |
| Primary hover | `--af-color-primary-hover` | `#0052A3` | Hover/focus action |
| Primary active | `--af-color-primary-active` | `#003F7D` | Pressed/active rõ ràng |
| Primary soft | `--af-color-primary-soft` | `#EAF4FF` | Badge, selected row, info surface |
| Navy text | `--af-color-navy-950` | `#0B1F3A` | Heading, navigation text đậm |
| Text chính | `--af-color-text` | `#0F172A` | Nội dung chính |
| Text phụ | `--af-color-text-secondary` | `#475569` | Mô tả, metadata dễ đọc |
| Text phụ nhẹ | `--af-color-text-muted` | `#64748B` | Hint không quan trọng; không dùng cho body nhỏ |
| Border | `--af-color-border` | `#E2E8F0` | Viền mặc định |
| Border mạnh | `--af-color-border-strong` | `#CBD5E1` | Input, divider cần nhận biết |
| Accent teal | `--af-color-accent` | `#0F766E` | Điểm nhấn phụ rất tiết chế |
| Accent surface | `--af-color-accent-soft` | `#CCFBF1` | Badge/accent background |
| Success text | `--af-color-success` | `#166534` | Thành công/trạng thái active |
| Success surface | `--af-color-success-soft` | `#ECFDF3` | Nền success |
| Warning text | `--af-color-warning` | `#92400E` | Cảnh báo cần chú ý |
| Warning surface | `--af-color-warning-soft` | `#FFFBEB` | Nền warning |
| Error text | `--af-color-error` | `#B42318` | Lỗi/destructive |
| Error surface | `--af-color-error-soft` | `#FEF3F2` | Nền lỗi/destructive nhẹ |
| Info text | `--af-color-info` | `#075985` | Thông tin bổ trợ |
| Info surface | `--af-color-info-soft` | `#F0F9FF` | Nền info |
| Focus ring | `--af-color-focus` | `#0066CC` | Focus keyboard 2px |
| Overlay | `--af-color-overlay` | `rgba(15, 23, 42, 0.42)` | Dialog/sheet overlay |

`#0066CC` là primary canonical vì cho tương phản phù hợp với chữ trắng ở cỡ thông thường. `#0284C7` có thể dùng làm màu phụ hoặc nền non-text, nhưng không mặc định dùng chữ trắng cỡ nhỏ trên màu này nếu chưa kiểm tra tương phản.

### Quy tắc màu

- Nền trang mặc định là `#F8FAFC`; surface là `#FFFFFF`; `#F0F7FF` chỉ dùng để phân lớp nhẹ.
- Primary blue được dành cho CTA, active navigation, link, focus và selected state. Không dùng blue làm nền toàn trang.
- Chữ trên nền primary phải là `#FFFFFF`; chữ trên nền trắng dùng `#0F172A` hoặc `#475569`.
- Badge trạng thái cần cặp text/surface tương ứng và luôn có nhãn rõ ràng.
- Mọi cặp màu mới phải được kiểm tra WCAG AA: tối thiểu 4.5:1 cho text thường, 3:1 cho text lớn và thành phần non-text/focus cần nhận biết.
- Không đặt primary, error hoặc warning cạnh nhau chỉ bằng màu; dùng khoảng cách, nhãn và icon Lucide khi cần.

## 5. Typography

### Font family

- **Heading và body:** `Be Vietnam Pro`, dùng asset đã có trong `frontend/src/styles/fonts.css`.
- **Mã tài khoản, branch code, ID, số liệu cần căn cột:** `Geist Mono Variable`.
- Không thêm font package mới trong đợt chuẩn hoá này. Noto Sans chỉ là phương án nghiên cứu nếu kiểm thử sau này chứng minh Be Vietnam Pro chưa đủ cho một vùng đặc biệt.

### Type scale

| Token | Kích thước / line-height | Weight | Dùng cho |
|---|---:|---:|---|
| `meta` | 12 / 16 | 400–500 | Hint, timestamp, eyebrow ngắn |
| `label` | 14 / 20 | 500–600 | Label, button phụ, table header |
| `body` | 16 / 24 | 400–500 | Nội dung mặc định, form input |
| `section` | 18 / 26 | 600 | Tiêu đề card/section |
| `page` | 24 / 32 | 600–700 | Tiêu đề trang |
| `display` | 32 / 40 | 700 | Hero/KPI chính |
| `display-lg` | 40 / 48 | 700 | Chỉ dùng cho dashboard hero khi cần |

Quy tắc bổ sung:

- Body mobile không nhỏ hơn 16px cho nội dung tương tác.
- Độ dài dòng mục tiêu là 60–75 ký tự ở desktop và 35–60 ký tự ở mobile.
- Chỉ dùng chữ hoa cho eyebrow hoặc nhãn rất ngắn; không viết hoa toàn bộ nội dung tiếng Việt.
- Không để text tràn khỏi button/card; tiêu đề dài cần wrap có chủ ý hoặc ellipsis kèm accessible full label.

## 6. Layout, spacing và surface

### Spacing

Dùng nhịp cơ sở 4px, ưu tiên dãy: `4, 8, 12, 16, 20, 24, 32, 40, 48, 64`.

- Padding control: 12–16px ngang, tối thiểu 44px chiều cao vùng chạm.
- Padding card: 20–24px desktop, 16px mobile.
- Khoảng cách giữa section: 32–48px.
- Gutter trang: 16px mobile, 24px tablet, 32px desktop.
- Không dùng margin âm để sửa lỗi layout; giải quyết bằng grid/flex và container rõ ràng.

### Container và breakpoint

- Mobile-first; kiểm tra tối thiểu ở `320`, `375`, `414`, `768`, `1024` và `1440px`.
- Nội dung quản trị thông thường giới hạn khoảng 1440px; POS/table rộng có thể dùng vùng 1600px nhưng vẫn phải có layout fallback.
- Không để toàn trang xuất hiện horizontal scroll. Bảng rộng chỉ được scroll trong container có chủ đích hoặc chuyển thành card ở mobile.
- Ưu tiên CSS grid cho dashboard và flex cho toolbar; không ép các form nhiều trường vào một hàng trên mobile.

### Radius và shadow

| Thành phần | Radius |
|---|---:|
| Input, button, select | 8px |
| Card, table surface | 12px |
| Dialog, sheet | 16px |
| Badge/chip/avatar | 9999px |

Shadow phải lạnh và rất nhẹ, ví dụ `0 8px 24px rgba(15, 23, 42, 0.08)`. Không dùng shadow nặng, glow xanh hoặc viền đậm để tạo hierarchy; ưu tiên surface, spacing và border `#E2E8F0`.

### Z-index contract

`0` content, `10` sticky section, `20` header, `40` popover, `50` sheet/drawer, `100` dialog, `1000` toast/critical overlay. Mỗi layer cần có lý do; không tự ý dùng z-index lớn hơn contract.

## 7. Quy chuẩn component

### Button và action

- Primary blue: một CTA chính mỗi khu vực tác vụ.
- Secondary: nền trắng, border `#CBD5E1`, text `#0F172A`.
- Tertiary: không viền, dùng cho hành động ít quan trọng.
- Destructive: dùng cặp error text/surface và confirmation khi mutation không dễ hoàn tác.
- Tất cả button có trạng thái hover, active, focus-visible, disabled và loading; không để loading tạo layout shift.
- Icon-only button phải có accessible name và tooltip phù hợp; vùng chạm tối thiểu 44×44px.

### Navigation và shell

- Active route cần đồng thời có icon Lucide, label và selected surface; không chỉ đổi màu chữ.
- Owner Platform và Operations dùng product-plane blue/white tokens, nhưng giữ nav hierarchy riêng để tránh lẫn ngữ cảnh.
- Platform Root là secure-plane riêng; có thể dùng biến thể navy/white sau khi được duyệt, nhưng không được kế thừa quyền, route hoặc context từ Owner.
- Header sticky phải giữ branch scope, trạng thái và tài khoản trong vùng nhìn thấy; mobile chuyển nhóm phụ vào sheet có focus trap.

### Form và validation

- Label luôn hiển thị; placeholder không thay thế label.
- Required, helper text và lỗi inline dùng tiếng Việt tự nhiên.
- Error summary phải focusable; lỗi trường được liên kết bằng `aria-describedby`.
- Submit đang xử lý phải disable đúng phạm vi, giữ dữ liệu nhập và hiển thị trạng thái.
- Dialog destructive cần nêu rõ đối tượng, trạng thái sau mutation và hành động huỷ.

### Table và dữ liệu vận hành

- Desktop ưu tiên cột định danh, trạng thái, phạm vi và action; cột phụ có thể ẩn theo breakpoint.
- Số tiền, ID và mã dùng `Geist Mono` hoặc tabular numbers để căn cột.
- Row hover/selected phải có surface tint; không dùng màu chữ đỏ/xanh đơn độc để biểu thị trạng thái.
- Mobile chuyển sang card hoặc scroll nội bộ có tiêu đề cột/aria rõ ràng; không làm vỡ viewport.
- Bộ lọc phải hiển thị giá trị đang áp dụng, có clear/reset và trạng thái loading rõ.

### Dialog, drawer và sheet

- Focus trap, Escape, nút đóng có accessible name và trả focus về trigger.
- Nội dung dài scroll bên trong vùng nội dung; footer action giữ ổn định.
- Không để dialog vượt viewport ở 320/375px; form dài dùng sheet hoặc modal có layout phân đoạn.

### Status, icon và motion

- Status dùng badge/text/icon kết hợp; ví dụ “Đang hoạt động”, “Tạm ngưng”, “Đã vô hiệu hoá”.
- Lucide React là icon family duy nhất; stroke nhất quán 1.75–2px.
- Icon trang trí có `aria-hidden`; icon độc lập có nhãn truy cập.
- Tuyệt đối không dùng emoji làm icon chức năng.
- Micro-interaction 150–220ms, modal/sheet 220–300ms, ưu tiên opacity/transform. Phải tôn trọng `prefers-reduced-motion`.

## 8. Accessibility và chất lượng

- Mục tiêu WCAG AA cho text, focus, form và non-text controls.
- Keyboard có thể đi qua toàn bộ navigation, toolbar, table action, dialog và sheet.
- Focus ring rõ, tối thiểu 2px, không bị `outline: none` nếu chưa có replacement hợp lệ.
- Semantic HTML trước ARIA; heading order không nhảy cấp.
- Kiểm tra 320/375/414/768/1024/1440px, zoom 200% và reduced motion.
- Dành không gian cho loading/ảnh để tránh layout shift; không render skeleton gây nhấp nháy.
- Lazy-load route nặng khi hợp lý, nhưng không để split route làm mất error boundary hoặc trạng thái loading tiếng Việt.
- Không tạo mock business logic trong production module.

## 9. Roadmap file/màn hình theo ưu tiên

Owner đã uỷ quyền triển khai toàn bộ lộ trình. Thứ tự thực thi là từ nền tảng khung → component dùng chung → shell → màn hình chi tiết.

### P0 — Token và nguồn chuẩn giao diện

1. `frontend/src/styles/globals.css` — gom token màu, typography, radius, shadow, focus và semantic state vào một bảng canonical; giảm trùng lặp giữa `.public-theme`, `.pos-workspace` và `.operational-workspace`.
2. `frontend/src/styles/fonts.css` — kiểm tra mapping font/weight và fallback tiếng Việt; không thêm dependency mới.
3. `frontend/components.json` — xác nhận contract shadcn/Radix/Lucide.
4. `frontend/src/app/design-system/design-system-page.tsx` và các file trong `frontend/src/app/design-system/` — biến thành playground tiếng Việt và nguồn kiểm thử token.
5. Các primitives trong `frontend/src/components/ui/`: `button.tsx`, `card.tsx`, `badge.tsx`, `input.tsx`, `input-group.tsx`, `label.tsx`, `select.tsx`, `textarea.tsx`, `checkbox.tsx`, `switch.tsx`, `radio-group.tsx`, `table.tsx`, `tabs.tsx`, `dialog.tsx`, `drawer.tsx`, `sheet.tsx`, `alert.tsx`, `alert-dialog.tsx`, `form-validation.tsx`, `progress.tsx`, `tooltip.tsx`, `command.tsx`.

**Tiêu chí ra khỏi P0:** không còn raw hex trong consumer UI mới; primitive có đủ focus/disabled/loading/error; token pair đạt contrast; design-system page hiển thị đúng palette và type scale.

### P1 — App composition, shell và access flow

1. `frontend/src/main.tsx`, `frontend/src/App.tsx` — thống nhất theme boundary, focus/scroll restoration và error handling ở cấp app.
2. `frontend/src/features/owner-admin/components/owner-platform-shell.tsx` — page container, header/footer, context alert.
3. `frontend/src/features/owner-admin/components/owner-dashboard-header.tsx` và `owner-dashboard-navigation.tsx` — hierarchy Owner, branch scope, active route, responsive menu.
4. `frontend/src/app/layout/app-shell.tsx`, `operational-shell.tsx`, `app-header.tsx`, `mobile-navigation.tsx`, `navigation-config.ts` — shell POS/Operations và mobile navigation.
5. `frontend/src/features/platform-admin/components/platform-admin-shell.tsx`, `platform-navigation.ts` và các component navigation liên quan — secure-plane variant, không trộn quyền với product plane.
6. `frontend/src/app/page-loading.tsx`, error boundary và `frontend/src/app/pages/not-found-page.tsx` — loading, lỗi và empty state tiếng Việt.
7. `frontend/src/features/auth/pages/sign-in-page.tsx`, `owner-sign-in-page.tsx`, `platform-sign-in-page.tsx`, `platform-bootstrap-page.tsx`, `platform-recovery-page.tsx` — form xác thực, lỗi, password flow và focus.

**Tiêu chí ra khỏi P1:** route shell không đổi behavior; không mất branch scope/role; keyboard và mobile navigation hoạt động; không có overflow ở viewport nhỏ.

### P1 — Owner Platform core

1. `frontend/src/features/owner-admin/pages/owner-dashboard-page.tsx`
2. `frontend/src/features/owner-admin/pages/owner-catalog-page.tsx`
3. `frontend/src/features/owner-admin/pages/owner-branches-page.tsx`
4. `frontend/src/features/owner-admin/pages/owner-employees-page.tsx`
5. `frontend/src/features/owner-admin/pages/permission-settings-page.tsx`
6. Các component và API liên quan trong `frontend/src/features/owner-admin/` — bảng dữ liệu, filter, status mutation, confirmation và empty/error states.

### P2 — POS và Operations tần suất cao

1. `frontend/src/features/pos/pages/operations-dashboard-page.tsx`
2. `frontend/src/features/pos/pages/pos-page.tsx`
3. `frontend/src/features/pos/pages/orders-page.tsx`
4. `frontend/src/features/pos/pages/cash-session-page.tsx`
5. `frontend/src/features/pos/pages/daily-closing-page.tsx`
6. `frontend/src/features/pos/pages/kitchen-page.tsx`
7. `frontend/src/features/pos/pages/service-operations-page.tsx`
8. `frontend/src/features/pos/pages/availability-page.tsx`
9. POS components như `pos-order-workspace.tsx`, `payment-workspace.tsx`, các `payment-*`, `branch-scope-select.tsx`, `operational-status-badge.tsx` và feedback/recovery components.

**Ưu tiên UX của P2:** thao tác một tay/keyboard, trạng thái order và payment, chống double submit, hiển thị branch đang xem, phản hồi nhanh và không làm mất dữ liệu khi refresh/lỗi mạng.

### P2 — Backoffice vận hành và dữ liệu

1. `frontend/src/features/inventory/pages/inventory-page.tsx`
2. `frontend/src/features/catalog/pages/catalog-admin-page.tsx`
3. `frontend/src/features/customers/pages/customers-page.tsx`
4. `frontend/src/features/owner-admin/pages/owner-inventory-page.tsx`
5. `frontend/src/features/owner-admin/pages/owner-customers-page.tsx`
6. `frontend/src/features/owner-admin/pages/owner-growth-page.tsx`
7. `frontend/src/features/owner-admin/pages/owner-notifications-page.tsx`
8. Các component catalog, inventory, customer, notification center, table/filter và KPI liên quan.

### P3 — Invitation, recovery và edge states

1. `frontend/src/features/owner-admin/pages/owner-invitation-page.tsx`
2. `frontend/src/features/owner-admin/pages/manager-workforce-invitation-page.tsx`
3. `frontend/src/features/owner-admin/pages/workforce-invitation-page.tsx`
4. `frontend/src/features/owner-admin/pages/workforce-recovery-page.tsx`
5. `frontend/src/features/notifications/workforce-notifications-page.tsx`
6. `frontend/src/features/auth/components/brand-operational-landing-route.tsx` và route `/start` cùng các redirect/empty/error state liên quan.

### P3 — Platform Root

1. `frontend/src/features/platform-admin/pages/platform-administration-page.tsx`
2. `frontend/src/features/platform-admin/pages/platform-bootstrap-page.tsx`
3. `frontend/src/features/platform-admin/pages/platform-recovery-page.tsx`
4. `frontend/src/features/platform-admin/pages/platform-sign-in-page.tsx`
5. `frontend/src/features/platform-admin/components/platform-admin-shell.tsx` và navigation components.

Platform Root chỉ được nâng cấp sau khi có quyết định riêng về secure-plane visual variant. Mục tiêu là đưa về navy/white có kiểm soát nếu được duyệt, nhưng vẫn giữ biệt lập authority, route, session và audit; không áp dụng token Owner một cách mù quáng.

## 10. Trình tự triển khai đã thực hiện

1. Đã chốt bảng token Ocean/Royal Blue + White và theme boundary.
2. Đã cập nhật primitives, typography và design-system playground.
3. Đã cập nhật Owner/Operations/Platform shells.
4. Đã cập nhật các access/error/loading surface thông qua primitive và shell chung.
5. Đã cập nhật POS/Operations và các touch target vận hành.
6. Đã cập nhật backoffice theo token/component chung và Platform Root secure-plane.
7. Đang hoàn tất visual/accessibility regression ở các viewport, route/role và CI ledger trước khi mở PR.

## 11. Quyết định Owner đã chốt

1. `#0066CC` là primary canonical; các biến thể hover/active/soft được dùng qua semantic token.
2. Platform Root chuyển sang secure-plane navy/white sáng, vẫn biệt lập authority, route, session và audit.
3. Token nâu/kem cũ đã bị loại khỏi active CSS token set.
4. Be Vietnam Pro và Geist Mono hiện có tiếp tục là typography chuẩn; không thêm font runtime mới.
5. Thực thi tuần tự P0 → P1 → P2 → P3, không thay đổi API calls, state management, routing, business rules hoặc test IDs.
