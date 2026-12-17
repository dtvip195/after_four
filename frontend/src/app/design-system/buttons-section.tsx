import { Coffee, LoaderCircle, Plus, Trash2 } from "lucide-react"

import { ShowcaseSection, Specimen } from "@/app/design-system/showcase-section"
import { Button } from "@/components/ui/button"

function ButtonsSection() {
  return (
    <ShowcaseSection
      id="buttons"
      eyebrow="C · Nút bấm"
      title="Hành động rõ, emphasis có giới hạn"
      description="Mỗi vùng chỉ nên có một hành động chính nổi bật. Có thể kiểm tra trực tiếp trạng thái rê chuột và lấy nét bằng chuột hoặc bàn phím."
    >
      <div className="grid gap-10">
        <Specimen title="Biến thể">
          <div className="flex flex-wrap items-center gap-3">
            <Button className="min-h-target px-4">Chính</Button>
            <Button variant="secondary" className="min-h-target px-4">
              Phụ
            </Button>
            <Button variant="outline" className="min-h-target px-4">
              Có viền
            </Button>
            <Button variant="ghost" className="min-h-target px-4">
              Trong suốt
            </Button>
            <Button variant="destructive" className="min-h-target px-4">
              <Trash2 aria-hidden="true" />
              Nguy hiểm
            </Button>
          </div>
        </Specimen>

        <div className="grid gap-10 xl:grid-cols-2">
          <Specimen
            title="Kích thước"
            description="xs/sm dành cho desktop density; touch contexts dùng target 44–48px."
          >
            <div className="flex flex-wrap items-end gap-3">
              <Button size="xs">Rất nhỏ</Button>
              <Button size="sm">Nhỏ</Button>
              <Button size="default">Mặc định</Button>
              <Button size="lg" className="min-h-touch px-5">
                Cảm ứng
              </Button>
            </div>
          </Specimen>

          <Specimen title="Hành động có biểu tượng">
            <div className="flex flex-wrap items-center gap-3">
              <Button size="icon" className="size-target" aria-label="Thêm mục">
                <Plus aria-hidden="true" />
              </Button>
              <Button
                size="icon"
                variant="secondary"
                className="size-target"
                aria-label="Mở công cụ cafe"
              >
                <Coffee aria-hidden="true" />
              </Button>
              <Button variant="outline" className="min-h-target px-4">
                <Coffee aria-hidden="true" />
                Có icon
              </Button>
            </div>
          </Specimen>
        </div>

        <Specimen title="Vô hiệu hóa và đang tải">
          <div className="flex flex-wrap items-center gap-3">
            <Button disabled className="min-h-target px-4">
              Đã vô hiệu hóa
            </Button>
            <Button
              disabled
              aria-busy="true"
              className="min-h-target px-4"
            >
              <LoaderCircle aria-hidden="true" className="animate-spin" />
              Đang xử lý
            </Button>
            <p className="w-full text-sm text-muted-foreground">
              Trạng thái đang tải giữ nguyên kích thước điều khiển và khóa thao tác lặp.
            </p>
          </div>
        </Specimen>
      </div>
    </ShowcaseSection>
  )
}

export { ButtonsSection }
