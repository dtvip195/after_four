import { Coffee, FileSearch, Settings2 } from "lucide-react"

import { OverlayDemos } from "@/app/design-system/overlay-demos"
import { ShowcaseSection, Specimen } from "@/app/design-system/showcase-section"
import { ShowcaseTable } from "@/app/design-system/showcase-table"
import { Button } from "@/components/ui/button"
import {
  Card,
  CardAction,
  CardContent,
  CardDescription,
  CardFooter,
  CardHeader,
  CardTitle,
} from "@/components/ui/card"
import {
  Command,
  CommandEmpty,
  CommandGroup,
  CommandInput,
  CommandItem,
  CommandList,
  CommandSeparator,
  CommandShortcut,
} from "@/components/ui/command"
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs"

function PrimitivesSection() {
  return (
    <ShowcaseSection
      id="primitives"
      eyebrow="F · Khung chứa và điều hướng cơ sở"
      title="Thành phần cơ sở thật, không sao chép thành phần"
      description="Các thành phần dưới đây là mã nguồn shadcn/ui có thể chỉnh sửa trực tiếp. Tương tác được giữ gọn và chỉ phục vụ kiểm tra hệ thống thiết kế."
    >
      <div className="grid gap-10">
        <div className="grid gap-10 xl:grid-cols-2">
          <Specimen title="Thẻ">
            <Card>
              <CardHeader>
                <CardTitle>Thẻ có ranh giới rõ</CardTitle>
                <CardDescription>
                  Chỉ dùng thẻ khi một khối thật sự độc lập về nội dung hoặc hành vi.
                </CardDescription>
                <CardAction>
                  <Button variant="ghost" size="sm" className="min-h-target">
                    Chi tiết
                  </Button>
                </CardAction>
              </CardHeader>
              <CardContent>
                <p className="text-sm leading-6 text-muted-foreground">
                  Phần lớn bố cục nên dùng căn chỉnh, khoảng cách và đường phân cách trước khi
                  thêm thẻ hoặc bóng đổ.
                </p>
              </CardContent>
              <CardFooter className="border-t">
                <span className="text-xs text-muted-foreground">
                  Mẫu thành phần
                </span>
              </CardFooter>
            </Card>
          </Specimen>

          <Specimen title="Thẻ chuyển nội dung">
            <Tabs defaultValue="overview">
              <TabsList className="min-h-target">
                <TabsTrigger className="min-h-target px-3" value="overview">
                  Tổng quan
                </TabsTrigger>
                <TabsTrigger className="min-h-target px-3" value="details">
                  Chi tiết
                </TabsTrigger>
                <TabsTrigger
                  className="min-h-target px-3"
                  value="disabled"
                  disabled
                >
                  Đã vô hiệu hóa
                </TabsTrigger>
              </TabsList>
              <TabsContent
                value="overview"
                className="mt-4 rounded-xl border bg-card p-5"
              >
                <p className="font-semibold">Nội dung tổng quan</p>
                <p className="mt-2 text-sm text-muted-foreground">
                  Thẻ giữ ngữ cảnh và không dùng riêng màu sắc để biểu thị mục đang chọn.
                </p>
              </TabsContent>
              <TabsContent
                value="details"
                className="mt-4 rounded-xl border bg-card p-5"
              >
                <p className="font-semibold">Nội dung chi tiết</p>
                <p className="mt-2 text-sm text-muted-foreground">
                  Thành phần Radix quản lý điều hướng bằng bàn phím.
                </p>
              </TabsContent>
            </Tabs>
          </Specimen>
        </div>

        <Specimen
          title="Bảng"
          description="Khung của bảng cho phép cuộn ngang có chủ đích trên màn hình hẹp."
          className="min-w-0"
        >
          <ShowcaseTable />
        </Specimen>

        <div className="grid gap-10 xl:grid-cols-[0.8fr_1.2fr]">
          <Specimen
            title="Bảng lệnh"
            description="Tìm nhanh có trạng thái trống và các mục thuận tiện cho bàn phím."
          >
            <Command className="min-h-72 rounded-xl border bg-card shadow-sm">
              <CommandInput placeholder="Tìm thành phần…" />
              <CommandList>
                <CommandEmpty>Không tìm thấy thành phần.</CommandEmpty>
                <CommandGroup heading="Mẫu trình bày">
                  <CommandItem className="min-h-target">
                    <Coffee aria-hidden="true" />
                    Biến thương hiệu
                    <CommandShortcut>⌘1</CommandShortcut>
                  </CommandItem>
                  <CommandItem className="min-h-target">
                    <FileSearch aria-hidden="true" />
                    Mẫu bảng
                    <CommandShortcut>⌘2</CommandShortcut>
                  </CommandItem>
                </CommandGroup>
                <CommandSeparator />
                <CommandGroup heading="Khác">
                  <CommandItem className="min-h-target" disabled>
                    <Settings2 aria-hidden="true" />
                    Cấu hình chưa khả dụng
                  </CommandItem>
                </CommandGroup>
              </CommandList>
            </Command>
          </Specimen>

          <Specimen
            title="Hộp thoại, bảng bên, ngăn kéo và danh sách thả xuống"
            description="Mở từng lớp phủ để kiểm tra quản lý lấy nét, hành vi đóng và kích thước thích ứng."
          >
            <div className="rounded-xl border bg-card p-5">
              <OverlayDemos />
            </div>
          </Specimen>
        </div>
      </div>
    </ShowcaseSection>
  )
}

export { PrimitivesSection }
