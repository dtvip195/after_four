import { useCallback, useEffect, useMemo, useState } from "react"
import { CircleAlert, ClipboardList, PackageCheck, Plus, RefreshCw, Search, Tags } from "lucide-react"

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
import { readOwnerBranchMenu, readOwnerCatalogAdministration } from "@/features/owner-admin/owner-catalog-api"
import { OwnerPlatformShell, useOwnerPlatformContext } from "@/features/owner-admin/components/owner-platform-shell"
import { useOwnerAuth } from "@/features/owner-admin/owner-auth-context"
import { ownerRequest } from "@/features/owner-admin/owner-api"
import { ownerErrorMessage } from "@/features/owner-admin/lib/owner-error"
import { formatVnd } from "@/features/pos/lib/format-vnd"

import type { BranchCommercialMenu, CatalogAdministrationSnapshot, LifecycleStatus } from "@/features/catalog/types/catalog"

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
      pageDescription="Quản lý danh mục món, phiên bản, giá nháp và phạm vi bán theo thương hiệu và chi nhánh đang chọn."
    >
      <OwnerCatalogContent />
    </OwnerPlatformShell>
  )
}

function OwnerCatalogContent() {
  const { session } = useOwnerAuth()
  const { brandName, selectedBranchId, selectedBranchName, contextLoading, registerRefresh } = useOwnerPlatformContext()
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
    } catch (caught: unknown) {
      setError(ownerErrorMessage(caught, "Không thể lưu thay đổi danh mục. Vui lòng kiểm tra lại dữ liệu."))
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

  const activeVariants = snapshot?.variants.filter((variant) => variant.lifecycle_status === "active") ?? []
  const readyVariants = snapshot?.variants.filter((variant) => {
    const assortment = snapshot.branch_assortment.find((item) => item.variant_id === variant.id)
    const publishedPrice = snapshot.price_versions.some((price) => price.variant_id === variant.id && price.lifecycle_status === "published")
    return variant.lifecycle_status === "active" && assortment?.included && assortment.available && publishedPrice
  }) ?? []

  return (
      <div className="space-y-5">
        <div className="flex flex-wrap justify-end gap-2">
          <Button type="button" variant="outline" onClick={() => void reload()} disabled={loading || contextLoading}>
            <RefreshCw aria-hidden="true" className={loading ? "animate-spin" : ""} /> Làm mới
          </Button>
          <Button type="button" onClick={() => setTab("configuration")} disabled={!snapshot}>
            <Plus aria-hidden="true" /> Tạo món
          </Button>
        </div>
        <section aria-label="Phạm vi danh mục" className="flex flex-col gap-3 rounded-xl border border-border/70 bg-card px-4 py-3 shadow-xs sm:flex-row sm:items-center sm:justify-between sm:px-5">
          <div className="flex min-w-0 items-center gap-3">
            <div className="flex size-10 shrink-0 items-center justify-center rounded-xl bg-primary/10 text-primary"><ClipboardList aria-hidden="true" className="size-5" /></div>
            <div className="min-w-0">
              <p className="text-xs font-medium tracking-wide text-muted-foreground uppercase">Phạm vi đang xem</p>
              <p className="truncate font-semibold">{brandName}</p>
            </div>
          </div>
          <div className="text-left text-sm sm:text-right">
            <p className="text-xs text-muted-foreground">Chi nhánh</p>
            <p className="font-medium">{selectedBranchName ?? (contextLoading ? "Đang tải…" : "Chưa chọn chi nhánh")}</p>
          </div>
        </section>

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
                  products={products}
                  query={query}
                  statusFilter={statusFilter}
                  categoryFilter={categoryFilter}
                  onQueryChange={setQuery}
                  onStatusChange={setStatusFilter}
                  onCategoryChange={setCategoryFilter}
                  onCreate={() => setTab("configuration")}
                />
              </TabsContent>
              <TabsContent value="configuration" id="catalog-configuration" className="space-y-5">
                <Alert className="border-information-foreground/20 bg-information">
                  <Tags aria-hidden="true" />
                  <AlertTitle>Quy trình tạo món</AlertTitle>
                  <AlertDescription>Tạo danh mục, món và phiên bản từ dữ liệu thật của thương hiệu. Các bản ghi mới bắt đầu ở trạng thái nháp để Chủ sở hữu kiểm tra trước khi đưa vào vận hành.</AlertDescription>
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

function CatalogOverview({ snapshot, products, query, statusFilter, categoryFilter, onQueryChange, onStatusChange, onCategoryChange, onCreate }: {
  snapshot: CatalogAdministrationSnapshot
  products: CatalogAdministrationSnapshot["products"]
  query: string
  statusFilter: LifecycleStatus | "all"
  categoryFilter: string
  onQueryChange: (value: string) => void
  onStatusChange: (value: LifecycleStatus | "all") => void
  onCategoryChange: (value: string) => void
  onCreate: () => void
}) {
  return <Card>
    <CardHeader className="gap-4 border-b border-border/70 pb-4"><div className="flex flex-col gap-1 sm:flex-row sm:items-end sm:justify-between"><div><CardTitle>Danh sách món</CardTitle><p className="mt-1 text-sm text-muted-foreground">Tìm theo mã hoặc tên món; trạng thái hiển thị theo dữ liệu Catalog của thương hiệu.</p></div><Badge variant="secondary">{products.length.toLocaleString("vi-VN")} kết quả</Badge></div>
      <div className="grid gap-3 md:grid-cols-[minmax(0,1fr)_12rem_14rem]"><div className="relative"><Search aria-hidden="true" className="pointer-events-none absolute top-1/2 left-3 size-4 -translate-y-1/2 text-muted-foreground" /><Label htmlFor="owner-catalog-search" className="sr-only">Tìm món theo mã hoặc tên</Label><Input id="owner-catalog-search" value={query} onChange={(event) => onQueryChange(event.target.value)} placeholder="Theo mã hoặc tên món" className="pl-9" /></div><FilterSelect label="Trạng thái" value={statusFilter} onChange={(value) => onStatusChange(value as LifecycleStatus | "all")} options={lifecycleFilters} /><FilterSelect label="Danh mục" value={categoryFilter} onChange={onCategoryChange} options={[{ value: "all", label: "Tất cả danh mục" }, ...snapshot.categories.map((category) => ({ value: category.id, label: category.name }))]} /></div>
    </CardHeader>
    <CardContent className="p-0">
      {products.length === 0 ? <div className="px-6 py-12 text-center"><p className="font-medium">Không có món phù hợp</p><p className="mt-1 text-sm text-muted-foreground">Thử xóa bộ lọc hoặc tạo món mới trong phần cấu hình.</p><Button type="button" variant="outline" className="mt-4" onClick={onCreate}><Plus aria-hidden="true" /> Tạo món</Button></div> : <>
        <div className="hidden lg:block"><Table><TableHeader><TableRow><TableHead>Mã món</TableHead><TableHead>Tên món</TableHead><TableHead>Danh mục</TableHead><TableHead>Phiên bản</TableHead><TableHead>Trạng thái</TableHead><TableHead className="text-right">Giá đang công bố</TableHead></TableRow></TableHeader><TableBody>{products.map((product) => <CatalogProductRow key={product.id} product={product} snapshot={snapshot} />)}</TableBody></Table></div>
        <div className="grid gap-3 p-4 lg:hidden">{products.map((product) => <CatalogProductCard key={product.id} product={product} snapshot={snapshot} />)}</div>
      </>}
    </CardContent>
  </Card>
}

function CatalogProductRow({ product, snapshot }: { product: CatalogAdministrationSnapshot["products"][number]; snapshot: CatalogAdministrationSnapshot }) {
  const variants = snapshot.variants.filter((variant) => variant.product_id === product.id)
  const publishedPrices = snapshot.price_versions.filter((price) => variants.some((variant) => variant.id === price.variant_id) && price.lifecycle_status === "published")
  return <TableRow><TableCell className="font-mono text-xs text-muted-foreground">{product.code}</TableCell><TableCell className="font-medium">{product.name}</TableCell><TableCell>{snapshot.categories.find((category) => category.id === product.category_id)?.name ?? "Chưa phân loại"}</TableCell><TableCell>{variants.length.toLocaleString("vi-VN")}</TableCell><TableCell><LifecycleBadge status={product.lifecycle_status} /></TableCell><TableCell className="text-right font-medium">{publishedPrices[0] ? formatVnd(publishedPrices[0].amount_minor) : <span className="text-muted-foreground">Chưa công bố</span>}</TableCell></TableRow>
}

function CatalogProductCard({ product, snapshot }: { product: CatalogAdministrationSnapshot["products"][number]; snapshot: CatalogAdministrationSnapshot }) {
  const variants = snapshot.variants.filter((variant) => variant.product_id === product.id)
  const publishedPrices = snapshot.price_versions.filter((price) => variants.some((variant) => variant.id === price.variant_id) && price.lifecycle_status === "published")
  return <article className="rounded-xl border border-border/70 p-4"><div className="flex items-start justify-between gap-3"><div><p className="font-semibold">{product.name}</p><p className="mt-1 font-mono text-xs text-muted-foreground">{product.code}</p></div><LifecycleBadge status={product.lifecycle_status} /></div><dl className="mt-4 grid grid-cols-2 gap-3 text-sm"><div><dt className="text-muted-foreground">Danh mục</dt><dd className="mt-0.5 font-medium">{snapshot.categories.find((category) => category.id === product.category_id)?.name ?? "Chưa phân loại"}</dd></div><div><dt className="text-muted-foreground">Phiên bản</dt><dd className="mt-0.5 font-medium">{variants.length.toLocaleString("vi-VN")}</dd></div><div className="col-span-2"><dt className="text-muted-foreground">Giá đang công bố</dt><dd className="mt-0.5 font-medium">{publishedPrices[0] ? formatVnd(publishedPrices[0].amount_minor) : "Chưa công bố"}</dd></div></dl></article>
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
