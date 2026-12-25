# AFTER FOUR UI/UX Design System

**Document status:** ACTIVE
**Trạng thái:** ACTIVE · Compact Ocean implementation profile

**Phạm vi:** Frontend React/Vite của AFTER FOUR, gồm Public/Auth, Owner Platform, POS & Operations và Platform Root. Tài liệu này chỉ mô tả UI/design system; API, phân quyền, routing, state và business transition vẫn thuộc domain/backend và không bị thay đổi bởi redesign.

## 1. Định hướng thị giác

AFTER FOUR dùng cấu trúc thông tin và kỷ luật shell theo `satnaing/shadcn-admin`: nền quản trị sáng, surface trắng, top header gọn, bảng dữ liệu mật độ cao vừa phải và active route rõ ràng. Các shell vận hành khác vẫn có thể dùng sidebar; Owner Platform dùng một header ngang duy nhất theo quy tắc mới. Ngôn ngữ thị giác là **Ocean & White**:

- Navy cho hierarchy và nội dung chính.
- Xanh nước biển cho CTA, link, focus và active navigation.
- Xanh băng cho selected surface và vùng thông tin phụ.
- Màu trạng thái chỉ là tín hiệu hỗ trợ, luôn đi kèm nhãn/icon/text.

Mục tiêu là compact, sạch và có chiều sâu bằng spacing, typography, surface contrast và border mảnh; không dùng viền đen, gradient trang trí hoặc drop-shadow nặng.

Skill `ui-ux-pro-max` được áp dụng cho contrast, hierarchy, spacing, typography, touch target và accessibility. Lucide React là icon family duy nhất; tiếng Việt `vi-VN` là ngôn ngữ hiển thị mặc định.

## 2. Stack và nguyên tắc kiến trúc UI

- React + TypeScript + Vite, Tailwind CSS v4 qua `@tailwindcss/vite`.
- shadcn/ui source components với Radix primitives, `class-variance-authority`, `clsx`, `tailwind-merge`, `lucide-react`.
- `frontend/src/components/ui/` là lớp primitive dùng chung và business-agnostic.
- `frontend/src/features/` giữ component/orchestration theo feature; không chuyển business rule vào primitive.
- `frontend/src/styles/ocean-tokens.css` là nguồn token Ocean; `frontend/src/styles/globals.css` ánh xạ token vào biến shadcn/Tailwind.
- Không thay đổi API calls, state management, routing paths, authorization, hotkey `F3`, draft/create/reprice/confirm order flow.

## 3. Color tokens

| Vai trò | CSS token | Giá trị | Sử dụng |
| --- | --- | --- | --- |
| Canvas | `--bg-canvas` | `#eef4f9` | Nền Owner canvas, tách rõ khỏi surface trắng |
| Surface | `--bg-surface` | `#ffffff` | Card, table, panel, modal |
| Subtle surface | `--bg-subtle` | `#e8f3fa` | Selected row, section phụ |
| Border cấu trúc | `--border-strong` | `#94a3b8` | Header, sidebar, cột bill, thanh toán |
| Border mặc định | `--border-subtle` | `#cbd5e1` | Border nội dung 1px |
| Text chính | `--text-primary` | `#0f172a` | Heading, label, navigation |
| Text phụ | `--text-secondary` | `#475569` | Metadata, mô tả, hint |
| Brand | `--brand-primary` | `#0369a1` | CTA, active, link, focus |
| Brand hover | `--brand-hover` | `#075985` | Hover/pressed |
| Brand soft | `--brand-soft` | `#e0f2fe` | Active surface, badge info |
| Success surface | `--status-ok-bg` | `#ecfdf5` | Nền trạng thái tốt |
| Success text | `--status-ok-fg` | `#047857` | Chữ trạng thái tốt |

Token bổ sung trong `ocean-tokens.css` gồm `--radius-card: 12px`, `--radius-control: 10px`, `--control-height-compact: 2.25rem`, `--control-height-primary: 2.5rem`, `--control-height-touch: 2.75rem`, `--sidebar-width-expanded: 15rem`, `--sidebar-width-collapsed: 4.25rem` và `--topbar-height: 3rem`.

### Contrast và shape rules

- Canvas Owner luôn dùng `#eef4f9`, surface/card/panel dùng `#ffffff`; header, sidebar, cột bill và thanh toán dùng `--border-strong` để phân lớp rõ ràng.
- Chữ chính dùng `#0f172a`, chữ phụ dùng `#475569`; CTA dùng `#0369a1` và hover `#075985` nhằm giữ tương phản WCAG AA.
- Shadow surface/elevated được tắt (`none`); phân lớp bằng canvas, surface, border và spacing, không chồng shadow lên border.
- Icon Lucide trong card món, tab, toolbar và badge dùng trực tiếp ở kích thước 14–16px. Không bọc icon bằng vòng tròn/ring thừa; trạng thái dùng text hoặc dot tối giản.
- Không lồng nhiều lớp `rounded-full`/border trong một control. POS giữ nguyên grid thực đơn 5 cột, business logic/API/state/routing và hotkey `F3`.

## 4. Typography, number và compact scale

- Heading/body: Be Vietnam Pro đã self-host trong `frontend/src/styles/fonts.css`.
- Mã kỹ thuật, ID, số liệu căn cột: Geist Mono Variable khi phù hợp.
- Body mặc định 14–16px; metadata/table utility 12–13px; page title compact 20–24px.
- Nhịp spacing cơ sở 4px: ưu tiên `4 / 8 / 12 / 16 / 20 / 24 / 32px`.
- `Button`, `Input`, `Select`, control bảng mặc định `h-9`, `text-[13px]` hoặc `text-sm`, padding ngang `px-3`.
- POS stepper tối thiểu 40px; thao tác thanh toán/xác nhận tối thiểu 40–44px.
- Card radius 12px, control radius 10px, dialog/sheet radius 16px, badge compact `rounded-md`.
- Mọi số lượng và tiền VND bắt buộc dùng `.money-num` hoặc `numeric-data` với `font-variant-numeric: tabular-nums`; chuỗi tiền authoritative không chuyển sang số JavaScript thiếu chính xác.

## 5. Component contract

Primitive tại `frontend/src/components/ui/` phải được ưu tiên trước khi tạo component tương đương:

- `Button`: `default` là primary compact; `outline`/`ghost` cho hành động phụ; icon-only phải có accessible name.
- `Input`, `Textarea`, `Select`: label hiển thị, focus ring, lỗi semantic, không dùng placeholder thay cho label.
- `Card`: surface trắng, border semantic mảnh, không shadow, header/content compact.
- `Table`: header sạch, số liệu tabular, hover/selected surface, overflow nội bộ trên màn hình hẹp.
- `Tabs`: `rounded-md` hoặc line compact; active dùng đồng thời `--brand-soft` và `--brand-primary`.
- `Dialog`, `Sheet`, `AlertDialog`, `ScrollArea`: Radix focus management, Escape, overlay semantic, viewport bounded và footer ổn định. Popup chi tiết mặc định `w-[94vw] max-w-5xl`; nội dung phức tạp dùng grid `minmax(0,1.15fr)_minmax(360px,.85fr)`, mọi cột có `min-w-0` và vùng cuộn riêng. Dialog xác nhận đơn giản có thể giữ kích thước compact.
- `Skeleton`, empty state, loading/error feedback phải giữ chỗ và hướng dẫn recovery bằng tiếng Việt; không lộ machine code.

## 6. Layout map

| Khu vực | Shell | Route chính | Hợp đồng layout |
| --- | --- | --- | --- |
| Public/Auth | `PublicApp` | `/sign-in`, `/owner/sign-in`, invitation, recovery, `/design-system` | Ocean canvas, form surface trắng compact, lỗi nằm cạnh field. |
| Owner Platform | `OwnerPlatformShell` | `/owner/dashboard`, `/owner/menu`, `/owner/branches`, `/owner/employees`, `/owner/inventory`, `/owner/customers`, `/owner/growth`, `/owner/settings/permissions`, `/owner/notifications` | Không dùng left sidebar desktop; một top header ngang gồm nav chính và `Khác ▾`, branch scope, action header, page header, KPI và data table. Mobile dùng navigation Sheet từ cùng header. |
| POS & Operations | `OperationalShell` | `/pos`, `/dashboard`, `/orders`, `/kitchen`, `/service`, `/availability`, `/cash`, `/daily-closing`, `/notifications` | Route ngoài POS có sidebar; `/pos` dành toàn viewport cho workspace bán hàng. |
| Platform Root | `PlatformAdminShell` | `/platform/sign-in`, `/platform/bootstrap`, `/platform/recovery`, `/platform/administration/*` | Authority plane riêng, cùng nền Ocean sáng nhưng giữ auth/route context độc lập. |

## 7. Owner Platform

- Owner desktop bỏ left sidebar. Header ngang nền `--brand-primary` gồm AFTER FOUR, các route thường dùng (Tổng quan, Thực đơn, Kho, Chi nhánh, Khách hàng, Nhân sự) và dropdown `Khác ▾` cho Quyền truy cập, Tăng trưởng, Giá vốn. Active route dùng nền trắng mờ + chữ trắng; focus phải nhìn thấy.
- Top header `h-14`, giữ branch filter, trạng thái, reload, thông báo và tài khoản ở bên phải; mobile ẩn nav ngang để mở navigation Sheet, không tạo thêm rail/sidebar cố định.
- Dashboard gồm KPI Card compact cho doanh thu, số đơn, giá trị đơn trung bình và cảnh báo tồn kho; số tiền dùng `.money-num`.
- Biểu đồ doanh thu/khung giờ dùng palette Ocean, grid nhẹ và tooltip có label/value rõ ràng.
- Menu, variant, inventory, invoice, branch, employee, report và permission dùng toolbar search/filter thống nhất, header table sạch, loading skeleton và empty state rõ.
- CTA chính chỉ có một trong mỗi vùng thao tác; thao tác phụ dùng outline/ghost.

## 8. POS Terminal `/pos`

Workspace dùng `h-[calc(100vh-...)] min-h-0 overflow-hidden`, tỷ lệ menu khoảng 62–65% và order/payment 35–38%.

**Menu trái:**

- Topbar tối giản: AFTER FOUR, chi nhánh, reload, thông báo, tài khoản.
- Search nhỏ gọn giữ hotkey `F3`; category tabs compact `rounded-md`, không lồng vòng tròn/ring.
- Product card `p-2`, `rounded-lg`, `border-[var(--border-subtle)]`, chỉ hiển thị icon thuần, tên món truncate và giá `.money-num`; không đặt badge trạng thái dài trên card.
- Loading dùng skeleton; không có món thì empty state giải thích được bước tiếp theo.

**Đơn hàng và thanh toán phải:**

- Cấu trúc bắt buộc `flex h-full min-h-0 flex-col overflow-hidden`.
- Header shrink-free: tab mã `AF-...`, tạo đơn mới, segmented `Mang về`/`Tại bàn`, tìm khách theo SĐT và thêm nhanh.
- Danh sách món `flex-1 min-h-0 overflow-y-auto`; flex item tên món luôn `min-w-0`, `truncate`/`line-clamp-2` để không bóp chữ dọc từng ký tự.
- Stepper `-`/`+` tối thiểu 40–44px trên touch; đơn giá, thành tiền, tổng số lượng dùng `.money-num`; ghi chú/món thêm là action phụ tinh tế.
- Footer `shrink-0 bg-white`, không chồng lên danh sách món; có tổng kết và `Thanh toán` primary màu xanh kèm tổng tiền `.money-num` và badge số lượng. Header/order context không có badge `Nháp` hoặc divider trang trí dư; chỉ giữ divider giữa các dòng món cần thiết. Banner kết nối dài không chiếm layout; chỉ có badge `Mất kết nối` nhỏ khi trình duyệt thật sự offline.
- Nút `Thanh toán` mở `Dialog` shadcn ngang rộng `w-[94vw] max-w-5xl` với grid hai cột `minmax(0,1.15fr)_minmax(360px,.85fr)`: bên trái là bảng đồ uống/SL/đơn giá/thành tiền cùng khách và thời gian; bên phải là tổng tiền hàng, giảm giá, khách cần trả, tiền khách thanh toán, phương thức và mệnh giá nhanh. Mỗi cột `min-w-0`, bảng có overflow ngang nội bộ, footer modal có CTA `Thanh toán` duy nhất; command/API settlement cũ vẫn được gọi nguyên trạng.

Business flow tạo/nháp/khôi phục/định giá lại/xác nhận, cash settlement, customer, modifier, note, branch scope và idempotency không đổi.

## 9. Accessibility và responsive QA

- Mục tiêu WCAG AA: text thường tối thiểu 4.5:1, text lớn/non-text focus tối thiểu 3:1.
- Keyboard focus rõ ràng; giữ skip link, label, error summary, `aria-live` và Radix focus trap.
- Touch target của hành động quan trọng tối thiểu 44×44px; compact desktop không được làm mất hit area cần thiết.

### 8.1 POS inline controls

- `QuantityControl` là primitive dùng chung cho web POS và mobile POS: một pill duy nhất chứa `− / số lượng / +`, border brand xanh, focus ring rõ, accessible label tiếng Việt và trạng thái disabled.
- Quantity control dùng `tabular-nums`, giữ một dòng món khi thêm cùng variant; không tạo button lớn tách rời cho dấu cộng/trừ.
- `+` trong customer search là action inline nằm trong cùng container với input; icon tìm kiếm là button tích hợp ở mép trái, input ở giữa, nút thêm khách hàng ở mép phải.
- CTA có nội dung như `+ Nhân viên`, `+ Tạo món`, `+ Thêm chi nhánh` không bị thay bằng icon-only. Chỉ quantity/add-remove inline mới dùng compact circular/pill treatment.
- `Định giá lại` không hiển thị trên POS web/mobile; command/reconciliation backend vẫn được giữ trong domain/API khi còn consumer khác.
- Màu không truyền tải trạng thái một mình; dùng nhãn tiếng Việt, icon hoặc text bổ trợ.
- Tôn trọng `prefers-reduced-motion`; focus, disabled, loading và error phải dễ nhận biết.
- Visual QA tại 390, 768, 1024, 1440px; zoom 200%; keyboard-only; label tiếng Việt dài; tablet và desktop.

### 8.2 Icon-only add controls

- Web dùng `IconOnlyAddButton`; mobile có primitive tương ứng. Mọi nút chỉ có dấu `+` hoặc icon Plus phải dùng primitive này, không tự tạo `<Button>` riêng.
- Component token `--icon-only-add-size` là `1.75rem` (28px) cho control compact, chiều rộng bằng chiều cao, `border-radius: 9999px`, `padding: 0`, border `--icon-only-add-border`, icon 16px căn giữa. Vùng chạm lớn hơn dành cho quantity/payment control, không làm phình nút cộng icon-only.
- Trạng thái bắt buộc: border xanh, hover/active dùng `--brand-soft`/`--brand-hover`, focus ring `--focus-ring`, disabled giảm tương phản nhưng vẫn giữ hình tròn. Mỗi nút có `aria-label` và `title` tiếng Việt.
- Quantity pill vẫn là ngoại lệ có cấu trúc `− / số lượng / +`; các nút cộng/trừ bên trong cũng phải tròn và không được kéo giãn. CTA có icon và text như `+ Nhân viên`, `+ Tạo món`, `+ Thêm chi nhánh` giữ dạng nút chữ nhật.

## 10. Anti-patterns

- Không dùng border `#000`, outline đen dày, shadow nặng, gradient tím, nền xanh phủ toàn trang hoặc icon emoji.
- Không thêm UI library/icon library thứ hai; không bê CSS/daisyUI lạ vào repo.
- Không dồn nhiều CTA primary trong cùng toolbar/section.
- Không hard-code màu trong feature component; dùng semantic CSS variables/Tailwind tokens.
- Không để VND, ID, tên món hoặc flex child gây wrap từng ký tự; dùng `min-w-0`, `truncate`/`line-clamp` và `.money-num`.
- Không suy diễn quyền từ hidden control, branch đang chọn hoặc client state.

## 11. Verification

Chạy từ `frontend/`:

```bash
npm run typecheck
npm run lint
npm run build
npm run verify:palette
```

`/design-system` là smoke test cho token/primitive; Owner và POS vẫn cần QA thủ công theo luồng API thật sau khi chạy server.
