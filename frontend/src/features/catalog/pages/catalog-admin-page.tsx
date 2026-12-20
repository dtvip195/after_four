import { useCallback, useEffect, useState } from "react"
import { CircleDollarSign, FileLock2, Layers3, RefreshCw, Settings2 } from "lucide-react"
import { messages } from "@after-four/contracts"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Button } from "@/components/ui/button"
import { Card, CardContent } from "@/components/ui/card"
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs"
import { CatalogCommercialPanel } from "@/features/catalog/components/catalog-commercial-panel"
import { CatalogContextPanel } from "@/features/catalog/components/catalog-context-panel"
import { CatalogFeedback } from "@/features/catalog/components/catalog-feedback"
import { CatalogMasterDataPanel } from "@/features/catalog/components/catalog-master-data-panel"
import { CatalogModifierPanel } from "@/features/catalog/components/catalog-modifier-panel"
import { readBranchMenu, readCatalogAdministration } from "@/features/catalog/catalog-api"
import { useCatalogContexts } from "@/features/catalog/hooks/use-catalog-contexts"
import { useCatalogAdministrationMutations } from "@/features/catalog/hooks/use-catalog-administration-mutations"
import { ApiError } from "@/lib/api-client"

import type { BranchCommercialMenu, CatalogAdministrationSnapshot } from "@/features/catalog/types/catalog"

function toApiError(caught: unknown) {
  return caught instanceof ApiError
    ? caught
    : new ApiError(500, { error: { message: messages.catalog.errors.catalog_request_failed } })
}

function CatalogAdminPage() {
  const contexts = useCatalogContexts()
  const [brandId, setBrandId] = useState("")
  const [branchId, setBranchId] = useState("")
  const [snapshot, setSnapshot] = useState<CatalogAdministrationSnapshot | null>(null)
  const [menu, setMenu] = useState<BranchCommercialMenu | null>(null)
  const [loading, setLoading] = useState(false)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState<ApiError | null>(null)
  const [success, setSuccess] = useState<string | null>(null)

  const selectedBrand = contexts.directory?.brands.find((brand) => brand.id === brandId)

  useEffect(() => {
    if (!brandId && contexts.directory?.brands[0]) {
      const firstBrandId = contexts.directory.brands[0].id
      queueMicrotask(() => setBrandId(firstBrandId))
    }
  }, [brandId, contexts.directory])

  useEffect(() => {
    if (!selectedBrand) {
      queueMicrotask(() => setBranchId(""))
      return
    }
    if (!selectedBrand.branches.some((branch) => branch.id === branchId)) {
      const firstBranchId = selectedBrand.branches[0]?.id ?? ""
      queueMicrotask(() => setBranchId(firstBranchId))
    }
  }, [branchId, selectedBrand])

  const reload = useCallback(async () => {
    if (!brandId || !branchId) return
    setLoading(true)
    setError(null)
    try {
      setSnapshot(await readCatalogAdministration(brandId, branchId))
    } catch (caught: unknown) {
      setSnapshot(null)
      setError(toApiError(caught))
    } finally {
      setLoading(false)
    }
  }, [brandId, branchId])

  useEffect(() => {
    queueMicrotask(() => void reload())
  }, [reload])

  const runMutation = useCallback(
    async (action: () => Promise<unknown>, message: string) => {
      setBusy(true)
      setError(null)
      setSuccess(null)
      try {
        await action()
        setSuccess(message)
        await reload()
      } catch (caught: unknown) {
        setError(toApiError(caught))
      } finally {
        setBusy(false)
      }
    },
    [reload]
  )
  const mutations = useCatalogAdministrationMutations({ brandId, branchId, runMutation })

  const previewMenu = useCallback(async () => {
    if (!branchId) return
    setBusy(true)
    setError(null)
    try {
      setMenu(await readBranchMenu(branchId))
    } catch (caught: unknown) {
      setMenu(null)
      setError(toApiError(caught))
    } finally {
      setBusy(false)
    }
  }, [branchId])

  return (
    <div className="space-y-6">
      <header className="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
        <div>
          <p className="text-meta font-bold tracking-label text-brand-clay">DANH MỤC · THẨM QUYỀN THƯƠNG MẠI</p>
          <h1 className="mt-1 text-page font-bold tracking-heading">Thực đơn thương mại</h1>
          <p className="mt-1 max-w-3xl text-sm text-muted-foreground">
            Quản trị danh mục, phiên bản giá và danh sách hàng tại Chi nhánh bằng dữ liệu API thật.
          </p>
        </div>
        <Button type="button" variant="outline" onClick={() => void reload()} disabled={loading || !branchId}>
          <RefreshCw aria-hidden="true" className={loading ? "animate-spin" : ""} /> Làm mới
        </Button>
      </header>

      <CatalogContextPanel
        directory={contexts.directory}
        loading={contexts.loading}
        error={contexts.error}
        brandId={brandId}
        branchId={branchId}
        onBrandChange={(value) => {
          setBrandId(value)
          setSnapshot(null)
          setMenu(null)
        }}
        onBranchChange={(value) => {
          setBranchId(value)
          setSnapshot(null)
          setMenu(null)
        }}
        onRetry={() => void contexts.reload()}
      />

      <CatalogFeedback error={error} success={success} />

      {snapshot && (
        <>
          <PolicyGates />
          <CollectionBoundsNotice snapshot={snapshot} />
          <Tabs defaultValue="master" className="gap-4">
            <TabsList className="h-auto w-full justify-start overflow-x-auto p-1">
              <TabsTrigger value="master"><Layers3 aria-hidden="true" /> Dữ liệu gốc</TabsTrigger>
              <TabsTrigger value="modifiers"><Settings2 aria-hidden="true" /> Tùy chọn</TabsTrigger>
              <TabsTrigger value="commercial"><CircleDollarSign aria-hidden="true" /> Giá và Chi nhánh</TabsTrigger>
            </TabsList>
            <TabsContent value="master">
              <CatalogMasterDataPanel
                snapshot={snapshot}
                busy={busy}
                mutations={mutations}
              />
            </TabsContent>
            <TabsContent value="modifiers">
              <CatalogModifierPanel
                snapshot={snapshot}
                busy={busy}
                mutations={mutations}
              />
            </TabsContent>
            <TabsContent value="commercial">
              <CatalogCommercialPanel
                snapshot={snapshot}
                busy={busy}
                menu={menu}
                mutations={mutations}
                previewMenu={previewMenu}
              />
            </TabsContent>
          </Tabs>
        </>
      )}

      {!snapshot && !loading && !error && brandId && branchId && (
        <Card>
          <CardContent className="py-8 text-center text-muted-foreground">
            Không có dữ liệu danh mục để hiển thị.
          </CardContent>
        </Card>
      )}
    </div>
  )
}

function PolicyGates() {
  return (
    <Alert className="border-warning-foreground/20 bg-warning text-warning-foreground">
      <FileLock2 aria-hidden="true" />
      <AlertTitle>Các quyết định của Chủ sở hữu vẫn được bảo toàn</AlertTitle>
      <AlertDescription>
        Không có lệnh vòng đời sản phẩm; việc công bố giá đang bị khóa an toàn. Giá nháp không phải giá bán;
        quyền công bố giá đang chờ quyết định của Chủ sở hữu.
      </AlertDescription>
    </Alert>
  )
}

function CollectionBoundsNotice({ snapshot }: { snapshot: CatalogAdministrationSnapshot }) {
  if (snapshot.collection_bounds.truncated.length === 0) return null
  const labels: Record<string, string> = {
    categories: "danh mục",
    products: "món",
    variants: "phiên bản",
    modifier_groups: "nhóm tùy chọn",
    modifier_options: "lựa chọn",
    price_versions: "phiên bản giá",
    branch_assortment: "phạm vi bán",
  }
  return (
    <Alert>
      <AlertTitle>Danh sách đã đạt giới hạn an toàn</AlertTitle>
      <AlertDescription>
        Tải lại theo phạm vi hẹp hơn trước khi chỉnh sửa: {snapshot.collection_bounds.truncated.map((value) => labels[value] ?? "một phần dữ liệu").join(", ")}.
      </AlertDescription>
    </Alert>
  )
}

export { CatalogAdminPage }
