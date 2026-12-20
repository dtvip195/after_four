import { Check, Coffee, ConciergeBell, Layers3, Package } from "lucide-react"
import { useState } from "react"

import { Button } from "@/components/ui/button"
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from "@/components/ui/dialog"

type CatalogCreateChoice = "product" | "modifier"

type OwnerCatalogCreateDialogProps = {
  open: boolean
  onOpenChange: (open: boolean) => void
  onContinue: (choice: CatalogCreateChoice) => void
}

const createChoices: Array<{
  value: CatalogCreateChoice | "service" | "combo"
  title: string
  description: string
  supported: boolean
  icon: typeof Coffee
}> = [
  {
    value: "product",
    title: "Món mới",
    description: "Tạo món từ danh mục và dữ liệu sản phẩm của thương hiệu.",
    supported: true,
    icon: Coffee,
  },
  {
    value: "modifier",
    title: "Topping / phụ thêm",
    description: "Tạo nhóm tùy chọn và lựa chọn đi kèm món.",
    supported: true,
    icon: Layers3,
  },
  {
    value: "service",
    title: "Dịch vụ đi kèm",
    description: "Loại tài nguyên riêng chưa có trong Catalog hiện tại.",
    supported: false,
    icon: ConciergeBell,
  },
  {
    value: "combo",
    title: "Combo",
    description: "Quy tắc gói món chưa được hỗ trợ trong Catalog hiện tại.",
    supported: false,
    icon: Package,
  },
]

function OwnerCatalogCreateDialog({ open, onOpenChange, onContinue }: OwnerCatalogCreateDialogProps) {
  const [choice, setChoice] = useState<CatalogCreateChoice | null>(null)

  function handleOpenChange(nextOpen: boolean) {
    if (!nextOpen) setChoice(null)
    onOpenChange(nextOpen)
  }

  function continueCreation() {
    if (!choice) return
    onContinue(choice)
    onOpenChange(false)
  }

  return (
    <Dialog open={open} onOpenChange={handleOpenChange}>
      <DialogContent className="max-w-3xl gap-0 overflow-hidden p-0">
        <DialogHeader className="border-b border-border/70 bg-muted/30 p-6 pr-14">
          <DialogTitle className="text-xl sm:text-2xl">Món mới</DialogTitle>
          <DialogDescription>Chọn loại nội dung muốn tạo trong phạm vi thương hiệu đang xem.</DialogDescription>
        </DialogHeader>
        <div className="p-4 sm:p-6">
          <div role="radiogroup" aria-label="Loại nội dung mới" className="grid gap-3 sm:grid-cols-2">
            {createChoices.map(({ value, title, description, supported, icon: Icon }) => {
              const selected = choice === value
              return (
                <button
                  key={value}
                  type="button"
                  role="radio"
                  aria-checked={selected}
                  disabled={!supported}
                  onClick={() => { if (supported) setChoice(value as CatalogCreateChoice) }}
                  className={[
                    "relative flex min-h-32 flex-col items-start gap-3 rounded-xl border p-4 text-left outline-none transition-all",
                    "focus-visible:border-ring focus-visible:ring-3 focus-visible:ring-ring/40",
                    supported ? "hover:-translate-y-0.5 hover:border-primary/60 hover:shadow-sm" : "cursor-not-allowed opacity-55",
                    selected ? "border-primary bg-primary/5 ring-2 ring-primary/20" : "border-border/80 bg-card",
                  ].join(" ")}
                >
                  <span className={selected ? "grid size-10 place-items-center rounded-xl bg-primary text-primary-foreground" : "grid size-10 place-items-center rounded-xl bg-muted text-muted-foreground"}>
                    <Icon aria-hidden="true" className="size-5" />
                  </span>
                  <span>
                    <span className="block font-semibold">{title}</span>
                    <span className="mt-1 block text-sm leading-5 text-muted-foreground">{description}</span>
                  </span>
                  {selected && <Check aria-hidden="true" className="absolute top-4 right-4 size-5 text-primary" />}
                  {!supported && <span className="absolute top-4 right-4 rounded-full bg-muted px-2 py-0.5 text-[0.6875rem] font-medium text-muted-foreground">Chưa hỗ trợ</span>}
                </button>
              )
            })}
          </div>
        </div>
        <DialogFooter className="flex-col-reverse sm:flex-row sm:justify-between">
          <p className="text-xs leading-5 text-muted-foreground">Nội dung mới sẽ bắt đầu ở trạng thái nháp để Chủ sở hữu kiểm tra.</p>
          <div className="flex flex-col-reverse gap-2 sm:flex-row">
            <Button type="button" variant="outline" onClick={() => handleOpenChange(false)}>Hủy</Button>
            <Button type="button" disabled={!choice} onClick={continueCreation}>Tiếp tục</Button>
          </div>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  )
}

export { OwnerCatalogCreateDialog }
export type { CatalogCreateChoice }
