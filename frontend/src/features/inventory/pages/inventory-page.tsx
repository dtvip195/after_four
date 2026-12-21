import { createContext, useCallback, useContext, useEffect, useState } from "react"
import {
  AlertTriangle,
  ClipboardCheck,
  Coins,
  PackageCheck,
  Plus,
  RefreshCw,
  Scale,
  Trash2,
  Warehouse,
} from "lucide-react"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { FieldErrorMessage, FormValidationSummary } from "@/components/ui/form-validation"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table"
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs"
import { Textarea } from "@/components/ui/textarea"
import { useBrandOperationalAuth } from "@/features/auth/use-brand-operational-auth"
import {
  createMaterial,
  createRecipe,
  createStocktake,
  createSupplier,
  postStocktake,
  readInventory,
  readInventoryCostReport,
  receiveGoods,
  recordWaste,
  transitionRecipe,
} from "@/features/inventory/inventory-api"
import { useBranchScope } from "@/features/pos/branch-scope-context"
import { OperationFeedback } from "@/features/pos/components/operation-feedback"
import { useCommandIntent } from "@/features/pos/hooks/use-command-intent"
import { operationalStatusLabel } from "@/lib/operational-status"
import { useFormValidation } from "@/hooks/use-form-validation"

import type {
  InventoryCostReport,
  InventoryRecipe,
  InventoryStocktake,
  InventoryWorkspace,
} from "@/features/inventory/types/inventory"
import type { FieldErrors } from "@/components/ui/form-validation"

const stateText = {
  not_initialized: "Chưa khởi tạo",
  zero: "Đã xác minh · 0",
  unvalued: "Có số lượng · thiếu giá",
  valued: "Đã định giá",
} as const

const materialKindLabels: Readonly<Record<string, string>> = {
  ingredient: "Nguyên liệu", buy_finished: "Thành phẩm mua sẵn", packaging: "Bao bì",
}
const provenanceLabels: Readonly<Record<string, string>> = {
  owner_verified: "Chủ sở hữu xác minh", operator_verified: "Nhân viên vận hành xác minh",
  supplier_document: "Chứng từ nhà cung cấp", pending_verification: "Chờ xác minh",
}
const wasteReasonLabels: Readonly<Record<string, string>> = {
  expired_spoiled: "Hết hạn hoặc hư hỏng", preparation_error: "Lỗi pha chế",
  dropped_damaged: "Rơi hoặc hư hại", remake: "Làm lại món", other: "Khác",
}
const assuranceLabels: Readonly<Record<string, string>> = {
  verified: "Đã xác minh", complete: "Đầy đủ", partial: "Một phần", missing: "Còn thiếu",
  unknown: "Chưa xác định", unvalued: "Chưa định giá", verified_internal_source: "Nguồn nội bộ đã xác minh",
  missing_input: "Thiếu dữ liệu đầu vào",
}
const movementTypeLabels: Readonly<Record<string, string>> = {
  goods_receipt: "Nhận hàng", consumption: "Tiêu hao", waste: "Hao hụt",
  stocktake_correction: "Điều chỉnh kiểm kê", opening_stock: "Tồn đầu kỳ",
}
const reportReasonLabels: Readonly<Record<string, string>> = {
  "Historical Order line snapshots with succeeded Payment refunds allocated pro rata; management estimate only": "Ảnh chụp dòng đơn hàng lịch sử, với khoản hoàn tiền thành công được phân bổ theo tỷ lệ; chỉ là ước tính quản trị.",
  "No Inventory consumption occurred in the selected cohort": "Không phát sinh tiêu hao kho trong nhóm dữ liệu đã chọn.",
  "Sales, payment or refund evidence is incomplete or inconsistent": "Bằng chứng bán hàng, thanh toán hoặc hoàn tiền chưa đầy đủ hoặc không nhất quán.",
  "Actual Inventory consumption cost contains unvalued evidence": "Chi phí tiêu hao kho thực tế có bằng chứng chưa được định giá.",
  "Required management margin inputs are unavailable": "Không có đủ dữ liệu đầu vào bắt buộc để tính biên lợi nhuận quản trị.",
  "Net historical sales less actual Inventory consumption cost; management estimate, not accounting profit": "Doanh thu thuần lịch sử trừ chi phí tiêu hao kho thực tế; đây là ước tính quản trị, không phải lợi nhuận kế toán.",
}
function finiteLabel(labels: Readonly<Record<string, string>>, value: string, fallback: string) {
  return labels[value] ?? fallback
}

function requestFingerprint(form: FormData) {
  return JSON.stringify([...form.entries()])
}

function formValue(form: FormData, key: string) {
  return String(form.get(key) ?? "").trim()
}

function InventoryPage({ embedded = false, initialTab = "positions" }: { embedded?: boolean; initialTab?: "positions" | "cost" }) {
  const { branch, loading: branchLoading, error: branchError } = useBranchScope()
  const { commandReady } = useBrandOperationalAuth()
  const [workspace, setWorkspace] = useState<InventoryWorkspace | null>(null)
  const [costReport, setCostReport] = useState<InventoryCostReport | null>(null)
  const [loading, setLoading] = useState(false)
  const [readError, setReadError] = useState<unknown>(null)
  const [costError, setCostError] = useState<unknown>(null)
  const [success, setSuccess] = useState<string | null>(null)
  const [recipeComponents, setRecipeComponents] = useState([{ materialId: "", quantity: "", unit: "g" }])
  const { busySlot, commandError, runCommand, unknownOutcome } = useCommandIntent()
  const branchId = branch?.id

  const reload = useCallback(async (signal?: AbortSignal) => {
    if (!branchId) return
    setLoading(true)
    setReadError(null)
    try {
      setWorkspace(await readInventory(branchId, signal))
    } catch (caught: unknown) {
      if (!(caught instanceof DOMException && caught.name === "AbortError")) setReadError(caught)
    } finally {
      if (!signal?.aborted) setLoading(false)
    }
  }, [branchId])

  useEffect(() => {
    const controller = new AbortController()
    queueMicrotask(() => { void reload(controller.signal) })
    return () => controller.abort()
  }, [reload])

  async function command(slot: string, fingerprint: string, message: string, operation: (key: string) => Promise<unknown>) {
    try {
      await runCommand(slot, fingerprint, operation)
      setSuccess(message)
      await reload()
    } catch { /* Shared command state preserves retry and unknown-outcome evidence. */ }
  }

  async function loadCosts() {
    if (!branchId) return
    setCostError(null)
    try {
      setCostReport(await readInventoryCostReport(branchId))
    } catch (caught: unknown) {
      setCostError(caught)
    }
  }

  async function loadOlderMovements() {
    if (!branchId || !workspace?.movementPage.nextCursor) return
    setReadError(null)
    try {
      const older = await readInventory(branchId, undefined, workspace.movementPage.nextCursor)
      setWorkspace((current) => current && ({
        ...current,
        movements: [...current.movements, ...older.movements],
        movementPage: older.movementPage,
      }))
    } catch (caught: unknown) {
      setReadError(caught)
    }
  }

  if (branchLoading) return <p role="status">Đang xác minh Chi nhánh…</p>
  if (branchError || !branch) return <OperationFeedback error={branchError ?? new Error("Không có Chi nhánh được cấp quyền.")} />

  return <div className="space-y-5">
    {!embedded && <header className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
      <div>
        <p className="text-meta font-bold tracking-label text-brand-clay">KHO · {branch.name}</p>
        <h1 className="mt-1 text-page font-bold tracking-heading">Kho & giá vốn quản trị</h1>
        <p className="mt-1 max-w-3xl text-sm text-muted-foreground">Số lượng, công thức và chi phí chỉ trở thành nguồn tin cậy sau khi có bằng chứng thực tế và phê duyệt. “Chưa khởi tạo” không phải là 0.</p>
      </div>
      <Button variant="outline" className="min-h-target" disabled={loading} onClick={() => void reload()}>
        <RefreshCw aria-hidden="true" className={loading ? "animate-spin" : ""} />Làm mới
      </Button>
    </header>}

    {!commandReady && <Alert role="status"><AlertTitle>Phiên chỉ đọc</AlertTitle><AlertDescription>Đăng nhập lại để ghi nhận nghiệp vụ. Dữ liệu đang hiển thị vẫn lấy từ nguồn chính thức của máy chủ.</AlertDescription></Alert>}
    {!workspace?.sourceTruth.actualOpeningStockPresent && <Alert role="status"><AlertTriangle /><AlertTitle>Chưa có kiểm đếm đầu kỳ đã duyệt</AlertTitle><AlertDescription>Không hiển thị tồn khả dụng giả. Hãy thực hiện kiểm đếm vật lý và phê duyệt kiểm kê trước khi phụ thuộc vào số dư.</AlertDescription></Alert>}
    {success && <Alert role="status"><PackageCheck /><AlertTitle>Đã ghi nhận</AlertTitle><AlertDescription>{success}</AlertDescription></Alert>}
    <OperationFeedback error={readError} />
    <OperationFeedback error={commandError} unknownOutcome={unknownOutcome} />
    {loading && <p role="status" className="text-sm text-muted-foreground">Đang tải sổ cái và trạng thái chính thức…</p>}

    {workspace && <Tabs defaultValue={initialTab} className="space-y-4">
      <TabsList className="h-auto w-full justify-start overflow-x-auto p-1" aria-label="Khu vực quản lý kho">
        <TabsTrigger className="min-h-target" value="positions">Tồn kho</TabsTrigger>
        <TabsTrigger className="min-h-target" value="materials">Vật tư</TabsTrigger>
        <TabsTrigger className="min-h-target" value="receiving">Nhận hàng</TabsTrigger>
        <TabsTrigger className="min-h-target" value="recipes">Công thức</TabsTrigger>
        <TabsTrigger className="min-h-target" value="stocktake">Kiểm kê</TabsTrigger>
        <TabsTrigger className="min-h-target" value="waste">Hao hụt</TabsTrigger>
        <TabsTrigger className="min-h-target" value="cost">Giá vốn</TabsTrigger>
      </TabsList>

      <TabsContent value="positions" className="space-y-4">
        <section className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4" aria-label="Tóm tắt tồn kho">
          {workspace.positions.length === 0 ? <EmptyCard text="Chưa có vật tư. Hãy tạo vật tư trước khi ghi nhận kho." /> : workspace.positions.map((position) => <Card key={position.id}>
            <CardHeader className="pb-3"><div className="flex items-start justify-between gap-3"><div><CardTitle>{position.materialName}</CardTitle><CardDescription>{position.materialCode}</CardDescription></div><Badge variant={position.state === "not_initialized" || position.state === "unvalued" ? "secondary" : "default"}>{stateText[position.state]}</Badge></div></CardHeader>
            <CardContent><p className="font-mono text-2xl font-semibold tabular-nums">{position.state === "not_initialized" ? "—" : position.quantity} <span className="text-sm font-normal text-muted-foreground">{position.baseUnit}</span></p><p className="mt-2 text-xs text-muted-foreground">Bình quân: {position.averageUnitCostVnd === null ? "Thiếu bằng chứng giá" : `${position.averageUnitCostVnd} VND/${position.baseUnit}`}</p></CardContent>
          </Card>)}
        </section>
        <DataCard title="Biến động kho gần nhất" description="Sổ cái chỉ ghi thêm; điều chỉnh là sự kiện mới.">
          <Table><TableHeader><TableRow><TableHead>Thời điểm</TableHead><TableHead>Loại</TableHead><TableHead>Vật tư</TableHead><TableHead className="text-right">Thay đổi</TableHead><TableHead className="text-right">Số dư</TableHead><TableHead>Định giá</TableHead></TableRow></TableHeader><TableBody>
            {workspace.movements.map((movement) => <TableRow key={movement.id}><TableCell>{new Date(movement.effectiveAt).toLocaleString("vi-VN")}</TableCell><TableCell>{finiteLabel(movementTypeLabels, movement.movementType, "Loại biến động không xác định")}</TableCell><TableCell>Vật tư trong sổ kho</TableCell><TableCell className="text-right font-mono">{movement.quantityDelta} {movement.baseUnit}</TableCell><TableCell className="text-right font-mono">{movement.balanceAfter}</TableCell><TableCell>{movement.valuationStatus === "valued" ? `${movement.totalCostVnd} VND` : "Chưa định giá"}</TableCell></TableRow>)}
          </TableBody></Table>
          {workspace.movements.length === 0 && <EmptyLine text="Chưa có biến động. Tồn kho vẫn chưa được suy diễn." />}
          {workspace.movementPage.nextCursor && <Button variant="outline" className="mt-3 min-h-target w-full" onClick={() => void loadOlderMovements()}>Tải biến động cũ hơn</Button>}
        </DataCard>
      </TabsContent>

      <TabsContent value="materials" className="grid gap-5 xl:grid-cols-[minmax(0,1fr)_28rem]">
        <DataCard title="Danh mục vật tư" description="Danh tính theo Chi nhánh, đơn vị cơ sở chính xác và nguồn gốc.">
          <Table><TableHeader><TableRow><TableHead>Mã</TableHead><TableHead>Tên</TableHead><TableHead>Loại</TableHead><TableHead>Đơn vị</TableHead><TableHead>Nguồn gốc</TableHead></TableRow></TableHeader><TableBody>{workspace.materials.map((material) => <TableRow key={material.id}><TableCell className="font-mono">{material.code}</TableCell><TableCell>{material.name}</TableCell><TableCell>{finiteLabel(materialKindLabels, material.materialKind, "Loại vật tư không xác định")}</TableCell><TableCell>{material.purchaseUnit} × {material.purchaseToBaseFactor} → {material.baseUnit}</TableCell><TableCell>{finiteLabel(provenanceLabels, material.provenanceClassification, "Nguồn gốc không xác định")}</TableCell></TableRow>)}</TableBody></Table>
          {workspace.materials.length === 0 && <EmptyLine text="Chưa có vật tư được xác minh." />}
        </DataCard>
        <FormCard title="Tạo vật tư" description="Không nhập số lượng tồn hoặc giá ước đoán tại đây." onSubmit={(form) => {
          if (!branchId) return
          const input = { code: formValue(form, "code"), name: formValue(form, "name"), material_kind: formValue(form, "kind"), category: formValue(form, "category"), base_unit: formValue(form, "baseUnit"), purchase_unit: formValue(form, "purchaseUnit"), purchase_to_base_factor: formValue(form, "factor"), provenance_classification: formValue(form, "provenance"), provenance_reference: formValue(form, "reference") }
          void command("material:create", requestFingerprint(form), "Vật tư đã được tạo; số dư vẫn ở trạng thái chưa khởi tạo.", (key) => createMaterial(branchId, input, { idempotencyKey: key }))
        }} busy={busySlot !== null || !commandReady}>
          <Field name="code" label="Mã vật tư" placeholder="COFFEE_BEAN" />
          <Field name="name" label="Tên hiển thị" placeholder="Tên thực tế" />
          <Field name="category" label="Nhóm" placeholder="nguyên liệu" />
          <SelectField name="kind" label="Loại" items={[["ingredient", "Nguyên liệu"], ["buy_finished", "Thành phẩm mua sẵn"], ["packaging", "Bao bì"]]} />
          <SelectField name="baseUnit" label="Đơn vị cơ sở" items={[["g", "g"], ["ml", "ml"], ["each", "cái"]]} />
          <Field name="purchaseUnit" label="Đơn vị mua" placeholder="kg / gói / cái" />
          <Field name="factor" label="Hệ số sang đơn vị cơ sở" inputMode="decimal" placeholder="1000" />
          <SelectField name="provenance" label="Phân loại bằng chứng" items={[["owner_verified", "Chủ sở hữu xác minh"], ["operator_verified", "Nhân viên vận hành xác minh"], ["supplier_document", "Chứng từ nhà cung cấp"], ["pending_verification", "Chờ xác minh"]]} />
          <Field name="reference" label="Tham chiếu bằng chứng" placeholder="Số/chứng từ hoặc quyết định" />
        </FormCard>
      </TabsContent>

      <TabsContent value="receiving" className="grid gap-5 xl:grid-cols-2">
        <FormCard title="Nhà cung cấp" description="Danh mục cơ bản; không phải đơn mua hàng hay công nợ phải trả." onSubmit={(form) => {
          if (!branchId) return
          const input = { code: formValue(form, "code"), name: formValue(form, "name"), provenance_classification: formValue(form, "provenance"), document_reference: formValue(form, "reference") || undefined }
          void command("supplier:create", requestFingerprint(form), "Nhà cung cấp đã được ghi nhận.", (key) => createSupplier(branchId, input, { idempotencyKey: key }))
        }} busy={busySlot !== null || !commandReady}>
          <Field name="code" label="Mã nhà cung cấp" placeholder="SUPPLIER_01" /><Field name="name" label="Tên nhà cung cấp" />
          <SelectField name="provenance" label="Nguồn bằng chứng" items={[["owner_verified", "Chủ sở hữu xác minh"], ["operator_verified", "Nhân viên vận hành xác minh"], ["supplier_document", "Chứng từ nhà cung cấp"], ["pending_verification", "Chờ xác minh"]]} />
          <Field name="reference" label="Tham chiếu tài liệu (tùy chọn)" required={false} />
        </FormCard>
        <FormCard title="Nhận hàng thực tế" description="Số lượng chấp nhận tạo biến động; chi phí còn thiếu không được thay bằng 0." onSubmit={(form) => {
          if (!branchId) return
          const cost = formValue(form, "totalCost")
          const evidence = formValue(form, "costEvidence")
          const input = { supplier_id: formValue(form, "supplier"), supplier_document_reference: formValue(form, "document") || undefined, lines: [{ material_id: formValue(form, "material"), received_quantity: formValue(form, "received"), accepted_quantity: formValue(form, "accepted"), rejected_quantity: formValue(form, "rejected") || "0", purchase_unit: formValue(form, "unit"), actual_total_cost_vnd: cost || undefined, cost_evidence_classification: cost ? "verified_actual" : "missing", cost_evidence_reference: cost ? evidence : undefined }] }
          void command("receipt:create", requestFingerprint(form), "Phiếu nhận hàng đã được ghi đúng một lần vào sổ cái.", (key) => receiveGoods(branchId, input, { idempotencyKey: key }))
        }} busy={busySlot !== null || !commandReady || workspace.materials.length === 0 || workspace.suppliers.length === 0}>
          <SelectField name="supplier" label="Nhà cung cấp" items={workspace.suppliers.map((supplier) => [supplier.id, `${supplier.code} · ${supplier.name}`])} />
          <SelectField name="material" label="Vật tư" items={workspace.materials.map((material) => [material.id, `${material.code} · ${material.name}`])} />
          <Field name="received" label="Số lượng nhận" inputMode="decimal" /><Field name="accepted" label="Số lượng chấp nhận" inputMode="decimal" /><Field name="rejected" label="Số lượng từ chối" inputMode="decimal" placeholder="0" required={false} /><Field name="unit" label="Đơn vị mua" placeholder="Khớp với danh mục vật tư" />
          <Field name="totalCost" label="Tổng giá mua thực tế (VND, có thể bỏ trống)" inputMode="decimal" required={false} /><Field name="costEvidence" label="Bằng chứng giá (bắt buộc khi có giá)" required={false} /><Field name="document" label="Chứng từ nhận hàng" required={false} />
        </FormCard>
        <DataCard title="Lịch sử nhận hàng" description="Bằng chứng và biến động không được sửa hoặc xóa."><Table><TableHeader><TableRow><TableHead>Thời điểm</TableHead><TableHead>Nhà cung cấp</TableHead><TableHead>Số dòng</TableHead></TableRow></TableHeader><TableBody>{workspace.receipts.map((receipt) => <TableRow key={receipt.id}><TableCell>{new Date(receipt.receivedAt).toLocaleString("vi-VN")}</TableCell><TableCell>Nhà cung cấp theo hồ sơ</TableCell><TableCell>{receipt.lines.length}</TableCell></TableRow>)}</TableBody></Table>{workspace.receipts.length === 0 && <EmptyLine text="Chưa có lần nhận hàng thực tế." />}</DataCard>
      </TabsContent>

      <TabsContent value="recipes" className="grid gap-5 xl:grid-cols-[minmax(0,1fr)_30rem]">
        <DataCard title="Các phiên bản công thức" description="Nháp → Đã gửi → Đã phê duyệt → Có hiệu lực; định mức nguyên liệu đề xuất không tự động được duyệt.">
          <div className="space-y-3">{workspace.recipes.map((recipe) => <RecipeCard key={recipe.id} recipe={recipe} disabled={busySlot !== null || !commandReady} run={(transition, input) => {
            if (!branchId) return
            const path = transition === "submit" ? "submissions" : transition === "approve" ? "approvals" : "activations"
            void command(`recipe:${recipe.id}:${transition}`, `${recipe.id}:${recipe.version}:${transition}:${JSON.stringify(input)}`, `Công thức phiên bản ${recipe.versionNumber} đã chuyển trạng thái.`, (key) => transitionRecipe(branchId, recipe, path, input, { idempotencyKey: key }))
          }} />)}{workspace.recipes.length === 0 && <EmptyLine text="Chưa có công thức. Không có tiêu hao tự động." />}</div>
        </DataCard>
        <FormCard title="Soạn bản nháp công thức" description="Chỉ nhập công thức thực tế có bằng chứng; dữ liệu ở đây chưa được phê duyệt." onSubmit={(form) => {
          if (!branchId) return
          const input = {
            catalog_variant_id: formValue(form, "variantId"),
            yield_quantity: formValue(form, "yieldQuantity"),
            yield_unit: formValue(form, "yieldUnit"),
            servings_yield: formValue(form, "servingsYield"),
            evidence_reference: formValue(form, "reference"),
            components: recipeComponents.map((component) => ({
              material_id: component.materialId,
              quantity: component.quantity,
              unit: component.unit,
            })),
          }
          void command("recipe:create", `${requestFingerprint(form)}:${JSON.stringify(recipeComponents)}`, "Bản nháp công thức đã được lưu; chưa có hiệu lực.", (key) => createRecipe(branchId, input, { idempotencyKey: key }))
        }} busy={busySlot !== null || !commandReady || workspace.materials.length === 0}>
          <Field name="variantId" label="Biến thể danh mục" /><Field name="yieldQuantity" label="Sản lượng mỗi mẻ" inputMode="decimal" /><SelectField name="yieldUnit" label="Đơn vị sản lượng" items={[["g", "g"], ["ml", "ml"], ["each", "cái"]]} /><Field name="servingsYield" label="Số khẩu phần mỗi mẻ" inputMode="decimal" /><Field name="reference" label="Bằng chứng công thức" />
          <fieldset className="space-y-3"><legend className="font-medium">Thành phần</legend>{recipeComponents.map((component, index) => <div key={index} className="grid grid-cols-[1fr_6rem_6rem_auto] gap-2"><select id={`inventory-recipe-material-${index}`} name={`recipe-material-${index}`} required aria-label={`Vật tư ${index + 1}`} className="min-h-target rounded-md border bg-background px-3 text-sm" value={component.materialId} onChange={(event) => setRecipeComponents((current) => current.map((item, itemIndex) => itemIndex === index ? { ...item, materialId: event.target.value } : item))}><option value="">Chọn vật tư</option>{workspace.materials.map((material) => <option key={material.id} value={material.id}>{material.code}</option>)}</select><Input id={`inventory-recipe-quantity-${index}`} name={`recipe-quantity-${index}`} aria-label={`Số lượng ${index + 1}`} inputMode="decimal" required value={component.quantity} onChange={(event) => setRecipeComponents((current) => current.map((item, itemIndex) => itemIndex === index ? { ...item, quantity: event.target.value } : item))} /><select aria-label={`Đơn vị ${index + 1}`} className="min-h-target rounded-md border bg-background px-2 text-sm" value={component.unit} onChange={(event) => setRecipeComponents((current) => current.map((item, itemIndex) => itemIndex === index ? { ...item, unit: event.target.value } : item))}><option>g</option><option>kg</option><option>ml</option><option>l</option><option value="each">cái</option></select><Button type="button" size="icon" variant="ghost" aria-label={`Xóa thành phần ${index + 1}`} disabled={recipeComponents.length === 1} onClick={() => setRecipeComponents((current) => current.filter((_, itemIndex) => itemIndex !== index))}><Trash2 /></Button></div>)}<Button type="button" variant="outline" className="min-h-target" onClick={() => setRecipeComponents((current) => [...current, { materialId: "", quantity: "", unit: "g" }])}><Plus />Thêm thành phần</Button></fieldset>
        </FormCard>
      </TabsContent>

      <TabsContent value="stocktake" className="grid gap-5 xl:grid-cols-2">
        <FormCard title="Ghi nhận kiểm đếm vật lý" description="Kết quả kiểm đếm được giữ nguyên; ghi điều chỉnh vào sổ cần quyền phê duyệt kho." onSubmit={(form) => {
          if (!branchId) return
          const input = { lines: [{ material_id: formValue(form, "material"), physical_quantity: formValue(form, "physical"), verified_unit_cost_vnd: formValue(form, "unitCost") || undefined }] }
          void command("stocktake:create", requestFingerprint(form), "Kết quả kiểm đếm vật lý đã được lưu và đang chờ duyệt ghi sổ.", (key) => createStocktake(branchId, input, { idempotencyKey: key }))
        }} busy={busySlot !== null || !commandReady || workspace.materials.length === 0}>
          <SelectField name="material" label="Vật tư" items={workspace.materials.map((material) => [material.id, `${material.code} · ${material.name}`])} /><Field name="physical" label="Số lượng vật lý theo đơn vị cơ sở" inputMode="decimal" /><Field name="unitCost" label="Đơn giá VND đã xác minh (tùy chọn)" inputMode="decimal" required={false} />
        </FormCard>
        <DataCard title="Các lượt kiểm đếm" description="Chênh lệch chỉ phục vụ đối chiếu và chưa tác động sổ cái cho đến khi được ghi sổ."><div className="space-y-3">{workspace.stocktakes.map((stocktake) => <StocktakeCard key={stocktake.id} stocktake={stocktake} disabled={busySlot !== null || !commandReady} onPost={(reason) => {
          if (!branchId) return
          void command(`stocktake:${stocktake.id}:post`, `${stocktake.id}:${stocktake.version}:${reason}`, "Điều chỉnh kiểm kê đã được ghi vào sổ cái.", (key) => postStocktake(branchId, stocktake, reason, { idempotencyKey: key }))
        }} />)}{workspace.stocktakes.length === 0 && <EmptyLine text="Chưa có lượt kiểm đếm." />}</div></DataCard>
      </TabsContent>

      <TabsContent value="waste" className="grid gap-5 xl:grid-cols-2">
        <FormCard title="Ghi nhận hao hụt hoặc hư hỏng" description="Hao hụt là sự kiện có thể quy trách nhiệm, không phải xóa tồn kho không giải thích." onSubmit={(form) => {
          if (!branchId) return
          const input = { material_id: formValue(form, "material"), quantity: formValue(form, "quantity"), unit: formValue(form, "unit"), reason_code: formValue(form, "reason"), explanation: formValue(form, "explanation") }
          void command("waste:create", requestFingerprint(form), "Hao hụt đã được ghi nhận và trừ tồn đúng một lần.", (key) => recordWaste(branchId, input, { idempotencyKey: key }))
        }} busy={busySlot !== null || !commandReady || workspace.materials.length === 0}>
          <SelectField name="material" label="Vật tư" items={workspace.materials.map((material) => [material.id, `${material.code} · ${material.name}`])} /><Field name="quantity" label="Số lượng" inputMode="decimal" /><SelectField name="unit" label="Đơn vị" items={[["g", "g"], ["kg", "kg"], ["ml", "ml"], ["l", "l"], ["each", "cái"]]} /><SelectField name="reason" label="Lý do" items={[["expired_spoiled", "Hết hạn / hỏng"], ["preparation_error", "Lỗi pha chế"], ["dropped_damaged", "Rơi / hư hại"], ["remake", "Làm lại món"], ["other", "Khác"]]} /><TextField name="explanation" label="Giải thích bắt buộc" />
        </FormCard>
        <DataCard title="Lịch sử hao hụt" description="Tác động chi phí chỉ có khi tồn kho đã được định giá."><Table><TableHeader><TableRow><TableHead>Thời điểm</TableHead><TableHead>Lý do</TableHead><TableHead className="text-right">Số lượng</TableHead><TableHead>Giải thích</TableHead></TableRow></TableHeader><TableBody>{workspace.wasteEvents.map((event) => <TableRow key={event.id}><TableCell>{new Date(event.occurredAt).toLocaleString("vi-VN")}</TableCell><TableCell>{finiteLabel(wasteReasonLabels, event.reasonCode, "Lý do không xác định")}</TableCell><TableCell className="text-right font-mono">{event.quantity} {event.baseUnit}</TableCell><TableCell>{event.explanation}</TableCell></TableRow>)}</TableBody></Table>{workspace.wasteEvents.length === 0 && <EmptyLine text="Chưa có sự kiện hao hụt." />}</DataCard>
      </TabsContent>

      <TabsContent value="cost" className="space-y-4">
        <Alert><Coins /><AlertTitle>Góc nhìn quản trị, không phải báo cáo kế toán theo luật định</AlertTitle><AlertDescription>Quyền đọc được kiểm tra từ Hồ sơ Quyền hạn tại Chi nhánh. Dữ liệu đầu vào còn thiếu vẫn được giữ là thiếu; không thay bằng 0.</AlertDescription></Alert>
        <Button className="min-h-target" onClick={() => void loadCosts()}><Scale />Tải báo cáo giá vốn</Button>
        <OperationFeedback error={costError} />
        {costReport && <>
          <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-4">
            <Metric title="Giá trị tồn kho" value={costReport.inventoryValueVnd} assurance={costReport.inventoryValueAssurance} />
            <Metric title="Doanh số gộp theo nhóm dữ liệu" value={costReport.grossSalesVnd} assurance={costReport.salesAssurance} note={costReport.salesReason} />
            <Metric title="Khoản hoàn tiền thành công được phân bổ" value={costReport.allocatedSuccessfulRefundsVnd} assurance={costReport.salesAssurance} />
            <Metric title="Doanh số thuần theo nhóm dữ liệu" value={costReport.netSalesVnd} assurance={costReport.salesAssurance} />
            <Metric title="Chi phí tiêu hao" value={costReport.actualConsumptionCostVnd} assurance={costReport.actualConsumptionAssurance} />
            <Metric title="Chi phí hao hụt" value={costReport.wasteCostVnd} assurance={costReport.wasteCostAssurance} />
            <Metric title="Biên lợi nhuận gộp quản trị" value={costReport.managementMarginVnd} assurance={costReport.managementMarginAssurance} note={costReport.managementMarginReason} />
            <Metric title="Phần đóng góp sau hao hụt" value={costReport.managementContributionAfterWasteVnd} assurance={costReport.managementContributionAssurance} />
          </div>
          <div className="grid gap-4 xl:grid-cols-2">
            <DataCard title="Chi phí theo sản phẩm" description="Ảnh chụp dòng đơn hàng lịch sử; hoàn tiền cấp đơn hàng được phân bổ theo tỷ lệ. Làm lại tăng chi phí nhưng không tăng doanh thu.">
              <Table><TableHeader><TableRow><TableHead>Biến thể</TableHead><TableHead className="text-right">Doanh thu thuần</TableHead><TableHead className="text-right">Chi phí thực tế</TableHead><TableHead className="text-right">Biên lợi nhuận</TableHead><TableHead>Mức đảm bảo</TableHead></TableRow></TableHeader><TableBody>{costReport.productCostVisibility.map((item) => <TableRow key={item.catalogVariantId}><TableCell className="font-mono text-xs">{item.catalogVariantId}</TableCell><TableCell className="text-right font-mono">{amount(item.netSalesVnd)}</TableCell><TableCell className="text-right font-mono">{amount(item.actualConsumptionCostVnd)}</TableCell><TableCell className="text-right font-mono">{amount(item.managementMarginVnd)}</TableCell><TableCell>{finiteLabel(assuranceLabels, item.assurance, "Mức đảm bảo không xác định")}</TableCell></TableRow>)}</TableBody></Table>
              {costReport.productCostVisibility.length === 0 && <EmptyLine text="Chưa có nhóm dữ liệu tiêu hao để đối soát sản phẩm." />}
            </DataCard>
            <DataCard title="Xu hướng chi phí" description="Chi phí tiêu hao và hao hụt theo ngày ghi nhận; chi phí chưa biết không hiển thị thành 0.">
              <Table><TableHeader><TableRow><TableHead>Ngày</TableHead><TableHead className="text-right">Tiêu hao</TableHead><TableHead className="text-right">Hao hụt</TableHead></TableRow></TableHeader><TableBody>{costReport.costTrend.map((item) => <TableRow key={item.date}><TableCell>{item.date}</TableCell><TableCell className="text-right font-mono">{amount(item.actualConsumptionCostVnd)}</TableCell><TableCell className="text-right font-mono">{amount(item.wasteCostVnd)}</TableCell></TableRow>)}</TableBody></Table>
              {costReport.costTrend.length === 0 && <EmptyLine text="Chưa có biến động chi phí trong kỳ." />}
            </DataCard>
          </div>
        </>}
      </TabsContent>
    </Tabs>}
  </div>
}

function DataCard({ title, description, children }: { title: string; description: string; children: React.ReactNode }) {
  return <Card className="min-w-0"><CardHeader><CardTitle>{title}</CardTitle><CardDescription>{description}</CardDescription></CardHeader><CardContent className="overflow-x-auto">{children}</CardContent></Card>
}

function FormCard({ title, description, children, busy, onSubmit }: { title: string; description: string; children: React.ReactNode; busy: boolean; onSubmit: (form: FormData) => void }) {
  const [errors, setErrors] = useState<Record<string, string>>({})
  function clear(name: string) { setErrors((current) => { const next = { ...current }; delete next[name]; return next }) }
  function submit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault()
    const nextErrors: Record<string, string> = {}
    for (const control of Array.from(event.currentTarget.elements)) {
      if (!(control instanceof HTMLInputElement || control instanceof HTMLTextAreaElement || control instanceof HTMLSelectElement)) continue
      const name = control.name
      if (!name) continue
      if (control.required && !control.value.trim()) nextErrors[name] = messages.validation.errors.required
      else if (control instanceof HTMLInputElement && control.inputMode === "decimal" && control.value.trim() && !/^\d+(?:\.\d+)?$/.test(control.value.trim())) nextErrors[name] = messages.common.errors.invalid_decimal
    }
    const form = new FormData(event.currentTarget)
    if (formValue(form, "totalCost") && !formValue(form, "costEvidence")) nextErrors.costEvidence = messages.operations.errors.cost_evidence_missing
    setErrors(nextErrors)
    if (Object.keys(nextErrors).length > 0) return
    onSubmit(form)
  }
  const fieldIds = Object.fromEntries(Object.keys(errors).map((name) => [name, `inventory-${name}`]))
  return <Card><CardHeader><CardTitle>{title}</CardTitle><CardDescription>{description}</CardDescription></CardHeader><CardContent><InventoryValidationContext.Provider value={{ clear, errors }}><form className="space-y-4" noValidate onSubmit={submit}>{Object.keys(errors).length > 0 && <FormValidationSummary errors={errors} fieldIds={fieldIds} />}{children}<Button type="submit" className="min-h-target w-full" disabled={busy}><ClipboardCheck />Ghi nhận chính thức</Button></form></InventoryValidationContext.Provider></CardContent></Card>
}

const InventoryValidationContext = createContext<{ clear: (name: string) => void; errors: Record<string, string> }>({ clear: () => undefined, errors: {} })

function Field({ name, label, ...props }: { name: string; label: string } & React.ComponentProps<typeof Input>) {
  const validation = useContext(InventoryValidationContext)
  const id = `inventory-${name}`
  const error = validation.errors[name]
  return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><Input id={id} name={name} required className="min-h-target" aria-invalid={Boolean(error)} aria-describedby={error ? `${id}-error` : undefined} {...props} onChange={(event) => { validation.clear(name); props.onChange?.(event) }} /><FieldErrorMessage id={`${id}-error`} error={error} /></div>
}

function TextField({ name, label }: { name: string; label: string }) {
  const validation = useContext(InventoryValidationContext)
  const id = `inventory-${name}`
  const error = validation.errors[name]
  return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><Textarea id={id} name={name} required maxLength={500} onChange={() => validation.clear(name)} aria-invalid={Boolean(error)} aria-describedby={error ? `${id}-error` : undefined} /><FieldErrorMessage id={`${id}-error`} error={error} /></div>
}

function SelectField({ name, label, items }: { name: string; label: string; items: string[][] }) {
  const validation = useContext(InventoryValidationContext)
  const id = `inventory-${name}`
  const error = validation.errors[name]
  return <div className="space-y-2"><Label htmlFor={id}>{label}</Label><Select name={name} required onValueChange={() => validation.clear(name)}><SelectTrigger id={id} className="min-h-target w-full" aria-invalid={Boolean(error)} aria-describedby={error ? `${id}-error` : undefined}><SelectValue placeholder="Chọn…" /></SelectTrigger><SelectContent>{items.map(([value, text]) => <SelectItem key={value} value={value}>{text}</SelectItem>)}</SelectContent></Select><FieldErrorMessage id={`${id}-error`} error={error} /></div>
}

function RecipeCard({ recipe, disabled, run }: { recipe: InventoryRecipe; disabled: boolean; run: (transition: "submit" | "approve" | "activate", input: Record<string, string | number | boolean | null>) => void }) {
  const [effectiveAt, setEffectiveAt] = useState("")
  type RecipeField = "effectiveAt"
  const fieldIds: Record<RecipeField, string> = { effectiveAt: `effective-${recipe.id}` }
  const validation = useFormValidation<RecipeField>()
  function activate() {
    const errors: FieldErrors<RecipeField> = {}
    if (!effectiveAt) errors.effectiveAt = messages.validation.errors.required
    else if (Number.isNaN(new Date(effectiveAt).getTime())) errors.effectiveAt = messages.common.errors.invalid_effective_time
    if (validation.applyFieldErrors(errors)) run("activate", { effective_at: new Date(effectiveAt).toISOString() })
  }
  return <Card><CardHeader><div className="flex flex-wrap items-start justify-between gap-3"><div><CardTitle className="font-mono text-base">{recipe.catalogVariantId}</CardTitle><CardDescription>v{recipe.versionNumber} · {recipe.components.length} thành phần · {recipe.servingsYield} khẩu phần</CardDescription></div><Badge>{operationalStatusLabel(recipe.status)}</Badge></div></CardHeader><CardContent className="flex flex-wrap items-end gap-2">{Object.keys(validation.fieldErrors).length > 0 && <div className="w-full"><FormValidationSummary errors={validation.fieldErrors} fieldIds={fieldIds} /></div>}<p className="mr-auto text-xs text-muted-foreground">Bằng chứng: {recipe.evidenceReference}</p>{recipe.status === "draft" && <Button size="sm" className="min-h-target" disabled={disabled} onClick={() => run("submit", {})}>Gửi duyệt</Button>}{recipe.status === "submitted" && <Button size="sm" className="min-h-target" disabled={disabled} onClick={() => run("approve", {})}>Phê duyệt</Button>}{recipe.status === "approved" && <><div><Label htmlFor={fieldIds.effectiveAt} className="text-xs">Có hiệu lực từ</Label><Input id={fieldIds.effectiveAt} type="datetime-local" className="min-h-target" value={effectiveAt} onChange={(event) => { setEffectiveAt(event.target.value); validation.clearFieldError("effectiveAt") }} aria-invalid={Boolean(validation.fieldErrors.effectiveAt)} aria-describedby={validation.fieldErrors.effectiveAt ? `${fieldIds.effectiveAt}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.effectiveAt}-error`} error={validation.fieldErrors.effectiveAt} /></div><Button size="sm" className="min-h-target" disabled={disabled} onClick={activate}>Kích hoạt</Button></>}</CardContent></Card>
}

function StocktakeCard({ stocktake, disabled, onPost }: { stocktake: InventoryStocktake; disabled: boolean; onPost: (reason: string) => void }) {
  const [reason, setReason] = useState("")
  type StocktakeField = "reason"
  const fieldIds: Record<StocktakeField, string> = { reason: `stocktake-reason-${stocktake.id}` }
  const validation = useFormValidation<StocktakeField>()
  function post() {
    const errors: FieldErrors<StocktakeField> = {}
    if (!reason.trim()) errors.reason = messages.common.errors.reason_required
    if (validation.applyFieldErrors(errors)) onPost(reason.trim())
  }
  return <Card><CardHeader><div className="flex items-start justify-between gap-3"><div><CardTitle>{new Date(stocktake.countedAt).toLocaleString("vi-VN")}</CardTitle><CardDescription>{stocktake.lines.length} vật tư · v{stocktake.version}</CardDescription></div><Badge>{operationalStatusLabel(stocktake.status)}</Badge></div></CardHeader>{stocktake.status === "counted" && <CardContent className="flex flex-col gap-2">{Object.keys(validation.fieldErrors).length > 0 && <FormValidationSummary errors={validation.fieldErrors} fieldIds={fieldIds} />}<div className="flex flex-col gap-2 sm:flex-row"><div className="flex-1"><Input id={fieldIds.reason} aria-label="Lý do ghi sổ kiểm kê" className="min-h-target" value={reason} onChange={(event) => { setReason(event.target.value); validation.clearFieldError("reason") }} placeholder="Lý do điều chỉnh bắt buộc" aria-invalid={Boolean(validation.fieldErrors.reason)} aria-describedby={validation.fieldErrors.reason ? `${fieldIds.reason}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.reason}-error`} error={validation.fieldErrors.reason} /></div><Button className="min-h-target" disabled={disabled} onClick={post}>Ghi sổ</Button></div></CardContent>}</Card>
}

function Metric({ title, value, assurance, note }: { title: string; value: string | null; assurance: string; note?: string }) {
  return <Card><CardHeader><CardDescription>{title}</CardDescription><CardTitle className="font-mono text-2xl tabular-nums">{value === null ? "Không khả dụng" : `${value} VND`}</CardTitle></CardHeader><CardContent><Badge variant={assurance === "missing_input" ? "secondary" : "default"}>{finiteLabel(assuranceLabels, assurance, "Mức đảm bảo không xác định")}</Badge>{note && <p className="mt-2 text-xs text-muted-foreground">{reportReasonLabels[note] ?? "Không có mô tả nguồn dữ liệu bằng tiếng Việt."}</p>}</CardContent></Card>
}

function amount(value: string | null) {
  return value === null ? "Không khả dụng" : `${value} VND`
}

function EmptyCard({ text }: { text: string }) { return <Card className="sm:col-span-2 xl:col-span-4"><CardContent className="py-10 text-center text-muted-foreground"><Warehouse className="mx-auto mb-3 size-8" />{text}</CardContent></Card> }
function EmptyLine({ text }: { text: string }) { return <p className="py-8 text-center text-sm text-muted-foreground">{text}</p> }

export { InventoryPage }
