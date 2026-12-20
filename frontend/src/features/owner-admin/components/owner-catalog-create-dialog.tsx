import { Check, Coffee, ConciergeBell, Layers3, LoaderCircle, Package } from "lucide-react"
import { cloneElement, isValidElement, useState, type ReactElement, type ReactNode } from "react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Checkbox } from "@/components/ui/checkbox"
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from "@/components/ui/dialog"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs"
import { Textarea } from "@/components/ui/textarea"

import type { CatalogAdministrationSnapshot, CatalogProductDraftInput } from "@/features/catalog/types/catalog"
import type { OwnerDashboardBranchOption } from "@/features/owner-admin/types/owner-dashboard"

type CatalogCreateChoice = "product" | "modifier"

type OwnerCatalogCreateDialogProps = {
  open: boolean
  onOpenChange: (open: boolean) => void
  snapshot: CatalogAdministrationSnapshot
  branches: OwnerDashboardBranchOption[]
  selectedBranchId: string | null
  selectedBranchName: string | null
  initialDraft?: CatalogProductDraftInput | null
  busy: boolean
  error: string | null
  onSaveProduct: (input: CatalogProductDraftInput) => Promise<boolean>
  onSaveModifier: (input: { groupCode: string; groupName: string; optionCode: string; optionName: string }) => Promise<boolean>
}

const createChoices: Array<{
  value: CatalogCreateChoice | "service" | "combo"
  title: string
  description: string
  supported: boolean
  icon: typeof Coffee
}> = [
  { value: "product", title: "Món mới", description: "Tạo món, biến thể mặc định, giá nháp và phạm vi bán cho chi nhánh.", supported: true, icon: Coffee },
  { value: "modifier", title: "Topping / phụ thêm", description: "Tạo nhóm tùy chọn và lựa chọn đi kèm món.", supported: true, icon: Layers3 },
  { value: "service", title: "Dịch vụ đi kèm", description: "Loại tài nguyên riêng chưa có trong Catalog hiện tại.", supported: false, icon: ConciergeBell },
  { value: "combo", title: "Combo", description: "Quy tắc gói món chưa được hỗ trợ trong Catalog hiện tại.", supported: false, icon: Package },
]

type ProductErrors = Record<string, string>

function defaultProductDraft(snapshot: CatalogAdministrationSnapshot): CatalogProductDraftInput {
  return {
    categoryId: snapshot.categories[0]?.id ?? "",
    productCode: "",
    productName: "",
    description: "",
    variantCode: "",
    variantName: "Mặc định",
    amountMinor: "",
    included: true,
    available: true,
    modifierGroupIds: [],
  }
}

function OwnerCatalogCreateDialog({
  open,
  onOpenChange,
  snapshot,
  branches,
  selectedBranchId,
  selectedBranchName,
  initialDraft = null,
  busy,
  error,
  onSaveProduct,
  onSaveModifier,
}: OwnerCatalogCreateDialogProps) {
  const [choice, setChoice] = useState<CatalogCreateChoice | null>(initialDraft ? "product" : null)
  const [tab, setTab] = useState("information")
  const [draft, setDraft] = useState<CatalogProductDraftInput>(() => initialDraft ?? defaultProductDraft(snapshot))
  const [errors, setErrors] = useState<ProductErrors>({})
  const [modifierDraft, setModifierDraft] = useState({ groupCode: "", groupName: "", optionCode: "", optionName: "" })
  const [modifierErrors, setModifierErrors] = useState<ProductErrors>({})

  const editing = Boolean(initialDraft?.productId)

  function updateDraft<K extends keyof CatalogProductDraftInput>(key: K, value: CatalogProductDraftInput[K]) {
    setDraft((current) => ({ ...current, [key]: value, ...(key === "included" || key === "available" ? { assortmentDirty: true } : {}) }))
    setErrors((current) => { const next = { ...current }; delete next[key]; return next })
  }

  function validateProduct() {
    const next: ProductErrors = {}
    if (!draft.productName.trim()) next.productName = "Tên món là bắt buộc."
    if (!draft.productCode.trim()) next.productCode = "Mã món là bắt buộc."
    else if (!/^[A-Za-z0-9_-]{2,80}$/.test(draft.productCode.trim())) next.productCode = "Mã món chỉ gồm chữ, số, dấu gạch ngang hoặc gạch dưới."
    if (!draft.categoryId) next.categoryId = "Hãy chọn nhóm món."
    if (!draft.variantName.trim()) next.variantName = "Tên phiên bản là bắt buộc."
    if (!draft.variantCode.trim()) next.variantCode = "Mã phiên bản là bắt buộc."
    if (!draft.amountMinor || !/^[1-9]\d*$/.test(draft.amountMinor)) next.amountMinor = "Giá bán phải là số nguyên dương theo đơn vị VND."
    if (draft.included && !selectedBranchId) next.branch = "Hãy chọn chi nhánh trước khi lưu phạm vi bán."
    setErrors(next)
    if (Object.keys(next).length > 0) {
      const firstField = Object.keys(next)[0]
      setTab(["productName", "productCode", "categoryId"].includes(firstField) ? "information" : firstField === "branch" ? "branch" : "commercial")
      return false
    }
    return true
  }

  async function submitProduct(keepOpen: boolean) {
    if (!validateProduct()) return
    const saved = await onSaveProduct({
      ...draft,
      productCode: draft.productCode.trim().toUpperCase(),
      productName: draft.productName.trim(),
      description: draft.description.trim(),
      variantCode: draft.variantCode.trim().toUpperCase(),
      variantName: draft.variantName.trim(),
      amountMinor: draft.amountMinor.trim(),
    })
    if (saved && keepOpen) {
      setDraft(defaultProductDraft(snapshot))
      setChoice("product")
      setTab("information")
      setErrors({})
    }
    if (saved && !keepOpen) onOpenChange(false)
  }

  async function submitModifier() {
    const next: ProductErrors = {}
    if (!modifierDraft.groupCode.trim()) next.groupCode = "Mã nhóm tùy chọn là bắt buộc."
    if (!modifierDraft.groupName.trim()) next.groupName = "Tên nhóm tùy chọn là bắt buộc."
    if (!modifierDraft.optionCode.trim()) next.optionCode = "Mã lựa chọn là bắt buộc."
    if (!modifierDraft.optionName.trim()) next.optionName = "Tên lựa chọn là bắt buộc."
    setModifierErrors(next)
    if (Object.keys(next).length > 0) return
    const saved = await onSaveModifier({
      groupCode: modifierDraft.groupCode.trim().toUpperCase(),
      groupName: modifierDraft.groupName.trim(),
      optionCode: modifierDraft.optionCode.trim().toUpperCase(),
      optionName: modifierDraft.optionName.trim(),
    })
    if (saved) onOpenChange(false)
  }

  function choose(next: CatalogCreateChoice) {
    setChoice(next)
    setTab(next === "product" ? "information" : "modifier")
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="grid max-h-[calc(100svh-1rem)] w-[calc(100%-1rem)] max-w-5xl min-w-0 grid-rows-[auto_minmax(0,1fr)_auto] gap-0 overflow-hidden p-0 sm:max-w-5xl">
        <DialogHeader className="border-b border-border/70 bg-muted/30 p-5 pr-14 sm:p-6 sm:pr-16">
          <DialogTitle className="text-xl sm:text-2xl">{editing ? "Chỉnh sửa món" : "Tạo món"}</DialogTitle>
          <DialogDescription>{editing ? "Cập nhật thông tin món trong phạm vi thương hiệu và chi nhánh đang xem." : "Tạo dữ liệu món thật trong phạm vi thương hiệu hiện tại. Bản ghi mới bắt đầu ở trạng thái nháp."}</DialogDescription>
        </DialogHeader>

        <div className="min-h-0 min-w-0 overflow-x-hidden overflow-y-auto p-4 sm:p-6">
          {error && <Alert variant="destructive" role="alert" className="mb-4"><AlertTitle>Không thể hoàn tất thao tác</AlertTitle><AlertDescription>{error}</AlertDescription></Alert>}
          {!choice ? (
            <div className="space-y-4">
              <div><h2 className="font-semibold">Chọn loại nội dung</h2><p className="mt-1 text-sm text-muted-foreground">Chọn loại được hỗ trợ bởi Catalog hiện tại.</p></div>
              <div role="radiogroup" aria-label="Loại nội dung mới" className="grid gap-3 sm:grid-cols-2">
                {createChoices.map(({ value, title, description, supported, icon: Icon }) => {
                  const selected = choice === value
                  return (
                    <button key={value} type="button" role="radio" aria-checked={selected} disabled={!supported} onClick={() => supported && choose(value as CatalogCreateChoice)} className={["relative flex min-h-32 flex-col items-start gap-3 rounded-xl border p-4 text-left outline-none transition-all", "focus-visible:border-ring focus-visible:ring-3 focus-visible:ring-ring/40", supported ? "hover:-translate-y-0.5 hover:border-primary/60 hover:shadow-sm" : "cursor-not-allowed opacity-55", selected ? "border-primary bg-primary/5 ring-2 ring-primary/20" : "border-border/80 bg-card"].join(" ")}>
                      <span className={selected ? "grid size-10 place-items-center rounded-xl bg-primary text-primary-foreground" : "grid size-10 place-items-center rounded-xl bg-muted text-muted-foreground"}><Icon aria-hidden="true" className="size-5" /></span>
                      <span><span className="block font-semibold">{title}</span><span className="mt-1 block text-sm leading-5 text-muted-foreground">{description}</span></span>
                      {selected && <Check aria-hidden="true" className="absolute top-4 right-4 size-5 text-primary" />}
                      {!supported && <span className="absolute top-4 right-4 rounded-full bg-muted px-2 py-0.5 text-[0.6875rem] font-medium text-muted-foreground">Chưa hỗ trợ</span>}
                    </button>
                  )
                })}
              </div>
            </div>
          ) : choice === "modifier" ? (
            <ModifierDraftForm draft={modifierDraft} errors={modifierErrors} onChange={(key, value) => { setModifierDraft((current) => ({ ...current, [key]: value })); setModifierErrors((current) => { const next = { ...current }; delete next[key]; return next }) }} />
          ) : (
            <Tabs value={tab} onValueChange={setTab} className="gap-5">
              <TabsList variant="line" className="grid w-full grid-cols-2 gap-1 rounded-none border-b border-border/70 p-0 group-data-horizontal/tabs:h-auto sm:flex sm:justify-start sm:gap-2">
                <TabsTrigger value="information" className="min-h-11 px-3">Thông tin</TabsTrigger>
                <TabsTrigger value="detail" className="min-h-11 px-3">Mô tả chi tiết</TabsTrigger>
                <TabsTrigger value="branch" className="min-h-11 px-3">Chi nhánh kinh doanh</TabsTrigger>
                <TabsTrigger value="commercial" className="min-h-11 px-3">Giá và phạm vi bán</TabsTrigger>
              </TabsList>
              {Object.keys(errors).length > 0 && <Alert variant="destructive" role="alert"><AlertTitle>Kiểm tra lại thông tin</AlertTitle><AlertDescription>Điền đủ các trường bắt buộc trước khi lưu. Lỗi cụ thể nằm ngay dưới trường tương ứng.</AlertDescription></Alert>}
              <TabsContent value="information" className="space-y-5">
                <SectionHeading title="Thông tin món" description="Các trường này được lưu vào Catalog của thương hiệu." />
                <div className="grid gap-4 md:grid-cols-2">
                  <Field label="Tên món" required error={errors.productName}><Input value={draft.productName} onChange={(event) => updateDraft("productName", event.target.value)} placeholder="Ví dụ: Trà đào cam sả" aria-invalid={Boolean(errors.productName)} /></Field>
                  <Field label="Mã món" required error={errors.productCode} helper="Mã duy nhất trong thương hiệu."><Input value={draft.productCode} onChange={(event) => updateDraft("productCode", event.target.value)} placeholder="TRA-DAO-CAM-SA" aria-invalid={Boolean(errors.productCode)} disabled={editing} /></Field>
                  <Field label="Nhóm món" required error={errors.categoryId}><Select value={draft.categoryId} onValueChange={(value) => updateDraft("categoryId", value)} disabled={editing}><SelectTrigger className="w-full" aria-label="Nhóm món" aria-invalid={Boolean(errors.categoryId)}><SelectValue placeholder="Chọn nhóm món" /></SelectTrigger><SelectContent>{snapshot.categories.map((category) => <SelectItem key={category.id} value={category.id}>{category.name}</SelectItem>)}</SelectContent></Select></Field>
                  <ReadOnlyField label="Loại thực đơn" value="Đồ uống" helper="Chưa có trường dữ liệu riêng trong Catalog contract; không gửi semantics giả." />
                  <ReadOnlyField label="Loại món" value="Món chế biến" helper="Chưa có trường dữ liệu riêng trong Catalog contract; không gửi semantics giả." />
                  <ReadOnlyField label="Hình ảnh và thuế" value="Chưa hỗ trợ" helper="Quy trình tải ảnh và thuế chưa có API được phê duyệt." />
                </div>
              </TabsContent>
              <TabsContent value="detail" className="space-y-5">
                <SectionHeading title="Mô tả chi tiết" description="Mô tả được lưu cùng sản phẩm và có thể cập nhật lại sau." />
                <Field label="Mô tả món" helper="Không bắt buộc."><Textarea value={draft.description} onChange={(event) => updateDraft("description", event.target.value)} rows={6} placeholder="Mô tả ngắn về món…" /></Field>
                <ReadOnlyField label="Ghi chú hiển thị cho khách" value="Chưa hỗ trợ" helper="Hợp đồng Catalog hiện chưa có trường ghi chú riêng; không lưu tạm dữ liệu không có nơi nhận." />
              </TabsContent>
              <TabsContent value="branch" className="space-y-5">
                <SectionHeading title="Chi nhánh kinh doanh" description="Chủ sở hữu chỉ có thể tạo phạm vi trong thương hiệu và chi nhánh mà máy chủ đã chọn." />
                {errors.branch && <p className="text-sm font-medium text-destructive" role="alert">{errors.branch}</p>}
                <div className="space-y-3">{branches.length === 0 ? <Alert variant="destructive"><AlertTitle>Chưa có chi nhánh</AlertTitle><AlertDescription>Hãy chọn hoặc khởi tạo chi nhánh trước khi tạo món.</AlertDescription></Alert> : branches.map((branch) => {
                  const selected = branch.id === selectedBranchId
                  return <div key={branch.id} className={["flex items-start gap-3 rounded-xl border p-4", selected ? "border-primary/50 bg-primary/5" : "border-border/70 bg-muted/20"].join(" ")}><Checkbox checked={selected && draft.included} disabled={!selected || busy} aria-label={`Bán tại ${branch.name}`} onCheckedChange={(checked) => updateDraft("included", checked === true)} /><div className="min-w-0"><p className="font-medium">{branch.name}</p><p className="mt-1 text-sm text-muted-foreground">{selected ? `${selectedBranchName ?? "Chi nhánh đang xem"} · thuộc thương hiệu hiện tại` : "Đổi chi nhánh ở đầu trang trước khi tạo phạm vi bán"}</p></div>{selected && <span className="ml-auto shrink-0 rounded-full bg-primary/10 px-2 py-1 text-xs font-medium text-primary">Đang chọn</span>}</div>
                })}</div>
                <Alert><AlertTitle>Phạm vi được kiểm tra ở máy chủ</AlertTitle><AlertDescription>Ứng dụng không thể chọn chi nhánh khác với chi nhánh trong phiên Chủ sở hữu. Máy chủ vẫn kiểm tra phạm vi thương hiệu và chi nhánh cho từng yêu cầu.</AlertDescription></Alert>
              </TabsContent>
              <TabsContent value="commercial" className="space-y-5">
                <SectionHeading title="Giá và phạm vi bán" description="Giá mới được lưu ở trạng thái nháp; không tự động công bố giá hay thực đơn." />
                <div className="grid gap-4 md:grid-cols-2">
                  <Field label="Giá bán (VND)" required error={errors.amountMinor} helper="Nhập số nguyên, không dùng dấu phân cách."><Input inputMode="numeric" type="number" min="1" value={draft.amountMinor} onChange={(event) => updateDraft("amountMinor", event.target.value)} placeholder="45000" aria-invalid={Boolean(errors.amountMinor)} /></Field>
                  <Field label="Tên phiên bản / kích cỡ" required error={errors.variantName}><Input value={draft.variantName} onChange={(event) => updateDraft("variantName", event.target.value)} placeholder="Mặc định" /></Field>
                  <Field label="Mã phiên bản" required error={errors.variantCode} helper="Mã duy nhất của biến thể trong sản phẩm."><Input value={draft.variantCode} onChange={(event) => updateDraft("variantCode", event.target.value)} placeholder="TRA-DAO-CAM-SA-STD" disabled={editing} /></Field>
                  <ReadOnlyField label="Modifier / topping" value={snapshot.modifier_groups.length ? `${snapshot.modifier_groups.length} nhóm có thể áp dụng` : "Chưa có nhóm tùy chọn"} helper="Có thể chọn nhóm tùy chọn hiện có bên dưới." />
                </div>
                {snapshot.modifier_groups.length > 0 && <fieldset className="space-y-3 rounded-xl border border-border/70 p-4"><legend className="px-1 text-sm font-semibold">Nhóm tùy chọn áp dụng</legend>{snapshot.modifier_groups.map((group) => <label key={group.id} className="flex min-h-11 items-center gap-3 rounded-lg px-2 py-1 hover:bg-muted/60"><Checkbox checked={draft.modifierGroupIds.includes(group.id)} onCheckedChange={(checked) => updateDraft("modifierGroupIds", checked === true ? [...draft.modifierGroupIds, group.id] : draft.modifierGroupIds.filter((id) => id !== group.id))} /><span className="min-w-0 flex-1"><span className="block font-medium">{group.name}</span><span className="block text-xs text-muted-foreground">{group.options.length} lựa chọn · {group.minimum_selections}–{group.maximum_selections} lựa chọn</span></span></label>)}</fieldset>}
                <label className="flex items-start gap-3 rounded-xl border border-border/70 bg-muted/20 p-4"><Checkbox checked={draft.available} onCheckedChange={(checked) => updateDraft("available", checked === true)} /><span><span className="block font-medium">Cho phép bán tại chi nhánh đang chọn</span><span className="mt-1 block text-sm text-muted-foreground">Chỉ cập nhật phạm vi khả dụng. Sản phẩm và biến thể vẫn là bản nháp, giá chưa được công bố.</span></span></label>
              </TabsContent>
            </Tabs>
          )}
        </div>

        <div className="flex flex-col gap-3 border-t border-border/70 bg-muted/30 p-4 sm:flex-row sm:items-center sm:justify-between sm:px-6">
          <p className="min-w-0 text-xs leading-5 text-muted-foreground">{choice === "product" ? "Món và giá mới được lưu ở trạng thái nháp." : "Các bản ghi mới bắt đầu ở trạng thái nháp."}</p>
          <div className="flex shrink-0 flex-wrap justify-end gap-2">
            <Button type="button" variant="outline" onClick={() => onOpenChange(false)} disabled={busy}>Bỏ qua</Button>
            {choice === null ? <Button type="button" disabled>Tiếp tục</Button> : choice === "modifier" ? <Button type="button" onClick={() => void submitModifier()} disabled={busy}>{busy && <LoaderCircle aria-hidden="true" className="animate-spin" />}Lưu</Button> : <>
              {!editing && <Button type="button" variant="outline" onClick={() => void submitProduct(true)} disabled={busy}>{busy && <LoaderCircle aria-hidden="true" className="animate-spin" />}Lưu và tạo thêm món</Button>}
              <Button type="button" onClick={() => void submitProduct(false)} disabled={busy}>{busy && <LoaderCircle aria-hidden="true" className="animate-spin" />}Lưu</Button>
            </>}
          </div>
        </div>
      </DialogContent>
    </Dialog>
  )
}

function SectionHeading({ title, description }: { title: string; description: string }) {
  return <div><h2 className="text-base font-semibold">{title}</h2><p className="mt-1 text-sm leading-6 text-muted-foreground">{description}</p></div>
}

function Field({ label, required = false, error, helper, children }: { label: string; required?: boolean; error?: string; helper?: string; children: ReactNode }) {
  const id = `${label.replace(/[^a-zA-Z0-9]+/g, "-").toLowerCase()}-field`
  const control = isValidElement(children)
    ? cloneElement(children as ReactElement<{ id?: string; "aria-describedby"?: string; "aria-invalid"?: boolean }>, {
      id,
      "aria-describedby": error ? `${id}-error` : undefined,
      "aria-invalid": error ? true : undefined,
    })
    : children
  return <div className="space-y-1.5"><Label htmlFor={id}>{label}{required && <span className="ml-1 text-destructive" aria-hidden="true">*</span>}</Label>{control}{helper && !error && <p className="text-xs leading-5 text-muted-foreground">{helper}</p>}{error && <p id={`${id}-error`} className="text-xs font-medium text-destructive" role="alert">{error}</p>}</div>
}

function ReadOnlyField({ label, value, helper }: { label: string; value: string; helper: string }) {
  return <div className="space-y-1.5"><Label>{label}</Label><div className="flex min-h-10 items-center rounded-md border border-input bg-muted/50 px-3 text-sm text-muted-foreground">{value}</div><p className="text-xs leading-5 text-muted-foreground">{helper}</p></div>
}

function ModifierDraftForm({ draft, errors, onChange }: { draft: { groupCode: string; groupName: string; optionCode: string; optionName: string }; errors: ProductErrors; onChange: (key: keyof typeof draft, value: string) => void }) {
  return <div className="space-y-5"><SectionHeading title="Tạo topping / phụ thêm" description="Tạo một nhóm tùy chọn và lựa chọn đầu tiên. Có thể áp dụng nhóm này cho món sau khi lưu." /><div className="grid gap-4 md:grid-cols-2"><Field label="Mã nhóm" required error={errors.groupCode}><Input value={draft.groupCode} onChange={(event) => onChange("groupCode", event.target.value)} placeholder="SIZE" /></Field><Field label="Tên nhóm" required error={errors.groupName}><Input value={draft.groupName} onChange={(event) => onChange("groupName", event.target.value)} placeholder="Kích cỡ" /></Field><Field label="Mã lựa chọn" required error={errors.optionCode}><Input value={draft.optionCode} onChange={(event) => onChange("optionCode", event.target.value)} placeholder="LARGE" /></Field><Field label="Tên lựa chọn" required error={errors.optionName}><Input value={draft.optionName} onChange={(event) => onChange("optionName", event.target.value)} placeholder="Lớn" /></Field></div><Alert><AlertTitle>Giới hạn của flow hiện tại</AlertTitle><AlertDescription>Flow này tạo nhóm và lựa chọn ở trạng thái nháp. Việc công bố hay thay đổi quy tắc bán vẫn cần các policy hiện có.</AlertDescription></Alert></div>
}

export { OwnerCatalogCreateDialog }
export type { CatalogCreateChoice }
