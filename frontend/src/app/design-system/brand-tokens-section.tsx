import { CheckCircle2, CircleAlert, CircleX, Info } from "lucide-react"

import { ColorSwatchGrid } from "@/app/design-system/color-swatch-grid"
import {
  brandColors,
  semanticColors,
  statusColors,
} from "@/app/design-system/showcase-data"
import {
  ShowcaseSection,
  Specimen,
} from "@/app/design-system/showcase-section"

const spacingSteps = [1, 2, 3, 4, 5, 6, 8, 10, 12, 16] as const

const statusExamples = [
  {
    label: "Thành công",
    className: "bg-success text-success-foreground",
    icon: CheckCircle2,
  },
  {
    label: "Cần chú ý",
    className: "bg-warning text-warning-foreground",
    icon: CircleAlert,
  },
  {
    label: "Có lỗi",
    className: "bg-error text-error-foreground",
    icon: CircleX,
  },
  {
    label: "Thông tin",
    className: "bg-information text-information-foreground",
    icon: Info,
  },
] as const

function BrandTokensSection() {
  return (
    <ShowcaseSection
      id="tokens"
      eyebrow="A · Thương hiệu và biến thiết kế"
      title="Một nền tảng ấm, rõ và có kỷ luật"
      description="Mọi mẫu màu dưới đây đọc trực tiếp biến CSS khi chạy. HEX là giá trị triển khai ban đầu để chủ sở hữu đánh giá, chưa phải màu thương hiệu chính thức."
    >
      <div className="grid gap-10">
        <Specimen
          title="Bảng màu thương hiệu"
          description="Màu nhận diện; Clay chỉ dùng cho điểm nhấn có chủ đích."
        >
          <ColorSwatchGrid tokens={brandColors} />
        </Specimen>

        <Specimen
          title="Bảng màu ngữ nghĩa"
          description="Thành phần nên dùng biến ngữ nghĩa thay vì giá trị màu thương hiệu trực tiếp."
        >
          <ColorSwatchGrid tokens={semanticColors} />
        </Specimen>

        <Specimen
          title="Bảng màu trạng thái"
          description="Ví dụ trung tính để kiểm tra contrast; không phải mapping trạng thái bàn hoặc đơn hàng."
        >
          <div className="grid gap-5">
            <ColorSwatchGrid tokens={statusColors} />
            <div className="flex flex-wrap gap-3">
              {statusExamples.map(({ label, className, icon: Icon }) => (
                <span
                  key={label}
                  className={`inline-flex min-h-10 items-center gap-2 rounded-lg px-3 text-sm font-semibold ${className}`}
                >
                  <Icon aria-hidden="true" className="size-4" />
                  {label}
                </span>
              ))}
            </div>
          </div>
        </Specimen>

        <div className="grid gap-10 xl:grid-cols-2">
          <Specimen
            title="Thang khoảng cách"
            description="Cơ sở 4px; điều khiển 40px, vùng thao tác ưu tiên 44px và vùng chạm 48px."
          >
            <div className="grid gap-3">
              {spacingSteps.map((step) => (
                <div key={step} className="grid grid-cols-[3rem_1fr_4rem] items-center gap-3">
                  <span className="numeric-data text-xs text-muted-foreground">
                    {step}
                  </span>
                  <div
                    className="h-3 max-w-full rounded-sm bg-brand-clay"
                    style={{ width: `calc(var(--spacing) * ${step})` }}
                  />
                  <span className="numeric-data text-right text-xs text-muted-foreground">
                    {step * 4}px
                  </span>
                </div>
              ))}
            </div>
          </Specimen>

          <Specimen
            title="Bo góc, đường viền và bóng đổ"
            description="Đường viền và khoảng trắng tạo phân cấp; bóng đổ chỉ dùng để thể hiện độ nổi."
          >
            <div className="grid grid-cols-2 gap-4 sm:grid-cols-4">
              {[
                ["4px", "rounded-sm"],
                ["6px", "rounded-md"],
                ["8px", "rounded-lg"],
                ["12px", "rounded-xl"],
              ].map(([label, radius]) => (
                <div key={label}>
                  <div className={`h-16 border-2 border-input bg-card ${radius}`} />
                  <p className="numeric-data mt-2 text-center text-xs text-muted-foreground">
                    {label}
                  </p>
                </div>
              ))}
            </div>
            <div className="mt-6 grid gap-4 sm:grid-cols-3">
              <div className="rounded-lg border bg-card p-4">
                <p className="text-sm font-medium">Đường viền</p>
                <p className="mt-1 text-xs text-muted-foreground">Đường phân cách 1px</p>
              </div>
              <div className="rounded-lg border bg-card p-4 shadow-sm">
                <p className="text-sm font-medium">Nhẹ</p>
                <p className="mt-1 text-xs text-muted-foreground">shadow-sm</p>
              </div>
              <div className="rounded-lg bg-card p-4 shadow-md ring-1 ring-foreground/10">
                <p className="text-sm font-medium">Nổi</p>
                <p className="mt-1 text-xs text-muted-foreground">shadow-md</p>
              </div>
            </div>
          </Specimen>
        </div>

        <Specimen
          title="Vòng lấy nét"
          description="Dùng phím Tab để kiểm tra lấy nét thật. Bản xem trước bên cạnh giữ vòng hiển thị để so sánh."
        >
          <div className="flex flex-wrap items-center gap-4">
            <button
              type="button"
              className="min-h-target rounded-lg border border-input bg-card px-4 text-sm font-medium outline-none focus-visible:border-ring focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 focus-visible:ring-offset-background"
            >
              Tab để lấy nét
            </button>
            <div className="min-h-target rounded-lg border border-ring bg-card px-4 py-3 text-sm font-medium ring-2 ring-ring ring-offset-2 ring-offset-background">
              Bản xem trước lấy nét
            </div>
          </div>
        </Specimen>
      </div>
    </ShowcaseSection>
  )
}

export { BrandTokensSection }
