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
import { useAuth } from "@/features/auth/auth-context"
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

function requestFingerprint(form: FormData) {
  return JSON.stringify([...form.entries()])
}

function formValue(form: FormData, key: string) {
  return String(form.get(key) ?? "").trim()
}

function InventoryPage() {
  const { branch, loading: branchLoading, error: branchError } = useBranchScope()
  const { commandReady } = useAuth()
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

  if (branchLoading) return <p role="status">Đang xác minh Branch…</p>
  if (branchError || !branch) return <OperationFeedback error={branchError ?? new Error("Không có Branch được cấp quyền.")} />

  return <div className="space-y-5">
    <header className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
      <div>
        <p className="text-meta font-bold tracking-label text-brand-clay">INVENTORY · {branch.name}</p>
        <h1 className="mt-1 text-page font-bold tracking-heading">Kho & giá vốn quản trị</h1>
        <p className="mt-1 max-w-3xl text-sm text-muted-foreground">Số lượng, Recipe và chi phí chỉ trở thành nguồn tin cậy sau khi có bằng chứng thực tế và phê duyệt. “Chưa khởi tạo” không phải là 0.</p>
      </div>
      <Button variant="outline" className="min-h-target" disabled={loading} onClick={() => void reload()}>
        <RefreshCw aria-hidden="true" className={loading ? "animate-spin" : ""} />Làm mới
      </Button>
    </header>

    {!commandReady && <Alert role="status"><AlertTitle>Phiên chỉ đọc</AlertTitle><AlertDescription>Đăng nhập lại để ghi nhận nghiệp vụ. Dữ liệu đang hiển thị vẫn lấy từ backend authoritative.</AlertDescription></Alert>}
    {!workspace?.sourceTruth.actualOpeningStockPresent && <Alert role="status"><AlertTriangle /><AlertTitle>Chưa có opening count đã duyệt</AlertTitle><AlertDescription>Không hiển thị tồn khả dụng giả. Hãy thực hiện kiểm đếm vật lý và phê duyệt stocktake trước khi phụ thuộc vào số dư.</AlertDescription></Alert>}
    {success && <Alert role="status"><PackageCheck /><AlertTitle>Đã ghi nhận</AlertTitle><AlertDescription>{success}</AlertDescription></Alert>}
    <OperationFeedback error={readError} />
    <OperationFeedback error={commandError} unknownOutcome={unknownOutcome} />
    {loading && <p role="status" className="text-sm text-muted-foreground">Đang tải ledger và trạng thái authoritative…</p>}

    {workspace && <Tabs defaultValue="positions" className="space-y-4">
      <TabsList className="h-auto w-full justify-start overflow-x-auto p-1" aria-label="Khu vực quản lý kho">
        <TabsTrigger className="min-h-target" value="positions">Tồn kho</TabsTrigger>
        <TabsTrigger className="min-h-target" value="materials">Vật tư</TabsTrigger>
        <TabsTrigger className="min-h-target" value="receiving">Nhận hàng</TabsTrigger>
        <TabsTrigger className="min-h-target" value="recipes">Recipe</TabsTrigger>
        <TabsTrigger className="min-h-target" value="stocktake">Kiểm kê</TabsTrigger>
        <TabsTrigger className="min-h-target" value="waste">Waste</TabsTrigger>
        <TabsTrigger className="min-h-target" value="cost">Giá vốn</TabsTrigger>
      </TabsList>

      <TabsContent value="positions" className="space-y-4">
        <section className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4" aria-label="Tóm tắt tồn kho">
          {workspace.positions.length === 0 ? <EmptyCard text="Chưa có material. Tạo material trước khi ghi nhận kho." /> : workspace.positions.map((position) => <Card key={position.id}>
            <CardHeader className="pb-3"><div className="flex items-start justify-between gap-3"><div><CardTitle>{position.materialName}</CardTitle><CardDescription>{position.materialCode}</CardDescription></div><Badge variant={position.state === "not_initialized" || position.state === "unvalued" ? "secondary" : "default"}>{stateText[position.state]}</Badge></div></CardHeader>
            <CardContent><p className="font-mono text-2xl font-semibold tabular-nums">{position.state === "not_initialized" ? "—" : position.quantity} <span className="text-sm font-normal text-muted-foreground">{position.baseUnit}</span></p><p className="mt-2 text-xs text-muted-foreground">Bình quân: {position.averageUnitCostVnd === null ? "Thiếu bằng chứng giá" : `${position.averageUnitCostVnd} VND/${position.baseUnit}`}</p></CardContent>
          </Card>)}
        </section>
        <DataCard title="Stock movement gần nhất" description="Ledger append-only; correction là sự kiện mới.">
          <Table><TableHeader><TableRow><TableHead>Thời điểm</TableHead><TableHead>Loại</TableHead><TableHead>Material</TableHead><TableHead className="text-right">Thay đổi</TableHead><TableHead className="text-right">Số dư</TableHead><TableHead>Định giá</TableHead></TableRow></TableHeader><TableBody>
            {workspace.movements.map((movement) => <TableRow key={movement.id}><TableCell>{new Date(movement.effectiveAt).toLocaleString("vi-VN")}</TableCell><TableCell>{movement.movementType}</TableCell><TableCell className="font-mono text-xs">{movement.materialId.slice(0, 8)}</TableCell><TableCell className="text-right font-mono">{movement.quantityDelta} {movement.baseUnit}</TableCell><TableCell className="text-right font-mono">{movement.balanceAfter}</TableCell><TableCell>{movement.valuationStatus === "valued" ? `${movement.totalCostVnd} VND` : "Chưa định giá"}</TableCell></TableRow>)}
          </TableBody></Table>
          {workspace.movements.length === 0 && <EmptyLine text="Chưa có movement. Tồn kho vẫn chưa được suy diễn." />}
          {workspace.movementPage.nextCursor && <Button variant="outline" className="mt-3 min-h-target w-full" onClick={() => void loadOlderMovements()}>Tải movement cũ hơn</Button>}
        </DataCard>
      </TabsContent>

      <TabsContent value="materials" className="grid gap-5 xl:grid-cols-[minmax(0,1fr)_28rem]">
        <DataCard title="Material master" description="Danh tính theo Branch, đơn vị cơ sở chính xác và provenance.">
          <Table><TableHeader><TableRow><TableHead>Mã</TableHead><TableHead>Tên</TableHead><TableHead>Loại</TableHead><TableHead>Đơn vị</TableHead><TableHead>Provenance</TableHead></TableRow></TableHeader><TableBody>{workspace.materials.map((material) => <TableRow key={material.id}><TableCell className="font-mono">{material.code}</TableCell><TableCell>{material.name}</TableCell><TableCell>{material.materialKind}</TableCell><TableCell>{material.purchaseUnit} × {material.purchaseToBaseFactor} → {material.baseUnit}</TableCell><TableCell>{material.provenanceClassification}</TableCell></TableRow>)}</TableBody></Table>
          {workspace.materials.length === 0 && <EmptyLine text="Chưa có material được xác minh." />}
        </DataCard>
        <FormCard title="Tạo material" description="Không nhập số lượng tồn hoặc giá ước đoán tại đây." onSubmit={(form) => {
          if (!branchId) return
          const input = { code: formValue(form, "code"), name: formValue(form, "name"), material_kind: formValue(form, "kind"), category: formValue(form, "category"), base_unit: formValue(form, "baseUnit"), purchase_unit: formValue(form, "purchaseUnit"), purchase_to_base_factor: formValue(form, "factor"), provenance_classification: formValue(form, "provenance"), provenance_reference: formValue(form, "reference") }
          void command("material:create", requestFingerprint(form), "Material đã được tạo; số dư vẫn ở trạng thái chưa khởi tạo.", (key) => createMaterial(branchId, input, { idempotencyKey: key }))
        }} busy={busySlot !== null || !commandReady}>
          <Field name="code" label="Mã material" placeholder="COFFEE_BEAN" />
          <Field name="name" label="Tên hiển thị" placeholder="Tên thực tế" />
          <Field name="category" label="Nhóm" placeholder="ingredient" />
          <SelectField name="kind" label="Loại" items={[["ingredient", "Nguyên liệu"], ["buy_finished", "BUY thành phẩm"], ["packaging", "Bao bì"]]} />
          <SelectField name="baseUnit" label="Đơn vị cơ sở" items={[["g", "g"], ["ml", "ml"], ["each", "each"]]} />
          <Field name="purchaseUnit" label="Đơn vị mua" placeholder="kg / pack / each" />
          <Field name="factor" label="Hệ số sang đơn vị cơ sở" inputMode="decimal" placeholder="1000" />
          <SelectField name="provenance" label="Phân loại bằng chứng" items={[["owner_verified", "Owner xác minh"], ["operator_verified", "Operator xác minh"], ["supplier_document", "Chứng từ supplier"], ["pending_verification", "Chờ xác minh"]]} />
          <Field name="reference" label="Tham chiếu bằng chứng" placeholder="Số/chứng từ hoặc quyết định" />
        </FormCard>
      </TabsContent>

      <TabsContent value="receiving" className="grid gap-5 xl:grid-cols-2">
        <FormCard title="Supplier" description="Danh mục nhẹ; không phải Purchase Order hay Accounts Payable." onSubmit={(form) => {
          if (!branchId) return
          const input = { code: formValue(form, "code"), name: formValue(form, "name"), provenance_classification: formValue(form, "provenance"), document_reference: formValue(form, "reference") || undefined }
          void command("supplier:create", requestFingerprint(form), "Supplier đã được ghi nhận.", (key) => createSupplier(branchId, input, { idempotencyKey: key }))
        }} busy={busySlot !== null || !commandReady}>
          <Field name="code" label="Mã supplier" placeholder="SUPPLIER_01" /><Field name="name" label="Tên supplier" />
          <SelectField name="provenance" label="Provenance" items={[["owner_verified", "Owner xác minh"], ["operator_verified", "Operator xác minh"], ["supplier_document", "Chứng từ supplier"], ["pending_verification", "Chờ xác minh"]]} />
          <Field name="reference" label="Tham chiếu tài liệu (tùy chọn)" required={false} />
        </FormCard>
        <FormCard title="Nhận hàng thực tế" description="Accepted quantity tạo movement; missing cost không được thay bằng 0." onSubmit={(form) => {
          if (!branchId) return
          const cost = formValue(form, "totalCost")
          const evidence = formValue(form, "costEvidence")
          const input = { supplier_id: formValue(form, "supplier"), supplier_document_reference: formValue(form, "document") || undefined, lines: [{ material_id: formValue(form, "material"), received_quantity: formValue(form, "received"), accepted_quantity: formValue(form, "accepted"), rejected_quantity: formValue(form, "rejected") || "0", purchase_unit: formValue(form, "unit"), actual_total_cost_vnd: cost || undefined, cost_evidence_classification: cost ? "verified_actual" : "missing", cost_evidence_reference: cost ? evidence : undefined }] }
          void command("receipt:create", requestFingerprint(form), "Goods Receipt đã post đúng một lần vào ledger.", (key) => receiveGoods(branchId, input, { idempotencyKey: key }))
        }} busy={busySlot !== null || !commandReady || workspace.materials.length === 0 || workspace.suppliers.length === 0}>
          <SelectField name="supplier" label="Supplier" items={workspace.suppliers.map((supplier) => [supplier.id, `${supplier.code} · ${supplier.name}`])} />
          <SelectField name="material" label="Material" items={workspace.materials.map((material) => [material.id, `${material.code} · ${material.name}`])} />
          <Field name="received" label="Số lượng nhận" inputMode="decimal" /><Field name="accepted" label="Số lượng accepted" inputMode="decimal" /><Field name="rejected" label="Số lượng rejected" inputMode="decimal" placeholder="0" required={false} /><Field name="unit" label="Đơn vị mua" placeholder="Đúng với material master" />
          <Field name="totalCost" label="Tổng giá mua thực tế (VND, có thể bỏ trống)" inputMode="decimal" required={false} /><Field name="costEvidence" label="Bằng chứng giá (bắt buộc khi có giá)" required={false} /><Field name="document" label="Chứng từ nhận hàng" required={false} />
        </FormCard>
        <DataCard title="Lịch sử receipt" description="Bằng chứng và movement không được sửa/xóa."><Table><TableHeader><TableRow><TableHead>Thời điểm</TableHead><TableHead>Supplier</TableHead><TableHead>Lines</TableHead></TableRow></TableHeader><TableBody>{workspace.receipts.map((receipt) => <TableRow key={receipt.id}><TableCell>{new Date(receipt.receivedAt).toLocaleString("vi-VN")}</TableCell><TableCell className="font-mono text-xs">{receipt.supplierId.slice(0, 8)}</TableCell><TableCell>{receipt.lines.length}</TableCell></TableRow>)}</TableBody></Table>{workspace.receipts.length === 0 && <EmptyLine text="Chưa có receipt thực tế." />}</DataCard>
      </TabsContent>

      <TabsContent value="recipes" className="grid gap-5 xl:grid-cols-[minmax(0,1fr)_30rem]">
        <DataCard title="Recipe versions" description="Draft → Submitted → Approved → Effective; candidate BOM không tự động được duyệt.">
          <div className="space-y-3">{workspace.recipes.map((recipe) => <RecipeCard key={recipe.id} recipe={recipe} disabled={busySlot !== null || !commandReady} run={(transition, input) => {
            if (!branchId) return
            const path = transition === "submit" ? "submissions" : transition === "approve" ? "approvals" : "activations"
            void command(`recipe:${recipe.id}:${transition}`, `${recipe.id}:${recipe.version}:${transition}:${JSON.stringify(input)}`, `Recipe v${recipe.versionNumber} đã chuyển sang ${transition}.`, (key) => transitionRecipe(branchId, recipe, path, input, { idempotencyKey: key }))
          }} />)}{workspace.recipes.length === 0 && <EmptyLine text="Chưa có Recipe. Không có tiêu hao tự động." />}</div>
        </DataCard>
        <FormCard title="Author Recipe draft" description="Chỉ nhập công thức thực tế có bằng chứng; dữ liệu ở đây chưa được approved." onSubmit={(form) => {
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
          void command("recipe:create", `${requestFingerprint(form)}:${JSON.stringify(recipeComponents)}`, "Recipe Draft đã được lưu; chưa có hiệu lực.", (key) => createRecipe(branchId, input, { idempotencyKey: key }))
        }} busy={busySlot !== null || !commandReady || workspace.materials.length === 0}>
          <Field name="variantId" label="Catalog Variant UUID" /><Field name="yieldQuantity" label="Batch yield quantity" inputMode="decimal" /><SelectField name="yieldUnit" label="Yield unit" items={[["g", "g"], ["ml", "ml"], ["each", "each"]]} /><Field name="servingsYield" label="Số serving trong batch" inputMode="decimal" /><Field name="reference" label="Bằng chứng công thức" />
          <fieldset className="space-y-3"><legend className="font-medium">Thành phần</legend>{recipeComponents.map((component, index) => <div key={index} className="grid grid-cols-[1fr_6rem_6rem_auto] gap-2"><select id={`inventory-recipe-material-${index}`} name={`recipe-material-${index}`} required aria-label={`Material ${index + 1}`} className="min-h-target rounded-md border bg-background px-3 text-sm" value={component.materialId} onChange={(event) => setRecipeComponents((current) => current.map((item, itemIndex) => itemIndex === index ? { ...item, materialId: event.target.value } : item))}><option value="">Chọn material</option>{workspace.materials.map((material) => <option key={material.id} value={material.id}>{material.code}</option>)}</select><Input id={`inventory-recipe-quantity-${index}`} name={`recipe-quantity-${index}`} aria-label={`Quantity ${index + 1}`} inputMode="decimal" required value={component.quantity} onChange={(event) => setRecipeComponents((current) => current.map((item, itemIndex) => itemIndex === index ? { ...item, quantity: event.target.value } : item))} /><select aria-label={`Unit ${index + 1}`} className="min-h-target rounded-md border bg-background px-2 text-sm" value={component.unit} onChange={(event) => setRecipeComponents((current) => current.map((item, itemIndex) => itemIndex === index ? { ...item, unit: event.target.value } : item))}><option>g</option><option>kg</option><option>ml</option><option>l</option><option>each</option></select><Button type="button" size="icon" variant="ghost" aria-label={`Xóa thành phần ${index + 1}`} disabled={recipeComponents.length === 1} onClick={() => setRecipeComponents((current) => current.filter((_, itemIndex) => itemIndex !== index))}><Trash2 /></Button></div>)}<Button type="button" variant="outline" className="min-h-target" onClick={() => setRecipeComponents((current) => [...current, { materialId: "", quantity: "", unit: "g" }])}><Plus />Thêm thành phần</Button></fieldset>
        </FormCard>
      </TabsContent>

      <TabsContent value="stocktake" className="grid gap-5 xl:grid-cols-2">
        <FormCard title="Ghi nhận physical count" description="Count được giữ nguyên; posting correction cần quyền phê duyệt inventory." onSubmit={(form) => {
          if (!branchId) return
          const input = { lines: [{ material_id: formValue(form, "material"), physical_quantity: formValue(form, "physical"), verified_unit_cost_vnd: formValue(form, "unitCost") || undefined }] }
          void command("stocktake:create", requestFingerprint(form), "Physical count đã được lưu, đang chờ duyệt posting.", (key) => createStocktake(branchId, input, { idempotencyKey: key }))
        }} busy={busySlot !== null || !commandReady || workspace.materials.length === 0}>
          <SelectField name="material" label="Material" items={workspace.materials.map((material) => [material.id, `${material.code} · ${material.name}`])} /><Field name="physical" label="Physical quantity (base unit)" inputMode="decimal" /><Field name="unitCost" label="Verified unit cost VND (tùy chọn)" inputMode="decimal" required={false} />
        </FormCard>
        <DataCard title="Count sessions" description="Variance là chênh lệch đối chiếu, chưa tác động ledger đến khi post."><div className="space-y-3">{workspace.stocktakes.map((stocktake) => <StocktakeCard key={stocktake.id} stocktake={stocktake} disabled={busySlot !== null || !commandReady} onPost={(reason) => {
          if (!branchId) return
          void command(`stocktake:${stocktake.id}:post`, `${stocktake.id}:${stocktake.version}:${reason}`, "Stocktake correction đã post vào ledger.", (key) => postStocktake(branchId, stocktake, reason, { idempotencyKey: key }))
        }} />)}{workspace.stocktakes.length === 0 && <EmptyLine text="Chưa có count session." />}</div></DataCard>
      </TabsContent>

      <TabsContent value="waste" className="grid gap-5 xl:grid-cols-2">
        <FormCard title="Ghi nhận waste/spoilage" description="Waste là sự kiện attributable, không phải xóa tồn kho không giải thích." onSubmit={(form) => {
          if (!branchId) return
          const input = { material_id: formValue(form, "material"), quantity: formValue(form, "quantity"), unit: formValue(form, "unit"), reason_code: formValue(form, "reason"), explanation: formValue(form, "explanation") }
          void command("waste:create", requestFingerprint(form), "Waste đã được ghi nhận và trừ tồn đúng một lần.", (key) => recordWaste(branchId, input, { idempotencyKey: key }))
        }} busy={busySlot !== null || !commandReady || workspace.materials.length === 0}>
          <SelectField name="material" label="Material" items={workspace.materials.map((material) => [material.id, `${material.code} · ${material.name}`])} /><Field name="quantity" label="Số lượng" inputMode="decimal" /><SelectField name="unit" label="Đơn vị" items={[["g", "g"], ["kg", "kg"], ["ml", "ml"], ["l", "l"], ["each", "each"]]} /><SelectField name="reason" label="Lý do" items={[["expired_spoiled", "Hết hạn / hỏng"], ["preparation_error", "Lỗi pha chế"], ["dropped_damaged", "Rơi / hư hại"], ["remake", "Remake"], ["other", "Khác"]]} /><TextField name="explanation" label="Giải thích bắt buộc" />
        </FormCard>
        <DataCard title="Waste history" description="Cost impact chỉ có khi tồn kho đã được định giá."><Table><TableHeader><TableRow><TableHead>Thời điểm</TableHead><TableHead>Reason</TableHead><TableHead className="text-right">Số lượng</TableHead><TableHead>Giải thích</TableHead></TableRow></TableHeader><TableBody>{workspace.wasteEvents.map((event) => <TableRow key={event.id}><TableCell>{new Date(event.occurredAt).toLocaleString("vi-VN")}</TableCell><TableCell>{event.reasonCode}</TableCell><TableCell className="text-right font-mono">{event.quantity} {event.baseUnit}</TableCell><TableCell>{event.explanation}</TableCell></TableRow>)}</TableBody></Table>{workspace.wasteEvents.length === 0 && <EmptyLine text="Chưa có waste event." />}</DataCard>
      </TabsContent>

      <TabsContent value="cost" className="space-y-4">
        <Alert><Coins /><AlertTitle>Management view, không phải kế toán/statutory reporting</AlertTitle><AlertDescription>Quyền đọc được kiểm tra từ Permission Profile tại Branch. Missing input giữ nguyên là thiếu dữ liệu; không thay bằng 0.</AlertDescription></Alert>
        <Button className="min-h-target" onClick={() => void loadCosts()}><Scale />Tải báo cáo giá vốn</Button>
        <OperationFeedback error={costError} />
        {costReport && <>
          <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-4">
            <Metric title="Giá trị tồn kho" value={costReport.inventoryValueVnd} assurance={costReport.inventoryValueAssurance} />
            <Metric title="Gross sales theo cohort" value={costReport.grossSalesVnd} assurance={costReport.salesAssurance} note={costReport.salesReason} />
            <Metric title="Refund succeeded phân bổ" value={costReport.allocatedSuccessfulRefundsVnd} assurance={costReport.salesAssurance} />
            <Metric title="Net sales theo cohort" value={costReport.netSalesVnd} assurance={costReport.salesAssurance} />
            <Metric title="Chi phí tiêu hao" value={costReport.actualConsumptionCostVnd} assurance={costReport.actualConsumptionAssurance} />
            <Metric title="Chi phí waste" value={costReport.wasteCostVnd} assurance={costReport.wasteCostAssurance} />
            <Metric title="Management gross margin" value={costReport.managementMarginVnd} assurance={costReport.managementMarginAssurance} note={costReport.managementMarginReason} />
            <Metric title="Contribution sau waste" value={costReport.managementContributionAfterWasteVnd} assurance={costReport.managementContributionAssurance} />
          </div>
          <div className="grid gap-4 xl:grid-cols-2">
            <DataCard title="Product cost visibility" description="Order line snapshot lịch sử; refund cấp Order được phân bổ pro rata. Remake tăng cost nhưng không tăng sales.">
              <Table><TableHeader><TableRow><TableHead>Variant</TableHead><TableHead className="text-right">Net sales</TableHead><TableHead className="text-right">Actual cost</TableHead><TableHead className="text-right">Margin</TableHead><TableHead>Assurance</TableHead></TableRow></TableHeader><TableBody>{costReport.productCostVisibility.map((item) => <TableRow key={item.catalogVariantId}><TableCell className="font-mono text-xs">{item.catalogVariantId}</TableCell><TableCell className="text-right font-mono">{amount(item.netSalesVnd)}</TableCell><TableCell className="text-right font-mono">{amount(item.actualConsumptionCostVnd)}</TableCell><TableCell className="text-right font-mono">{amount(item.managementMarginVnd)}</TableCell><TableCell>{item.assurance}</TableCell></TableRow>)}</TableBody></Table>
              {costReport.productCostVisibility.length === 0 && <EmptyLine text="Chưa có consumption cohort để đối soát sản phẩm." />}
            </DataCard>
            <DataCard title="Cost trend" description="Chi phí tiêu hao và waste theo ngày ghi nhận; unknown cost không hiển thị thành 0.">
              <Table><TableHeader><TableRow><TableHead>Ngày</TableHead><TableHead className="text-right">Consumption</TableHead><TableHead className="text-right">Waste</TableHead></TableRow></TableHeader><TableBody>{costReport.costTrend.map((item) => <TableRow key={item.date}><TableCell>{item.date}</TableCell><TableCell className="text-right font-mono">{amount(item.actualConsumptionCostVnd)}</TableCell><TableCell className="text-right font-mono">{amount(item.wasteCostVnd)}</TableCell></TableRow>)}</TableBody></Table>
              {costReport.costTrend.length === 0 && <EmptyLine text="Chưa có cost movement trong kỳ." />}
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
  return <Card><CardHeader><CardTitle>{title}</CardTitle><CardDescription>{description}</CardDescription></CardHeader><CardContent><InventoryValidationContext.Provider value={{ clear, errors }}><form className="space-y-4" noValidate onSubmit={submit}>{Object.keys(errors).length > 0 && <FormValidationSummary errors={errors} fieldIds={fieldIds} />}{children}<Button type="submit" className="min-h-target w-full" disabled={busy}><ClipboardCheck />Ghi nhận authoritative</Button></form></InventoryValidationContext.Provider></CardContent></Card>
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
  return <Card><CardHeader><div className="flex flex-wrap items-start justify-between gap-3"><div><CardTitle className="font-mono text-base">{recipe.catalogVariantId}</CardTitle><CardDescription>v{recipe.versionNumber} · {recipe.components.length} components · {recipe.servingsYield} servings</CardDescription></div><Badge>{recipe.status}</Badge></div></CardHeader><CardContent className="flex flex-wrap items-end gap-2">{Object.keys(validation.fieldErrors).length > 0 && <div className="w-full"><FormValidationSummary errors={validation.fieldErrors} fieldIds={fieldIds} /></div>}<p className="mr-auto text-xs text-muted-foreground">Evidence: {recipe.evidenceReference}</p>{recipe.status === "draft" && <Button size="sm" className="min-h-target" disabled={disabled} onClick={() => run("submit", {})}>Submit</Button>}{recipe.status === "submitted" && <Button size="sm" className="min-h-target" disabled={disabled} onClick={() => run("approve", {})}>Approve</Button>}{recipe.status === "approved" && <><div><Label htmlFor={fieldIds.effectiveAt} className="text-xs">Có hiệu lực từ</Label><Input id={fieldIds.effectiveAt} type="datetime-local" className="min-h-target" value={effectiveAt} onChange={(event) => { setEffectiveAt(event.target.value); validation.clearFieldError("effectiveAt") }} aria-invalid={Boolean(validation.fieldErrors.effectiveAt)} aria-describedby={validation.fieldErrors.effectiveAt ? `${fieldIds.effectiveAt}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.effectiveAt}-error`} error={validation.fieldErrors.effectiveAt} /></div><Button size="sm" className="min-h-target" disabled={disabled} onClick={activate}>Activate</Button></>}</CardContent></Card>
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
  return <Card><CardHeader><div className="flex items-start justify-between gap-3"><div><CardTitle>{new Date(stocktake.countedAt).toLocaleString("vi-VN")}</CardTitle><CardDescription>{stocktake.lines.length} material · v{stocktake.version}</CardDescription></div><Badge>{stocktake.status}</Badge></div></CardHeader>{stocktake.status === "counted" && <CardContent className="flex flex-col gap-2">{Object.keys(validation.fieldErrors).length > 0 && <FormValidationSummary errors={validation.fieldErrors} fieldIds={fieldIds} />}<div className="flex flex-col gap-2 sm:flex-row"><div className="flex-1"><Input id={fieldIds.reason} aria-label="Lý do post stocktake" className="min-h-target" value={reason} onChange={(event) => { setReason(event.target.value); validation.clearFieldError("reason") }} placeholder="Lý do điều chỉnh bắt buộc" aria-invalid={Boolean(validation.fieldErrors.reason)} aria-describedby={validation.fieldErrors.reason ? `${fieldIds.reason}-error` : undefined} /><FieldErrorMessage id={`${fieldIds.reason}-error`} error={validation.fieldErrors.reason} /></div><Button className="min-h-target" disabled={disabled} onClick={post}>Post</Button></div></CardContent>}</Card>
}

function Metric({ title, value, assurance, note }: { title: string; value: string | null; assurance: string; note?: string }) {
  return <Card><CardHeader><CardDescription>{title}</CardDescription><CardTitle className="font-mono text-2xl tabular-nums">{value === null ? "Không khả dụng" : `${value} VND`}</CardTitle></CardHeader><CardContent><Badge variant={assurance === "missing_input" ? "secondary" : "default"}>{assurance}</Badge>{note && <p className="mt-2 text-xs text-muted-foreground">{note}</p>}</CardContent></Card>
}

function amount(value: string | null) {
  return value === null ? "Không khả dụng" : `${value} VND`
}

function EmptyCard({ text }: { text: string }) { return <Card className="sm:col-span-2 xl:col-span-4"><CardContent className="py-10 text-center text-muted-foreground"><Warehouse className="mx-auto mb-3 size-8" />{text}</CardContent></Card> }
function EmptyLine({ text }: { text: string }) { return <p className="py-8 text-center text-sm text-muted-foreground">{text}</p> }

export { InventoryPage }
