import { useEffect, useMemo, useState } from "react"
import { CheckCircle2, Coffee, RefreshCw, Search, ShieldX } from "lucide-react"

import { Alert, AlertDescription, AlertTitle } from "@/components/ui/alert"
import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card"
import { Checkbox } from "@/components/ui/checkbox"
import { Input } from "@/components/ui/input"
import { Label } from "@/components/ui/label"
import { CatalogContextPanel } from "@/features/catalog/components/catalog-context-panel"
import { quoteVariant, readBranchMenu } from "@/features/catalog/catalog-api"
import { usePosCatalogContexts } from "@/features/catalog/hooks/use-pos-catalog-contexts"
import { formatVnd } from "@/features/pos/lib/format-vnd"
import { ApiError } from "@/lib/api-client"

import type { BranchCommercialMenu, CommercialMenuItem } from "@/features/catalog/types/catalog"

function PosPage() {
  const contexts = usePosCatalogContexts()
  const [brandId, setBrandId] = useState("")
  const [branchId, setBranchId] = useState("")
  const [menu, setMenu] = useState<BranchCommercialMenu | null>(null)
  const [selected, setSelected] = useState<CommercialMenuItem | null>(null)
  const [selections, setSelections] = useState<Record<string, string[]>>({})
  const [query, setQuery] = useState("")
  const [loading, setLoading] = useState(false)
  const [error, setError] = useState<ApiError | null>(null)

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

  useEffect(() => {
    if (!branchId) return
    queueMicrotask(() => {
      setLoading(true)
      setError(null)
      setSelected(null)
    })
    void readBranchMenu(branchId)
      .then(setMenu)
      .catch((caught: unknown) => {
        setMenu(null)
        setError(
          caught instanceof ApiError
            ? caught
            : new ApiError(500, { error: { message: "Không thể tải Branch menu." } })
        )
      })
      .finally(() => setLoading(false))
  }, [branchId])

  const items = useMemo(() => {
    const normalized = query.trim().toLocaleLowerCase("vi")
    if (!normalized) return menu?.items ?? []
    return (menu?.items ?? []).filter((item) =>
      `${item.product.name} ${item.variant_name} ${item.category.name}`
        .toLocaleLowerCase("vi")
        .includes(normalized)
    )
  }, [menu, query])

  return (
    <div className="space-y-6">
      <header>
        <p className="text-meta font-bold tracking-label text-brand-clay">POS · AUTHORITATIVE CATALOG</p>
        <h1 className="mt-1 text-page font-bold tracking-heading">POS Catalog</h1>
        <p className="mt-1 text-sm text-muted-foreground">
          Chỉ xem Catalog, sellability và giá published; POS 2C không có cart, Order hay Payment.
        </p>
      </header>

      <CatalogContextPanel
        directory={contexts.directory}
        loading={contexts.loading}
        error={contexts.error}
        brandId={brandId}
        branchId={branchId}
        onBrandChange={(value) => {
          setBrandId(value)
          setMenu(null)
        }}
        onBranchChange={(value) => {
          setBranchId(value)
          setMenu(null)
        }}
        onRetry={() => void contexts.reload()}
      />

      {error && (
        <Alert variant={error.status === 403 ? "default" : "destructive"}>
          <ShieldX aria-hidden="true" />
          <AlertTitle>{error.status === 403 ? "Cần MFA cho POS Catalog" : "Không tải được menu"}</AlertTitle>
          <AlertDescription>{error.message}</AlertDescription>
        </Alert>
      )}

      {menu && (
        <div className="grid gap-5 xl:grid-cols-[minmax(0,1fr)_24rem]">
          <section className="space-y-4" aria-label="Catalog sản phẩm">
            <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
              <div className="relative w-full max-w-md">
                <Search aria-hidden="true" className="absolute top-1/2 left-3 size-4 -translate-y-1/2 text-muted-foreground" />
                <Label htmlFor="catalog-search" className="sr-only">Tìm trong Catalog</Label>
                <Input
                  id="catalog-search"
                  className="pl-9"
                  value={query}
                  onChange={(event) => setQuery(event.target.value)}
                  placeholder="Tìm Product, Variant hoặc Category"
                />
              </div>
              <Badge variant="secondary">{items.length} Variant</Badge>
            </div>
            {items.length === 0 ? (
              <Card>
                <CardContent className="py-10 text-center text-muted-foreground">
                  Không có Variant phù hợp trong Branch menu.
                </CardContent>
              </Card>
            ) : (
              <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
                {items.map((item) => (
                  <button
                    key={item.variant_id}
                    type="button"
                    className="rounded-xl text-left outline-none focus-visible:ring-2 focus-visible:ring-ring"
                    onClick={() => {
                      setSelected(item)
                      setSelections({})
                    }}
                  >
                    <Card className="h-full transition-colors hover:bg-accent/40">
                      <CardHeader>
                        <div className="flex items-start justify-between gap-2">
                          <span className="flex size-9 items-center justify-center rounded-lg bg-secondary">
                            <Coffee aria-hidden="true" className="size-4" />
                          </span>
                          <Badge variant={item.sellable ? "default" : "secondary"}>
                            {item.sellable ? "Sellable" : "Unavailable"}
                          </Badge>
                        </div>
                        <CardTitle>{item.product.name}</CardTitle>
                        <CardDescription>{item.variant_name} · {item.category.name}</CardDescription>
                      </CardHeader>
                      <CardContent>
                        {item.price ? (
                          <p className="numeric-data text-lg font-bold">{formatVnd(item.price.amount_minor)}</p>
                        ) : (
                          <p className="font-medium text-destructive">Chưa có giá published</p>
                        )}
                        {!item.sellable && (
                          <p className="mt-2 text-xs text-muted-foreground">
                            {item.rejection_reasons.join(" · ")}
                          </p>
                        )}
                      </CardContent>
                    </Card>
                  </button>
                ))}
              </div>
            )}
          </section>
          <aside aria-label="Chi tiết thương mại" className="xl:sticky xl:top-24 xl:self-start">
            <CommercialDetail
              item={selected}
              branchId={branchId}
              selections={selections}
              setSelections={setSelections}
              onQuote={setSelected}
            />
          </aside>
        </div>
      )}

      {loading && (
        <div role="status" className="flex items-center gap-2 text-sm text-muted-foreground">
          <RefreshCw aria-hidden="true" className="size-4 animate-spin" />Đang tải menu thương mại…
        </div>
      )}
    </div>
  )
}

function CommercialDetail({
  item,
  branchId,
  selections,
  setSelections,
  onQuote,
}: {
  item: CommercialMenuItem | null
  branchId: string
  selections: Record<string, string[]>
  setSelections: (value: Record<string, string[]>) => void
  onQuote: (item: CommercialMenuItem) => void
}) {
  const [validating, setValidating] = useState(false)
  const [error, setError] = useState<string | null>(null)
  if (!item) {
    return (
      <Card>
        <CardContent className="py-10 text-center text-muted-foreground">
          Chọn một Variant để xem Price evidence và Modifiers.
        </CardContent>
      </Card>
    )
  }
  return (
    <Card>
      <CardHeader>
        <CardTitle>{item.product.name}</CardTitle>
        <CardDescription>{item.variant_name} · menu revision {item.menu_revision}</CardDescription>
      </CardHeader>
      <CardContent className="space-y-5">
        {item.price ? (
          <div>
            <p className="numeric-data text-2xl font-bold">{formatVnd(item.price.amount_minor)}</p>
            <p className="mt-1 break-all text-xs text-muted-foreground">
              Price Version {item.price.price_version_id}
            </p>
          </div>
        ) : (
          <Alert variant="destructive">
            <AlertTitle>Không có giá authoritative</AlertTitle>
            <AlertDescription>Variant không thể được hiển thị là purchasable.</AlertDescription>
          </Alert>
        )}
        {item.modifier_groups.map((group) => (
          <fieldset key={group.id} className="space-y-2 rounded-lg border p-3">
            <legend className="px-1 font-semibold">{group.name}</legend>
            <p className="text-xs text-muted-foreground">
              Chọn {group.minimum_selections}–{group.maximum_selections}
            </p>
            {group.options.map((option) => {
              const selectedOption = selections[group.id]?.includes(option.id) ?? false
              return (
                <label key={option.id} className="flex min-h-target items-center gap-2">
                  <Checkbox
                    checked={selectedOption}
                    onCheckedChange={(checked) => {
                      const existing = selections[group.id] ?? []
                      const next = checked === true
                        ? [...existing, option.id]
                        : existing.filter((id) => id !== option.id)
                      setSelections({ ...selections, [group.id]: next })
                    }}
                  />
                  {option.name}
                </label>
              )
            })}
          </fieldset>
        ))}
        {error && <p className="text-sm text-destructive">{error}</p>}
        {item.selections_valid && item.accepted && (
          <p className="flex items-center gap-2 text-sm font-medium text-success-foreground">
            <CheckCircle2 aria-hidden="true" className="size-4" />Quote được chấp nhận
          </p>
        )}
        <Button
          className="w-full"
          disabled={validating || !item.sellable}
          onClick={() => {
            setValidating(true)
            setError(null)
            void quoteVariant(branchId, item.variant_id, selections)
              .then(onQuote)
              .catch((caught: unknown) =>
                setError(caught instanceof Error ? caught.message : "Không thể xác minh Modifier.")
              )
              .finally(() => setValidating(false))
          }}
        >
          Xác minh Commercial Quote
        </Button>
      </CardContent>
    </Card>
  )
}

export { PosPage }
