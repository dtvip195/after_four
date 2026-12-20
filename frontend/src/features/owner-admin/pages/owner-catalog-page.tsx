import { useCallback, useEffect, useMemo, useState } from "react"
import { ArrowLeft, ArrowRight, CircleAlert, ClipboardList, PackageCheck, Plus, RefreshCw, Search, Tags } from "lucide-react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select"
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table"
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs"
import { CatalogCommercialPanel } from "@/features/catalog/components/catalog-commercial-panel"
import { CatalogMasterDataPanel } from "@/features/catalog/components/catalog-master-data-panel"
import { CatalogModifierPanel } from "@/features/catalog/components/catalog-modifier-panel"
import { LifecycleBadge } from "@/features/catalog/components/lifecycle-badge"
import { useCatalogAdministrationMutations } from "@/features/catalog/hooks/use-catalog-administration-mutations"
import { OwnerCatalogCreateDialog } from "@/features/owner-admin/components/owner-catalog-create-dialog"
import { OwnerPlatformShell, useOwnerPlatformContext } from "@/features/owner-admin/components/owner-platform-shell"
import { readOwnerBranchMenu, readOwnerCatalogAdministration } from "@/features/owner-admin/owner-catalog-api"
import { useOwnerAuth } from "@/features/owner-admin/owner-auth-context"
import { ownerRequest } from "@/features/owner-admin/owner-api"
import { ownerErrorMessage } from "@/features/owner-admin/lib/owner-error"
import { formatVnd } from "@/features/pos/lib/format-vnd"

import type { BranchCommercialMenu, CatalogAdministrationSnapshot, CatalogProductDraftInput, LifecycleStatus, ProductRecord } from "@/features/catalog/types/catalog"

const pageSize = 20

const lifecycleFilters: Array<{ value: LifecycleStatus | "all"; label: string }> = [
  { value: "all", label: "Tất cả trạng thái" },
  { value: "active", label: "Đang hoạt động" },
  { value: "draft", label: "Bản nháp" },
  { value: "inactive", label: "Không hoạt động" },
  { value: "archived", label: "Đã lưu trữ" },
]

function OwnerCatalogPage() {
  return (
    <OwnerPlatformShell
      pageTitle="Thực đơn"
      pageDescription="Quản lý món, danh mục, phiên bản, giá nháp và phạm vi bán theo thương hiệu và chi nhánh đang chọn."
    >
      <OwnerCatalogContent />
    </OwnerPlatformShell>
  )
}

function OwnerCatalogContent() {
  const { session } = useOwnerAuth()
  const { brandName, branches, selectedBranchId, selectedBranchName, contextLoading, registerRefresh } = useOwnerPlatformContext()
  const brandId = session?.brandId ?? ""
  const branchId = selectedBranchId ?? ""
  const [snapshot, setSnapshot] = useState<CatalogAdministrationSnapshot | null>(null)
  const [menu, setMenu] = useState<BranchCommercialMenu | null>(null)
  const [loading, setLoading] = useState(false)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<string | null>(null)
  const [success, setSuccess] = useState<string | null>(null)
  const [query, setQuery] = useState("")
  const [statusFilter, setStatusFilter] = useState<LifecycleStatus | "all">("all")
  const [categoryFilter, setCategoryFilter] = useState("all")
  const [tab, setTab] = useState("overview")
  const [page, setPage] = useState(1)
  const [createDialogOpen, setCreateDialogOpen] = useState(false)
  const [editingDraft, setEditingDraft] = useState<CatalogProductDraftInput | null>(null)

  const reload = useCallback(async () => {
    if (!brandId || !branchId) return
    setLoading(true)
    setError(null)
    try {
      setSnapshot(await readOwnerCatalogAdministration(brandId, branchId))
    } catch (caught: unknown) {
      setSnapshot(null)
      setError(ownerErrorMessage(caught, "Không thể tải danh mục của thương hiệu. Vui lòng thử lại."))
    } finally {
      setLoading(false)
    }
  }, [brandId, branchId])

  useEffect(() => {
    queueMicrotask(() => { void reload() })
  }, [reload])

  useEffect(() => registerRefresh(() => { void reload() }), [registerRefresh, reload])

  const runMutation = useCallback(async (action: () => Promise<unknown>, message: string) => {
    setBusy(true)
    setError(null)
    setSuccess(null)
    try {
      await action()
      setSuccess(message)
      await reload()
      return true
    } catch (caught: unknown) {
      setError(ownerErrorMessage(caught, "Không thể lưu thay đổi danh mục. Vui lòng kiểm tra lại dữ liệu."))
      return false
    } finally {
      setBusy(false)
    }
  }, [reload])

  const mutations = useCatalogAdministrationMutations({
    brandId,
    branchId,
    runMutation,
    request: ownerRequest,
  })

  const previewMenu = useCallback(async () => {
    if (!branchId) return
    setBusy(true)
    setError(null)
    try {
      setMenu(await readOwnerBranchMenu(branchId))
    } catch (caught: unknown) {
      setMenu(null)
      setError(ownerErrorMessage(caught, "Không thể xem trước thực đơn của chi nhánh."))
    } finally {
      setBusy(false)
    }
  }, [branchId])

  const products = useMemo(() => {
    if (!snapshot) return []
    const normalizedQuery = query.trim().toLocaleLowerCase("vi-VN")
    return snapshot.products.filter((product) => {
      const categoryMatches = categoryFilter === "all" || product.category_id === categoryFilter
      const statusMatches = statusFilter === "all" || product.lifecycle_status === statusFilter
      const queryMatches = !normalizedQuery || `${product.code} ${product.name} ${product.description ?? ""}`
        .toLocaleLowerCase("vi-VN").includes(normalizedQuery)
      return categoryMatches && statusMatches && queryMatches
    })
  }, [categoryFilter, query, snapshot, statusFilter])

  const pageCount = Math.max(1, Math.ceil(products.length / pageSize))
  const currentPage = Math.min(page, pageCount)
  const visibleProducts = products.slice((currentPage - 1) * pageSize, currentPage * pageSize)
  const activeVariants = snapshot?.variants.filter((variant) => variant.lifecycle_status === "active") ?? []
  const readyVariants = snapshot?.variants.filter((variant) => {
    const assortment = snapshot.branch_assortment.find((item) => item.variant_id === variant.id)
    const publishedPrice = snapshot.price_versions.some((price) => price.variant_id === variant.id && price.lifecycle_status === "published")
    return variant.lifecycle_status === "active" && assortment?.included && assortment.available && publishedPrice
  }) ?? []

  const openCreateDialog = useCallback(() => {
    setEditingDraft(null)
    setCreateDialogOpen(true)
  }, [])

  const editProduct = useCallback((product: ProductRecord) => {
    if (!snapshot) return
    const variant = snapshot.variants.find((item) => item.product_id === product.id)
    const price = variant ? snapshot.price_versions.find((item) => item.variant_id === variant.id && item.lifecycle_status !== "cancelled") : undefined
    const assortment = variant ? snapshot.branch_assortment.find((item) => item.variant_id === variant.id) : undefined
    setEditingDraft({
      productId: product.id,
      productVersion: product.lock_version,
      categoryId: product.category_id,
      productCode: product.code,
      productName: product.name,
      description: product.description ?? "",
      variantId: variant?.id,
      variantVersion: variant?.lock_version,
      variantCode: variant?.code ?? `${product.code}-STD`,
      variantName: variant?.name ?? "Mặc định",
      amountMinor: price?.amount_minor ?? "",
      priceVersionId: price?.id,
      priceVersion: price?.lock_version,
      assortmentVersion: assortment?.lock_version,
      assortmentDirty: false,
      included: assortment?.included ?? true,
      available: assortment?.available ?? true,
      modifierGroupIds: snapshot.modifier_applications
        .filter((application) => application.product_id === product.id && application.enabled)
        .map((application) => application.modifier_group_id),
    })
    setCreateDialogOpen(true)
  }, [snapshot])

  const saveProduct = useCallback(async (input: CatalogProductDraftInput) => {
    const result = input.productId ? await mutations.updateProductDraft(input) : await mutations.createProductDraft(input)
    return result === true
  }, [mutations])

  const saveModifier = useCallback(async (input: { groupCode: string; groupName: string; optionCode: string; optionName: string }) => {
    const result = await mutations.createModifierDraft(input)
    return result === true
  }, [mutations])

  return (
    <div className="space-y-5">
      <div className="flex flex-col gap-3 rounded-xl border border-border/70 bg-card p-3 shadow-xs sm:flex-row sm:items-center sm:justify-between sm:p-4">
        <div className="flex min-w-0 items-center gap-3">
          <div className="flex size-10 shrink-0 items-center justify-center rounded-xl bg-primary/10 text-primary"><ClipboardList aria-hidden="true" className="size-5" /></div>
          <div className="min-w-0">
            <p className="text-xs font-medium tracking-wide text-muted-foreground uppercase">Phạm vi đang xem</p>
            <p className="truncate font-semibold">{brandName}</p>
            <p className="truncate text-sm text-muted-foreground">{selectedBranchName ?? (contextLoading ? "Đang tải…" : "Chưa chọn chi nhánh")}</p>
          </div>
        </div>
        <div className="flex flex-wrap gap-2">
          <Button type="button" variant="outline" onClick={() => void reload()} disabled={loading || contextLoading}>
            <RefreshCw aria-hidden="true" className={loading ? "animate-spin" : ""} /> Làm mới
          </Button>
          <Button type="button" onClick={openCreateDialog} disabled={!snapshot}>
            <Plus aria-hidden="true" /> Món mới
          </Button>
        </div>
      </div>

      {error && <Alert variant="destructive" role="alert"><CircleAlert aria-hidden="true" /><AlertTitle>Không thể hoàn tất thao tác</AlertTitle><AlertDescription>{error}</AlertDescription></Alert>}
      {success && <Alert role="status" className="border-success-foreground/20 bg-success"><AlertDescription className="text-success-foreground">{success}</AlertDescription></Alert>}

      {loading || contextLoading ? <CatalogLoadingState /> : snapshot ? (
        <>
          <CatalogSummary snapshot={snapshot} activeVariantCount={activeVariants.length} readyVariantCount={readyVariants.length} />
          <Tabs value={tab} onValueChange={setTab} className="gap-4">
            <TabsList className="h-auto w-full justify-start overflow-x-auto p-1">
              <TabsTrigger value="overview">Danh sách món</TabsTrigger>
              <TabsTrigger value="configuration">Cấu hình món</TabsTrigger>
              <TabsTrigger value="commercial">Giá và phạm vi bán</TabsTrigger>
            </TabsList>
            <TabsContent value="overview">
              <CatalogOverview
                snapshot={snapshot}
                products={visibleProducts}
                totalProducts={products.length}
                page={currentPage}
                pageCount={pageCount}
                query={query}
                statusFilter={statusFilter}
                categoryFilter={categoryFilter}
                onQueryChange={(value) => { setQuery(value); setPage(1) }}
                onStatusChange={(value) => { setStatusFilter(value); setPage(1) }}
                onCategoryChange={(value) => { setCategoryFilter(value); setPage(1) }}
                onPageChange={setPage}
                onCreate={openCreateDialog}
                onEdit={editProduct}
              />
            </TabsContent>
            <TabsContent value="configuration" id="catalog-configuration" className="space-y-5 scroll-mt-28">
              <Alert className="border-information-foreground/20 bg-information">
                <Tags aria-hidden="true" />
                <AlertTitle>Quy trình tạo món</AlertTitle>
                <AlertDescription>Tạo danh mục, món, phiên bản và tùy chọn từ dữ liệu thật của thương hiệu. Bản ghi mới bắt đầu ở trạng thái nháp; giá và phạm vi bán được kiểm tra riêng theo chính sách.</AlertDescription>
              </Alert>
              <CatalogMasterDataPanel snapshot={snapshot} busy={busy} mutations={mutations} />
              <CatalogModifierPanel snapshot={snapshot} busy={busy} mutations={mutations} />
            </TabsContent>
            <TabsContent value="commercial">
              <CatalogCommercialPanel snapshot={snapshot} busy={busy} menu={menu} mutations={mutations} previewMenu={previewMenu} />
            </TabsContent>
          </Tabs>
        </>
      ) : (
        <Card><CardContent className="py-12 text-center text-muted-foreground">Chưa có dữ liệu danh mục trong phạm vi này.</CardContent></Card>
      )}

      {snapshot && createDialogOpen && <OwnerCatalogCreateDialog
        open={createDialogOpen}
        onOpenChange={(open) => { setCreateDialogOpen(open); if (!open) setEditingDraft(null) }}
        snapshot={snapshot}
        branches={branches}
        selectedBranchId={branchId || null}
        selectedBranchName={selectedBranchName}
        initialDraft={editingDraft}
        busy={busy}
        error={error}
        onSaveProduct={saveProduct}
        onSaveModifier={saveModifier}
      />}
    </div>
  )
}

function CatalogSummary({ snapshot, activeVariantCount, readyVariantCount }: { snapshot: CatalogAdministrationSnapshot; activeVariantCount: number; readyVariantCount: number }) {
  const cards = [
    { label: "Danh mục", value: snapshot.categories.length, icon: Tags },
    { label: "Món", value: snapshot.products.length, icon: ClipboardList },
    { label: "Phiên bản hoạt động", value: activeVariantCount, icon: PackageCheck },
    { label: "Đủ điều kiện bán", value: readyVariantCount, icon: PackageCheck },
  ]
  return <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">{cards.map(({ label, value, icon: Icon }) => <Card key={label} size="sm"><CardContent className="flex items-center justify-between gap-3"><div><p className="text-sm text-muted-foreground">{label}</p><p className="mt-1 text-2xl font-semibold tracking-tight">{value.toLocaleString("vi-VN")}</p></div><div className="flex size-10 items-center justify-center rounded-xl bg-muted text-muted-foreground"><Icon aria-hidden="true" className="size-5" /></div></CardContent></Card>)}</div>
}

function CatalogOverview({ snapshot, products, totalProducts, page, pageCount, query, statusFilter, categoryFilter, onQueryChange, onStatusChange, onCategoryChange, onPageChange, onCreate, onEdit }: {
  snapshot: CatalogAdministrationSnapshot
  products: CatalogAdministrationSnapshot["products"]
  totalProducts: number
  page: number
  pageCount: number
  query: string
  statusFilter: LifecycleStatus | "all"
  categoryFilter: string
  onQueryChange: (value: string) => void
  onStatusChange: (value: LifecycleStatus | "all") => void
  onCategoryChange: (value: string) => void
  onPageChange: (value: number) => void
  onCreate: () => void
  onEdit: (product: CatalogAdministrationSnapshot["products"][number]) => void
}) {
  return <Card>
    <CardHeader className="gap-4 border-b border-border/70 pb-4">
      <div className="flex flex-col gap-1 sm:flex-row sm:items-end sm:justify-between">
        <div><CardTitle>Danh sách món</CardTitle><p className="mt-1 text-sm text-muted-foreground">Tìm theo mã hoặc tên món; lọc theo danh mục và trạng thái bán trong phạm vi Chi nhánh đang xem.</p></div>
        <Badge variant="secondary">{totalProducts.toLocaleString("vi-VN")} kết quả</Badge>
      </div>
      <div className="grid items-end gap-3 md:grid-cols-[minmax(0,1fr)_13rem_13rem]">
        <div className="relative"><Search aria-hidden="true" className="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-muted-foreground" /><Label htmlFor="owner-catalog-search" className="sr-only">Tìm món theo mã hoặc tên</Label><Input id="owner-catalog-search" value={query} onChange={(event) => onQueryChange(event.target.value)} placeholder="Theo mã hoặc tên món" className="pl-9" /></div>
        <FilterSelect label="Trạng thái bán" value={statusFilter} onChange={(value) => onStatusChange(value as LifecycleStatus | "all")} options={lifecycleFilters} />
        <FilterSelect label="Danh mục" value={categoryFilter} onChange={onCategoryChange} options={[{ value: "all", label: "Tất cả danh mục" }, ...snapshot.categories.map((category) => ({ value: category.id, label: category.name }))]} />
      </div>
    </CardHeader>
    <CardContent className="p-0">
      {products.length === 0 ? <div className="px-6 py-12 text-center"><p className="font-medium">Không có món phù hợp</p><p className="mt-1 text-sm text-muted-foreground">Thử xóa bộ lọc hoặc tạo món mới trong phần cấu hình.</p><Button type="button" variant="outline" className="mt-4" onClick={onCreate}><Plus aria-hidden="true" /> Món mới</Button></div> : <>
        <div className="hidden lg:block"><Table><TableHeader><TableRow><TableHead>Mã món</TableHead><TableHead>Tên món</TableHead><TableHead>Danh mục</TableHead><TableHead>Phiên bản</TableHead><TableHead>Trạng thái bán</TableHead><TableHead className="text-right">Giá đang công bố</TableHead><TableHead className="text-right">Thao tác</TableHead></TableRow></TableHeader><TableBody>{products.map((product) => <CatalogProductRow key={product.id} product={product} snapshot={snapshot} onEdit={() => onEdit(product)} />)}</TableBody></Table></div>
        <div className="grid gap-3 p-4 lg:hidden">{products.map((product) => <CatalogProductCard key={product.id} product={product} snapshot={snapshot} onEdit={() => onEdit(product)} />)}</div>
        <div className="flex flex-col gap-3 border-t border-border/70 px-4 py-3 text-sm sm:flex-row sm:items-center sm:justify-between">
          <p className="text-muted-foreground">Trang {page} / {pageCount}</p>
          <div className="flex gap-2"><Button type="button" variant="outline" size="sm" onClick={() => onPageChange(Math.max(1, page - 1))} disabled={page <= 1}><ArrowLeft aria-hidden="true" /> Trước</Button><Button type="button" variant="outline" size="sm" onClick={() => onPageChange(Math.min(pageCount, page + 1))} disabled={page >= pageCount}>Sau <ArrowRight aria-hidden="true" /></Button></div>
        </div>
      </>}
    </CardContent>
  </Card>
}

function CatalogProductRow({ product, snapshot, onEdit }: { product: CatalogAdministrationSnapshot["products"][number]; snapshot: CatalogAdministrationSnapshot; onEdit: () => void }) {
  const variants = snapshot.variants.filter((variant) => variant.product_id === product.id)
  const publishedPrices = snapshot.price_versions.filter((price) => variants.some((variant) => variant.id === price.variant_id) && price.lifecycle_status === "published")
  return <TableRow><TableCell className="font-mono text-xs text-muted-foreground">{product.code}</TableCell><TableCell className="font-medium">{product.name}</TableCell><TableCell>{snapshot.categories.find((category) => category.id === product.category_id)?.name ?? "Chưa phân loại"}</TableCell><TableCell>{variants.length.toLocaleString("vi-VN")}</TableCell><TableCell><LifecycleBadge status={product.lifecycle_status} /></TableCell><TableCell className="text-right font-medium">{publishedPrices[0] ? formatVnd(publishedPrices[0].amount_minor) : <span className="text-muted-foreground">Chưa công bố</span>}</TableCell><TableCell className="text-right"><Button type="button" variant="outline" size="sm" onClick={onEdit}>Sửa</Button></TableCell></TableRow>
}

function CatalogProductCard({ product, snapshot, onEdit }: { product: CatalogAdministrationSnapshot["products"][number]; snapshot: CatalogAdministrationSnapshot; onEdit: () => void }) {
  const variants = snapshot.variants.filter((variant) => variant.product_id === product.id)
  const publishedPrices = snapshot.price_versions.filter((price) => variants.some((variant) => variant.id === price.variant_id) && price.lifecycle_status === "published")
  return <article className="rounded-xl border border-border/70 p-4"><div className="flex items-start justify-between gap-3"><div><p className="font-semibold">{product.name}</p><p className="mt-1 font-mono text-xs text-muted-foreground">{product.code}</p></div><LifecycleBadge status={product.lifecycle_status} /></div><dl className="mt-4 grid grid-cols-2 gap-3 text-sm"><div><dt className="text-muted-foreground">Danh mục</dt><dd className="mt-0.5 font-medium">{snapshot.categories.find((category) => category.id === product.category_id)?.name ?? "Chưa phân loại"}</dd></div><div><dt className="text-muted-foreground">Phiên bản</dt><dd className="mt-0.5 font-medium">{variants.length.toLocaleString("vi-VN")}</dd></div><div className="col-span-2"><dt className="text-muted-foreground">Giá đang công bố</dt><dd className="mt-0.5 font-medium">{publishedPrices[0] ? formatVnd(publishedPrices[0].amount_minor) : "Chưa công bố"}</dd></div></dl><Button type="button" variant="outline" className="mt-4 w-full" onClick={onEdit}>Sửa món</Button></article>
}

function FilterSelect({ label, value, onChange, options }: { label: string; value: string; onChange: (value: string) => void; options: Array<{ value: string; label: string }> }) {
  const id = `owner-catalog-${label}`
  return <div className="space-y-1.5"><Label htmlFor={id}>{label}</Label><Select value={value} onValueChange={onChange}><SelectTrigger id={id} className="w-full"><SelectValue /></SelectTrigger><SelectContent>{options.map((option) => <SelectItem key={option.value} value={option.value}>{option.label}</SelectItem>)}</SelectContent></Select></div>
}

function CatalogLoadingState() {
  return <div className="space-y-5" aria-label="Đang tải danh mục" aria-busy="true"><div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-4">{Array.from({ length: 4 }, (_, index) => <Card key={index} size="sm"><CardContent className="space-y-3"><LoadingBar className="h-4 w-24" /><LoadingBar className="h-8 w-14" /></CardContent></Card>)}</div><Card><CardContent className="space-y-4 p-6"><LoadingBar className="h-8 w-48" /><LoadingBar className="h-10 w-full" /><LoadingBar className="h-14 w-full" /><LoadingBar className="h-14 w-full" /></CardContent></Card></div>
}

function LoadingBar({ className }: { className: string }) {
  return <div className={`animate-pulse rounded-md bg-muted ${className}`} aria-hidden="true" />
}

export { OwnerCatalogPage }
